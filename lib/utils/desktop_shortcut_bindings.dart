part of 'desktop_shortcuts.dart';

@immutable
class DesktopShortcutChord {
  const DesktopShortcutChord(this.key, {this.modifiers = 0});

  static const primaryModifier = 1;
  static const shiftModifier = 2;
  static const altModifier = 4;
  static const controlModifier = 8;
  static const _systemModifier = 16;
  static const _supportedModifiers =
      primaryModifier | shiftModifier | altModifier | controlModifier;

  final LogicalKeyboardKey key;
  final int modifiers;

  static bool _tracksMacOSModifiers = false;
  static ({PhysicalKeyboardKey key, bool isUp, int flags})?
  _macOSModifierSnapshot;

  /// The macOS embedder can send an event with the command flag set without
  /// identifying which command key is pressed, particularly for accessibility
  /// tools. Use that event's flags before consulting the pressed-key state.
  static void trackMacOSModifiers() {
    if (_tracksMacOSModifiers) return;
    _tracksMacOSModifiers = true;
    // KeyEvent exposes no event-specific modifier flags. The legacy message
    // arrives immediately before HardwareKeyboard and Focus handle the key.
    // ignore: deprecated_member_use
    RawKeyboard.instance.addListener((event) {
      // ignore: deprecated_member_use
      if (event.data case final RawKeyEventDataMacOs data) {
        final snapshot = (
          key: event.physicalKey,
          // ignore: deprecated_member_use
          isUp: event is RawKeyUpEvent,
          flags:
              // ignore: deprecated_member_use
              (data.modifiers & RawKeyEventDataMacOs.modifierCommand != 0
                  ? primaryModifier
                  : 0) |
              // ignore: deprecated_member_use
              (data.modifiers & RawKeyEventDataMacOs.modifierShift != 0
                  ? shiftModifier
                  : 0) |
              // ignore: deprecated_member_use
              (data.modifiers & RawKeyEventDataMacOs.modifierOption != 0
                  ? altModifier
                  : 0) |
              // ignore: deprecated_member_use
              (data.modifiers & RawKeyEventDataMacOs.modifierControl != 0
                  ? controlModifier
                  : 0),
        );
        _macOSModifierSnapshot = snapshot;
        scheduleMicrotask(() {
          if (identical(_macOSModifierSnapshot, snapshot)) {
            _macOSModifierSnapshot = null;
          }
        });
      }
    });
  }

  static int currentModifiers(bool isMacOS, {KeyEvent? event}) {
    final native = _macOSModifierSnapshot;
    if (native != null &&
        isMacOS &&
        event != null &&
        native.key == event.physicalKey &&
        native.isUp == (event is KeyUpEvent)) {
      return native.flags;
    }
    final keyboard = HardwareKeyboard.instance;
    return (keyboard.isShiftPressed ? shiftModifier : 0) |
        (keyboard.isAltPressed ? altModifier : 0) |
        ((isMacOS ? keyboard.isMetaPressed : keyboard.isControlPressed)
            ? primaryModifier
            : 0) |
        ((isMacOS && keyboard.isControlPressed) ? controlModifier : 0) |
        ((!isMacOS && keyboard.isMetaPressed) ? _systemModifier : 0);
  }

  static const _modifiers = [
    LogicalKeyboardKey.shift,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.control,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.alt,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.meta,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.altGraph,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.numLock,
    LogicalKeyboardKey.scrollLock,
  ];

  static bool isModifierKey(LogicalKeyboardKey key) => _modifiers.contains(key);

  factory DesktopShortcutChord.fromEvent(KeyEvent event, {bool? isMacOS}) {
    final mods = currentModifiers(isMacOS ?? Platform.isMacOS, event: event);
    final key = event.logicalKey;
    if ((mods == 0 || mods == shiftModifier) &&
        (event.character == '?' ||
            event.character == null &&
                (key == .question || key == .slash && mods == shiftModifier))) {
      return const DesktopShortcutChord(LogicalKeyboardKey.question);
    }
    // Flutter can report the shifted symbol or the base key for the same
    // physical key, depending on the platform and its active layout.
    final baseKey = mods & shiftModifier == 0
        ? key
        : switch ((event.physicalKey, key)) {
            (.bracketLeft, .braceLeft) => LogicalKeyboardKey.bracketLeft,
            (.bracketRight, .braceRight) => LogicalKeyboardKey.bracketRight,
            (.digit1, .exclamation) => LogicalKeyboardKey.digit1,
            (.digit2, .at) => LogicalKeyboardKey.digit2,
            _ => key,
          };
    return DesktopShortcutChord(baseKey, modifiers: mods);
  }

  bool matches(KeyEvent event, {required bool isMacOS}) =>
      DesktopShortcutChord.fromEvent(event, isMacOS: isMacOS) == this;

  bool get canUseWhileEditing =>
      modifiers & primaryModifier != 0 &&
          (Platform.isMacOS || modifiers & altModifier == 0) ||
      _functionKeyOffset(key) != null;

  bool get _isValid =>
      !isModifierKey(key) &&
      !key.isAutogenerated &&
      key.keyLabel.isNotEmpty &&
      modifiers & ~_supportedModifiers == 0;

  bool _isReserved({required bool isMacOS}) {
    if (!_isValid || key == .escape || key == .tab) return true;
    if (!isMacOS && modifiers & controlModifier != 0) return true;
    if (modifiers & altModifier != 0 && key == .f4) return true;
    if (!isMacOS &&
        (modifiers & (primaryModifier | altModifier)) != 0 &&
        (key == .delete || key == .f4)) {
      return true;
    }
    if (modifiers & primaryModifier == 0) return false;
    if (const [
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.keyC,
      LogicalKeyboardKey.keyQ,
      LogicalKeyboardKey.keyV,
      LogicalKeyboardKey.keyW,
      LogicalKeyboardKey.keyX,
      LogicalKeyboardKey.keyY,
      LogicalKeyboardKey.keyZ,
    ].contains(key)) {
      return true;
    }
    if (!isMacOS) return false;
    // Preserve the shortcuts in the AppKit app, window, Edit and Find menus.
    return const [
          LogicalKeyboardKey.comma,
          LogicalKeyboardKey.keyE,
          LogicalKeyboardKey.keyG,
          LogicalKeyboardKey.keyH,
          LogicalKeyboardKey.keyJ,
          LogicalKeyboardKey.keyM,
          LogicalKeyboardKey.semicolon,
        ].contains(key) ||
        key == .keyF && modifiers != primaryModifier;
  }

  DesktopShortcutChord get _comparisonChord => switch (key) {
    .numpadEnter => DesktopShortcutChord(.enter, modifiers: modifiers),
    .question when modifiers == 0 => const DesktopShortcutChord(
      .slash,
      modifiers: shiftModifier,
    ),
    _ => this,
  };

  String label({bool? isMacOS, String? keyLabel}) {
    final mac = isMacOS ?? Platform.isMacOS;
    return [
      if (modifiers & controlModifier != 0) 'Ctrl',
      if (modifiers & altModifier != 0) mac ? '⌥' : 'Alt',
      if (modifiers & shiftModifier != 0) 'Shift',
      if (modifiers & primaryModifier != 0) mac ? '⌘' : 'Ctrl',
      keyLabel ??
          switch (key) {
            .arrowLeft => '←',
            .arrowRight => '→',
            .arrowUp => '↑',
            .arrowDown => '↓',
            .space => 'Space',
            .escape => 'Esc',
            _ => key.keyLabel,
          },
    ].join(' + ');
  }

  static int? _functionKeyOffset(LogicalKeyboardKey key) {
    final offset = key.keyId - LogicalKeyboardKey.f1.keyId;
    return offset >= 0 && offset <= 23 ? offset : null;
  }

  // AppKit menu equivalents are single Unicode values, including the Apple
  // private use values for arrows and function keys.
  String? get macOSKeyEquivalent {
    if (modifiers & primaryModifier == 0) return null;
    if (_functionKeyOffset(key) case final offset?) {
      return String.fromCharCode(0xf704 + offset);
    }
    return switch (key) {
      .arrowUp => '\uf700',
      .arrowDown => '\uf701',
      .arrowLeft => '\uf702',
      .arrowRight => '\uf703',
      .home => '\uf729',
      .end => '\uf72b',
      .pageUp => '\uf72c',
      .pageDown => '\uf72d',
      .delete => '\uf728',
      .backspace => '\u007f',
      .enter || .numpadEnter => '\r',
      .space => ' ',
      _ when key.keyLabel.runes.length == 1 => key.keyLabel.toLowerCase(),
      _ => null,
    };
  }

  List<int> _toStorage() => [key.keyId, modifiers];

  static DesktopShortcutChord? _fromStorage(Object? value) {
    if (value case [final int keyId, final int modifiers] when keyId >= 0x20) {
      if (LogicalKeyboardKey.findKeyByKeyId(keyId) case final key?) {
        return DesktopShortcutChord(key, modifiers: modifiers);
      }
      if (keyId <= 0x10ffff && !(keyId >= 0xd800 && keyId <= 0xdfff)) {
        return DesktopShortcutChord(
          LogicalKeyboardKey(keyId),
          modifiers: modifiers,
        );
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is DesktopShortcutChord &&
      key == other.key &&
      modifiers == other.modifiers;

  @override
  int get hashCode => Object.hash(key, modifiers);
}

/// A reserved combination has no owner. A conflicting combination names the
/// action that already uses it.
typedef DesktopShortcutProblem = ({DesktopShortcut? owner});

abstract final class DesktopShortcutBindings {
  static const storageKey = 'desktopShortcutBindings';
  static final _revision = ValueNotifier<int>(0);
  static final _recording = ValueNotifier<bool>(false);
  static Map<DesktopShortcut, DesktopShortcutChord> _overrides = const {};
  static Box<dynamic>? _box;
  static StreamSubscription<BoxEvent>? _subscription;
  static Future<void> _pendingWrite = Future.value();

  static ValueListenable<int> get revision => _revision;
  static ValueListenable<bool> get recording => _recording;
  static bool get isRecording => _recording.value;
  static Map<DesktopShortcut, DesktopShortcutChord> get overrides => _overrides;

  static void attachToStore(Box<dynamic>? box) {
    unawaited(_subscription?.cancel());
    _box = box;
    _loadStoredBindings();
    _subscription = box?.watch(key: storageKey).listen((_) {
      if (identical(_box, box)) _loadStoredBindings();
    });
  }

  static void setRecording(bool value) => _recording.value = value;

  static void _replace(Map<DesktopShortcut, DesktopShortcutChord> value) {
    if (value.length == _overrides.length &&
        value.entries.every((entry) => _overrides[entry.key] == entry.value)) {
      return;
    }
    _overrides = Map.unmodifiable(value);
    _revision.value++;
  }

  static void _loadStoredBindings() {
    final value = _box?.get(storageKey);
    final bindings = <DesktopShortcut, DesktopShortcutChord>{};
    if (value is Map) {
      for (final action in DesktopShortcut.values) {
        final chord = DesktopShortcutChord._fromStorage(value[action.name]);
        if (chord != null &&
            chord != action.defaultChord &&
            !_isReserved(action, chord)) {
          bindings[action] = chord;
        }
      }
    }
    // A backup can come from an older release or a different platform. Prefer
    // a valid built-in binding when stored keys would select two actions.
    while (true) {
      final active = <DesktopShortcutChord, DesktopShortcut>{};
      DesktopShortcut? invalid;
      for (final action in DesktopShortcut.values) {
        final chord =
            (bindings[action] ?? action.defaultChord)._comparisonChord;
        if (active[chord] case final other?) {
          invalid = bindings.containsKey(action) ? action : other;
          break;
        }
        active[chord] = action;
      }
      if (invalid == null || bindings.remove(invalid) == null) break;
    }
    _replace(bindings);
  }

  static bool _isReserved(DesktopShortcut action, DesktopShortcutChord chord) =>
      !action.canRebind ||
      chord._isReserved(isMacOS: Platform.isMacOS) ||
      (Platform.isMacOS &&
          chord == DesktopShortcut.focusSearch.defaultChord &&
          action != .focusSearch);

  /// Plugins never own an application key, even while a built-in is rebound.
  static bool availableToPlugin(DesktopShortcutChord chord) {
    if (chord._isReserved(isMacOS: Platform.isMacOS)) return false;
    if (chord.modifiers &
                (DesktopShortcutChord.primaryModifier |
                    DesktopShortcutChord.controlModifier |
                    DesktopShortcutChord.altModifier) ==
            0 &&
        DesktopShortcutChord._functionKeyOffset(chord.key) == null) {
      return false;
    }
    final signature = chord._comparisonChord;
    return !DesktopShortcut.values.any(
      (key) =>
          key.chord._comparisonChord == signature ||
          key.defaultChord._comparisonChord == signature,
    );
  }

  static DesktopShortcutProblem? check(
    DesktopShortcut action,
    DesktopShortcutChord chord,
  ) {
    if (_isReserved(action, chord)) return (owner: null);
    final signature = chord._comparisonChord;
    for (final other in DesktopShortcut.values) {
      if (other != action && other.chord._comparisonChord == signature) {
        return (owner: other);
      }
    }
    return null;
  }

  static Future<void> assign(
    DesktopShortcut action,
    DesktopShortcutChord chord,
  ) => _write(() {
    if (check(action, chord) != null) {
      throw StateError('Shortcut is reserved or already in use');
    }
    return {..._overrides}
      ..remove(action)
      ..addAll({if (chord != action.defaultChord) action: chord});
  });

  static List<DesktopShortcut> resetConflicts(DesktopShortcut action) {
    final toReset = <DesktopShortcut>{action};
    var current = action;
    while (true) {
      final signature = current.defaultChord._comparisonChord;
      final conflict = _overrides.entries
          .where((entry) => entry.value._comparisonChord == signature)
          .firstOrNull
          ?.key;
      if (conflict == null || !toReset.add(conflict)) break;
      current = conflict;
    }
    return toReset.skip(1).toList(growable: false);
  }

  static Future<void> restoreDefault(
    DesktopShortcut action, {
    List<DesktopShortcut> confirmedConflicts = const [],
  }) => _write(() {
    final conflicts = resetConflicts(action);
    if (conflicts.any((action) => !confirmedConflicts.contains(action))) {
      throw StateError('Shortcut reset conflicts with another assignment');
    }
    return {..._overrides}
      ..remove(action)
      ..removeWhere((key, _) => conflicts.contains(key));
  });

  static Future<void> restoreAll() => _write(() => {});

  static Future<void> _write(
    Map<DesktopShortcut, DesktopShortcutChord> Function() update,
  ) {
    final box = _box;
    if (box == null) return Future.sync(() => _replace(update()));
    final operation = _pendingWrite.then((_) async {
      final updated = update();
      if (updated.isEmpty) {
        await box.delete(storageKey);
      } else {
        await box.put(storageKey, {
          for (final entry in updated.entries)
            entry.key.name: entry.value._toStorage(),
        });
      }
      if (identical(box, _box)) _replace(updated);
    });
    // A failed write should report its own error without blocking later edits.
    _pendingWrite = operation.then<void>((_) {}, onError: (_, _) {});
    return operation;
  }
}
