import 'dart:io' show File, Platform;

import 'package:yuri/common/widgets/back_detector.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _command = Platform.isMacOS
    ? LogicalKeyboardKey.metaLeft
    : LogicalKeyboardKey.controlLeft;
final _otherCommand = Platform.isMacOS
    ? LogicalKeyboardKey.controlLeft
    : LogicalKeyboardKey.metaLeft;
const _menuChannel = MethodChannel(
  'io.github.sanshanhyo.expiliplus/desktop_shortcuts',
);

Future<bool> _invokeNativeFind(
  WidgetTester tester, [
  String action = 'focusSearch',
]) async {
  final reply = await tester.binding.defaultBinaryMessenger
      .handlePlatformMessage(
        _menuChannel.name,
        _menuChannel.codec.encodeMethodCall(MethodCall(action)),
        null,
      );
  return _menuChannel.codec.decodeEnvelope(reply!) as bool;
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

Future<void> _chord(
  WidgetTester tester,
  LogicalKeyboardKey key, [
  List<LogicalKeyboardKey> held = const [],
]) async {
  for (final modifier in held) {
    await tester.sendKeyDownEvent(modifier);
  }
  await tester.sendKeyEvent(key);
  for (final modifier in held.reversed) {
    await tester.sendKeyUpEvent(modifier);
  }
  await tester.pump();
}

void main() {
  test('macOS Find sends Command-F to the app search action', () {
    final menu = File('macos/Runner/Base.lproj/MainMenu.xib')
        .readAsStringSync();
    final findItem = RegExp(
      r'<menuItem\b[^>]*\btitle="Find…"[^>]*>[\s\S]*?</menuItem>',
    ).firstMatch(menu)?.group(0);
    expect(findItem, contains('keyEquivalent="f"'));
    expect(findItem, contains('selector="focusDesktopSearch:"'));
  });

  testWidgets('one visible page responds to the exact platform chord', (
    tester,
  ) async {
    DesktopShortcutScope.installMacOSMenuHandler();
    addTearDown(() => _menuChannel.setMethodCallHandler(null));
    final refreshes = <String>[];
    var visible = 'home';
    var focused = 0;
    await tester.pumpWidget(
      _app(
        Row(
          children: [
            DesktopShortcutScope(
              page: .home,
              isVisible: () => visible == 'home',
              onFocusSearch: () => focused++,
              onRefresh: () => refreshes.add('home'),
              child: const Text('Home feed'),
            ),
            DesktopShortcutScope(
              page: .dynamics,
              isVisible: () => visible == 'dynamics',
              onFocusSearch: () => focused++,
              onRefresh: () => refreshes.add('dynamics'),
              child: const Text('Dynamics feed'),
            ),
          ],
        ),
      ),
    );
    await _chord(tester, .keyR, [_otherCommand]);
    await _chord(tester, .keyR, [_command, .shiftLeft]);
    await _chord(tester, .keyR, [_command, .altLeft]);
    await _chord(tester, .keyR, [_command, _otherCommand]);
    expect(refreshes, isEmpty);

    await _chord(tester, .keyR, [_command]);
    expect(find.text('Refresh…'), findsOneWidget);
    expect(await _invokeNativeFind(tester, 'refresh'), isTrue);
    visible = 'dynamics';
    await _chord(tester, .keyR, [_command]);
    await _chord(tester, .keyF, [_command]);
    expect(refreshes, ['home', 'home', 'dynamics']);
    expect(find.text('Refresh…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Refresh…'), findsNothing);
    expect(focused, 1);
  });

  testWidgets('a top popup blocks the background shortcuts', (tester) async {
    var backgroundRefreshes = 0;
    var frontRefreshes = 0;
    await tester.pumpWidget(
      _app(
        DesktopShortcutScope(
          page: .home,
          onRefresh: () => backgroundRefreshes++,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => DesktopShortcutScope(
                  page: .sidePanel,
                  onRefresh: () => frontRefreshes++,
                  child: const AlertDialog(title: Text('Current panel')),
                ),
              ),
              child: const Text('Open panel'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open panel'));
    await tester.pumpAndSettle();
    await _chord(tester, .keyR, [_command]);
    expect(frontRefreshes, 1);
    expect(backgroundRefreshes, 0);
    Navigator.of(tester.element(find.text('Current panel'))).pop();
    await tester.pumpAndSettle();
    await _chord(tester, .keyR, [_command]);
    expect(backgroundRefreshes, 1);
  });

  testWidgets('focus search accepts text after closing shortcut help', (
    tester,
  ) async {
    final focus = FocusNode();
    final text = TextEditingController(text: 'last query');
    addTearDown(focus.dispose);
    addTearDown(text.dispose);
    DesktopShortcutScope.installMacOSMenuHandler();
    addTearDown(() => _menuChannel.setMethodCallHandler(null));
    await tester.pumpWidget(
      _app(
        DesktopShortcutScope(
          page: .home,
          onFocusSearch: () => focusDesktopSearch(focus, text),
          child: TextField(focusNode: focus, controller: text),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pumpAndSettle();
    expect(find.text('Shortcuts'), findsOneWidget);
    expect(await _invokeNativeFind(tester), isFalse);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(await _invokeNativeFind(tester), isTrue);
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    expect(
      text.selection,
      const TextSelection(baseOffset: 0, extentOffset: 10),
    );
    tester.testTextInput.enterText('tv');
    await tester.pump();
    expect(text.text, 'tv');
  });

  testWidgets('text input keeps its shortcuts and IME can handle Escape', (
    tester,
  ) async {
    var navigations = 0;
    var refreshes = 0;
    var searchFocuses = 0;
    var backToTop = 0;
    DesktopShortcutScope.installMacOSMenuHandler();
    addTearDown(() => _menuChannel.setMethodCallHandler(null));
    await tester.pumpWidget(
      _app(
        BackDetector(
          onBack: () => navigations++,
          child: DesktopShortcutScope(
            page: .searchResults,
            onFocusSearch: () => searchFocuses++,
            onRefresh: () => refreshes++,
            onBackToTop: () => backToTop++,
            child: const TextField(),
          ),
        ),
      ),
    );
    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'zhong',
        selection: TextSelection.collapsed(offset: 5),
        composing: TextRange(start: 0, end: 5),
      ),
    );
    await tester.pump();
    expect(isComposingDesktopText, isTrue);

    await _chord(tester, .escape);
    await _chord(tester, .home);
    await _chord(tester, .keyR, [_command]);
    await _chord(tester, .keyF, [_command]);
    expect(await _invokeNativeFind(tester), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pump();
    expect(find.text('Shortcuts'), findsNothing);
    expect(navigations, 0);
    expect(backToTop, 0);
    expect(refreshes, 0);
    expect(searchFocuses, 0);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await _chord(tester, .home);
    expect(backToTop, 1);
  });

  testWidgets('modified Escape leaves application back alone', (tester) async {
    var navigations = 0;
    await tester.pumpWidget(
      _app(
        BackDetector(
          onBack: () => navigations++,
          child: const Focus(autofocus: true, child: Text('Page')),
        ),
      ),
    );
    await tester.pump();
    for (final modifier in [
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.shiftLeft,
    ]) {
      await _chord(tester, .escape, [modifier]);
    }
    expect(navigations, 0);
    await _chord(tester, .escape);
    expect(navigations, 1);
  });

  testWidgets('inactive tabs do not steal search or refresh', (tester) async {
    final calls = <String>[];
    Widget page(String name) => DesktopShortcutScope(
      page: .home,
      onRefresh: () => calls.add('refresh $name'),
      onFocusSearch: () => calls.add('search $name'),
      child: Text(name),
    );
    await tester.pumpWidget(
      _app(
        Stack(
          children: [
            page('visible'),
            TickerMode(enabled: false, child: page('hidden')),
          ],
        ),
      ),
    );
    await _chord(tester, .keyF, [_command]);
    await _chord(tester, .keyR, [_command]);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['search visible', 'refresh visible']);
  });

  testWidgets('Escape during shortcut recording cannot close the route', (
    tester,
  ) async {
    var pops = 0;
    await tester.pumpWidget(
      _app(
        BackDetector(
          onBack: () => pops++,
          child: const Focus(autofocus: true, child: Text('Page')),
        ),
      ),
    );
    await tester.pump();
    addTearDown(() => DesktopShortcutBindings.setRecording(false));
    DesktopShortcutBindings.setRecording(true);
    await _chord(tester, .escape);
    expect(pops, 0);
    DesktopShortcutBindings.setRecording(false);
    await _chord(tester, .escape);
    expect(pops, 1);
  });
}
