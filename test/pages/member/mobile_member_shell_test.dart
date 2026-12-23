import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/space/space/data.dart';
import 'package:ex_piliplus/models_new/space/space/tab2.dart';
import 'package:ex_piliplus/pages/member/controller.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  test('profile removes duplicate overview and exposes collection tabs', () {
    final data = SpaceData(
      tab2: const [
        SpaceTab2(param: 'home'),
        SpaceTab2(param: 'favorite'),
        SpaceTab2(
          param: 'contribute',
          items: [SpaceTab2Item(param: 'ugcSeason')],
        ),
        SpaceTab2(param: 'dynamic'),
        SpaceTab2(param: 'dynamic'),
      ],
    );
    expect(mobileMemberSections(data).map((e) => e.param), [
      'dynamic',
      'contribute',
      'ugcSeason',
      'favorite',
    ]);
    expect(data.tab2, hasLength(5));
    expect(mobileMemberSections(SpaceData()), isEmpty);
  });

  testWidgets('three tabs join the hero at both viewport edges while pinning', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 840);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const capture = ValueKey('member-backdrop');
    const tabs = [Tab(text: '动态'), Tab(text: '投稿'), Tab(text: '合集')];
    final controller = TabController(length: tabs.length, vsync: tester);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RepaintBoundary(
          key: capture,
          child: Material(
            child: MobileMemberShell(
              name: 'UP',
              tabs: tabs,
              tabController: controller,
              heroBuilder: (_) => const SizedBox(
                height: 530,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: MobileMemberFade.header(),
                ),
              ),
              onShare: () {},
              menu: const SizedBox.square(dimension: 44),
              content: ListView.builder(
                itemCount: 36,
                itemExtent: 60,
                itemBuilder: (_, _) => const SizedBox(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(TabBar);
    expect(tester.getSize(bar).width, 420);
    final offset = tester
        .widget<MobileMemberBackdrop>(find.byType(MobileMemberBackdrop))
        .collapse;
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    for (final distance in [360.0, 140.0, 36.0, 0.0]) {
      scroll.position.jumpTo(scroll.position.maxScrollExtent - distance);
      await tester.pumpAndSettle();
      final join = tester.getTopLeft(bar).dy.round();
      expect(join, closeTo(62 + distance, 1));
      if (distance == 36) expect(offset.value, inExclusiveRange(0, 1));
      if (distance == 0) {
        expect(offset.value, 1);
        break;
      }
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(capture),
      );
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        } finally {
          image.dispose();
        }
      });
      int channel(int x, int y, int c) =>
          bytes!.getUint8((420 * y + x) * 4 + c);
      for (final x in [2, 210, 417]) {
        for (int c = 0; c < 3; c++) {
          expect(channel(x, join, c), closeTo(channel(x, join - 1, c), 6));
          expect(channel(x, join, c), closeTo(channel(210, join, c), 4));
        }
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile tabs pin, swipe, and retain the first feed offset', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 670);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var shares = 0;
    const name = '海边散步日记和旅行创作手记';
    const tabs = [
      Tab(text: '动态'),
      Tab(text: '投稿'),
      Tab(text: '合集'),
      Tab(text: '收藏'),
    ];
    final controller = TabController(length: 4, vsync: tester);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(
          child: MobileMemberShell(
            name: name,
            tabs: tabs,
            tabController: controller,
            heroBuilder: (_) => const SizedBox(height: 530),
            menu: IconButton(
              icon: const Icon(Icons.more_horiz_rounded),
              onPressed: () {},
            ),
            onShare: () => shares++,
            content: TabBarView(
              controller: controller,
              children: [
                for (var i = 0; i < tabs.length; i++)
                  ListView.builder(
                    key: PageStorageKey('section$i'),
                    padding: EdgeInsets.zero,
                    itemCount: 100,
                    itemExtent: 72,
                    itemBuilder: (_, index) => Text('section $i item $index'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(name), findsNothing);
    // Only 18 px of the strip fit before the first scroll.
    tester.view.physicalSize = const Size(320, 548);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(320, 670);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(180, 610), const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(find.text(name), findsOneWidget);
    expect(tester.getTopLeft(find.byType(TabBar)).dy, closeTo(62, 1));
    await tester.tap(find.byIcon(Icons.ios_share_rounded));
    expect(shares, 1);
    final before = tester.getTopLeft(find.text('section 0 item 4'));
    await tester.dragFrom(const Offset(270, 410), const Offset(-243, 0));
    await tester.pumpAndSettle();
    expect(controller.index, 1);
    await tester.tap(find.text('动态'));
    await tester.pumpAndSettle();
    expect(controller.index, 0);
    expect(tester.getTopLeft(find.text('section 0 item 4')), before);
    expect(tester.takeException(), isNull);
  });
}
