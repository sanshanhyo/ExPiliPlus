import 'dart:async';

import 'package:ex_piliplus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:ex_piliplus/models_new/live/live_feed_index/data.dart';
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

class FixtureLiveController extends LiveController {
  final requests = <Completer<LoadingState>>[];
  bool empty = false;
  int pages = 0;
  @override
  Future<LoadingState> customGetData() async {
    if (areaIndex.value != 0) {
      final c = Completer<LoadingState>();
      requests.add(c);
      return c.future;
    }
    pages++;
    return Success(
      LiveIndexData.fromJson({
        'has_more': page == 1 ? 1 : 0,
        'card_list': [
          if (!empty)
            for (int i = 0; i < 30; i++)
              {
                'card_type': 'small_card_v1',
                'card_data': {
                  'small_card_v1': {
                    'roomid': page * 100 + i,
                    'title': '直播间 $i',
                    'uname': '主播 $i',
                    'cover': '',
                    'face': '',
                  },
                },
              },
        ],
      }),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
    'live home survives resize, paging, racing categories and empty refresh',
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
      tester.view.physicalSize = const Size(410, 800);
      await tester.pump();
      expect(tester.takeException(), isNull);
      controller.scrollController.jumpTo(
        controller.scrollController.position.maxScrollExtent,
      );
      await tester.pump();
      await tester.pump();
      expect(controller.pages, 2);
      controller
        ..onSelectArea(
          1,
          const CardLiveItem(areaV2ParentId: 0, areaV2Id: 0),
        )
        ..onSelectArea(
          2,
          const CardLiveItem(areaV2ParentId: 0, areaV2Id: 1),
        );
      controller.requests.last.complete(
        Success(
          LiveSecondData(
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
      controller.requests.first.complete(const Error('过期'));
      await tester.pump();
      expect(find.text('最新直播'), findsOneWidget);
      controller
        ..empty = true
        ..onSelectArea(0, null);
      await tester.pump();
      await tester.pump();
      expect(find.byType(DesktopLiveHero), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
