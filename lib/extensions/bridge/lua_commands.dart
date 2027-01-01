import 'package:yuri/extensions/bridge/lua_command_contract.dart';
import 'package:yuri_runtime/lua_invocation.dart';

/// Bridges are attached only by the live app. The offline SDK has no player or
/// navigator and cannot dispatch host actions.
abstract final class LuaCommandBridge {
  static Future<Object?> Function(LuaInvocation call)? playback;
  static bool Function(String route)? open;
  static bool Function(String script, String message)? notify;
  static Map<String, Object?>? theme;
  static Map<String, Object?>? window;
}

Future<Object?> runLuaCommand(LuaInvocation call) async {
  final op = luaCommandOperations[call.method];
  if (op == null ||
      !call.active ||
      !op.permissions.every(call.permissions.contains) ||
      (op.interactive && !call.interactive)) {
    throw StateError('command unavailable');
  }
  final args = call.args;
  if (args.keys.any((k) => !op.args.containsKey(k))) {
    throw const FormatException('unknown command argument');
  }
  switch (call.method) {
    case 'theme.snapshot':
      return LuaCommandBridge.theme ?? (throw StateError('theme unavailable'));
    case 'window.snapshot':
      return LuaCommandBridge.window ??
          (throw StateError('window unavailable'));
    case 'ui.open':
      final route = luaDestinations[args['page']];
      if (route == null) throw const FormatException('unknown destination');
      return LuaCommandBridge.open?.call(route) ?? false;
    case 'ui.notify':
      final text = args['text'];
      if (text is! String ||
          text.trim().isEmpty ||
          text.runes.length > 120 ||
          RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(text)) {
        throw const FormatException('invalid message');
      }
      return LuaCommandBridge.notify?.call(call.scriptId, text.trim()) ?? false;
    default:
      final playback = LuaCommandBridge.playback;
      if (playback == null) throw StateError('player unavailable');
      if (call.method != 'player.snapshot' &&
          call.method != 'player.media' &&
          (args['session'] is! String || (args['session'] as String).isEmpty)) {
        throw const FormatException('missing playback session');
      }
      return playback(call);
  }
}
