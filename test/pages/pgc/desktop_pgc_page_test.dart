import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_index_result/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/result.dart';
import 'package:ex_piliplus/pages/pgc/controller.dart';
import 'package:ex_piliplus/pages/pgc/view.dart';
import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_hero.dart';
import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_rows.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class FixturePgcController extends PgcController {
  FixturePgcController(HomeTabType type, this.items) : super(tabType: type);
  List<PgcIndexItem> items;

  @override
  Future<LoadingState<List<PgcIndexItem>?>> customGetData() async =>
      Success(page == 1 ? [...items] : <PgcIndexItem>[]);

  @override
  Future<void> queryPgcTimeline() async {
    timelineState.value = Success([
      TimelineResult(
        date: '12-20',
        dayOfWeek: 7,
        isToday: 1,
        episodes: [
          for (final item in items)
            Episode(
              title: item.title,
              seasonId: item.seasonId,
              cover: item.cover,
              pubTime: '19:00',
              pubIndex: '第3话',
            ),
        ],
      ),
    ]);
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

  for (final tab in [HomeTabType.bangumi, HomeTabType.cinema]) {
    testWidgets('desktop ${tab.name} features and responsive collection', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1360, 950);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Get.put(AccountService());
      final controller = FixturePgcController(
        tab,
        List.generate(
          20,
          (i) => PgcIndexItem(
            seasonId: i + 1,
            title: '推荐作品 $i',
            cover: '',
            indexShow: '全12集',
          ),
        ),
      );
      Get.put<PgcController>(controller, tag: tab.name);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: PgcPage(tabType: tab)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DesktopPgcHero), findsOneWidget);
      controller.scrollController.jumpTo(480);
      await tester.pump();
      expect(find.byType(DesktopPgcPoster), findsWidgets);
      controller.scrollController.jumpTo(0);
      await tester.pump();
      expect(
        find.byType(ActionChip),
        tab == HomeTabType.cinema ? findsNWidgets(4) : findsNothing,
      );
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(410, 880);
      await tester.pump();
      expect(tester.takeException(), isNull);
      final oldHero = tester.state(find.byType(DesktopPgcHero));
      controller.onChangeAccount(false);
      await tester.pump();
      expect(tester.state(find.byType(DesktopPgcHero)), isNot(same(oldHero)));
      await tester.pump(const Duration(milliseconds: 300));
      controller.items = [];
      await controller.onRefresh();
      await tester.pump();
      expect(find.byType(DesktopPgcHero), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
