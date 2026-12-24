import 'dart:io';

import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/video_popup_menu.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/search_panel/all/widgets/activity.dart';
import 'package:ex_piliplus/pages/search_panel/all/widgets/user.dart';
import 'package:ex_piliplus/pages/search_panel/video/mobile_results.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

Widget _frame(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(
        size: Size(320, 640),
        textScaler: TextScaler.linear(1.6),
      ),
      child: SizedBox(width: 320, child: child),
    ),
  ),
);

void main() {
  late Directory store;
  setUpAll(() async {
    store = await Directory.systemTemp.createTemp('mobile-video-results');
    Hive.init(store.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.video = await Hive.openBox<dynamic>('video');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
  });
  tearDownAll(() async {
    await Hive.close();
    await store.delete(recursive: true);
  });

  testWidgets('Mobile video sort changes only when a new order is selected', (
    tester,
  ) async {
    final orders = <ArchiveFilterType>[];
    await tester.pumpWidget(
      _frame(
        MobileVideoOrderBar(
          selected: ArchiveFilterType.totalrank,
          onChanged: orders.add,
        ),
      ),
    );
    await tester.tap(find.text('默认排序'));
    await tester.tap(find.text('播放多'));
    expect(orders, [ArchiveFilterType.click]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Result titles keep the original highlight, menu and pagination',
    (tester) async {
      final video = SearchVideoItemModel.fromJson({
        'aid': 42,
        'bvid': 'BV1test',
        'title': '<em>Flutter</em> tests',
        'author': 'a long uploader name',
        'pic': '',
        'duration': '02:00',
        'play': 9876543,
        'danmaku': 2024,
      });
      var requested = false;
      SearchVideoItemModel? removed;
      await tester.pumpWidget(
        _frame(
          CustomScrollView(
            slivers: [
              MobileVideoResults(
                items: [video],
                onLoadMore: () => requested = true,
                onRemove: (item) => removed = item,
              ),
            ],
          ),
        ),
      );
      expect(requested, isTrue);
      expect(find.byType(LibraryItem), findsOneWidget);
      final title = tester.widget<Text>(
        find.text('Flutter tests'),
      );
      final mark = (title.textSpan! as TextSpan).children!.first as TextSpan;
      expect(mark.text, 'Flutter');
      expect(mark.style?.fontWeight, FontWeight.w700);
      tester.widget<VideoPopupMenu>(find.byType(VideoPopupMenu)).onRemove!();
      expect(removed, same(video));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Mixed result modules fit narrow screens with large text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _frame(
        ListView(
          children: [
            SearchAllUserItem(
              mobile: true,
              item: SearchUser(
                mid: 1,
                uname: 'a very long creator name without a level',
                fans: 200,
                videos: 11,
                usign: 'a long signature from their profile',
              ),
            ),
            SearchActivityItem(
              mobile: true,
              item: SearchActivity(
                url: 'https://example.com',
                title: 'Title',
                status: 1,
                desc: 'description',
              ),
            ),
          ],
        ),
      ),
    );
    expect(find.text('Title'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
