import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/settings_import.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/utils/grid.dart' show SliverGridDelegateWithExtentAndRatio;
import 'package:yuri/utils/storage_key.dart';

void main() {
  late Box<dynamic> store;

  setUp(() async {
    store = await Hive.openBox<dynamic>('studio-platform', bytes: Uint8List(0));
    GStorage.setting = store;
    StudioLayout.attach(store, mobile: true);
  });
  tearDown(() async {
    StudioLayout.attach(store, mobile: false);
    await store.close();
  });

  test(
    'mobile and desktop settings stay separate on migration and import',
    () async {
      await store.putAll({
        SettingBoxKey.navBarSort: [1, 0, 2],
        SettingBoxKey.recommendCardWidth: 180.0,
        StudioLayout.storageKey: {
          'sidebar': {
            'items': ['watchLater', 'offline'],
            'size': 110,
          },
          'player': {
            'items': ['play', 'pip', 'fullscreen'],
          },
        },
      });
      StudioLayout.attach(store, mobile: true);
      expect(StudioLayout.current.items(.sidebar), ['dynamics', 'home']);
      expect(StudioLayout.current.size(.home), 180);
      expect(store.containsKey(StudioLayout.mobileStorageKey), isFalse);
      expect(StudioLayout.current.resolvedItems(.player), contains('dmChart'));
      expect(StudioArea.home.platformOptions, contains('recent'));
      expect(
        StudioLayout.current.withItems(.sidebar, ['settings']).items(.sidebar),
        ['dynamics', 'home'],
      );
      StudioLayout.attach(store, mobile: true, tablet: true);
      expect(StudioLayout.current.items(.sidebar), [
        'dynamics',
        'home',
        'mine',
      ]);
      final phone = StudioLayout.current
          .reset(.sidebar)
          .withSize(.sidebar, 48)
          .withItems(.player, ['play', 'dmChart', 'episode', 'fullscreen']);
      await phone.save();
      final separate = StudioLayout.book.separate().update(
        StudioLayout.profiles.update(phone.withSize(.home, 320)),
        true,
      );
      await separate.save();
      StudioLayout.applyOrientation(true);
      expect(StudioLayout.current.size(.home), 320);
      StudioLayout.applyOrientation(false);
      expect(StudioLayout.current.size(.home), 180);
      StudioLayout.attach(store, mobile: false);
      expect(StudioLayout.current.size(.sidebar), 110);
      expect(StudioLayout.current.items(.player), [
        'play',
        'pip',
        'fullscreen',
      ]);
      final plan = SettingsImportPlan.parse(
        {store.name: Map<String, dynamic>.from(store.toMap())},
        settingsKey: store.name,
        videoKey: 'video',
      );
      await store.putAll(plan.settings!);
      StudioLayout.attach(store, mobile: true, landscape: true);
      expect(StudioLayout.current.size(.home), 320);
      expect(StudioLayout.current.size(.sidebar), 48);
      expect(StudioLayout.current.items(.sidebar), isNull);
      expect(StudioLayout.current.items(.player), [
        'play',
        'dmChart',
        'episode',
        'fullscreen',
      ]);
      expect(StudioLayout.current.resolvedItems(.sidebar), [
        'home',
        'dynamics',
      ]);
    },
  );

  test('linking either orientation preserves the other profile library across restarts', () async {
    for (final landscape in [true, false]) {
      final portrait = StudioProfiles.initial(const StudioLayout()).add('竖向');
      final wide = StudioProfiles.initial(
        const StudioLayout().withSize(.home, 310),
      ).add('宽屏');
      final linked = StudioBook(portrait, wide).link(landscape);
      final shared = linked.forDirection(false);
      await linked.update(shared.add('共用'), landscape).save();
      final exported = SettingsImportPlan.parse(
        {store.name: Map<String, dynamic>.from(store.toMap())},
        settingsKey: store.name,
        videoKey: 'video',
      );
      await store.putAll(exported.settings!);
      StudioLayout.attach(store, mobile: true);
      expect(StudioLayout.book.split, isFalse);
      expect(StudioLayout.book.forDirection(!landscape).name, '共用');
      final recovered = StudioLayout.book.separate();
      expect(recovered.forDirection(!landscape).name, landscape ? '竖向' : '宽屏');
      expect(recovered.forDirection(landscape).name, '共用');
      expect(recovered.forDirection(true).active.size(.home), 310);
    }
  });

  Finder key(String id) => find.byKey(ValueKey('studio-$id'));
  Future<void> open(
    WidgetTester tester,
    TargetPlatform platform,
    Size size,
  ) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    StudioLayout.attach(
      store,
      mobile: platform != TargetPlatform.windows,
      landscape: size.width > size.height,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(platform: platform),
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              const StudioButton(),
              ValueListenableBuilder(
                valueListenable: StudioLayout.listenable,
                builder: (context, value, _) =>
                    Text('size=${value.size(.card)}'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(StudioButton));
    await tester.pumpAndSettle();
  }

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.windows,
  ]) {
    final windows = platform == TargetPlatform.windows;
    testWidgets(
      '$platform editor switches all canvases and saves to the right store',
      (tester) async {
        try {
          await open(
            tester,
            platform,
            windows
                ? const Size(1280, 820)
                : Size(platform == TargetPlatform.iOS ? 390 : 360, 780),
          );
          for (final area in StudioArea.values) {
            await tester.tap(key('tab-${area.name}'));
            await tester.pumpAndSettle();
            expect(key('canvas-${area.name}'), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
          if (!windows) {
            final start = tester.getTopLeft(key('grip')).dy;
            await tester.drag(key('grip'), const Offset(0, -120));
            await tester.pumpAndSettle();
            expect(tester.getTopLeft(key('grip')).dy, lessThan(start));
            tester.view.physicalSize = const Size(780, 360);
            await tester.pumpAndSettle();
            expect(key('grip'), findsNothing);
            for (final area in StudioArea.values) {
              await tester.tap(key('tab-${area.name}'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
            tester.view.physicalSize = const Size(390, 844);
            await tester.pumpAndSettle();
          }
          await tester.tap(key('tab-card'));
          await tester.pumpAndSettle();
          await tester.drag(key('size'), const Offset(75, 0));
          await tester.pumpAndSettle();
          await tester.tap(windows ? find.text('保存') : find.byTooltip('保存'));
          await tester.pumpAndSettle();
          final saved = StudioLayout.current.size(.card);
          expect(saved, greaterThan(14));
          expect(find.text('size=$saved'), findsOneWidget);
          expect(
            store.containsKey(
              windows ? StudioLayout.storageKey : StudioLayout.mobileStorageKey,
            ),
            isTrue,
          );
          expect(
            store.containsKey(
              windows ? StudioLayout.mobileStorageKey : StudioLayout.storageKey,
            ),
            isFalse,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets('touch drag, undo, redo and independent landscape edits', (
    tester,
  ) async {
    try {
      await open(tester, TargetPlatform.android, const Size(390, 844));
      await tester.tap(key('tab-sidebar'));
      await tester.pumpAndSettle();
      final source = tester.getCenter(key('piece-home'));
      final destination =
          tester.getCenter(key('piece-dynamics')) + const Offset(20, 0);
      final drag = await tester.startGesture(source);
      await tester.pump(const Duration(milliseconds: 350));
      await drag.moveTo(destination);
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      bool swapped() =>
          tester.getCenter(key('piece-home')).dx >
          tester.getCenter(key('piece-dynamics')).dx;
      expect(swapped(), isTrue);
      await tester.tap(find.byTooltip('撤销'));
      await tester.pumpAndSettle();
      expect(swapped(), isFalse);
      await tester.tap(find.byTooltip('重做'));
      await tester.pumpAndSettle();
      expect(swapped(), isTrue);
      await tester.tap(key('profiles'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.text('横屏布局')));
      await tester.pumpAndSettle();
      await tester.drag(key('size'), const Offset(74, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('保存'));
      await tester.pumpAndSettle();
      expect(StudioLayout.current.items(.sidebar), ['dynamics', 'home']);
      expect(StudioLayout.current.size(.sidebar), isNull);
      StudioLayout.applyOrientation(true);
      expect(StudioLayout.current.size(.sidebar), greaterThan(66));
      expect(StudioLayout.current.items(.sidebar), ['dynamics', 'home']);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test(
    'start page candidates follow visible destinations, not legacy settings',
    () async {
      await store.putAll({
        SettingBoxKey.defaultHomePage: NavigationBarType.home.index,
        SettingBoxKey.navBarSort: [0, 1],
      });
      await const StudioLayout().withItems(.sidebar, [
        'mine',
        'dynamics',
        'search',
      ]).save();
      expect(Pref.navigationBars, [NavigationBarType.dynamics]);
      expect(Pref.defaultHomePage, NavigationBarType.dynamics);
      await StudioLayout.current.withItems(.sidebar, [
        'dynamics',
        'home',
      ]).save();
      expect(Pref.defaultHomePage, NavigationBarType.home);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform live rotation edits the corresponding draft, with accurate navigation and tabs',
      (tester) async {
        try {
          await store.put(SettingBoxKey.tabBarSort, [2, 1]);
          await StudioLayout.book.separate().save();
          await open(tester, platform, const Size(390, 844));
          expect(
            tester.getCenter(key('phone-avatar')).dx,
            lessThan(tester.getCenter(key('phone-messages')).dx),
          );
          expect(
            tester.getCenter(key('channel-hot')).dx,
            lessThan(tester.getCenter(key('channel-rcmd')).dx),
          );
          expect(key('channel-live'), findsNothing);
          Future<void> columns(int n) async {
            await tester.tap(key('density'));
            await tester.pumpAndSettle();
            await tester.tapAt(tester.getCenter(key('columns-$n')));
            await tester.pumpAndSettle();
            expect(tester.widget<Slider>(key('size')).value, n);
          }

          await columns(3);
          await tester.tap(key('tab-sidebar'));
          await tester.pumpAndSettle();
          expect(
            tester.widget<Flex>(key('phone-navigation')).direction,
            Axis.horizontal,
          );
          expect(tester.getSize(key('piece-home')), const Size(86, 48));
          tester.view.physicalSize = const Size(844, 390);
          await tester.pumpAndSettle();
          expect(
            tester.widget<Flex>(key('phone-navigation')).direction,
            Axis.vertical,
          );
          expect(tester.getSize(key('piece-home')), const Size(66, 68));
          expect(find.byIcon(Icons.mail_outline), findsOneWidget);
          expect(find.byIcon(Icons.search_outlined), findsOneWidget);
          await tester.tap(key('tab-home'));
          await tester.pumpAndSettle();
          await columns(4);
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          expect(tester.widget<Slider>(key('size')).value, 3);
          await tester.tap(find.byTooltip('保存'));
          await tester.pumpAndSettle();
          StudioLayout.attach(store, mobile: true, landscape: false);
          expect(StudioLayout.current.homeColumns, 3);
          StudioLayout.applyOrientation(true);
          expect(StudioLayout.current.homeColumns, 4);
          expect(StudioLayout.current.reset(.home).homeColumns, isNull);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets('grid uses all four distinct column counts on phones', (
    tester,
  ) async {
    for (final width in [390.0, 420.0]) {
      for (var count = 1; count <= 4; count++) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: width - 24,
                child: GridView.builder(
                  itemCount: 8,
                  gridDelegate: SliverGridDelegateWithExtentAndRatio(
                    maxCrossAxisExtent: 240,
                    crossAxisSpacing: 8,
                    fixedCrossAxisCount: count,
                  ),
                  itemBuilder: (_, index) => Text('tile$index'),
                ),
              ),
            ),
          ),
        );
        final y = tester.getTopLeft(find.text('tile0')).dy;
        expect(tester.getTopLeft(find.text('tile${count - 1}')).dy, y);
        expect(tester.getTopLeft(find.text('tile$count')).dy, greaterThan(y));
      }
    }
  });

  testWidgets('long press near a drawer edge scrolls until release', (
    tester,
  ) async {
    try {
      await open(tester, TargetPlatform.iOS, const Size(390, 844));
      await tester.tap(key('tab-player'));
      await tester.pumpAndSettle();
      final drawer = find.byKey(const ValueKey(StudioArea.player));
      final list = tester.widget<ListView>(drawer);
      final bounds = tester.getRect(drawer);
      final source = tester.getCenter(
        find
            .descendant(
              of: drawer,
              matching: find.byIcon(Icons.drag_indicator_rounded),
            )
            .first,
      );
      final drag = await tester.startGesture(source);
      await tester.pump(const Duration(milliseconds: 350));
      await drag.moveTo(Offset(bounds.center.dx, bounds.bottom - 5));
      await tester.pump(const Duration(milliseconds: 400));
      expect(list.controller!.offset, greaterThan(80));
      await drag.cancel();
      await tester.pumpAndSettle();
      final stopped = list.controller!.offset;
      await tester.pump(const Duration(milliseconds: 200));
      expect(list.controller!.offset, stopped);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
