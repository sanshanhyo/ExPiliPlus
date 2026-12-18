import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:ex_piliplus/pages/rcmd/view.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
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
