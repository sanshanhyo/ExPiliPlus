// Executable contract checks for both backends, without an app or test package.
import 'dart:convert';
import 'dart:io';

import 'package:yuri_runtime_native/yuri_runtime_native.dart';

void require(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main() async {
  require(LuaRuntime.supported, 'Requested native backend unavailable');
  final header = File('vendor/lua.h').readAsStringSync();
  final version = ['MAJOR', 'MINOR', 'RELEASE']
      .map(
        (name) =>
            RegExp('LUA_VERSION_${name}_N\\s+(\\d+)').firstMatch(header)![1],
      )
      .join('.');
  require(
    version == luaInterpreterVersion,
    'Vendored interpreter version drift',
  );
  const api = 'return {f=function(x) return x end}';
  const payload = <String, Object?>{
    'numbers': [9007199254740993, -12, 2.5],
    'text': '你好\u0000☂',
  };
  final value = await LuaRuntime.run(api, 'f', payload);
  require(
    value is Map &&
        value['text'] == payload['text'] &&
        jsonEncode(value['numbers']) == jsonEncode(payload['numbers']),
    'Wire values changed',
  );
  const counter = 'local n=0; return {f=function() n=n+1; return n end}';
  final first = LuaResident(counter);
  final second = LuaResident(counter);
  try {
    require(await first.run('f', {}) == 1, 'First call failed');
    require(await first.run('f', {}) == 2, 'Resident state was lost');
    require(await second.run('f', {}) == 1, 'Resident sessions were shared');
    require(await LuaRuntime.run(counter, 'f', {}) == 1, 'One-shot was shared');
  } finally {
    first.dispose();
    second.dispose();
  }
  stdout.writeln('Lua $luaInterpreterVersion / ABI $luaNativeAbi OK');
}
