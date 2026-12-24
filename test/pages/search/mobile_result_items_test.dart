import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/search_panel/mobile_result_items.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('cache', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  Widget frame(Widget child) => MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: Scaffold(
      body: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
        child: SizedBox(width: 300, child: SingleChildScrollView(child: child)),
      ),
    ),
  );
  final title = [
    (isEm: true, text: 'Example'),
    (isEm: false, text: ' long result ' * 8),
  ];
  testWidgets('Narrow article and user rows keep metadata and touch actions', (
    tester,
  ) async {
    var count = 0;
    await tester.pumpWidget(
      frame(
        Column(
          children: [
            MobileResultFilters(
              order: 'Most recent',
              category: 'Very long category',
              onTap: () => count++,
            ),
            MobileUserResult(
              item: SearchUserItemModel(
                mid: 12,
                uname: 'Name' * 20,
                usign: 'Bio',
                fans: 123,
                videos: 10,
              ),
              onTap: () => count++,
            ),
            MobileArticleResult(
              item: SearchArticleItemModel(title: title, view: 28, reply: 1),
              onTap: () => count++,
              onLongPress: () => count++,
            ),
          ],
        ),
      ),
    );
    expect(find.text('Bio'), findsOneWidget);
    await tester.tap(find.byType(MobileResultFilters));
    await tester.tap(find.byType(MobileUserResult));
    await tester.longPress(find.byType(MobileArticleResult));
    expect(count, 3);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Mixed shelf poster and small live card avoid overflow', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      frame(
        Column(
          children: [
            SizedBox(
              height: 158,
              child: MobilePgcResult(
                item: SearchPgcItemModel(
                  title: title,
                  areas: 'JP',
                  indexShow: 'Episode 12',
                  mediaScore: {'score': 9.2},
                  seasonTypeName: 'Series',
                ),
                onTap: () => taps++,
                onLongPress: () {},
              ),
            ),
            SizedBox(
              width: 130,
              height: 190,
              child: MobileLiveResult(
                item: SearchLiveItemModel(
                  title: title,
                  uname: 'Streamer',
                  online: 654,
                  cateName: 'Games',
                ),
                onTap: () => taps++,
                onLongPress: () {},
              ),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byType(MobilePgcResult));
    await tester.tap(find.byType(MobileLiveResult));
    expect(taps, 2);
    expect(tester.takeException(), isNull);
  });
}
