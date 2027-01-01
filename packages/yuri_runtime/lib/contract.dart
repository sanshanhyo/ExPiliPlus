/// Platform-neutral descriptors. This entry point never opens a VM or loads a
/// Flutter library, and is safe for the offline SDK generator to import.
library;

import 'dart:convert';

import 'package:yuri_runtime/lua_operation.dart';
import 'package:yuri_runtime_native/limits.dart';

export 'package:yuri_runtime/lua_operation.dart';
export 'package:yuri_runtime/lua_storage_contract.dart';
export 'package:yuri_runtime/lua_ui_contract.dart';
export 'package:yuri_runtime_native/limits.dart'
    show luaNativeAbi, luaInterpreterVersion;

part 'src/manifest.dart';
part 'src/requests.dart';

const yuriRuntimeVersion = '1.0.0';
const yuriSdkVersion = '1.0.0';
const luaApiVersion = 1;

/// Application policy shared between the offline inspector and production
/// host. Unregistered operations fail closed.
class LuaPolicy {
  const LuaPolicy({
    required this.hookPermissions,
    required this.permissionLabels,
    required this.operations,
    required this.events,
    this.contentSources = const {},
    this.contentTypes = const {},
    this.contentFields = const {},
    this.privatePermissions = const {},
    this.externalPermissions = const {},
    this.externalExclusive = const {},
    this.boundMethods = const {},
    this.serviceSlots = 0,
    this.topicCount = 0,
    this.libraryPermissions = const {},
    this.requireSubscription = const {},
    this.readOnlyHooks = const {},
    this.readOnlyOperations = const {},
    this.interactiveHooks = const {},
    this.stateHooks = const {},
    this.userLibraryHooks = const {},
    this.externalMethods = const {},
    this.additionalLimits = const {},
    this.objectTypes = const [],
    this.inspect,
  });

  final Map<String, List<String>> hookPermissions, contentTypes;
  final Map<String, String> permissionLabels,
      contentSources,
      contentFields,
      libraryPermissions;
  final Map<String, LuaOperation> operations, events;
  final Set<String> privatePermissions,
      externalExclusive,
      boundMethods,
      readOnlyHooks,
      interactiveHooks,
      stateHooks,
      userLibraryHooks;
  final Map<String, String> externalPermissions;
  final Map<String, LuaOperation> externalMethods, readOnlyOperations;
  final int serviceSlots, topicCount;
  final Map<String, int> additionalLimits;
  final List<String> objectTypes;
  final Map<String, Object?>? Function(String)? inspect;

  /// Permissions which must be backed by a source or a compatible query.
  final Map<String, Set<String>> requireSubscription;

  bool isScoped(String permission) =>
      privatePermissions.contains(permission) ||
      externalPermissions.containsKey(permission) ||
      externalExclusive.contains(permission);
}

const luaHostVersions = {
  'api': luaApiVersion,
  'version': luaCapabilityVersion,
  'runtimeVersion': yuriRuntimeVersion,
  'sdkVersion': yuriSdkVersion,
  'nativeAbi': luaNativeAbi,
  'luaVersion': luaInterpreterVersion,
};
