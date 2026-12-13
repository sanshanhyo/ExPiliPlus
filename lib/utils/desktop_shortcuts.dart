import 'dart:async';
import 'dart:io' show Platform;

import 'package:ex_piliplus/common/widgets/flutter/text_field/editable_text.dart'
    as app_input;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

part 'desktop_shortcut_bindings.dart';

enum _Modifiers { none, command, shift }

enum DesktopShortcut {
  focusSearch(LogicalKeyboardKey.keyF, 'F', modifiers: .command),
  refresh(LogicalKeyboardKey.keyR, 'R', modifiers: .command),
  backToTop(LogicalKeyboardKey.home, 'Home'),
  escape(LogicalKeyboardKey.escape, 'Esc'),
  help(LogicalKeyboardKey.question, '?'),
  up(LogicalKeyboardKey.arrowUp, '↑'),
  down(LogicalKeyboardKey.arrowDown, '↓'),
  left(LogicalKeyboardKey.arrowLeft, '←'),
  right(LogicalKeyboardKey.arrowRight, '→'),
  enter(LogicalKeyboardKey.enter, 'Enter', alternate: .numpadEnter),
  playPause(LogicalKeyboardKey.space, 'Space'),
  mute(LogicalKeyboardKey.keyM, 'M'),
  fullscreen(LogicalKeyboardKey.keyF, 'F'),
  fullscreenInWindow(LogicalKeyboardKey.keyF, 'F', modifiers: .shift),
  wideMode(LogicalKeyboardKey.keyT, 'T'),
  danmaku(LogicalKeyboardKey.keyD, 'D'),
  subtitles(LogicalKeyboardKey.keyC, 'C'),
  pictureInPicture(LogicalKeyboardKey.keyP, 'P'),
  slowDown(LogicalKeyboardKey.bracketLeft, '['),
  speedUp(LogicalKeyboardKey.bracketRight, ']'),
  previousEpisode(
    LogicalKeyboardKey.bracketLeft,
    '[',
    modifiers: .shift,
    physicalAlias: .bracketLeft,
  ),
  nextEpisode(
    LogicalKeyboardKey.bracketRight,
    ']',
    modifiers: .shift,
    physicalAlias: .bracketRight,
  ),
  normalSpeed(
    LogicalKeyboardKey.digit1,
    '1',
    modifiers: .shift,
    physicalAlias: .digit1,
  ),
  doubleSpeed(
    LogicalKeyboardKey.digit2,
    '2',
    modifiers: .shift,
    physicalAlias: .digit2,
  ),
  previousFrame(LogicalKeyboardKey.comma, ','),
  nextFrame(LogicalKeyboardKey.period, '.'),
  screenshot(LogicalKeyboardKey.keyS, 'S'),
  lockControls(LogicalKeyboardKey.keyL, 'L'),
  like(LogicalKeyboardKey.keyQ, 'Q'),
  triple(LogicalKeyboardKey.keyR, 'R'),
  coin(LogicalKeyboardKey.keyW, 'W'),
  favorite(LogicalKeyboardKey.keyE, 'E'),
  watchLater(LogicalKeyboardKey.keyV, 'V'),
  follow(LogicalKeyboardKey.keyG, 'G');

  const DesktopShortcut(
    this.key,
    this._label, {
    this._modifiers = .none,
    this._alternate,
    this._physicalAlias,
  });

  final LogicalKeyboardKey key;
  final String _label;
  final _Modifiers _modifiers;
  final LogicalKeyboardKey? _alternate;
  final PhysicalKeyboardKey? _physicalAlias;

  DesktopShortcutChord get defaultChord => DesktopShortcutChord(
    key,
    modifiers: switch (_modifiers) {
      .command => DesktopShortcutChord.primaryModifier,
      .shift => DesktopShortcutChord.shiftModifier,
      .none => 0,
    },
  );

  DesktopShortcutChord get chord =>
      DesktopShortcutBindings.overrides[this] ?? defaultChord;

  bool get canRebind => this != escape;

  String label({bool? isMacOS, bool useDefault = false}) {
    final effective = useDefault ? defaultChord : chord;
    return effective.label(
      isMacOS: isMacOS,
      keyLabel: effective == defaultChord ? _label : null,
    );
  }

  bool matches(
    KeyEvent event, {
    bool repeat = false,
    bool? isMacOS,
    bool useDefault = false,
  }) =>
      (event is KeyDownEvent || (repeat && event is KeyRepeatEvent)) &&
      _matchesChord(
        event,
        isMacOS: isMacOS ?? Platform.isMacOS,
        useDefault: useDefault,
      );

  bool _matchesChord(
    KeyEvent event, {
    required bool isMacOS,
    bool useDefault = false,
  }) {
    if (event.synthesized) return false;
    final effective = useDefault ? defaultChord : chord;
    if (effective.matches(event, isMacOS: isMacOS)) return true;
    if (effective == defaultChord &&
        effective.modifiers ==
            DesktopShortcutChord.currentModifiers(isMacOS, event: event)) {
      return event.logicalKey == _alternate ||
          event.physicalKey == _physicalAlias;
    }
    return false;
  }

  static const playback = [
    playPause,
    left,
    right,
    up,
    down,
    enter,
    mute,
    fullscreen,
    fullscreenInWindow,
    wideMode,
    danmaku,
    subtitles,
    pictureInPicture,
    slowDown,
    speedUp,
    previousEpisode,
    nextEpisode,
    normalSpeed,
    doubleSpeed,
    previousFrame,
    nextFrame,
    screenshot,
    lockControls,
    like,
    triple,
    coin,
    favorite,
    watchLater,
    follow,
  ];

  /// Matches key-up too so the player can end an existing hold gesture.
  static DesktopShortcut? playbackBinding(KeyEvent event) {
    for (final shortcut in playback) {
      if (shortcut._matchesChord(event, isMacOS: Platform.isMacOS)) {
        return shortcut;
      }
    }
    return null;
  }
}

TextEditingValue? get _desktopEditingValue {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return null;
  final widget = context.widget;
  return switch (widget) {
    app_input.EditableText(:final controller) => controller.value,
    EditableText(:final controller) => controller.value,
    _ =>
      context
              .findAncestorWidgetOfExactType<app_input.EditableText>()
              ?.controller
              .value ??
          context
              .findAncestorWidgetOfExactType<EditableText>()
              ?.controller
              .value,
  };
}

bool get isEditingDesktopText => _desktopEditingValue != null;

bool get isComposingDesktopText {
  final composing = _desktopEditingValue?.composing;
  return composing != null && composing.isValid && !composing.isCollapsed;
}

void focusDesktopSearch(FocusNode focus, TextEditingController text) {
  focus.requestFocus();
  text.selection = TextSelection(baseOffset: 0, extentOffset: text.text.length);
}
