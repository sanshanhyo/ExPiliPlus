// One bounded interpreter per invocation or opted-in worker session.
// Dart validates JSON on both ends; this private FFI wire format preserves
// int64, double, boolean and UTF-8 values without a second JSON library.
#include "yuri_config.h"
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#define YURI_EXPORT __declspec(dllexport)
static uint64_t monotonic_ms(void) { return GetTickCount64(); }
#else
#define YURI_EXPORT __attribute__((visibility("default"), used))
static uint64_t monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts)) return UINT64_MAX;
    return (uint64_t)ts.tv_sec * 1000 + (uint64_t)ts.tv_nsec / 1000000;
}
#endif

enum {
    heap_limit = 4 * 1024 * 1024, max_text = 128 * 1024,
    max_wire_input = 768 * 1024, max_wire_output = 256 * 1024,
    max_depth = 20, max_nodes = 8192, deadline_ms = 250,
    t_null = 0, t_false, t_true, t_int, t_double, t_string, t_array, t_object
};

// Wire tags are shared with lua_embedded.dart, independent of limit values.
typedef struct {
    const uint8_t *input;
    uint32_t remaining;
    uint8_t *output;
    uint32_t written;
    size_t allocated;
    uint64_t start;
    unsigned ticks, polls, input_nodes, output_nodes, text_bytes;
} Request;

static Request *current(lua_State *L) {
    return *(Request **)lua_getextraspace(L);
}

static void *bounded_alloc(void *ud, void *ptr, size_t old, size_t size) {
    Request *r = (Request *)ud;
    if (!ptr) old = 0;
    if (!size) {
        free(ptr);
        r->allocated -= old;
        return NULL;
    }
    if (size > heap_limit - r->allocated + old) return NULL;
    void *next = realloc(ptr, size);
    if (next) r->allocated = r->allocated - old + size;
    return next;
}

static void deadline(lua_State *L) {
    if (monotonic_ms() - current(L)->start >= deadline_ms)
        luaL_error(L, "脚本运行超时");
}

// Native pattern matching and table.move may skip the VM count hook.
void yuri_lua_poll(lua_State *L) {
    if ((++current(L)->polls & 255u) == 0) deadline(L);
}

static void hook(lua_State *L, lua_Debug *unused) {
    (void)unused;
    if (++current(L)->ticks >= 10000) luaL_error(L, "脚本超出指令限制");
    deadline(L);
}

static void open_libraries(lua_State *L) {
    static const char *const names[] = {
        "assert", "error", "ipairs", "next", "pairs", "select",
        "tonumber", "tostring", "type", "_VERSION", NULL
    };
    static const char *const excluded[] = {"dump", "pack", "unpack", "packsize", NULL};
    luaopen_base(L);
    lua_newtable(L);
    for (int i = 0; names[i]; i++) {
        lua_getfield(L, -2, names[i]);
        lua_setfield(L, -2, names[i]);
    }
    lua_rawseti(L, LUA_REGISTRYINDEX, LUA_RIDX_GLOBALS);
    lua_pop(L, 1);
    luaL_requiref(L, LUA_MATHLIBNAME, luaopen_math, 1);
    lua_pop(L, 1);
    luaL_requiref(L, LUA_TABLIBNAME, luaopen_table, 1);
    lua_pop(L, 1);
    luaL_requiref(L, LUA_UTF8LIBNAME, luaopen_utf8, 1);
    lua_pop(L, 1);
    luaL_requiref(L, LUA_STRLIBNAME, luaopen_string, 1);
    for (int i = 0; excluded[i]; i++) {
        lua_pushnil(L);
        lua_setfield(L, -2, excluded[i]);
    }
    lua_pop(L, 1);
    lua_sethook(L, hook, LUA_MASKCOUNT, 100);
}

static const uint8_t *take(lua_State *L, uint32_t size) {
    Request *r = current(L);
    if (size > r->remaining) luaL_error(L, "脚本输入格式错误");
    const uint8_t *data = r->input;
    r->input += size;
    r->remaining -= size;
    return data;
}

static uint32_t read_count(lua_State *L) {
    uint32_t n;
    memcpy(&n, take(L, 4), 4);
    return n;
}

static void push_value(lua_State *L, unsigned depth) {
    if (depth > max_depth || ++current(L)->input_nodes > max_nodes || !lua_checkstack(L, 4))
        luaL_error(L, "脚本输入层级或项目过多");
    yuri_lua_poll(L);
    int tag = *take(L, 1);
    switch (tag) {
        case t_null: lua_pushnil(L); break;
        case t_false: case t_true: lua_pushboolean(L, tag == t_true); break;
        case t_int: {
            int64_t v;
            memcpy(&v, take(L, 8), 8);
            lua_pushinteger(L, (lua_Integer)v);
            break;
        }
        case t_double: {
            double v;
            memcpy(&v, take(L, 8), 8);
            if (!isfinite(v)) luaL_error(L, "无效数字");
            lua_pushnumber(L, v);
            break;
        }
        case t_string: {
            uint32_t n = read_count(L);
            lua_pushlstring(L, (const char *)take(L, n), n);
            break;
        }
        case t_array: case t_object: {
            uint32_t n = read_count(L);
            if (n > max_nodes) luaL_error(L, "脚本输入项目过多");
            lua_createtable(L, tag == t_array ? (int)n : 0, tag == t_object ? (int)n : 0);
            for (uint32_t i = 0; i < n; i++) {
                if (tag == t_object) {
                    uint32_t len = read_count(L);
                    lua_pushlstring(L, (const char *)take(L, len), len);
                }
                push_value(L, depth + 1);
                if (tag == t_object) lua_rawset(L, -3);
                else lua_rawseti(L, -2, (lua_Integer)i + 1);
            }
            break;
        }
        default: luaL_error(L, "脚本输入格式错误");
    }
}

static void emit(lua_State *L, const void *data, size_t n) {
    Request *r = current(L);
    if (n > max_wire_output - r->written) luaL_error(L, "脚本输出过长");
    if (n) memcpy(r->output + r->written, data, n);
    r->written += (uint32_t)n;
}

static void emit_tag(lua_State *L, uint8_t tag) {
    emit(L, &tag, 1);
}

static void emit_string(lua_State *L, int index) {
    size_t n;
    const char *value = lua_tolstring(L, index, &n);
    Request *r = current(L);
    if (n > max_text - r->text_bytes) luaL_error(L, "脚本输出过长");
    r->text_bytes += (uint32_t)n;
    uint32_t len = (uint32_t)n;
    emit(L, &len, 4);
    emit(L, value, n);
}

static void emit_value(lua_State *L, unsigned depth, int metadata) {
    Request *r = current(L);
    if (depth > max_depth || ++r->output_nodes > max_nodes || !lua_checkstack(L, 4))
        luaL_error(L, "脚本输出层级或项目过多");
    yuri_lua_poll(L);
    switch (lua_type(L, -1)) {
        case LUA_TNIL: emit_tag(L, t_null); return;
        case LUA_TBOOLEAN: emit_tag(L, lua_toboolean(L, -1) ? t_true : t_false); return;
        case LUA_TSTRING: emit_tag(L, t_string); emit_string(L, -1); return;
        case LUA_TNUMBER:
            if (lua_isinteger(L, -1)) {
                int64_t n = lua_tointeger(L, -1);
                emit_tag(L, t_int);
                emit(L, &n, 8);
            } else {
                double n = lua_tonumber(L, -1);
                if (!isfinite(n)) luaL_error(L, "脚本返回了无效数字");
                emit_tag(L, t_double);
                emit(L, &n, 8);
            }
            return;
        case LUA_TTABLE: break;
        default: luaL_error(L, "脚本返回值必须可转换为 JSON");
    }
    size_t length = lua_rawlen(L, -1);
    if (length > max_nodes) luaL_error(L, "脚本列表过长");
    uint32_t n = 0;
    emit_tag(L, length ? t_array : t_object);
    uint32_t count_offset = r->written;
    emit(L, &n, 4);
    lua_pushnil(L);
    while (lua_next(L, -2)) {
        yuri_lua_poll(L);
        if (length) {
            if (!lua_isinteger(L, -2) || lua_tointeger(L, -2) < 1 ||
                (uint64_t)lua_tointeger(L, -2) > length)
                luaL_error(L, "列表索引不连续");
            n++;
        } else {
            if (lua_type(L, -2) != LUA_TSTRING) luaL_error(L, "对象键必须是字符串");
            if (!(metadata && lua_isfunction(L, -1))) {
                emit_string(L, -2);
                emit_value(L, depth + 1, 0);
                n++;
            }
        }
        lua_pop(L, 1);
    }
    if (length) {
        if (length != n) luaL_error(L, "列表索引不连续");
        for (uint32_t i = 1; i <= n; i++) {
            lua_rawgeti(L, -1, i);
            emit_value(L, depth + 1, 0);
            lua_pop(L, 1);
        }
    }
    memcpy(r->output + count_offset, &n, 4);
}

static void validate_hooks(lua_State *L) {
    lua_pushliteral(L, "hooks");
    lua_rawget(L, -2);
    if (lua_istable(L, -1)) {
        size_t count = lua_rawlen(L, -1);
        if (count > 18) luaL_error(L, "声明入口过多");
        for (size_t i = 1; i <= count; i++) {
            lua_rawgeti(L, -1, (lua_Integer)i);
            if (lua_type(L, -1) != LUA_TSTRING) luaL_error(L, "入口名须为字符串");
            lua_pushvalue(L, -1);
            lua_rawget(L, -4);
            if (!lua_isfunction(L, -1)) luaL_error(L, "未定义入口函数 %s", lua_tostring(L, -2));
            lua_pop(L, 2);
        }
    }
    lua_pop(L, 1);
}

// The entire lifecycle that may allocate or throw is inside lua_pcall.
static int invoke(lua_State *L) {
    uint32_t source_len = read_count(L);
    if (source_len > 65536) return luaL_error(L, "脚本过长");
    const char *source = (const char *)take(L, source_len);
    uint32_t handler_len = read_count(L);
    if (handler_len > 512) return luaL_error(L, "入口名过长");
    const char *handler = (const char *)take(L, handler_len);
    // Bind the VM to one immutable source. Following frames omit the chunk.
    static const char plugin_key = 0;
    if (lua_rawgetp(L, LUA_REGISTRYINDEX, &plugin_key) == LUA_TNIL) {
        lua_pop(L, 1);
        open_libraries(L);
        if (luaL_loadbufferx(L, source, source_len, "=script", "t") != LUA_OK)
            return lua_error(L);
        lua_call(L, 0, 1);
        if (!lua_istable(L, -1)) return luaL_error(L, "脚本须返回插件表");
        lua_pushvalue(L, -1);
        lua_rawsetp(L, LUA_REGISTRYINDEX, &plugin_key);
    } else if (source_len || !handler_len) {
        return luaL_error(L, "脚本会话已变更");
    }
    if (!handler_len) validate_hooks(L);
    else {
        lua_pushlstring(L, handler, handler_len);
        lua_rawget(L, -2);
        if (!lua_isfunction(L, -1)) return luaL_error(L, "未找到脚本函数");
        push_value(L, 0);
        if (current(L)->remaining || !lua_istable(L, -1)) return luaL_error(L, "脚本输入格式错误");
        lua_call(L, 1, 1);
    }
    emit_value(L, 0, !handler_len);
    deadline(L);
    return 0;
}

// Include the upstream license in every delivered binary, including stripped builds.
static const char lua_license[] =
    "Copyright (C) 1994-2026 Lua.org, PUC-Rio.\n"
    "\n"
    "Permission is hereby granted, free of charge, to any person obtaining\n"
    "a copy of this software and associated documentation files (the\n"
    "\"Software\"), to deal in the Software without restriction, including\n"
    "without limitation the rights to use, copy, modify, merge, publish,\n"
    "distribute, sublicense, and/or sell copies of the Software, and to\n"
    "permit persons to whom the Software is furnished to do so, subject to\n"
    "the following conditions:\n"
    "\n"
    "The above copyright notice and this permission notice shall be\n"
    "included in all copies or substantial portions of the Software.\n"
    "\n"
    "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND,\n"
    "EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF\n"
    "MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.\n"
    "IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY\n"
    "CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,\n"
    "TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE\n"
    "SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.\n"
    ;

YURI_EXPORT uint32_t yuri_lua_abi(void) {
    const volatile char *license = lua_license;
    return license[0] == 'C' ? 1 : 0;
}

YURI_EXPORT void *yuri_lua_alloc(uint32_t size) {
    return size <= max_wire_input ? malloc(size) : NULL;
}

YURI_EXPORT void yuri_lua_free(void *ptr) { free(ptr); }

typedef struct {
    Request request;
    lua_State *L;
} Session;

static int initialize(Session *s, uint32_t seed) {
    s->L = lua_newstate(bounded_alloc, &s->request, seed);
    if (!s->L) return 0;
    *(Request **)lua_getextraspace(s->L) = &s->request;
    return 1;
}

// A positive size means a successful result. Negative sizes are bounded error
// messages, and zero means a bootstrap/allocation failure. Any execution error
// disposes the VM to avoid observing partially mutated globals after a fault.
YURI_EXPORT int32_t yuri_lua_session_run(Session *s, const uint8_t *input,
                                        uint32_t input_length, uint8_t *output,
                                        uint32_t capacity) {
    if (!s || !s->L || !output || !input || input_length > max_wire_input ||
        capacity < max_wire_output) return 0;
    Request *r = &s->request;
    size_t allocated = r->allocated;
    memset(r, 0, sizeof(*r));
    r->allocated = allocated;
    r->input = input;
    r->remaining = input_length;
    r->output = output;
    r->start = monotonic_ms();
    if (r->start == UINT64_MAX) return 0;
    lua_State *L = s->L;
    lua_sethook(L, hook, LUA_MASKCOUNT, 100);
    lua_pushcfunction(L, invoke);
    int status = lua_pcall(L, 0, 0, 0);
    int32_t size = (int32_t)r->written;
    if (status != LUA_OK) {
        size_t n = 0;
        const char *err = lua_type(L, -1) == LUA_TSTRING ? lua_tolstring(L, -1, &n) : NULL;
        if (n > 1024) n = 1024;
        if (n) memcpy(output, err, n);
        size = -(int32_t)n;
        lua_close(L);
        s->L = NULL;
    }
    r->input = NULL;
    r->output = NULL;
    return size;
}

YURI_EXPORT Session *yuri_lua_session_create(uint32_t seed) {
    Session *s = (Session *)calloc(1, sizeof(*s));
    if (s && initialize(s, seed)) return s;
    free(s);
    return NULL;
}

YURI_EXPORT void yuri_lua_session_destroy(Session *s) {
    if (!s) return;
    if (s->L) lua_close(s->L);
    free(s);
}

YURI_EXPORT int32_t yuri_lua_run(const uint8_t *input, uint32_t input_length,
                                uint8_t *output, uint32_t capacity, uint32_t seed) {
    Session s = {0};
    if (!initialize(&s, seed)) return 0;
    int32_t size = yuri_lua_session_run(&s, input, input_length, output, capacity);
    if (s.L) lua_close(s.L);
    return size;
}
