import 'dart:io' show Platform;

import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/tool_app_bar.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_catalog.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_center.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const _windowKey = ValueKey('desktop-settings-window');
const _fieldKey = ValueKey('desktop-settings-search');
const _appearanceKey = ValueKey('settings-category-appearance');
const _generalKey = ValueKey('settings-category-general');
const _closeKey = ValueKey('desktop-settings-close');
const _backgroundKey = ValueKey('underlying-page');

DesktopSettingsCatalog _catalog(ValueNotifier<bool> enabled) =>
    DesktopSettingsCatalog([
      DesktopSettingsCategory(
        id: .general,
        group: .application,
        title: 'General',
        icon: Icons.settings_outlined,
        sections: [
          DesktopSettingsSection(
            id: 'general',
            title: 'Startup & window',
            entries: [
              DesktopSettingsEntry(
                id: 'detail',
                title: 'Detail settings',
                builder: (context) => OutlinedButton(
                  onPressed: () => DesktopSettingsNavigator.of(context).push(
                    'Detail settings',
                    (_) => Scaffold(
                      appBar: toolAppBar(title: const Text('Editor title')),
                      body: const Center(child: Text('Nested editor')),
                    ),
                    hasOwnTitle: true,
                  ),
                  child: const Text('Open editor'),
                ),
              ),
              for (int i = 0; i < 24; i++)
                DesktopSettingsEntry(
                  id: 'filler-$i',
                  title: 'Window option $i',
                  builder: (_) => const SizedBox(height: 42),
                ),
            ],
          ),
        ],
      ),
      DesktopSettingsCategory(
        id: .appearance,
        group: .application,
        title: 'Appearance',
        icon: Icons.palette_outlined,
        sections: [
          DesktopSettingsSection(
            id: 'window',
            title: 'Window options',
            entries: [
              for (int i = 0; i < 12; i++)
                DesktopSettingsEntry(
                  id: 'appearance-filler-$i',
                  title: 'Palette option $i',
                  builder: (_) => const SizedBox(height: 42),
                ),
              DesktopSettingsEntry(
                id: 'advanced-preview',
                title: 'Picture in picture',
                aliases: const ['floating mini window'],
                isAdvanced: true,
                builder: (context) => ValueListenableBuilder<bool>(
                  valueListenable: enabled,
                  builder: (context, value, _) => Switch(
                    key: const ValueKey('pip-switch'),
                    value: value,
                    onChanged: (next) => enabled.value = next,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ]);

Future<GlobalKey<NavigatorState>> _start(
  WidgetTester tester, {
  required String route,
  required ValueNotifier<bool> enabled,
  WidgetBuilder? initialDetail,
}) async {
  final root = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      navigatorKey: root,
      home: Scaffold(
        body: ListView.builder(
          key: _backgroundKey,
          itemExtent: 48,
          itemCount: 50,
          itemBuilder: (_, index) => Text('Underlying item $index'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  root.currentState!.push(
    DesktopSettingsRoute(
      settings: RouteSettings(name: route),
      catalogBuilder: (_) => _catalog(enabled),
      initialDetail: initialDetail,
    ),
  );
  await tester.pumpAndSettle();
  return root;
}

void main() {
  test('settings uses the shared popup entrance and exit durations', () {
    final route = DesktopSettingsRoute(
      settings: const RouteSettings(name: '/setting'),
    );
    expect(route.transitionDuration, DesktopMotion.enter);
    expect(route.reverseTransitionDuration, DesktopMotion.exit);
  });

  tearDown(Get.reset);

  testWidgets(
    'theme shortcut opens its detail in Appearance and back stays in settings',
    (tester) async {
      final enabled = ValueNotifier(false);
      addTearDown(enabled.dispose);
      final root = await _start(
        tester,
        route: '/colorSetting',
        enabled: enabled,
        initialDetail: (_) => const Text('Theme details'),
      );
      expect(find.byKey(_windowKey), findsOneWidget);
      expect(find.text('Theme details'), findsOneWidget);
      expect(find.byKey(_appearanceKey), findsOneWidget);
      await root.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Theme details'), findsNothing);
      expect(find.text('Window options'), findsOneWidget);
      await root.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.byKey(_windowKey), findsNothing);
    },
  );

  testWidgets('narrow settings shortcut keeps the category and back action', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 660));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final enabled = ValueNotifier(false);
    addTearDown(enabled.dispose);
    final root = await _start(
      tester,
      route: '/colorSetting',
      enabled: enabled,
      initialDetail: (_) => const Text('Narrow theme'),
    );
    expect(find.text('Narrow theme'), findsOneWidget);
    expect(find.byKey(_appearanceKey), findsNothing);
    await root.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Window options'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'search options edit live and reveal their category and advanced row',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final enabled = ValueNotifier(false);
      addTearDown(enabled.dispose);
      final root = await _start(
        tester,
        route: '/settingsSearch',
        enabled: enabled,
      );

      final field = find.byKey(_fieldKey);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      await tester.enterText(field, 'floating mini window');
      await tester.pumpAndSettle();
      expect(find.text('Picture in picture'), findsOneWidget);
      final resultSwitch = find.byKey(const ValueKey('pip-switch'));
      await tester.tap(resultSwitch);
      await tester.pumpAndSettle();
      expect(enabled.value, isTrue);

      await tester.tap(find.text('Appearance › Window options'));
      await tester.pumpAndSettle();
      final windowBounds = tester.getRect(find.byKey(_windowKey));
      final rowBounds = tester.getRect(resultSwitch);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(rowBounds.top, greaterThan(windowBounds.top));
      expect(rowBounds.bottom, lessThan(windowBounds.bottom));
      expect(tester.widget<Switch>(resultSwitch).value, isTrue);
      root.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(_windowKey), findsNothing);
      expect(find.byKey(_backgroundKey), findsOneWidget);
    },
  );

  testWidgets(
    'the settings shortcut focuses the local search and Back closes one layer',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 730));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final enabled = ValueNotifier(false);
      addTearDown(enabled.dispose);
      final root = await _start(tester, route: '/setting', enabled: enabled);
      final field = find.byKey(_fieldKey);
      final modifier = Platform.isMacOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;

      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      await tester.enterText(field, 'no matching option');
      await tester.pumpAndSettle();
      expect(find.text('No matching settings'), findsOneWidget);

      await root.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.byKey(_windowKey), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      expect(find.text('Nested editor'), findsOneWidget);
      await root.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Nested editor'), findsNothing);
      expect(find.text('Open editor'), findsOneWidget);

      await tester.tap(find.byKey(_closeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_windowKey), findsNothing);
    },
  );

  for (final width in [1100.0, 520.0]) {
    testWidgets(
      'desktop back returns from editor to results to category at width $width',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final enabled = ValueNotifier(false);
        addTearDown(enabled.dispose);
        await _start(tester, route: '/setting', enabled: enabled);

        final back = find.byType(DesktopBackButton);
        final field = find.byKey(_fieldKey);
        expect(back, findsNothing);
        await tester.enterText(field, 'Detail settings');
        await tester.pumpAndSettle();
        expect(tester.getSize(back), const Size(32, 36));
        final origin = tester.getTopLeft(back);
        await tester.tap(find.text('Open editor'));
        await tester.pumpAndSettle();
        expect(find.text('Nested editor'), findsOneWidget);
        expect(back, findsOneWidget);
        expect(find.byType(BackButton), findsNothing);
        expect(tester.getTopLeft(back), origin);
        expect(find.byTooltip('Back'), findsOneWidget);
        expect(find.byKey(_closeKey), findsOneWidget);

        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.text('Nested editor'), findsNothing);
        expect(
          tester.widget<TextField>(field).controller!.text,
          'Detail settings',
        );
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);
        expect(back, findsNothing);
        expect(find.byKey(_windowKey), findsOneWidget);

        await tester.tap(find.text('Open editor'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(_closeKey));
        await tester.pumpAndSettle();
        expect(find.byKey(_windowKey), findsNothing);
        expect(find.byKey(_backgroundKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a second settings page pops locally and keeps its result', (
    tester,
  ) async {
    final enabled = ValueNotifier(false);
    addTearDown(enabled.dispose);
    await _start(tester, route: '/setting', enabled: enabled);
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    Future<int?> openPicker() => openLocalSettingsDetail<int>(
      tester.element(find.text('Nested editor')),
      'Picker',
      () => Scaffold(
        appBar: AppBar(title: const Text('Picker')),
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).pop(42),
            child: const Text('Choose'),
          ),
        ),
      ),
    );

    final cancelled = openPicker();
    await tester.pumpAndSettle();
    expect(find.byType(BackButton), findsNothing);
    expect(find.byType(DesktopBackButton), findsOneWidget);
    await tester.tap(find.byType(DesktopBackButton));
    await tester.pumpAndSettle();
    expect(await cancelled, isNull);
    expect(find.text('Nested editor'), findsOneWidget);

    final picked = openPicker();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    expect(await picked, 42);
    expect(find.text('Nested editor'), findsOneWidget);
    expect(find.byType(DesktopBackButton), findsOneWidget);
    await tester.tap(find.byKey(_closeKey));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'switching categories preserves offsets and a compact window still opens categories',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1050, 690));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final enabled = ValueNotifier(false);
      addTearDown(enabled.dispose);
      await _start(tester, route: '/setting', enabled: enabled);
      final scroll = find.descendant(
        of: find.byKey(const PageStorageKey(DesktopSettingsCategoryId.general)),
        matching: find.byType(Scrollable),
      );
      await tester.drag(scroll, const Offset(0, -390));
      await tester.pumpAndSettle();
      final offset = tester.state<ScrollableState>(scroll).position.pixels;
      expect(offset, greaterThan(100));
      await tester.tap(find.byKey(_appearanceKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_generalKey));
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(scroll).position.pixels, offset);

      await tester.binding.setSurfaceSize(const Size(600, 400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.byKey(const ValueKey('desktop-settings-categories')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Appearance').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const PageStorageKey(DesktopSettingsCategoryId.appearance)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'the desktop settings route supports the legacy search and category links',
    () {
      expect(
        DesktopSettingsRoute.matches('/setting?category=comments'),
        isTrue,
      );
      expect(DesktopSettingsRoute.matches('/settingsSearch'), isTrue);
      expect(DesktopSettingsRoute.matches('/settingMore'), isFalse);
    },
  );
}
