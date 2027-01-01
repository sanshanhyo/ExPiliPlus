import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yuri/services/lua/workshop_catalog.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:yuri/extensions/bridge/lua_contract.dart';
import 'package:yuri/extensions/bridge/lua_external.dart';
import 'package:yuri/extensions/bridge/lua_projection.dart';
import 'package:yuri/extensions/yuri_bridge.dart';
import 'package:yuri_runtime/yuri_runtime.dart';
import 'package:yuri_runtime_native/yuri_runtime_native.dart';

export 'package:yuri_runtime/yuri_runtime.dart'
    show LuaLibraryReader, LuaRunner, LuaOption;

typedef LuaScript = LuaPlugin<LuaExternalAccess>;

/// Flutter adapter. The host has sole ownership of the lifecycle listener
/// and notifier identities, even after a hot reload or account change.
class LuaService extends LuaEngine<LuaExternalAccess> with ChangeNotifier {
  LuaService._(LuaRunner runner)
    : super(
        runner: runner,
        policy: yuriLuaPolicy,
        bindings: const YuriBridge(),
        project: YuriProjection.project,
        projectLibrary: YuriProjection.libraryView,
      );

  @visibleForTesting
  factory LuaService.forTesting(LuaRunner runner) => LuaService._(runner);
  static final instance = LuaService._(LuaRuntime.run);
  static bool get supported => LuaRuntime.supported;

  final _configuration = ValueNotifier<int>(0);
  ValueListenable<int> get configuration => _configuration;
  AppLifecycleListener? _lifecycle;

  @override
  void onStateChanged() => notifyListeners();
  @override
  void onRevisionChanged(int value) => _configuration.value = value;

  @override
  Future<void> init(String root) async {
    await super.init(root);
    if (identical(this, instance)) {
      await WorkshopCatalog.instance.attach(root, this);
    }
  }

  @override
  void ready() {
    observeMobileLifecycle();
    super.ready();
    if (identical(this, instance)) {
      unawaited(WorkshopCatalog.instance.checkInstalled());
    }
  }

  void observeMobileLifecycle() {
    _lifecycle ??= AppLifecycleListener(
      onHide: () => setBackgrounded(true),
      onShow: () => setBackgrounded(false),
    );
  }

  @override
  Future<void> shutdown() {
    _lifecycle?.dispose();
    _lifecycle = null;
    return super.shutdown();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _lifecycle = null;
    disposeEngine();
    _configuration.dispose();
    super.dispose();
  }
}
