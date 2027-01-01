#ifndef YURI_LUA_CONFIG_H
#define YURI_LUA_CONFIG_H

/* Force-include for the embedded interpreter and all of its Lua sources.
 * These limits keep native recursion within mobile worker stack bounds. */
#define YURI_LUA_EMBEDDED 1
#define LUAI_MAXCCALLS 100
#define MAXCCALLS 100
#define LUAI_MAXSTACK 100000
struct lua_State;
void yuri_lua_poll(struct lua_State *L);
#endif
