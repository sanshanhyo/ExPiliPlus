import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_hero_background.dart';

import 'package:ex_piliplus/common/widgets/video_card/video_card_h.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:ex_piliplus/pages/rcmd/view.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/pages/hot/controller.dart';
import 'package:ex_piliplus/pages/hot/desktop_hot_banner.dart';
import 'package:ex_piliplus/pages/hot/view.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_card.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box extends Fake implements Box<dynamic> {
  bool? enabled;
  final changes = StreamController<BoxEvent>.broadcast(sync: true);
  @override
  Stream<BoxEvent> watch({dynamic key}) =>
      changes.stream.where((event) => key == null || event.key == key);
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      key == SettingBoxKey.desktopShowHotBanner
      ? enabled ?? defaultValue
      : defaultValue;
  void toggle(bool value) {
    enabled = value;
    changes.add(BoxEvent(SettingBoxKey.desktopShowHotBanner, value, false));
  }
}

class _Accounts extends Fake implements Box<LoginAccount> {
  @override
  bool get isNotEmpty => false;
}

void initHotTestStorage() {
  Accounts.account = _Accounts();
  GStorage.setting = _Box();
  GStorage.localCache = _Box();
}

class FixtureHotController extends HotController {
  FixtureHotController(this.videos);
  List<HotVideoItemModel> videos;
  @override
  Future<LoadingState<List<HotVideoItemModel>>> customGetData() async =>
      Success(page == 1 ? [...videos] : <HotVideoItemModel>[]);
}

HotVideoItemModel _item(int id) => HotVideoItemModel.fromJson({
  'aid': 170001 + id,
  'cid': 279786 + id,
  'bvid': 'BV17x411w7K$id',
  'title': '热门视频 $id',
  'duration': 120,
  'pic': '',
  'pubdate': 1700000000,
  'owner': {'mid': 1001, 'name': '作者 $id'},
  'stat': {'view': 1234, 'danmaku': 42},
});

Future<FixtureHotController> _pump(
  WidgetTester tester,
  double width,
  int count,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 880);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final controller = FixtureHotController(List.generate(count, _item));
  Get.put<HotController>(controller);
  await tester.pumpWidget(
    const GetMaterialApp(
      locale: Locale('zh'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: HotPage()),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<RcmdController> _recommendations(
  WidgetTester tester,
  double width,
  Future<LoadingState<List<HotVideoItemModel>>> Function() fetchHot,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 880);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final controller =
      RcmdController(
          useDesktopFeed: true,
          minUpFollowerCount: 0,
          fetchPage: (_, page) async =>
              Success(List.generate(60, (i) => _item(100 + page * 60 + i))),
        )
        ..enableSaveLastData = false
        ..savedRcmdTip = true;
  Get.put<RcmdController>(controller);
  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: RcmdPage(fetchHot: fetchHot)),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  setUpAll(initHotTestStorage);
  setUp(() {
    Get.testMode = true;
    (GStorage.setting as _Box).enabled = null;
  });
  tearDown(Get.reset);

  testWidgets('scrolling reuses featured controls until width changes', (
    tester,
  ) async {
    (GStorage.setting as _Box).enabled = true;
    await _recommendations(
      tester,
      1280,
      () async => Success(List.generate(8, _item)),
    );
    final banner = find.byType(DesktopHeroBackground);
    final position = Scrollable.of(tester.element(banner)).position;
    final builds = <Widget>{tester.widget(banner)};
    for (var i = 1; i <= 60; i++) {
      position.jumpTo(i * 3.0);
      await tester.pump(const Duration(milliseconds: 16));
      builds.add(tester.widget(banner));
    }
    expect(builds.length, 1);
    tester.view.physicalSize = const Size(640, 880);
    await tester.pumpAndSettle();
    expect(tester.widget(banner), isNot(same(builds.single)));
  });

  for (final width in [1280.0, 420.0]) {
    testWidgets('featured selection leaves grid intact at $width', (
      tester,
    ) async {
      (GStorage.setting as _Box).enabled = true;
      var videos = List.generate(8, _item);
      final controller = await _recommendations(
        tester,
        width,
        () async => Success(videos),
      );
      final banner = find.byType(DesktopHotBanner);
      final cards = find.byType(DesktopVideoCard);
      expect(banner, findsOneWidget);
      expect(cards, findsWidgets);
      final first = tester.getTopLeft(cards.first);
      expect(
        first.dy,
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.byKey(const ValueKey('hot-next'))).dy,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('hot-next')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: banner, matching: find.text('热门视频 1')),
        findsOneWidget,
      );
      expect(tester.getTopLeft(cards.first), first);
      expect(controller.loadingState.value.data!.first.title, '热门视频 100');
      videos = [_item(9)];
      final refresh = controller.onRefresh();
      await tester.pump(const Duration(milliseconds: 300));
      await refresh;
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: banner, matching: find.text('热门视频 9')),
        findsOneWidget,
      );
      expect(cards, findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'unset banner makes no requests and responds to setting changes',
    (tester) async {
      final box = GStorage.setting as _Box;
      var requests = 0;
      await _recommendations(tester, 1280, () async {
        requests++;
        return Success([_item(1)]);
      });
      expect(requests, 0);
      expect(find.byType(DesktopHotBanner), findsNothing);
      box.toggle(true);
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.byType(DesktopHotBanner), findsOneWidget);
      box.toggle(false);
      await tester.pumpAndSettle();
      expect(find.byType(DesktopHotBanner), findsNothing);
      expect(find.byType(DesktopVideoCard), findsWidgets);
    },
  );

  testWidgets('hot feed failure does not replace recommendations', (
    tester,
  ) async {
    (GStorage.setting as _Box).enabled = true;
    await _recommendations(tester, 1280, () async => const Error('offline'));
    expect(find.byType(DesktopHotBanner), findsNothing);
    expect(find.byType(HttpError), findsNothing);
    expect(find.byType(DesktopVideoCard), findsWidgets);
  });

  testWidgets('empty hot feed recovers on reload', (tester) async {
    final controller = await _pump(tester, 1000, 0);
    expect(find.byType(DesktopHotBanner), findsNothing);
    expect(find.byType(HttpError), findsOneWidget);
    controller.videos = [_item(0)];
    await controller.onReload();
    await tester.pumpAndSettle();
    expect(find.byType(HttpError), findsNothing);
    expect(find.byType(VideoCardH), findsOneWidget);
    expect(find.byType(DesktopHotBanner), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
