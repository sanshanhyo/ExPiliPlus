import 'dart:io';

import 'package:yuri/extensions/bridge/lua_commands.dart';
import 'package:yuri/extensions/bridge/lua_data.dart';
import 'package:yuri/extensions/bridge/lua_external.dart';
import 'package:yuri/extensions/bridge/lua_media.dart';
import 'package:yuri/extensions/yuri_contract.dart';
import 'package:yuri_runtime/yuri_runtime.dart';

/// Application-side providers. The runtime owns admission, budgets and
/// cancellation. Providers apply their own account and resource checks before
/// touching an application service. No Flutter object is returned to the VM.
final class YuriBridge implements LuaBindings<LuaExternalAccess> {
  const YuriBridge();

  @override
  LuaExternalAccess createAccess() => LuaExternalAccess();

  @override
  void forget(String scope) => LuaMedia.forget(scope);

  @override
  Future<void> clearData(Directory directory) =>
      clearLuaDataDirectory(directory);

  @override
  Future<Object?> invoke(
    LuaInvocation call, {
    required LuaExternalAccess access,
    required Map<String, String> services,
    required Map<String, LuaRecipient> recipients,
  }) {
    if (!call.active) throw StateError('expired');
    final method = call.method;
    if (luaDataOperations.containsKey(method)) return runLuaData(call);
    if (luaMediaOperations.containsKey(method)) return runLuaMedia(call);
    if (luaCommandOperations.containsKey(method)) return runLuaCommand(call);
    if (luaExternalOperations.containsKey(method)) {
      return runLuaExternal(
        call,
        access: access,
        services: services,
        recipients: recipients,
      );
    }
    throw const FormatException('unknown host method');
  }
}
