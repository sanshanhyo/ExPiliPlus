import 'package:yuri/common/widgets/video_card/video_card_v.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/rcmd_source.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/pages/rcmd/view.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      key == SettingBoxKey.showRefreshFAB ? false : defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    GStorage.setting = _MemoryBox();
  });

  testWidgets('collapsing toolbar retains grid cards until the data changes', (
    tester,
  ) async {
    final items = List.generate(
      40,
      (index) => RcmdVideoItemModel.fromJson({
        'id': index + 1,
        'goto': 'av',
        'pic': '',
        'title': 'item $index',
        'duration': 20,
        'pubdate': 1700000000,
        'owner': {'mid': 10, 'name': 'viewer'},
        'stat': {'view': 42, 'danmaku': 1},
      }),
    );
    final controller =
        RcmdController(
            useDesktopFeed: false,
            source: RcmdSource.web,
            minUpFollowerCount: 0,
            fetchPage: (source, page) async => Success(items),
          )
          ..enableSaveLastData = false
          ..savedRcmdTip = true;
    Get.put<RcmdController>(controller);
    final inset = ValueNotifier(90.0);
    addTearDown(inset.dispose);
    try {
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ValueListenableBuilder<double>(
              valueListenable: inset,
              builder: (_, value, _) => RcmdPage(topInset: value),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final cards = find.byType(VideoCardV);
      final first = tester.widget<VideoCardV>(cards.first);
      final top = tester.getTopLeft(cards.first).dy;
      for (var i = 1; i <= 40; i++) {
        inset.value = 90.0 - i;
        await tester.pump(const Duration(milliseconds: 8));
        expect(tester.widget<VideoCardV>(cards.first), same(first));
      }
      expect(tester.getTopLeft(cards.first).dy, top - 40);
      controller.loadingState.value = Success(items.reversed.toList());
      await tester.pump();
      expect(
        tester.widget<VideoCardV>(cards.first).videoItem,
        same(items.last),
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      Get.reset();
    }
  });

  testWidgets(
    'empty recommendation UI advances to a new bounded batch on tap',
    (
      tester,
    ) async {
      final requested = <int>[];
      final controller =
          RcmdController(
              useDesktopFeed: false,
              source: RcmdSource.web,
              minUpFollowerCount: 1000,
              fetchPage: (source, page) async {
                requested.add(page);
                return const Success([]);
              },
              lookupFollowers: (mids, {timeout}) async => {},
            )
            ..enableSaveLastData = false
            ..savedRcmdTip = true;
      Get.put<RcmdController>(controller);
      try {
        await tester.pumpWidget(
          const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: RcmdPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('本批推荐没有符合粉丝数条件的视频'), findsOneWidget);
        expect(find.text('加载下一批推荐'), findsOneWidget);
        expect(requested, [0, 1, 2]);
        expect(controller.followerFilterPaused, isTrue);

        await tester.tap(find.text('加载下一批推荐'));
        await tester.pumpAndSettle();

        expect(requested, [0, 1, 2, 3, 4, 5]);
        expect(controller.page, 6);
        expect(find.text('加载下一批推荐'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        Get.reset();
      }
    },
  );
}
