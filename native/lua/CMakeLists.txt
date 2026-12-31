cmake_minimum_required(VERSION 3.14)
project(yuri_lua LANGUAGES C)

# Only build the vendored, restricted interpreter and our FFI bridge.
# Avoid globbing so adding a vendor file cannot silently enable another module.
set(lua_vendor "${CMAKE_CURRENT_SOURCE_DIR}/../../macos/Lua/vendor")
set(lua_sources
  lapi.c lauxlib.c lbaselib.c lcode.c lctype.c ldebug.c ldo.c ldump.c
  lfunc.c lgc.c llex.c lmathlib.c lmem.c lobject.c lopcodes.c lparser.c
  lstate.c lstring.c lstrlib.c ltable.c ltablib.c ltm.c lundump.c
  lutf8lib.c lvm.c lzio.c)
list(TRANSFORM lua_sources PREPEND "${lua_vendor}/")

add_library(yuri_lua SHARED yuri_lua.c ${lua_sources})
target_include_directories(yuri_lua PRIVATE "${lua_vendor}")
set_target_properties(yuri_lua PROPERTIES C_STANDARD 11 C_STANDARD_REQUIRED ON
  C_VISIBILITY_PRESET hidden)
set(lua_config "${CMAKE_CURRENT_SOURCE_DIR}/yuri_config.h")
if(MSVC)
  target_compile_definitions(yuri_lua PRIVATE _CRT_SECURE_NO_WARNINGS NOMINMAX)
  target_compile_options(yuri_lua PRIVATE "/FI${lua_config}" /utf-8 /Gy /Gw
    "$<$<NOT:$<CONFIG:Debug>>:/O1>")
  target_link_options(yuri_lua PRIVATE "$<$<NOT:$<CONFIG:Debug>>:/OPT:REF,ICF>")
else()
  target_compile_options(yuri_lua PRIVATE -include "${lua_config}"
    -ffunction-sections -fdata-sections "$<$<NOT:$<CONFIG:Debug>>:-Os>")
endif()

if(WIN32)
  set_target_properties(yuri_lua PROPERTIES PREFIX "")
elseif(ANDROID OR CMAKE_SYSTEM_NAME STREQUAL "Linux")
  target_link_libraries(yuri_lua PRIVATE m)
  target_link_options(yuri_lua PRIVATE -Wl,--gc-sections -Wl,-z,max-page-size=16384
    -Wl,--no-undefined -Wl,--exclude-libs,ALL)
endif()
