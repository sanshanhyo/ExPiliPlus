// A disposable process handles either one metadata/ordinary call or one
// opt-in resident script. Only the resident protocol uses line-delimited JSON.
// A hard wall-clock limit also bounds work inside Lua's native library routines.
#import <Foundation/Foundation.h>
#import <sys/time.h>
#import <unistd.h>
#import "lua.h"
#import "lauxlib.h"
#import "lualib.h"

enum {
    requestLimit = 512 * 1024, scriptLimit = 64 * 1024,
    responseLimit = 128 * 1024, heapLimit = 4 * 1024 * 1024,
    maxDepth = 20, maxNodes = 8192
};

static size_t allocated;
static size_t textBytes;
static int nodes;
static int ticks = 1000;

static _Noreturn void fail(const char *message) {
    fprintf(stderr, "%.1024s", message ?: "脚本执行失败");
    fflush(stderr);
    _exit(1);
}

static void *allocate(void *unused, void *ptr, size_t oldSize, size_t size) {
    if (!ptr) oldSize = 0;  // oldSize otherwise encodes the new Lua object type.
    if (!size) {
        free(ptr);
        allocated -= oldSize;
        return NULL;
    }
    if (size > heapLimit - allocated + oldSize) return NULL;
    void *next = realloc(ptr, size);
    if (next) allocated = allocated - oldSize + size;
    return next;
}

static int panicHandler(lua_State *L) {
    fail(lua_type(L, -1) == LUA_TSTRING ? lua_tostring(L, -1) : "脚本内存不足");
}

static void countHook(lua_State *L, lua_Debug *unused) {
    if (--ticks <= 0) fail("脚本超出指令限制");
}

static void initRuntime(lua_State *L) {
    lua_atpanic(L, panicHandler);
    // Never call luaL_openlibs. Open base against a private globals table and
    // replace it with an explicit allowlist before running the user's chunk.
    luaopen_base(L);
    lua_newtable(L);
    const char *const names[] = {
        "assert", "error", "ipairs", "next", "pairs", "select", "tonumber",
        "tostring", "type", "_VERSION", NULL
    };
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
    for (NSString *name in @[@"dump", @"pack", @"unpack", @"packsize"]) {
        lua_pushnil(L);
        lua_setfield(L, -2, name.UTF8String);
    }
    lua_pop(L, 1);
    lua_sethook(L, countHook, LUA_MASKCOUNT, 1000);
}

static void pushString(lua_State *L, NSString *string) {
    NSData *data = [string dataUsingEncoding:NSUTF8StringEncoding];
    lua_pushlstring(L, data.bytes, data.length);
}

static void pushJSON(lua_State *L, id value, int depth) {
    if (depth > maxDepth || !lua_checkstack(L, 4)) fail("输入嵌套过深");
    if ([value isKindOfClass:[NSString class]]) {
        pushString(L, value);
    } else if ([value isKindOfClass:[NSNumber class]]) {
        if (CFGetTypeID((CFTypeRef)value) == CFBooleanGetTypeID()) {
            lua_pushboolean(L, [value boolValue]);
        } else if (CFNumberIsFloatType((CFNumberRef)value)) {
            lua_pushnumber(L, [value doubleValue]);
        } else {
            lua_pushinteger(L, [value longLongValue]);
        }
    } else if ([value isKindOfClass:[NSArray class]]) {
        lua_createtable(L, (int)[value count], 0);
        int index = 1;
        for (id item in value) {
            pushJSON(L, item, depth + 1);
            lua_rawseti(L, -2, index++);
        }
    } else if ([value isKindOfClass:[NSDictionary class]]) {
        lua_createtable(L, 0, (int)[value count]);
        for (NSString *key in value) {
            pushString(L, key);
            pushJSON(L, value[key], depth + 1);
            lua_rawset(L, -3);
        }
    } else {
        lua_pushnil(L);
    }
}

static NSString *readString(lua_State *L, int index) {
    size_t size;
    const char *bytes = lua_tolstring(L, index, &size);
    if (size > responseLimit - textBytes) fail("脚本输出过长");
    textBytes += size;
    NSString *value = [[[NSString alloc] initWithBytes:bytes length:size
                                             encoding:NSUTF8StringEncoding] autorelease];
    if (!value) fail("脚本输出必须是 UTF-8 文本");
    return value;
}

// Traverse only raw values. Count each occurrence, even if several fields
// reference the same object, so deeply shared or circular tables stay bounded.
static id readJSON(lua_State *L, int depth, BOOL metadata) {
    if (depth > maxDepth || ++nodes > maxNodes || !lua_checkstack(L, 4)) {
        fail("脚本输出层级或项目过多");
    }
    switch (lua_type(L, -1)) {
        case LUA_TNIL: return [NSNull null];
        case LUA_TBOOLEAN: return lua_toboolean(L, -1) ? @YES : @NO;
        case LUA_TSTRING: return readString(L, -1);
        case LUA_TNUMBER:
            if (lua_isinteger(L, -1)) return @(lua_tointeger(L, -1));
            if (!isfinite(lua_tonumber(L, -1))) fail("脚本返回了无效数字");
            return @(lua_tonumber(L, -1));
        case LUA_TTABLE: break;
        default: fail("脚本返回值必须可转换为 JSON");
    }
    size_t length = lua_rawlen(L, -1);
    if (length > maxNodes) fail("脚本列表过长");
    if (length) {
        // Only a contiguous, one-based table can be represented as an array.
        size_t count = 0;
        lua_pushnil(L);
        while (lua_next(L, -2)) {
            if (!lua_isinteger(L, -2) || lua_tointeger(L, -2) < 1 ||
                (size_t)lua_tointeger(L, -2) > length) fail("列表索引不连续");
            count++;
            lua_pop(L, 1);
        }
        if (count != length) fail("列表索引不连续");
        NSMutableArray *array = [NSMutableArray arrayWithCapacity:length];
        for (size_t i = 1; i <= length; i++) {
            lua_rawgeti(L, -1, (lua_Integer)i);
            [array addObject:readJSON(L, depth + 1, NO)];
            lua_pop(L, 1);
        }
        return array;
    }
    NSMutableDictionary *object = [NSMutableDictionary dictionary];
    lua_pushnil(L);
    while (lua_next(L, -2)) {
        if (lua_type(L, -2) != LUA_TSTRING) fail("对象键必须是字符串");
        if (!(metadata && lua_isfunction(L, -1))) {
            NSString *key = readString(L, -2);
            object[key] = readJSON(L, depth + 1, NO);
        }
        lua_pop(L, 1);
    }
    return object;
}

// Manifest inspection uses the same request as the SDK (empty handler).
// Validate declared entry points without invoking them or looking up metatables.
static void checkHooks(lua_State *L) {
    lua_pushliteral(L, "hooks");
    lua_rawget(L, -2);
    if (lua_istable(L, -1)) {
        const size_t count = lua_rawlen(L, -1);
        if (count > 18) fail("声明入口过多");
        for (size_t i = 1; i <= count; ++i) {
            lua_rawgeti(L, -1, (lua_Integer)i);
            if (lua_type(L, -1) != LUA_TSTRING) fail("入口名须为字符串");
            lua_pushvalue(L, -1);
            lua_rawget(L, -4);
            if (!lua_isfunction(L, -1)) {
                fprintf(stderr, "未定义入口函数 %.64s", lua_tostring(L, -2));
                _exit(1);
            }
            lua_pop(L, 2);
        }
    }
    lua_pop(L, 1);
}

static void execute(lua_State *L, NSData *payload, BOOL first, BOOL resident) {
    NSDictionary *request = [NSJSONSerialization JSONObjectWithData:payload options:0 error:NULL];
    if (![request isKindOfClass:[NSDictionary class]] ||
        ![request[@"source"] isKindOfClass:[NSString class]] ||
        ![request[@"handler"] isKindOfClass:[NSString class]] ||
        ![request[@"input"] isKindOfClass:[NSDictionary class]]) fail("脚本请求格式错误");
    NSData *source = [request[@"source"] dataUsingEncoding:NSUTF8StringEncoding];
    NSString *handler = request[@"handler"];
    if (source.length > scriptLimit || handler.length > 128) fail("脚本过长");
    if (resident && (!handler.length || (!first && source.length))) fail("脚本会话已变更");
    ticks = 1000;
    nodes = 0;
    textBytes = 0;
    lua_sethook(L, countHook, LUA_MASKCOUNT, 1000);
    if (first) {
        if (luaL_loadbufferx(L, source.bytes, source.length, "=script", "t") != LUA_OK ||
            lua_pcall(L, 0, 1, 0) != LUA_OK) panicHandler(L);
        if (!lua_istable(L, -1)) fail("脚本须返回插件表");
    }
    if (!handler.length) checkHooks(L);
    else {
        pushString(L, handler);
        lua_rawget(L, -2);
        if (!lua_isfunction(L, -1)) fail("未找到脚本函数");
        pushJSON(L, request[@"input"], 0);
        if (lua_pcall(L, 1, 1, 0) != LUA_OK) panicHandler(L);
    }
    id result = readJSON(L, 0, handler.length == 0);
    lua_settop(L, 1);  // Only the root table remains between requests.
    NSData *data = [NSJSONSerialization dataWithJSONObject:result
                       options:NSJSONWritingFragmentsAllowed error:NULL];
    if (!data || data.length > responseLimit) fail("脚本输出过长");
    if (fwrite(data.bytes, 1, data.length, stdout) != data.length ||
        (resident && fputc('\n', stdout) == EOF) || fflush(stdout)) fail("输出失败");
}

int main(int argc, const char *argv[]) {
    const BOOL resident = argc == 2 && strcmp(argv[1], "--resident") == 0;
    @autoreleasepool {
        lua_State *L = lua_newstate(allocate, NULL, arc4random());
        if (!L) fail("无法初始化 Lua");
        initRuntime(L);
        BOOL first = YES;
        do {
            @autoreleasepool {
                // A parent that disconnects or stops reading cannot leave an idle helper.
                alarm(first ? 2 : 60);
                static char bytes[requestLimit + 2];
                size_t length;
                if (resident) {
                    if (!fgets(bytes, sizeof(bytes), stdin)) break;
                    length = strlen(bytes);
                    if (!length || bytes[length - 1] != '\n') fail("脚本输入过长");
                    length--;
                } else {
                    length = fread(bytes, 1, sizeof(bytes), stdin);
                }
                if (!length || length > requestLimit || ferror(stdin)) fail("脚本输入过长");
                struct itimerval budget = {.it_value = {.tv_usec = 250000}};
                if (setitimer(ITIMER_REAL, &budget, NULL)) fail("无法设置脚本时限");
                execute(L, [NSData dataWithBytesNoCopy:bytes length:length freeWhenDone:NO], first, resident);
                first = NO;
            }
        } while (resident);
        lua_close(L);
    }
    return 0;
}
