import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_catalog.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_center.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/settings_import.dart';

const _promptTheme = DialogThemeData(
  constraints: BoxConstraints(minWidth: 280, maxWidth: 420),
);

void main() {
  late Box<dynamic> store;
  setUp(() async {
    store = await Hive.openBox<dynamic>('studio-test', bytes: Uint8List(0));
    GStorage.setting = store;
    StudioLayout.attach(store);
  });
  tearDown(() => store.close());

  test(
    'unknown inputs and missing essential blocks fall back independently',
    () {
      final layout = StudioLayout.fromMap(const {
        'home': {
          'items': ['header', 'bogus'],
          'size': -1,
        },
        'sidebar': {
          'items': ['history', 'history', 'bogus'],
        },
        'card': {
          'items': ['date', 'cover'],
          'size': 99,
        },
        'player': {
          'items': [0, null, 'quality'],
          'size': 'broken',
        },
      });
      expect(layout.items(.home), isNull);
      expect(layout.size(.home), 150);
      expect(layout.items(.sidebar), ['history']);
      expect(layout.items(.card), ['date', 'cover']);
      expect(layout.size(.card), 18);
      expect(layout.items(.player), isNull);
      expect(layout.size(.player), isNull);
      expect(StudioLayout.fromMap(layout.toMap()).toMap(), layout.toMap());
    },
  );

  test(
    'legacy preferences are inherited once by profiles without overrides',
    () async {
      final original = {
        'active': '默认',
        'profiles': {
          '旧方案': <String, dynamic>{},
          '自定义': {
            'sidebar': {
              'items': ['gap', 'favorites', 'divider', 'messages'],
            },
            'home': {'size': 312},
          },
        },
      };
      await store.putAll({
        StudioLayout.storageKey: original,
        StudioProfiles.legacyFeedWidthKey: 320.0,
        SettingBoxKey.recommendCardWidth: 190.0,
        SettingBoxKey.desktopSidebarShortcuts: [4, 1],
      });
      StudioLayout.attach(store);
      expect(store.get(StudioLayout.storageKey), original);
      final initial = StudioLayout.profiles;
      expect(initial.active.items(.sidebar), ['offline', 'history']);
      expect(initial.active.size(.home), 320);
      expect(initial.add('新方案', copy: false).active.items(.sidebar), isNull);
      expect(initial.add('新方案', copy: false).active.size(.home), isNull);
      await initial.active.reset(.sidebar).reset(.home).save();
      StudioLayout.attach(store);
      final restored = StudioLayout.profiles;
      expect(restored.active.items(.sidebar), isNull);
      expect(restored.active.size(.home), isNull);
      expect(restored.select('旧方案').active.items(.sidebar), [
        'offline',
        'history',
      ]);
      expect(restored.select('旧方案').active.size(.home), 320);
      expect(restored.select('自定义').active.items(.sidebar), [
        'gap',
        'favorites',
        'divider',
        'messages',
      ]);
      expect(restored.select('自定义').active.size(.home), 312);
      expect(store.get(SettingBoxKey.recommendCardWidth), 190.0);

      final imported = SettingsImportPlan.parse(
        {store.name: Map<String, dynamic>.from(store.toMap())},
        settingsKey: store.name,
        videoKey: 'video',
      );
      await store.putAll(imported.settings!);
      StudioLayout.attach(store);
      expect(StudioLayout.current.items(.sidebar), isNull);
      expect(StudioLayout.current.size(.home), isNull);
    },
  );

  test(
    'legacy backup, hidden shortcuts and watch-later opt-out survive import',
    () async {
      final plan = SettingsImportPlan.parse(
        {
          store.name: {
            StudioLayout.storageKey: {
              'card': {'size': 17},
            },
            SettingBoxKey.recommendCardWidth: 280.0,
            SettingBoxKey.showDesktopWatchLaterShortcut: false,
          },
        },
        settingsKey: store.name,
        videoKey: 'video',
      );
      await store.putAll(plan.settings!);
      StudioLayout.attach(store);
      expect(StudioLayout.current.items(.sidebar), ['messages']);
      expect(StudioLayout.current.size(.home), 280);
      expect(StudioLayout.current.size(.card), 17);
      await store.put(SettingBoxKey.desktopSidebarShortcuts, []);
      StudioLayout.attach(store);
      expect(StudioLayout.current.items(.sidebar), isEmpty);
    },
  );

  test('persist all overrides and restore just one area', () async {
    await const StudioLayout()
        .withItems(.home, ['feed', 'header'])
        .withItems(.sidebar, [])
        .withItems(.player, ['fullscreen', 'play'])
        .withSize(.card, 17)
        .save();
    StudioLayout.attach(store);
    final first = StudioLayout.current;
    expect(first.items(.home), ['feed', 'header']);
    expect(first.items(.sidebar), isEmpty);
    expect(first.size(.card), 17);
    expect(first.items(.player), ['fullscreen', 'play']);
    await first.reset(.home).save();
    StudioLayout.attach(store);
    expect(StudioLayout.current.items(.home), isNull);
    expect(StudioLayout.current.size(.card), 17);
  });

  Future<void> open(
    WidgetTester tester, {
    double width = 1100,
    bool dark = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: (dark ? ThemeData.dark() : ThemeData.light()).copyWith(
          dialogTheme: _promptTheme,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const StudioEditor(),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey('studio-$value'));

  for (final width in [1100.0, 540.0]) {
    testWidgets('settings opens layout directly below Yuri at width $width', (
      tester,
    ) async {
      GStorage.setting = store;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 760);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: root,
          theme: ThemeData(dialogTheme: _promptTheme),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(),
        ),
      );
      await tester.pumpAndSettle();
      root.currentState!.push(
        DesktopSettingsRoute(
          settings: const RouteSettings(name: '/setting'),
          catalogBuilder: (_) => DesktopSettingsCatalog([
            DesktopSettingsCategory(
              id: .general,
              group: .application,
              title: '常规',
              icon: Icons.settings_outlined,
              bodyBuilder: (_) => const Text('当前设置'),
            ),
            const DesktopSettingsCategory(
              id: .enhancements,
              group: .management,
              title: 'Yuri 设置',
              icon: Icons.auto_awesome_outlined,
            ),
            const DesktopSettingsCategory(
              id: .downloads,
              group: .management,
              title: '下载与存储',
              icon: Icons.download_outlined,
            ),
          ]),
        ),
      );
      await tester.pumpAndSettle();
      if (width < 675) {
        expect(find.text('自定义布局'), findsNothing);
        await tester.tap(
          find.byKey(const ValueKey('desktop-settings-categories')),
        );
        await tester.pumpAndSettle();
      }
      final action = find.byKey(const ValueKey('settings-category-layout'));
      expect(find.text('自定义布局'), findsOneWidget);
      expect(
        tester.getCenter(action).dy,
        greaterThan(tester.getCenter(find.text('Yuri 设置')).dy),
      );
      expect(
        tester.getCenter(action).dy,
        lessThan(tester.getCenter(find.text('下载与存储')).dy),
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(key('window')).width,
        width - (width < 720 ? 16 : 48),
      );
      expect(find.byType(StudioEditor), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('当前设置'), findsOneWidget);
      final search = find.byKey(const ValueKey('desktop-settings-search'));
      await tester.enterText(search, '自定义 布局');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-search-layout')));
      await tester.pumpAndSettle();
      expect(find.byType(StudioEditor), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, '自定义 布局');
    });
  }

  testWidgets(
    'direct canvas links and density presets use one cancellable draft',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    StudioButton.open(context, initialArea: .sidebar),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(key('canvas-sidebar'), findsOneWidget);
      await tester.tap(key('tab-home'));
      await tester.pumpAndSettle();
      await tester.tap(key('density'));
      await tester.pumpAndSettle();
      // The checked menu item's ink response receives taps for its label.
      await tester.tapAt(tester.getCenter(find.text('高密度')));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(key('size')).value, 190);
      expect(StudioLayout.current.size(.home), isNull);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(store.get(StudioLayout.storageKey), isNull);
    },
  );

  testWidgets(
    'real desktop launcher inherits the active Yuri theme and tracks changes',
    (tester) async {
      GStorage.setting = store;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1470, 858);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final mode = ValueNotifier(ThemeMode.dark);
      addTearDown(mode.dispose);
      const seed = Color(0xff5169a3);
      final light = ThemeData(
        dialogTheme: _promptTheme,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      );
      final dark = ThemeData(
        dialogTheme: _promptTheme,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpWidget(
        ValueListenableBuilder(
          valueListenable: mode,
          builder: (context, value, child) => MaterialApp(
            theme: light,
            darkTheme: dark,
            themeMode: value,
            home: const Scaffold(body: StudioButton()),
          ),
        ),
      );
      await tester.tap(find.byType(StudioButton));
      await tester.pumpAndSettle();
      for (final theme in [dark, light, dark]) {
        mode.value = theme.brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light;
        await tester.pumpAndSettle();
        final scheme = theme.colorScheme;
        expect(tester.getSize(key('window')), const Size(1120, 742));
        expect(find.text('自定义布局'), findsOneWidget);
        expect(
          tester.getTopRight(key('canvas-home')).dx,
          lessThan(tester.getTopLeft(key('size')).dx),
        );
        expect(
          tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
          scheme.surface,
        );
        expect(
          Theme.of(tester.element(key('tab-home'))).colorScheme.primary,
          scheme.primary,
        );
        final canvas = tester.widget<ColoredBox>(
          find
              .ancestor(
                of: key('canvas-home'),
                matching: find.byType(ColoredBox),
              )
              .first,
        );
        expect(canvas.color, scheme.surfaceContainerLow);
        final a = scheme.onSurface.computeLuminance();
        final b = canvas.color.computeLuminance();
        expect(
          a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05),
          greaterThan(4.5),
        );
      }
    },
  );

  testWidgets(
    'left-aligned tabs and card sample cover both statistics positions',
    (tester) async {
      await open(tester);
      final first = tester.getTopLeft(key('tab-home'));
      final toolbar = tester.getTopLeft(
        find.byIcon(Icons.dashboard_customize_rounded),
      );
      expect(first.dx, closeTo(toolbar.dx, .5));
      for (final area in StudioArea.values.skip(1)) {
        final tab = tester.getTopLeft(key('tab-${area.name}'));
        expect(tab.dx, greaterThan(first.dx));
        expect(tab.dy, closeTo(first.dy, .5));
      }
      await tester.tap(key('tab-card'));
      await tester.pumpAndSettle();
      expect(find.text('你所热爱的就是你的生活'), findsOneWidget);
      expect(find.text('32.5 万'), findsOneWidget);
      expect(find.text('7:11'), findsOneWidget);
      await tester.tap(key('toggle-stats'));
      await tester.pumpAndSettle();
      expect(find.textContaining('32.5 万'), findsOneWidget);
      expect(find.textContaining('7:11'), findsOneWidget);
      expect(
        find.descendant(
          of: key('piece-stats'),
          matching: find.textContaining('32.5 万'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('palette, undo, redo, cancel and save are transactional', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(key('toggle-recent'));
    await tester.pumpAndSettle();
    expect(key('piece-recent'), findsOneWidget);
    await tester.tap(find.byTooltip('撤销'));
    await tester.pumpAndSettle();
    expect(key('piece-recent'), findsNothing);
    await tester.tap(find.byTooltip('重做'));
    await tester.pumpAndSettle();
    expect(key('piece-recent'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(StudioLayout.current.items(.home), isNull);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(key('tab-card'));
    await tester.pumpAndSettle();
    await tester.tap(key('toggle-author'));
    await tester.pumpAndSettle();
    await tester.drag(key('size'), const Offset(60, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(StudioLayout.current.items(.card), ['cover', 'title', 'date']);
    expect(StudioLayout.current.size(.card), greaterThan(14));
  });

  testWidgets('drag palette to canvas then reorder blocks on canvas', (
    tester,
  ) async {
    await open(tester);
    final feed = tester.getRect(key('piece-feed'));
    final source = tester.getCenter(find.text('热搜'));
    await tester.dragFrom(source, feed.topCenter + const Offset(0, 8) - source);
    await tester.pumpAndSettle();
    expect(key('piece-popular'), findsOneWidget);
    final start = tester.getCenter(key('piece-header'));
    final end =
        tester.getBottomLeft(key('piece-popular')) + const Offset(20, -5);
    await tester.dragFrom(start, end - start);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(StudioLayout.current.items(.home), ['popular', 'header', 'feed']);
  });

  for (final width in [480.0, 700.0, 1120.0]) {
    testWidgets('all four canvases fit at width $width', (tester) async {
      await open(tester, width: width, dark: width == 700);
      for (final area in StudioArea.values) {
        await tester.tap(key('tab-${area.name}'));
        await tester.pumpAndSettle();
        expect(key('canvas-${area.name}'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }

  test(
    'old overrides migrate to named profiles and nested layouts persist',
    () async {
      await store.put(StudioLayout.storageKey, {
        'card': {'size': 17},
        'sidebar': {
          'items': ['offline', 'history'],
        },
      });
      StudioLayout.attach(store);
      final nested = StudioGroup(
        horizontal: false,
        children: [
          'header',
          StudioGroup(
            horizontal: true,
            children: [
              'watchLater',
              StudioGroup(
                horizontal: false,
                children: const ['recent', 'gap', 'gap#1', 'favorites'],
              ),
            ],
          ),
          'feed',
        ],
      );
      final first = StudioLayout.profiles;
      final layout = first.active.withTree(nested).withGap(.home, 14);
      final profiles = first.add('观影').update(layout).add('另一套', copy: false);
      await profiles.select('观影').save();
      StudioLayout.attach(store);
      final restored = StudioLayout.profiles;
      expect(restored.active.tree(.home).toMap(), nested.toMap());
      expect(restored.active.gap(.home), 14);
      expect(restored.active.size(.card), 17);
      expect(restored.select('另一套').active.size(.card), isNull);
      expect(restored.select('我的布局').active.items(.home), isNull);
      expect(restored.select('我的布局').active.items(.sidebar), [
        'offline',
        'history',
      ]);
      expect(
        restored.rename('方案').delete().layouts.keys,
        unorderedEquals(['我的布局', '另一套']),
      );
      expect(restored.active.withDefaultItems(.home).gap(.home), 14);
      expect(restored.active.reset(.home).gap(.home), isNull);
      expect(restored.active.withDefaultSize(.card).size(.card), isNull);
    },
  );

  test('latest of concurrent saves wins and invalid groups fall back to flat order', () async {
    await Future.wait([
      StudioLayout.current.withSize(.home, 220).save(),
      StudioLayout.current.withSize(.home, 341).save(),
    ]);
    expect(StudioLayout.current.size(.home), 341);
    StudioLayout.attach(store);
    expect(StudioLayout.current.size(.home), 341);
    final data = StudioLayout.fromMap(const {
      'home': {
        'items': ['header', 'gap', 'feed'],
        'tree': {
          'horizontal': true,
          'children': ['gap', 'header', 'feed'],
        },
      },
    });
    expect(data.tree(.home).horizontal, isFalse);
    expect(data.tree(.home).children, ['header', 'gap', 'feed']);
  });

  testWidgets(
    'profile actions stay in draft, support undo, and do not mutate original',
    (tester) async {
      await open(tester);
      await tester.tap(key('profiles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制布局'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '小窗');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      await tester.tap(key('toggle-recent'));
      await tester.pumpAndSettle();
      expect(StudioLayout.profiles.layouts.length, 1);
      await tester.tap(find.byTooltip('撤销'));
      await tester.pumpAndSettle();
      expect(key('piece-recent'), findsNothing);
      await tester.tap(find.byTooltip('重做'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(StudioLayout.profiles.name, '小窗');
      expect(StudioLayout.profiles.active.items(.home), [
        'header',
        'recent',
        'feed',
      ]);
      expect(StudioLayout.profiles.select('我的布局').active.items(.home), isNull);
    },
  );

  testWidgets(
    'multi-select, horizontal grouping and duplicate are reflected in canvas',
    (tester) async {
      await open(tester);
      for (final id in ['recent', 'quick']) {
        await tester.tap(key('toggle-$id'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('多选'));
      await tester.pumpAndSettle();
      await tester.tap(key('piece-recent'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('横向组合'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(key('piece-recent')).dy,
        tester.getTopLeft(key('piece-quick')).dy,
      );
      await tester.tap(find.byTooltip('复制组件'));
      await tester.pumpAndSettle();
      expect(key('piece-quick#1'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      final group = StudioLayout.current.tree(.home).enclosing('quick#1')!;
      expect(group.horizontal, isTrue);
      expect(group.children, ['recent', 'quick', 'quick#1']);
    },
  );

  testWidgets('stale editor cannot overwrite imported settings', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(key('toggle-recent'));
    await tester.pumpAndSettle();
    await store.put(StudioLayout.storageKey, {
      'card': {'size': 16},
    });
    StudioLayout.attach(store);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(StudioLayout.current.size(.card), 16);
    expect(StudioLayout.current.items(.home), isNull);
    expect(key('piece-recent'), findsNothing);
  });

  test(
    'settings imports refresh the layout immediately and reject bad root data',
    () async {
      GStorage.video = await Hive.openBox<dynamic>(
        'studio-video',
        bytes: Uint8List(0),
      );
      GStorage.localCache = await Hive.openBox<dynamic>(
        'studio-cache',
        bytes: Uint8List(0),
      );
      addTearDown(GStorage.video.close);
      addTearDown(GStorage.localCache.close);
      await StudioLayout.current.withSize(.card, 17).save();
      final plan = SettingsImportPlan.parse(
        {
          store.name: {
            StudioLayout.storageKey: {
              'card': {'size': 13},
            },
          },
        },
        settingsKey: store.name,
        videoKey: GStorage.video.name,
      );
      await GStorage.applySettingsImport(plan);
      expect(StudioLayout.current.size(.card), 13);
      expect(
        () => GStorage.prepareSettingsImport({
          store.name: {StudioLayout.storageKey: 'bad'},
        }),
        throwsFormatException,
      );
      expect(StudioLayout.current.size(.card), 13);
    },
  );
}
