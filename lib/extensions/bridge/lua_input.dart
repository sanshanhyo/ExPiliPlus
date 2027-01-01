import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:synchronized/synchronized.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_surface.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';

/// Bindings are local user preferences, never supplied by plugin code. The
/// source digest prevents a different implementation inheriting a trigger.
class LuaInput extends ChangeNotifier {
  LuaInput(this.host);
  static final instance = LuaInput(LuaService.instance);
  final LuaService host;
  static const button = ':button', page = ':page';
  static Map<String, String> entries(LuaScript script) => {
    if (script.hooks.contains('page')) page: '打开页面',
    if (script.hooks.contains('button')) button: '播放器按钮',
    ...script.shortcuts,
  };

  final _digest = Expando<String>();
  String _key(LuaScript script, String action) =>
      '${_digest[script] ??= sha256.convert(utf8.encode(script.source)).toString()}:$action';

  File? _file;
  final _lock = Lock();
  final _bound = <String, DesktopShortcutChord>{};
  Future<void> Function(String id)? _onButton;
  bool _opening = false;

  Future<void> attach(
    String root, {
    Future<void> Function(String id)? onButton,
  }) async {
    if (_file != null) return;
    _onButton = onButton;
    host.onClearBindings = () => _lock.synchronized(() {
      _bound.clear();
      notifyListeners();
    });
    final file = _file = File('$root/lua/shortcuts.json');
    try {
      if (file.existsSync() && await file.length() <= 256 * 1024) {
        final raw = jsonDecode(await file.readAsString());
        if (raw is Map) {
          for (final script in host.scripts) {
            for (final id in entries(script).keys) {
              final key = _key(script, id);
              if (raw[key] case [final int code, final int modifiers]) {
                final logical = LogicalKeyboardKey.findKeyByKeyId(code);
                if (logical == null) continue;
                final chord = DesktopShortcutChord(
                  logical,
                  modifiers: modifiers,
                );
                if (available(script, id, chord)) _bound[key] = chord;
              }
            }
          }
        }
      }
    } on Object {
      // A malformed binding file must not prevent launching the client.
      _bound.clear();
    }
    FocusManager.instance.addLateKeyEventHandler(handle);
  }

  @override
  void dispose() {
    if (_file != null) {
      host.onClearBindings = null;
      FocusManager.instance.removeLateKeyEventHandler(handle);
    }
    super.dispose();
  }

  DesktopShortcutChord? chord(LuaScript script, String action) =>
      _bound[_key(script, action)];

  bool available(LuaScript script, String action, DesktopShortcutChord chord) {
    if (!DesktopShortcutBindings.availableToPlugin(chord)) return false;
    final target = _key(script, action);
    for (final owner in host.scripts) {
      for (final id in entries(owner).keys) {
        final key = _key(owner, id);
        if (key != target && _bound[key] == chord) return false;
      }
    }
    return true;
  }

  Future<void> assign(
    LuaScript script,
    String action,
    DesktopShortcutChord? binding,
  ) => _lock.synchronized(() async {
    final file = _file;
    if (file == null ||
        !host.scripts.contains(script) ||
        !entries(script).containsKey(action)) {
      throw StateError('脚本已更新');
    }
    if (binding != null && !available(script, action, binding)) {
      throw StateError('快捷键不可用');
    }
    final updated = <String, DesktopShortcutChord>{};
    for (final owner in host.scripts) {
      for (final id in entries(owner).keys) {
        final key = _key(owner, id);
        final c = owner == script && id == action ? binding : _bound[key];
        if (c != null) updated[key] = c;
      }
    }
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    try {
      await tmp.writeAsString(
        jsonEncode({
          for (final e in updated.entries)
            e.key: [e.value.key.keyId, e.value.modifiers],
        }),
        flush: true,
      );
      await tmp.rename(file.path);
    } finally {
      if (tmp.existsSync()) await tmp.delete();
    }
    _bound
      ..clear()
      ..addAll(updated);
    notifyListeners();
  });

  KeyEventResult handle(KeyEvent event) {
    if (_bound.isEmpty ||
        event is! KeyDownEvent ||
        event.synthesized ||
        DesktopShortcutBindings.isRecording ||
        isEditingDesktopText ||
        isComposingDesktopText ||
        DesktopShortcutChord.isModifierKey(event.logicalKey)) {
      return .ignored;
    }
    final chord = DesktopShortcutChord.fromEvent(event);
    if (!_bound.containsValue(chord) ||
        !DesktopShortcutBindings.availableToPlugin(chord)) {
      return .ignored;
    }
    for (final script in host.scripts) {
      if (!script.enabled) continue;
      for (final id in entries(script).keys) {
        if (_bound[_key(script, id)] != chord) continue;
        if (id == page) {
          final context = FocusManager.instance.primaryFocus?.context;
          if (context == null ||
              !context.mounted ||
              Navigator.maybeOf(context) == null ||
              _opening ||
              ModalRoute.of(context) is PopupRoute) {
            return .ignored;
          }
          _opening = true;
          unawaited(
            openLuaPage(
              context,
              script.id,
            ).whenComplete(() => _opening = false),
          );
        } else if (id == button) {
          if (_onButton == null) return .ignored;
          unawaited(_onButton!(script.id));
        } else {
          unawaited(
            host.call(script.id, 'action', {
              'action': id,
              'input': 'shortcut',
            }, interactive: true),
          );
        }
        return .handled;
      }
    }
    return .ignored;
  }
}
