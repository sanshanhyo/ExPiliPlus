import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/search/search_trending/list.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/pages/search/widgets/mobile_discovery.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox(
      'discovery-settings',
      bytes: Uint8List(0),
    );
    GStorage.historyWord = await Hive.openBox(
      'discovery-history',
      bytes: Uint8List(0),
    );
    await GStorage.setting.putAll({
      SettingBoxKey.enableHotKey: false,
      SettingBoxKey.enableSearchRcmd: false,
      SettingBoxKey.searchSuggestion: false,
    });
  });
  tearDown(Get.reset);
  tearDownAll(Hive.close);

  Widget frame(Widget child) => MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 320, child: child),
    ),
  );

  testWidgets('Single search editor moves up on focus and clears to browsing', (
    tester,
  ) async {
    Get.testMode = true;
    final search = Get.put(SSearchController('test-search'));
    await tester.runAsync(() => search.replaceHistory(['Moon', 'Sun']));
    await tester.pumpWidget(
      frame(
        MobileSearchHome(
          search: search,
          autofocus: false,
          toggleRecording: () {},
          manageHistory: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    final initial = tester.getCenter(field).dy;
    final editor = tester.state(find.byType(EditableText));
    expect(search.searchFocusNode.hasFocus, isFalse);
    expect(find.text('Sun'), findsOneWidget);
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(tester.getCenter(field).dy, lessThan(initial - 30));
    expect(tester.state(find.byType(EditableText)), same(editor));
    await tester.enterText(field, 'mo');
    await tester.pumpAndSettle();
    expect(find.text('Moon', findRichText: true), findsOneWidget);
    expect(find.text('Sun', findRichText: true), findsNothing);
    await tester.tap(find.byIcon(Icons.north_west_rounded));
    await tester.pumpAndSettle();
    expect(search.controller.text, 'Moon');
    await tester.tap(find.byIcon(Icons.cancel_rounded));
    await tester.pumpAndSettle();
    expect(search.controller.text, isEmpty);
    expect(search.searchFocusNode.hasFocus, isFalse);
    expect(tester.getCenter(field).dy, closeTo(initial, .1));
    expect(find.text('Sun'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Trending card limits the feed to five items with a full-list action',
    (tester) async {
      var opened = false;
      await tester.pumpWidget(
        frame(
          Scaffold(
            body: MobileTrendPreview(
              items: List.generate(
                10,
                (i) => SearchTrendingItemModel(
                  keyword: 'query$i',
                  showName: 'result$i',
                ),
              ),
              onSelect: (_) {},
              onMore: () => opened = true,
            ),
          ),
        ),
      );
      expect(find.text('result4'), findsOneWidget);
      expect(find.text('result5'), findsNothing);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      expect(opened, isTrue);
    },
  );
}
