import 'dart:io';
import 'dart:ui' as ui;

import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/pages/setting/desktop/desktop_shortcut_settings.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

final _primaryKey = Platform.isMacOS
    ? LogicalKeyboardKey.metaLeft
    : LogicalKeyboardKey.controlLeft;

Future<void> _withPrimary(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(_primaryKey);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(_primaryKey);
  await tester.pump();
}

Future<void> _macOSKeyWithoutModifierTransitions(
  WidgetTester tester,
  int flags,
) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  for (final isDown in [true, false]) {
    // Reproduce the two messages sent by the macOS embedder for a key.
    // ignore: deprecated_member_use
    ServicesBinding.instance.keyEventManager.handleKeyData(
      ui.KeyData(
        timeStamp: Duration.zero,
        type: isDown ? ui.KeyEventType.down : ui.KeyEventType.up,
        physical: PhysicalKeyboardKey.keyK.usbHidUsage,
        logical: LogicalKeyboardKey.keyK.keyId,
        character: isDown ? 'k' : null,
        synthesized: false,
      ),
    );
    await messenger.handlePlatformMessage(
      SystemChannels.keyEvent.name,
      const JSONMessageCodec().encodeMessage({
        'keymap': 'macos',
        'type': isDown ? 'keydown' : 'keyup',
        'keyCode': 0x28,
        'characters': 'k',
        'charactersIgnoringModifiers': 'k',
        'modifiers': isDown ? flags : 0,
      }),
      null,
    );
  }
  await tester.pump();
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  tearDown(() {
    DesktopShortcutBindings.setRecording(false);
    DesktopShortcutBindings.attachToStore(null);
  });

  test(
    'a stored chord survives reopening Hive and clears with the backup key',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'desktop-shortcuts-',
      );
      final hive = Hive..init(folder.path);
      addTearDown(() async {
        DesktopShortcutBindings.attachToStore(null);
        await hive.close();
        await folder.delete(recursive: true);
      });
      var store = await hive.openBox<dynamic>('setting');
      DesktopShortcutBindings.attachToStore(store);

      const chord = DesktopShortcutChord(.keyU);
      await DesktopShortcutBindings.assign(.mute, chord);
      DesktopShortcutBindings.attachToStore(null);
      await store.close();
      store = await hive.openBox<dynamic>('setting');
      DesktopShortcutBindings.attachToStore(store);
      expect(DesktopShortcut.mute.chord, chord);

      await store.delete(DesktopShortcutBindings.storageKey);
      await Future<void>.delayed(Duration.zero);
      expect(DesktopShortcut.mute.chord, DesktopShortcut.mute.defaultChord);
    },
  );

  test('checking and restoring bindings preserves other shortcuts', () async {
    await DesktopShortcutBindings.assign(
      .mute,
      const DesktopShortcutChord(.keyU),
    );
    await DesktopShortcutBindings.assign(
      .refresh,
      const DesktopShortcutChord(.keyM),
    );
    await DesktopShortcutBindings.assign(
      .wideMode,
      const DesktopShortcutChord(.keyK),
    );
    expect(
      DesktopShortcutBindings.check(
        .help,
        const DesktopShortcutChord(.keyM),
      )?.owner,
      DesktopShortcut.refresh,
    );
    expect(
      DesktopShortcutBindings.check(
        .help,
        const DesktopShortcutChord(
          .keyQ,
          modifiers: DesktopShortcutChord.primaryModifier,
        ),
      ),
      (owner: null),
    );
    expect(DesktopShortcutBindings.resetConflicts(.mute), [
      DesktopShortcut.refresh,
    ]);
    await expectLater(
      DesktopShortcutBindings.restoreDefault(.mute),
      throwsStateError,
    );
    expect(DesktopShortcut.mute.chord.key, LogicalKeyboardKey.keyU);
    await DesktopShortcutBindings.restoreDefault(
      .mute,
      confirmedConflicts: [DesktopShortcut.refresh],
    );
    expect(DesktopShortcutBindings.overrides.keys, [DesktopShortcut.wideMode]);
    await restoreAllDesktopShortcuts();
    expect(DesktopShortcutBindings.overrides, isEmpty);
  });

  testWidgets(
    'capture rejects conflicts and activates the new chord in the current scope',
    (tester) async {
      var focused = 0;
      await tester.pumpWidget(
        _app(
          DesktopShortcutScope(
            page: .home,
            onFocusSearch: () => focused++,
            child: Builder(
              builder: (context) {
                final entry = desktopShortcutSettingsEntries(context).first;
                return entry.builder(context);
              },
            ),
          ),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('desktop-shortcut-edit-focusSearch')),
      );
      await tester.pumpAndSettle();
      expect(DesktopShortcutBindings.isRecording, isTrue);
      await _withPrimary(tester, .keyR);
      expect(find.text('Already assigned to Refresh'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await _withPrimary(tester, .keyQ);
      expect(find.text('This combination is reserved'), findsOneWidget);
      await _withPrimary(tester, .keyK);
      expect(find.text('This combination is reserved'), findsNothing);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(DesktopShortcutBindings.isRecording, isFalse);
      expect(find.text(DesktopShortcut.focusSearch.label()), findsOneWidget);
      await _withPrimary(tester, .keyF);
      expect(focused, 0);
      await _withPrimary(tester, .keyK);
      expect(focused, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      await tester.pumpAndSettle();
      expect(find.text('Shortcuts'), findsOneWidget);
      expect(find.text(DesktopShortcut.focusSearch.label()), findsWidgets);
      expect(
        find.text(DesktopShortcut.focusSearch.label(useDefault: true)),
        findsNothing,
      );
    },
  );

  testWidgets(
    'macOS receives the saved Find chord and temporary recording state',
    (tester) async {
      const channel = MethodChannel(
        'io.github.sanshanhyo.expiliplus/desktop_shortcuts',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      final sent = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (method) async {
        expect(method.method, 'setSearchBinding');
        sent.add(method.arguments as Map<Object?, Object?>);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        channel.setMethodCallHandler(null);
      });
      DesktopShortcutScope.installMacOSMenuHandler();
      await tester.pump();
      expect(sent.last, {
        'key': 'f',
        'modifiers': 1,
        'recording': false,
        'defaultRefresh': true,
      });
      DesktopShortcutBindings.setRecording(true);
      await tester.pump();
      expect(sent.last['recording'], isTrue);
      await DesktopShortcutBindings.assign(
        .focusSearch,
        const DesktopShortcutChord(
          .keyK,
          modifiers:
              DesktopShortcutChord.primaryModifier |
              DesktopShortcutChord.shiftModifier,
        ),
      );
      DesktopShortcutBindings.setRecording(false);
      await tester.pump();
      expect(sent.last, {
        'key': 'k',
        'modifiers': 3,
        'recording': false,
        'defaultRefresh': true,
      });
    },
  );

  testWidgets(
    'macOS preserves shortcut modifiers reported only on the key event',
    (tester) async {
      DesktopShortcutChord.trackMacOSModifiers();
      var focused = 0;
      await tester.pumpWidget(
        _app(
          DesktopShortcutScope(
            page: .home,
            onFocusSearch: () => focused++,
            child: Builder(
              builder: (context) =>
                  desktopShortcutSettingsEntries(context).first
                      .builder(context),
            ),
          ),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('desktop-shortcut-edit-focusSearch')),
      );
      await tester.pumpAndSettle();

      // AppKit reports the device-independent Command flag while some input
      // methods omit the separate left/right modifier down event.
      await _macOSKeyWithoutModifierTransitions(tester, 0x020000);
      expect(find.text('Shift + K'), findsOneWidget);
      await _macOSKeyWithoutModifierTransitions(tester, 0x040000);
      expect(find.text('Ctrl + K'), findsOneWidget);
      const commandFlag = 0x100000;
      await _macOSKeyWithoutModifierTransitions(tester, commandFlag);
      expect(HardwareKeyboard.instance.isMetaPressed, isFalse);
      const chord = DesktopShortcutChord(
        .keyK,
        modifiers: DesktopShortcutChord.primaryModifier,
      );
      expect(find.text(chord.label()), findsOneWidget);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(DesktopShortcut.focusSearch.chord, chord);

      await _macOSKeyWithoutModifierTransitions(tester, 0);
      expect(focused, 0);
      await _macOSKeyWithoutModifierTransitions(tester, commandFlag);
      expect(focused, 1);
    },
    skip: !Platform.isMacOS,
  );
}
