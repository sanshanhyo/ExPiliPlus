import 'dart:io';

import 'package:ex_piliplus/common/widgets/floating_navigation_bar.dart';
import 'package:ex_piliplus/common/widgets/flutter/tabs.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingMainController extends MainController {
  _RecordingMainController() : super(useDesktopNavigation: false);

  final selectedPages = <int>[];

  @override
  void setIndex(int value) {
    selectedPages.add(value);
    selectedIndex.value = value;
  }
}

void main() {
  late Directory tempDirectory;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'expiliplus-home-search-navigation-',
    );
    Hive.init(tempDirectory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.video = await Hive.openBox<dynamic>('video');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
    GStorage.userInfo = await Hive.openBox<UserInfoData>('userInfo');
  });

  setUp(() async {
    Get.testMode = true;
    await GStorage.setting.clear();
    await GStorage.setting.putAll({
      SettingBoxKey.autoUpdate: false,
      SettingBoxKey.dynamicBadgeMode: 0,
      SettingBoxKey.msgBadgeMode: 0,
      SettingBoxKey.navBarSort: [2, 0, 1],
      SettingBoxKey.defaultHomePage: 0,
    });
    Get.put<AccountService>(AccountService());
  });

  tearDown(Get.reset);

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  test(
    'search button shifts bar indices while preserving custom pages',
    () async {
      final controller = _RecordingMainController()..onInit();
      addTearDown(controller.onClose);
      expect(controller.navigationBars, [
        NavigationBarType.mine,
        NavigationBarType.home,
        NavigationBarType.dynamics,
      ]);
      expect(controller.selectedIndex.value, 1);
      expect(controller.bottomNavigationIndex, 1);

      await GStorage.setting.put(SettingBoxKey.showHomeSearchButton, true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.bottomNavigationIndex, 2);
      for (var pageIndex = 0; pageIndex < 3; pageIndex++) {
        controller.onBottomNavigationSelected(pageIndex + 1);
        expect(controller.selectedIndex.value, pageIndex);
        expect(controller.bottomNavigationIndex, pageIndex + 1);
      }
      expect(controller.selectedPages, [0, 1, 2]);

      await GStorage.setting.delete(SettingBoxKey.showHomeSearchButton);
      await Future<void>.delayed(Duration.zero);
      expect(controller.showHomeSearchButton.value, isFalse);
      expect(controller.bottomNavigationIndex, 2);
      controller.onBottomNavigationSelected(0);
      expect(controller.selectedIndex.value, 0);
    },
  );

  for (final mainTabBarView in [false, true]) {
    for (final direction in Axis.values) {
      testWidgets(
        'main page switching renders with animation=$mainTabBarView and $direction',
        (tester) async {
          await tester.runAsync(
            () => GStorage.setting.put(
              SettingBoxKey.mainTabBarView,
              mainTabBarView,
            ),
          );
          final controller = MainController(useDesktopNavigation: false)
            ..onInit();
          addTearDown(controller.onClose);
          final pages = List.generate(3, (index) => Text('Page $index'));
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: mainTabBarView
                    ? CustomTabBarView(
                        controller: controller.controller,
                        scrollDirection: direction,
                        physics: const NeverScrollableScrollPhysics(),
                        children: pages,
                      )
                    : PageView(
                        controller: controller.controller,
                        scrollDirection: direction,
                        physics: const NeverScrollableScrollPhysics(),
                        children: pages,
                      ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Page 1').hitTestable(), findsOneWidget);

          controller.setIndex(0);
          await tester.pumpAndSettle();
          expect(controller.selectedIndex.value, 0);
          expect(find.text('Page 0').hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  testWidgets(
    'search action opens the route and returns to the selected page',
    (
      tester,
    ) async {
      await tester.runAsync(
        () => GStorage.setting.put(SettingBoxKey.showHomeSearchButton, true),
      );
      final controller = _RecordingMainController()..onInit();
      addTearDown(controller.onClose);
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: TextButton(
              onPressed: () => controller.onBottomNavigationSelected(0),
              child: const Text('Open search'),
            ),
          ),
          getPages: [
            GetPage(
              name: '/search',
              page: () => const Scaffold(body: Text('Search page')),
            ),
          ],
        ),
      );

      await tester.tap(find.text('Open search'));
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/search');
      expect(find.text('Search page'), findsOneWidget);
      expect(controller.selectedPages, isEmpty);
      expect(controller.selectedIndex.value, 1);
      expect(controller.bottomNavigationIndex, 2);

      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.text('Open search'), findsOneWidget);
      expect(controller.selectedIndex.value, 1);
      expect(controller.bottomNavigationIndex, 2);
    },
  );

  test(
    'single-page navigation watches settings until controller closes',
    () async {
      await GStorage.setting.put(SettingBoxKey.navBarSort, [0]);
      await GStorage.setting.put(SettingBoxKey.hideBottomBar, true);
      final controller = _RecordingMainController()..onInit();
      expect(controller.navigationBars, [NavigationBarType.home]);
      expect(controller.hideBottomBar, isTrue);

      await GStorage.setting.put(SettingBoxKey.showHomeSearchButton, true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.showHomeSearchButton.value, isTrue);
      controller.onBottomNavigationSelected(1);
      expect(controller.selectedIndex.value, 0);
      expect(controller.bottomNavigationIndex, 1);

      controller.onClose();
      await GStorage.setting.put(SettingBoxKey.showHomeSearchButton, false);
      await Future<void>.delayed(Duration.zero);
      expect(controller.showHomeSearchButton.value, isTrue);
    },
  );

  testWidgets('floating search entry fits a narrow constrained bar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var tappedIndex = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: FloatingNavigationBar(
            selectedIndex: 1,
            onDestinationSelected: (index) => tappedIndex = index,
            destinations: const [
              FloatingNavigationDestination(
                label: 'Search',
                icon: Icon(Icons.search_outlined),
              ),
              FloatingNavigationDestination(
                label: 'Home',
                icon: Icon(Icons.home_outlined),
              ),
              FloatingNavigationDestination(
                label: 'Feed',
                icon: Icon(Icons.dynamic_feed_outlined),
              ),
              FloatingNavigationDestination(
                label: 'Me',
                icon: Icon(Icons.person_outline),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final search = find.byIcon(Icons.search_outlined);
    expect(
      tester.getCenter(search).dx,
      lessThan(tester.getCenter(find.byIcon(Icons.home_outlined)).dx),
    );
    await tester.tap(search);
    expect(tappedIndex, 0);
  });
}
