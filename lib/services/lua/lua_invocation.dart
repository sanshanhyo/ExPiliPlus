import 'dart:io';

/// This object is only visible to native providers. No directory, account ID
/// or Dart function is projected back into the Lua VM.
class LuaInvocation {
  const LuaInvocation({
    required this.method,
    required this.args,
    required this.permissions,
    required this.scriptId,
    required this.scope,
    required this.interactive,
    required this.directory,
    required this.library,
    required bool Function() isActive,
  }) : _current = isActive;
  final String method, scriptId, scope;
  final Map<String, Object?> args;
  final Set<String> permissions;
  final bool interactive;
  final Directory directory;
  final Future<Map<String, Object?>> Function(List<String> permissions) library;
  final bool Function() _current;
  bool get active => _current();
}
