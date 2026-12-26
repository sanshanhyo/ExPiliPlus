import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, Content;
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/my_reply/mobile_record.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/reply_visibility.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final video = ReplyInfo(
    id: Int64(1),
    mid: Int64(9),
    oid: Int64(42),
    type: Int64(1),
    ctime: Int64(DateTime(2026, 6, 2, 13).millisecondsSinceEpoch ~/ 1000),
    content: Content(message: 'Hello World'),
  );
  final feed = ReplyInfo(
    id: Int64(2),
    mid: Int64(9),
    oid: Int64(64),
    type: Int64(17),
    ctime: Int64(DateTime(2026, 6, 1, 19).millisecondsSinceEpoch ~/ 1000),
    content: Content(message: 'Two'),
  );
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.reply = await Hive.openBox<Uint8List>(
      'reply',
      bytes: Uint8List(0),
    );
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'data': {'b_3': 'test', 'b_4': 'test'},
                },
              ),
            );
          },
        ),
      );
    expect(Accounts.main.isLogin, isFalse);
  });
  tearDownAll(Hive.close);

  test('filters saved messages locally, grouping in original order by day', () {
    final items = [video, feed];
    expect(replyRecordDays(items).keys, [
      DateTime(2026, 6, 2),
      DateTime(2026, 6, 1),
    ]);
    expect(replyRecordDays(items, query: 'WORLD').values.single.single, video);
    expect(
      replyRecordDays(items, source: RecordSource.feed).values.single.single,
      feed,
    );
    expect(
      replyRecordDays(items, source: RecordSource.video, query: 'Two'),
      isEmpty,
    );
  });

  test(
    'visibility only exists for checked saved comments of the right account',
    () async {
      expect(ReplyVisibilityStore.read(video, 9), isNull);
      await ReplyVisibilityStore.remember(video, 9, .visible);
      expect(ReplyVisibilityStore.read(video, 9), isNull);
      await GStorage.reply!.put('1', video.writeToBuffer());
      await ReplyVisibilityStore.remember(video, 9, .restricted);
      expect(ReplyVisibilityStore.read(video, 9), ReplyVisibility.restricted);
      expect(ReplyVisibilityStore.read(video, 8), isNull);
      expect(ReplyVisibilityStore.read(feed, 9), isNull);
      await ReplyVisibilityStore.forget([video]);
      expect(ReplyVisibilityStore.read(video, 9), isNull);
    },
  );

  testWidgets(
    'narrow history supports source navigation and local search without checks',
    (tester) async {
      tester.view
        ..physicalSize = const Size(320, 720)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      ReplyInfo? opened;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: MobileReplyRecords(
            records: [video, feed],
            onOpen: (_) => fail('wrong navigation'),
            onSource: (item) => opened = item,
            onCheck: (_) => fail('no automatic checks'),
            onDelete: (_) => fail('no automatic deletes'),
            onRefresh: () {},
            onImport: () {},
            onExport: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.dynamic_feed_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.play_circle_outline));
      expect(opened, video);
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'two');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.play_circle_outline), findsNothing);
      expect(find.byIcon(Icons.dynamic_feed_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
