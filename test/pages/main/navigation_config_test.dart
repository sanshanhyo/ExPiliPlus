import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/setting/pages/bar_set.dart';
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  final _entries = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _entries.containsKey(key) ? _entries[key] : defaultValue;

  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) async {
    _entries.addAll(entries);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AccountService extends AccountService {
  @override
  void onInit() {}
}

void main() {
  const home = NavigationBarType.home;
  const dynamics = NavigationBarType.dynamics;
  const mine = NavigationBarType.mine;

  test('desktop defaults to Home and Feed', () {
    expect(NavigationBarType.resolveOrder(null, desktop: true), [
      home,
      dynamics,
    ]);
    expect(NavigationBarType.resolveOrder([], desktop: true), [home, dynamics]);
  });

  test(
    'desktop preserves the order and start index of visible destinations',
    () {
      final pages = NavigationBarType.resolveOrder(
        [dynamics.index, mine.index, home.index],
        desktop: true,
      );

      expect(pages, [dynamics, home]);
      expect(NavigationBarType.resolveStartIndex(pages, home.index), 1);
      expect(NavigationBarType.resolveStartIndex(pages, mine.index), 0);
    },
  );

  test('desktop keeps a single remaining destination and starts there', () {
    final pages = NavigationBarType.resolveOrder(
      [mine.index, dynamics.index],
      desktop: true,
    );

    expect(pages, [dynamics]);
    expect(NavigationBarType.resolveStartIndex(pages, home.index), 0);
    expect(NavigationBarType.resolveStartIndex(pages, mine.index), 0);
  });

  test('desktop starts on Home if My page was the only destination', () {
    final pages = NavigationBarType.resolveOrder([mine.index], desktop: true);

    expect(pages, [home]);
    expect(NavigationBarType.resolveStartIndex(pages, mine.index), 0);
  });

  test('unrecognized and repeated entries cannot create invalid indices', () {
    final pages = NavigationBarType.resolveOrder(
      [-1, 'home', 99, dynamics.index, dynamics.index],
      desktop: true,
    );

    expect(pages, [dynamics]);
    expect(NavigationBarType.resolveStartIndex(pages, 99), 0);
  });

  test('mobile keeps the My destination and saved start page', () {
    expect(NavigationBarType.resolveOrder(null, desktop: false), [
      home,
      dynamics,
      mine,
    ]);
    final pages = NavigationBarType.resolveOrder(
      [dynamics.index, mine.index],
      desktop: false,
    );

    expect(pages, [dynamics, mine]);
    expect(NavigationBarType.resolveStartIndex(pages, mine.index), 1);
  });

  group('saved navigation configuration', () {
    final settings = _MemoryBox();

    setUpAll(() {
      GStorage.setting = settings;
      Get.put<AccountService>(_AccountService());
    });

    setUp(settings._entries.clear);
    tearDownAll(Get.reset);

    test(
      'keeps valid saved navigation order and resolves the saved default',
      () {
        settings._entries.addAll({
          SettingBoxKey.navBarSort: [2, 0, 1],
          SettingBoxKey.defaultHomePage: 0,
        });
        final controller = MainController(useDesktopNavigation: false)
          ..setNavBarConfig();
        expect(controller.navigationBars, [
          NavigationBarType.mine,
          NavigationBarType.home,
          NavigationBarType.dynamics,
        ]);
        expect(controller.selectedIndex.value, 1);
      },
    );

    test(
      'filters obsolete entries and duplicates without reordering valid pages',
      () {
        settings._entries[SettingBoxKey.navBarSort] = [2, -1, '0', 99, 1, 2];
        expect(Pref.navigationBarsFor(desktop: false), [
          NavigationBarType.mine,
          NavigationBarType.dynamics,
        ]);
        expect(settings._entries[SettingBoxKey.navBarSort], [
          2,
          -1,
          '0',
          99,
          1,
          2,
        ]);
      },
    );

    for (final value in <Object?>[
      null,
      [],
      [99, -1, 'home'],
      'invalid',
    ]) {
      test('falls back to the full navigation list for $value', () {
        settings._entries[SettingBoxKey.navBarSort] = value;
        final controller = MainController(useDesktopNavigation: false)
          ..setNavBarConfig();
        expect(controller.navigationBars, NavigationBarType.values);
        expect(controller.selectedIndex.value, 0);
      });
    }

    for (final value in <Object?>[-1, 99, '0', false]) {
      test('invalid persisted default $value falls back to home', () {
        settings._entries[SettingBoxKey.defaultHomePage] = value;
        expect(Pref.defaultHomePage, NavigationBarType.home);
      });
    }

    testWidgets('hidden default renders the first visible classic bottom tab', (
      tester,
    ) async {
      settings._entries.addAll({
        SettingBoxKey.navBarSort: [1, 2],
        SettingBoxKey.defaultHomePage: 0,
      });
      final controller = MainController(useDesktopNavigation: false)
        ..setNavBarConfig();
      expect(Pref.defaultHomePage, NavigationBarType.dynamics);
      expect(controller.selectedIndex.value, 0);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: BottomNavigationBar(
              currentIndex: controller.selectedIndex.value,
              items: controller.navigationBars
                  .map(
                    (bar) => BottomNavigationBarItem(
                      icon: bar.icon,
                      label: bar.label,
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      expect(find.text('动态'), findsOneWidget);
      expect(find.text('我的'), findsOneWidget);
    });

    testWidgets('hiding the saved default also saves a visible replacement', (
      tester,
    ) async {
      settings._entries[SettingBoxKey.defaultHomePage] =
          NavigationBarType.home.index;
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: FlutterSmartDialog.init(),
          home: Scaffold(
            body: TextButton(
              onPressed: () => Get.to<void>(
                () => const BarSetPage(),
                arguments: {
                  'key': SettingBoxKey.navBarSort,
                  'title': 'Navbar',
                  'defaultBars': NavigationBarType.values,
                  'cachedOrder': [0, 1, 2],
                },
              ),
              child: const Text('Edit'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxListTile, '首页'));
      await tester.pump();
      await tester.tap(find.text('保存'));
      await tester.pump();
      expect(settings._entries[SettingBoxKey.navBarSort], [1, 2]);
      expect(settings._entries[SettingBoxKey.defaultHomePage], 1);
      expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
