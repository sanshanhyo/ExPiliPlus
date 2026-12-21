import 'package:ex_piliplus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:ex_piliplus/models_new/live/live_second_list/data.dart';
import 'package:ex_piliplus/pages/live/controller.dart';
import 'package:ex_piliplus/pages/live/view.dart';
import 'package:ex_piliplus/pages/live/widgets/desktop_live_hero.dart';

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_live_page_test.dart' show FixtureLiveController;

class _DrawBinding extends AutomatedTestWidgetsFlutterBinding {
  final samples = <int>[];
  @override
  void drawFrame() {
    final clock = Stopwatch()..start();
    super.drawFrame();
    clock.stop();
    samples.add(clock.elapsedMicroseconds);
  }
}

void main() {
  final binding = _DrawBinding();
  setUpAll(() async {
    GStorage.userInfo = await Hive.openBox('userInfo', bytes: Uint8List(0));
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'code': 0,
                'result': {
                  'season_id': 1,
                  'evaluate': '简介',
                  'styles': ['动画'],
                  'episodes': <dynamic>[],
                },
              },
            ),
          );
        },
      ),
    );
  });
  tearDownAll(Hive.close);
  tearDown(Get.reset);

  testWidgets(
    'desktop live repeated scroll, resizing and out of order categories',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1360, 950);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Get.put(AccountService());
      final controller = FixtureLiveController();
      Get.put<LiveController>(controller);
      await tester.pumpWidget(
        const GetMaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: LivePage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DesktopLiveHero), findsOneWidget);

      final scroll = controller.scrollController;
      scroll.jumpTo(scroll.position.maxScrollExtent);
      for (var i = 0; i < 5; ++i) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.pages, 2);
      scroll.jumpTo(0);
      await tester.pump();
      final extent = scroll.position.maxScrollExtent;
      expect(extent, greaterThan(500));
      binding.samples.clear();
      for (var i = 0; i < 360; i++) {
        final position = (60 - (i % 120 - 60).abs()) / 60;
        scroll.jumpTo(extent * position);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
      }
      final times = binding.samples.toList()..sort();
      expect(times.length, greaterThanOrEqualTo(350));
      debugPrint(
        'live debug drawFrame (excludes raster) samples=${times.length} p50_us=${times[times.length ~/ 2]} p95_us=${times[(times.length * .95).ceil() - 1]} max_us=${times.last} over_50ms=${times.where((v) => v > 50000).length} feed_requests=${controller.pages}',
      );
      expect(controller.pages, 2);
      for (var i = 0; i < 30; i++) {
        tester.view.physicalSize = i.isEven
            ? const Size(410, 800)
            : const Size(1360, 950);
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(controller.pages, 2);
      scroll.jumpTo(0);
      for (var i = 0; i < 60; i++) {
        controller.onSelectArea(
          1 + i % 2,
          CardLiveItem(areaV2ParentId: 0, areaV2Id: i + 1),
        );
        await tester.pump();
      }
      expect(controller.requests, hasLength(60));
      controller.requests.last.complete(
        Success(
          LiveSecondData(
            count: 1,
            cardList: [
              const CardLiveItem(
                roomid: 1000,
                title: '最新直播',
                face: '',
                cover: '',
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      for (final stale in controller.requests.sublist(0, 59).reversed) {
        stale.complete(const Error('过期'));
        await tester.pump();
      }
      expect(find.text('最新直播'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
