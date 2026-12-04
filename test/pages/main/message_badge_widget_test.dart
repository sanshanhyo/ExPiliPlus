import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/bilibili/im/interfaces/v1.pb.dart';
import 'package:ex_piliplus/grpc/grpc_req.dart';
import 'package:ex_piliplus/grpc/url.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:ex_piliplus/models/common/msg/msg_unread_type.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/home/view.dart' show msgBadge;
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox<T> implements Box<T> {
  final _entries = <dynamic, T>{};

  @override
  T? get(dynamic key, {T? defaultValue}) =>
      _entries.containsKey(key) ? _entries[key] : defaultValue;

  @override
  Future<void> put(dynamic key, T value) async {
    _entries[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnreadAdapter implements HttpClientAdapter {
  Future<RspTotalUnread> Function() response = () async => RspTotalUnread();
  int unreadRequests = 0;
  final unexpectedRequests = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path == '/x/frontend/finger/spi') {
      return ResponseBody.fromString(
        '{"code":0,"data":{"b_3":"badge-test","b_4":"badge-test"}}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.uri.path != GrpcUrl.getTotalUnread) {
      unexpectedRequests.add(options.uri.path);
      throw StateError('Unexpected request ${options.uri.path}');
    }
    unreadRequests++;
    final unread = await response();
    return ResponseBody.fromBytes(
      GrpcReq.compressProtobuf(unread.writeToBuffer()),
      200,
      headers: {
        'grpc-status': ['0'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final adapter = _UnreadAdapter();
  late MainController controller;

  setUpAll(() async {
    GStorage.setting = _MemoryBox<dynamic>();
    GStorage.localCache = _MemoryBox<dynamic>();
    GStorage.userInfo = _MemoryBox<UserInfoData>();
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    Request();
    Request.dio.interceptors.clear();
    Request.dio.httpClientAdapter = adapter;
    Accounts.main;
    await Future<void>.delayed(Duration.zero);
  });

  setUp(() {
    Get.testMode = true;
    Get.put<AccountService>(AccountService()).isLogin.value = true;
    controller = MainController()
      ..controller = PageController()
      ..hasHome = true
      ..msgUnReadTypes = {MsgUnReadType.pm};
    adapter
      ..unreadRequests = 0
      ..response = () async => RspTotalUnread();
    adapter.unexpectedRequests.clear();
  });

  tearDown(() {
    controller.onClose();
    expect(adapter.unexpectedRequests, isEmpty);
    Get.reset();
  });

  Future<void> mountBadge(WidgetTester tester) => tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(platform: TargetPlatform.android),
      home: Scaffold(
        body: Builder(
          builder: (context) => msgBadge(
            controller,
            AppLocalizations.of(context),
          ),
        ),
      ),
      getPages: [
        GetPage(
          name: '/whisper',
          page: () => Scaffold(
            body: Column(
              children: [
                const Text('Message center'),
                TextButton(
                  onPressed: () => Get.toNamed('/whisper/details'),
                  child: const Text('Open conversation'),
                ),
              ],
            ),
          ),
        ),
        GetPage(
          name: '/whisper/details',
          page: () => const Scaffold(body: Text('Conversation')),
        ),
      ],
    ),
  );

  for (final mode in [DynamicBadgeMode.point, DynamicBadgeMode.number]) {
    testWidgets('$mode shows no unread label for a null count', (tester) async {
      controller.msgBadgeMode = mode;
      await mountBadge(tester);
      await tester.pumpAndSettle();

      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
      expect(find.text('0'), findsNothing);
      expect(find.byIcon(Icons.notifications_none), findsOneWidget);
    });

    testWidgets('$mode removes the label when the server reports zero', (
      tester,
    ) async {
      controller
        ..msgBadgeMode = mode
        ..msgUnReadCount.value = '7';
      await mountBadge(tester);
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);

      await tester.runAsync(controller.queryUnreadMsg);
      await tester.pumpAndSettle();

      expect(adapter.unreadRequests, 1);
      expect(controller.msgUnReadCount.value, isNull);
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
      expect(find.text('0'), findsNothing);
      expect(find.text('7'), findsNothing);
    });

    testWidgets('$mode keeps a positive unread badge visible', (tester) async {
      controller
        ..msgBadgeMode = mode
        ..msgUnReadCount.value = '3';
      await mountBadge(tester);
      await tester.pumpAndSettle();

      final badge = tester.widget<Badge>(find.byType(Badge));
      expect(badge.isLabelVisible, isTrue);
      if (mode == DynamicBadgeMode.number) {
        expect(find.text('3'), findsOneWidget);
      } else {
        expect(badge.label, isNull);
      }
    });

    for (final freshCount in [0, 4]) {
      testWidgets(
        '$mode keeps unread cleared in messages and rechecks $freshCount on return',
        (tester) async {
          controller
            ..msgBadgeMode = mode
            ..msgUnReadCount.value = '7';
          await mountBadge(tester);
          await tester.pumpAndSettle();

          await tester.tap(find.byType(IconButton));
          await tester.pumpAndSettle();
          expect(Get.currentRoute, '/whisper');
          expect(find.text('Message center'), findsOneWidget);
          expect(controller.msgUnReadCount.value, isNull);
          expect(controller.lastCheckUnreadAt, greaterThan(0));

          controller.onChangeAccount(true);
          await tester.pump();
          expect(adapter.unreadRequests, 0);
          await tester.tap(find.text('Open conversation'));
          await tester.pumpAndSettle();
          expect(Get.currentRoute, '/whisper/details');
          await tester.runAsync(controller.queryUnreadMsg);
          expect(adapter.unreadRequests, 0);
          expect(controller.msgUnReadCount.value, isNull);

          expect(controller.msgUnReadCount.value, isNull);
          Get.back<void>();
          await tester.pumpAndSettle();
          expect(Get.currentRoute, '/whisper');
          expect(controller.msgUnReadCount.value, isNull);
          adapter.response = () async => RspTotalUnread(
            sessionSingleUnread: SessionSingleUnreadRsp(
              followUnread: Int64(freshCount),
            ),
          );
          Get.back<void>();
          await tester.pumpAndSettle();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pumpAndSettle();

          expect(adapter.unreadRequests, 1);
          expect(
            controller.msgUnReadCount.value,
            freshCount == 0 ? isNull : '$freshCount',
          );
          expect(
            tester.widget<Badge>(find.byType(Badge)).isLabelVisible,
            freshCount > 0,
          );
        },
      );
    }
  }

  testWidgets(
    'hidden mode keeps the unread label hidden for a positive count',
    (
      tester,
    ) async {
      controller
        ..msgBadgeMode = DynamicBadgeMode.hidden
        ..msgUnReadCount.value = '3';
      await mountBadge(tester);
      await tester.pumpAndSettle();

      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
      expect(find.text('3'), findsNothing);
    },
  );
}
