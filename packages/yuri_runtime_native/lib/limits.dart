/// Versions of the embedded interpreter and its host ABI (not the SDK API).
const luaNativeAbi = 1;
const luaInterpreterVersion = '5.5.1';

/// Maximum number of concurrently warm interpreters, regardless of account.
const luaResidentLimit = 3;
const luaResidentIdleSeconds = 45;

/// ABI 1 originally exposed only one-shot execution. Treat partial upgrades
/// as unavailable rather than advertising sessions the worker cannot run.
bool supportsLuaBridge(bool Function(String) provides) => const [
  'yuri_lua_abi',
  'yuri_lua_alloc',
  'yuri_lua_free',
  'yuri_lua_run',
  'yuri_lua_session_create',
  'yuri_lua_session_run',
  'yuri_lua_session_destroy',
].every(provides);
