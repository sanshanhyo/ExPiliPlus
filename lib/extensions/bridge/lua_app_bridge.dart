import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/extensions/bridge/lua_command_contract.dart';
import 'package:yuri/extensions/bridge/lua_commands.dart';
import 'package:yuri/services/lua/lua_service.dart';

/// No raw navigator parameters, URLs, route results or platform context.
class LuaAppBridge extends NavigatorObserver {
  LuaAppBridge(this.host);
  static final instance = LuaAppBridge(LuaService.instance);
  final LuaService host;
  final _clock = Stopwatch()..start();
  int _nextOpen = 0;
  int _nextToast = 0;

  void install() {
    LuaCommandBridge.playback = PlPlayerController.runLuaCommand;
    LuaCommandBridge.open = (route) {
      if (Get.key.currentState?.mounted != true ||
          _clock.elapsedMilliseconds < _nextOpen ||
          !luaDestinations.containsValue(route)) {
        return false;
      }
      _nextOpen = _clock.elapsedMilliseconds + 700;
      return Get.toNamed<void>(route) != null;
    };
    LuaCommandBridge.notify = (id, text) {
      final owner = host.scripts
          .where((s) => s.enabled && s.id == id)
          .firstOrNull;
      if (owner == null || _clock.elapsedMilliseconds < _nextToast) {
        return false;
      }
      _nextToast = _clock.elapsedMilliseconds + 1000;
      SmartDialog.showToast('${owner.name}  $text');
      return true;
    };
  }

  void _page(String event, Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name == null || !host.hasHook('event')) return;
    final page = pageName(name);
    if (page != null) host.emit(event, {'page': page});
  }

  static String? pageName(String name) {
    final path = name.split('?').first;
    if (path == '/') return 'main';
    if (path == '/videoV') return 'video';
    if (path == '/searchResult') return 'search';
    for (final pair in luaDestinations.entries) {
      if (pair.value == path) return pair.key;
    }
    return null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _page('page.open', route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _page('page.close', route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _page('page.close', route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _page('page.close', oldRoute);
    _page('page.open', newRoute);
  }
}

/// Emit only the trailing edge of resize and theme animations.
class LuaViewport extends StatefulWidget {
  const LuaViewport({super.key, required this.child});
  final Widget child;
  @override
  State<LuaViewport> createState() => _LuaViewportState();
}

class _LuaViewportState extends State<LuaViewport> {
  Timer? _pending;
  bool _windowChanged = false;
  bool _themeChanged = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final colors = ColorScheme.of(context);
    String hex(Color c) =>
        '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final theme = <String, Object?>{
      'dark': colors.brightness == Brightness.dark,
      'primary': hex(colors.primary),
      'secondary': hex(colors.secondary),
      'surface': hex(colors.surface),
      'onSurface': hex(colors.onSurface),
    };
    final window = <String, Object?>{
      'width': size.width.round(),
      'height': size.height.round(),
      'landscape': size.width > size.height,
      'reduceMotion': MediaQuery.disableAnimationsOf(context),
    };
    final oldTheme = LuaCommandBridge.theme;
    final oldWindow = LuaCommandBridge.window;
    LuaCommandBridge.theme = Map.unmodifiable(theme);
    LuaCommandBridge.window = Map.unmodifiable(window);
    if (oldTheme != null && !mapEquals(oldTheme, theme)) _themeChanged = true;
    if (oldWindow != null && !mapEquals(oldWindow, window)) {
      _windowChanged = true;
    }
    if (!_windowChanged && !_themeChanged) return;
    _pending?.cancel();
    if (!LuaService.instance.hasHook('event')) {
      _themeChanged = _windowChanged = false;
      return;
    }
    _pending = Timer(const Duration(milliseconds: 180), () {
      if (_themeChanged) LuaService.instance.emit('theme.changed', theme);
      if (_windowChanged) LuaService.instance.emit('window.changed', window);
      _themeChanged = _windowChanged = false;
    });
  }

  @override
  void dispose() {
    _pending?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
