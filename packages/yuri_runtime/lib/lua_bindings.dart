import 'dart:io';

import 'package:yuri_runtime/lua_invocation.dart';

/// Each enabled extension receives its own short-lived set of grants.
abstract interface class LuaSessionAccess {
  void clear();
  bool accepts(String topic);
  void record(String label);
}

typedef LuaRecipient = bool Function(Object payload);

/// Trusted operations live in the embedding app, never in a script.
/// Implementations must check [LuaInvocation.active] after async boundaries.
abstract interface class LuaBindings<A extends LuaSessionAccess> {
  A createAccess();
  Future<Object?> invoke(
    LuaInvocation call, {
    required A access,
    required Map<String, String> services,
    required Map<String, LuaRecipient> recipients,
  });
  void forget(String scope);
  Future<void> clearData(Directory directory);
}
