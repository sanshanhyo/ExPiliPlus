import 'dart:async';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/followed_uploader_comment_filter.dart';
import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box implements Box<dynamic> {
  final entriesByKey = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entriesByKey[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async =>
      entriesByKey[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LoginAccount _account(int mid) => LoginAccount(
  BiliCookieJar.fromJson({'DedeUserID': '$mid', 'bili_jct': 'test-csrf'}),
  'test-access-key',
  'test-refresh-token',
  {},
  'test-buvid',
);

ReplyInfo _comment(int mid, {List<ReplyInfo> replies = const []}) => ReplyInfo(
  id: Int64(mid + 1000),
  mid: Int64(mid),
  member: Member(mid: Int64(mid), name: 'Author $mid'),
  content: Content(message: 'Message $mid'),
  replies: replies,
  count: Int64(replies.length),
);

Widget _app(ReplyInfo reply, {void Function(ReplyInfo, int?)? onDelete}) =>
    GetMaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      navigatorObservers: [FlutterSmartDialog.observer],
      builder: FlutterSmartDialog.init(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReplyItemGrpc(
            replyItem: reply,
            replyLevel: 1,
            onDelete: onDelete,
            upMid: Int64(1001),
          ),
        ),
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  });
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pumpAndSettle();
}

void main() {
  final box = _Box();
  final requests = <RequestOptions>[];
  final waiting = <int, Completer<Map<String, dynamic>>>{};

  setUpAll(() {
    GStorage.setting = box;
    GStorage.localCache = _Box();
    box.entriesByKey[SettingBoxKey.retryCount] = 0;
    box.entriesByKey[SettingBoxKey.enableHttp2] = false;
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.path != Api.followings) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {
                    'code': 0,
                    'data': {'b_3': 'fixture', 'b_4': 'fixture'},
                  },
                ),
              );
              return;
            }
            requests.add(options);
            final mid = options.queryParameters['vmid'] as int;
            final data = await waiting.putIfAbsent(mid, Completer.new).future;
            handler.resolve(Response(requestOptions: options, data: data));
          },
        ),
      );
  });

  setUp(() async {
    requests.clear();
    waiting.clear();
    Accounts.accountMode[AccountType.main.index] = _account(1001);
    await FollowedUploaderCommentSettings.setTargets([]);
    FollowedUploaderCommentSettings.filter.refresh();
    ReplyGrpc.replyUsernameFilterList = '';
    ReplyGrpc.replyUidLengthLimit = 0;
  });

  tearDown(() async {
    for (final pending in waiting.values) {
      if (!pending.isCompleted) pending.complete({'code': 22115});
    }
    await FollowedUploaderCommentSettings.setTargets([]);
    FollowedUploaderCommentSettings.filter.refresh();
    Get.reset();
  });

  Map<String, dynamic> match([int mid = 42]) => {
    'code': 0,
    'data': {
      'list': [
        {'mid': mid},
      ],
      'total': 1,
    },
  };

  testWidgets('a match confirmed during preparation never paints its thread', (
    tester,
  ) async {
    await FollowedUploaderCommentSettings.setTargets([42]);
    final root = _comment(90, replies: [_comment(91)]);
    expect(FollowedUploaderCommentSettings.filter.enabled, true);
    await tester.pumpWidget(_app(root));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    expect(find.byType(FollowedUploaderCommentFilter), findsOneWidget);
    expect(find.textContaining('Message 90', findRichText: true), findsNothing);
    expect(find.textContaining('Message 91', findRichText: true), findsNothing);
    waiting[90]!.complete(match());
    waiting[91]!.complete({'code': 22115});
    await _settle(tester);
    expect(find.textContaining('Message 90', findRichText: true), findsNothing);
    expect(find.textContaining('Message 91', findRichText: true), findsNothing);
    expect(find.byType(FollowedUploaderCommentFilter), findsOneWidget);
    expect(
      tester.getSize(find.byType(FollowedUploaderCommentFilter)).height,
      0,
    );
  });

  testWidgets(
    'cold content waits briefly, confirmed author hides, clearing restores',
    (tester) async {
      await FollowedUploaderCommentSettings.setTargets([42]);
      final comment = _comment(1);
      await tester.pumpWidget(_app(comment));
      await _settle(tester);
      expect(
        find.textContaining('Message 1', findRichText: true),
        findsOneWidget,
      );
      expect(requests, hasLength(1));
      waiting[1]!.complete(match());
      await _settle(tester);
      expect(
        find.textContaining('Message 1', findRichText: true),
        findsNothing,
      );
      expect(
        comment.content.message,
        'Message 1',
        reason: 'The fetched data stays intact.',
      );
      await FollowedUploaderCommentSettings.setTargets([]);
      await _settle(tester);
      expect(
        find.textContaining('Message 1', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'inline matched child hides while siblings and parent stay visible',
    (tester) async {
      await FollowedUploaderCommentSettings.setTargets([42]);
      final root = _comment(10, replies: [_comment(11), _comment(12)]);
      await tester.pumpWidget(_app(root));
      await _settle(tester);
      waiting[10]!.complete({
        'code': 0,
        'data': {'list': [], 'total': 0},
      });
      waiting[11]!.complete(match());
      await _settle(tester);
      waiting[12]!.complete({'code': 22115, 'message': 'private'});
      await _settle(tester);
      expect(
        find.textContaining('Message 10', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Message 11', findRichText: true),
        findsNothing,
      );
      expect(
        find.textContaining('Message 12', findRichText: true),
        findsOneWidget,
      );
      expect(root.replies, hasLength(2));
      await FollowedUploaderCommentSettings.setTargets([]);
      await _settle(tester);
      expect(
        find.textContaining('Message 11', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'unavailable followings and similarly numbered UID stay visible',
    (tester) async {
      await FollowedUploaderCommentSettings.setTargets([42]);
      await tester.pumpWidget(_app(_comment(20)));
      await _settle(tester);
      waiting[20]!.complete(match(420));
      await _settle(tester);
      expect(
        find.textContaining('Message 20', findRichText: true),
        findsOneWidget,
      );
      await tester.pumpWidget(_app(_comment(21)));
      await _settle(tester);
      waiting[21]!.complete({'code': 22115});
      await _settle(tester);
      expect(
        find.textContaining('Message 21', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'account change restores a mounted hidden row before its new lookup',
    (tester) async {
      await FollowedUploaderCommentSettings.setTargets([42]);
      await tester.pumpWidget(_app(_comment(30)));
      await _settle(tester);
      waiting[30]!.complete(match());
      await _settle(tester);
      expect(
        find.textContaining('Message 30', findRichText: true),
        findsNothing,
      );
      waiting.remove(30);
      Accounts.accountMode[AccountType.main.index] = _account(1002);
      Accounts.mainRevision.value++;
      await _settle(tester);
      expect(
        find.textContaining('Message 30', findRichText: true),
        findsOneWidget,
      );
      waiting[30]!.complete({'code': 22115});
      await _settle(tester);
      expect(
        find.textContaining('Message 30', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets('original username and UID filters remain effective', (
    tester,
  ) async {
    ReplyGrpc.replyUsernameFilterList = 'Author 40';
    await tester.pumpWidget(_app(_comment(40)));
    await _settle(tester);
    expect(find.textContaining('Message 40', findRichText: true), findsNothing);
    expect(requests, isEmpty);
  });

  testWidgets('a hidden root hides its complete reply thread', (
    tester,
  ) async {
    await FollowedUploaderCommentSettings.setTargets([42]);
    final root = _comment(60, replies: [_comment(61)]);
    await tester.pumpWidget(_app(root));
    await _settle(tester);
    waiting[60]!.complete(match());
    waiting[61]!.complete({
      'code': 0,
      'data': {'list': [], 'total': 0},
    });
    await _settle(tester);
    expect(find.textContaining('Message 60', findRichText: true), findsNothing);
    expect(
      find.textContaining('Message 61', findRichText: true),
      findsNothing,
    );
    expect(root.replies, hasLength(1));
  });

  testWidgets('deleting a remaining preview uses its original data index', (
    tester,
  ) async {
    await FollowedUploaderCommentSettings.setTargets([42]);
    final root = _comment(70, replies: [_comment(71), _comment(72)]);
    int? deletedIndex;
    await tester.pumpWidget(
      _app(root, onDelete: (_, index) => deletedIndex = index),
    );
    await _settle(tester);
    waiting[70]!.complete({
      'code': 0,
      'data': {'list': [], 'total': 0},
    });
    waiting[71]!.complete(match());
    await _settle(tester);
    waiting[72]!.complete({
      'code': 0,
      'data': {'list': [], 'total': 0},
    });
    await _settle(tester);
    await tester.longPress(
      find.textContaining('Message 72', findRichText: true),
    );
    await _settle(tester);
    await tester.tap(find.text('Delete'));
    await _settle(tester);
    await tester.tap(find.text('Confirm'));
    await _settle(tester);
    expect(deletedIndex, 1);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('refreshing the same author retries an expired unknown result', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 12);
    var calls = 0;
    final account = Object();
    final filter = FollowedUploaderFilter(
      scope: () => FollowedUploaderScope(account: account, targets: const {42}),
      now: () => now,
      fetch: (_, _, _) async {
        calls++;
        return calls == 1 ? null : const VisibleFollowingPage([42], total: 1);
      },
    );
    final reply = _comment(50);
    Widget app() => MaterialApp(
      home: FollowedUploaderCommentFilter(
        reply: reply,
        filter: filter,
        builder: (_) => Text(filter.isHidden(50) ? 'hidden' : 'visible'),
      ),
    );
    await tester.pumpWidget(app());
    await _settle(tester);
    expect(find.text('visible'), findsOneWidget);
    expect(calls, 1);
    now = now.add(const Duration(seconds: 31));
    await tester.pumpWidget(app());
    await _settle(tester);
    expect(find.text('hidden'), findsOneWidget);
    expect(calls, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    filter.dispose();
  });
}
