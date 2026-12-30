import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:yuri/grpc/bilibili/im/interfaces/v1.pb.dart';
import 'package:yuri/grpc/grpc_req.dart';
import 'package:yuri/grpc/url.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:yuri/models/common/msg/msg_unread_type.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _PendingUnread {
  _PendingUnread(this.request);
  final ReqTotalUnread request;
  final response = Completer<RspTotalUnread?>();
}

class _UnreadAdapter implements HttpClientAdapter {
  final requests = <_PendingUnread>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path == '/x/frontend/finger/spi') {
      return ResponseBody.fromString(
        '{"code":0,"data":{"b_3":"fixture","b_4":"fixture"}}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    expect(options.uri.path, GrpcUrl.getTotalUnread);
    final pending = _PendingUnread(
      ReqTotalUnread.fromBuffer(
        GrpcReq.decompressProtobuf(options.data as Uint8List),
      ),
    );
    requests.add(pending);
    final data = await pending.response.future;
    return ResponseBody.fromBytes(
      data == null
          ? Uint8List(0)
          : GrpcReq.compressProtobuf(data.writeToBuffer()),
      200,
      headers: {
        'grpc-status': ['0'],
      },
    );
  }

  Future<_PendingUnread> waitFor(int index) async {
    for (
      var attempts = 0;
      requests.length <= index && attempts < 100;
      attempts++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(requests.length, greaterThan(index));
    return requests[index];
  }

  @override
  void close({bool force = false}) {}
}

RspTotalUnread _feed({
  int reply = 0,
  int at = 0,
  int like = 0,
  int system = 0,
}) => RspTotalUnread(
  msgFeedUnread: MsgFeedUnreadRsp(
    unread: {
      'reply': Int64(reply),
      'at': Int64(at),
      'like': Int64(like),
      'sys_msg': Int64(system),
    }.entries,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;
  late _UnreadAdapter adapter;
  late MainController controller;
  late AccountService service;

  setUpAll(() async {
    temporary = await Directory.systemTemp.createTemp('expiliplus-unread-');
    Hive.init(temporary.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
    GStorage.userInfo = await Hive.openBox<UserInfoData>('userInfo');
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    Request();
    Request.dio.interceptors.clear();
    Request.dio.httpClientAdapter = _UnreadAdapter();
    Accounts.main;
    await Future<void>.delayed(Duration.zero);
  });

  setUp(() async {
    Get.testMode = true;
    await GStorage.setting.put(SettingBoxKey.disableLikeMsg, true);
    service = Get.put<AccountService>(AccountService());
    service.isLogin.value = true;
    adapter = _UnreadAdapter();
    Request.dio.httpClientAdapter = adapter;
    controller = MainController()
      ..controller = PageController()
      ..hasHome = true
      ..hasDyn = false
      ..msgBadgeMode = DynamicBadgeMode.point
      ..msgUnReadTypes = {MsgUnReadType.reply};
  });

  tearDown(() {
    controller.onClose();
    Get.reset();
  });

  tearDownAll(() async {
    await Hive.close();
    await temporary.delete(recursive: true);
  });

  test('zero and negative feed counts never create a badge', () async {
    final first = controller.queryUnreadMsg();
    (await adapter.waitFor(0)).response.complete(_feed());
    await first;
    expect(controller.msgUnReadCount.value, isNull);
    final second = controller.queryUnreadMsg();
    (await adapter.waitFor(1)).response.complete(_feed(reply: -1));
    await second;
    expect(controller.msgUnReadCount.value, isNull);
    expect(
      adapter.requests.every((request) => request.request.unreadType == 2),
      isTrue,
    );
  });

  test(
    'only selected visible feed categories contribute and count caps at 99+',
    () async {
      controller.msgUnReadTypes = {
        MsgUnReadType.reply,
        MsgUnReadType.at,
        MsgUnReadType.like,
      };
      final first = controller.queryUnreadMsg();
      (await adapter.waitFor(0)).response
          .complete(_feed(reply: 2, at: 3, like: 50, system: 60));
      await first;
      expect(controller.msgUnReadCount.value, '5');
      final second = controller.queryUnreadMsg();
      (await adapter.waitFor(1)).response.complete(_feed(reply: 100));
      await second;
      expect(controller.msgUnReadCount.value, '99+');
    },
  );

  test(
    'private counts retain real conversations and exclude push-only indicators',
    () async {
      controller.msgUnReadTypes = {MsgUnReadType.pm};
      final first = controller.queryUnreadMsg();
      final request = await adapter.waitFor(0);
      expect(request.request.hasUnreadType(), isFalse);
      request.response.complete(
        RspTotalUnread(
          totalUnread: 90,
          sessionSingleUnread: SessionSingleUnreadRsp(
            unfollowPushMsg: 1,
            dustbinPushMsg: 1,
            dustbinUnread: Int64(20),
          ),
        ),
      );
      await first;
      expect(controller.msgUnReadCount.value, isNull);
      final second = controller.queryUnreadMsg();
      (await adapter.waitFor(1)).response.complete(
        RspTotalUnread(
          sessionSingleUnread: SessionSingleUnreadRsp(
            followUnread: Int64(1),
            unfollowUnread: Int64(2),
            bizMsgFollowUnread: Int64(3),
            bizMsgUnfollowUnread: Int64(4),
            customUnread: Int64(5),
          ),
        ),
      );
      await second;
      expect(controller.msgUnReadCount.value, '15');
    },
  );

  test(
    'custom private count falls back only when nested counter is absent',
    () async {
      controller.msgUnReadTypes = {MsgUnReadType.pm};
      final first = controller.queryUnreadMsg();
      (await adapter.waitFor(0)).response.complete(
        RspTotalUnread(
          customUnread: Int64(3),
          sessionSingleUnread: SessionSingleUnreadRsp(),
        ),
      );
      await first;
      expect(controller.msgUnReadCount.value, '3');
      final second = controller.queryUnreadMsg();
      (await adapter.waitFor(1)).response.complete(
        RspTotalUnread(
          customUnread: Int64(3),
          sessionSingleUnread: SessionSingleUnreadRsp(customUnread: Int64.ZERO),
        ),
      );
      await second;
      expect(controller.msgUnReadCount.value, isNull);
    },
  );

  test(
    'failed poll retains a verified positive until a successful zero arrives',
    () async {
      controller.msgUnReadCount.value = '4';
      final failed = controller.queryUnreadMsg();
      (await adapter.waitFor(0)).response.complete(null);
      await failed;
      expect(controller.msgUnReadCount.value, '4');
      final successful = controller.queryUnreadMsg();
      (await adapter.waitFor(1)).response.complete(_feed());
      await successful;
      expect(controller.msgUnReadCount.value, isNull);
    },
  );

  test('partial failure preserves positive successful categories', () async {
    controller.msgUnReadTypes = {MsgUnReadType.pm, MsgUnReadType.reply};
    final pending = controller.queryUnreadMsg();
    (await adapter.waitFor(0)).response.complete(null);
    (await adapter.waitFor(1)).response.complete(_feed(reply: 2));
    await pending;
    expect(controller.msgUnReadCount.value, '2');
  });

  test(
    'partial failure cannot turn an existing badge into an unverified zero',
    () async {
      controller.msgUnReadTypes = {MsgUnReadType.pm, MsgUnReadType.reply};
      controller.msgUnReadCount.value = '4';
      final pending = controller.queryUnreadMsg(true);
      (await adapter.waitFor(0)).response.complete(RspTotalUnread());
      (await adapter.waitFor(1)).response.complete(null);
      await pending;
      expect(controller.msgUnReadCount.value, '4');
    },
  );

  test(
    'clearing the badge invalidates an already pending positive poll',
    () async {
      final pending = controller.queryUnreadMsg();
      final request = await adapter.waitFor(0);
      controller.clearUnreadMsg();
      request.response.complete(_feed(reply: 8));
      await pending;
      expect(controller.msgUnReadCount.value, isNull);
    },
  );

  test(
    'a late older result cannot replace the newest zero unread count',
    () async {
      final older = controller.queryUnreadMsg();
      final first = await adapter.waitFor(0);
      final newer = controller.queryUnreadMsg();
      (await adapter.waitFor(1)).response.complete(_feed());
      await newer;
      first.response.complete(_feed(reply: 10));
      await older;
      expect(controller.msgUnReadCount.value, isNull);
    },
  );

  test(
    'logout clears the badge and prevents a pending poll from restoring it',
    () async {
      controller.msgUnReadCount.value = '9';
      final pending = controller.queryUnreadMsg();
      final request = await adapter.waitFor(0);
      service.isLogin.value = false;
      controller.onChangeAccount(false);
      expect(controller.msgUnReadCount.value, isNull);
      request.response.complete(_feed(reply: 9));
      await pending;
      expect(controller.msgUnReadCount.value, isNull);
    },
  );

  test(
    'account refresh discards old response even while login remains true',
    () async {
      final older = controller.queryUnreadMsg();
      final first = await adapter.waitFor(0);
      controller.msgUnReadCount.value = '8';
      controller.onChangeAccount(true);
      expect(controller.msgUnReadCount.value, isNull);
      (await adapter.waitFor(1)).response.complete(_feed());
      first.response.complete(_feed(reply: 8));
      await older;
      await Future<void>.delayed(Duration.zero);
      expect(controller.msgUnReadCount.value, isNull);
    },
  );

  test('reusing the same account after a role change drops stale replies', () async {
    final pending = controller.queryUnreadMsg();
    final request = await adapter.waitFor(0);
    Accounts.mainRevision.value += 2;
    request.response.complete(_feed(reply: 9));
    await pending;
    expect(controller.msgUnReadCount.value, isNull);
  });

  test(
    'account identity is checked before login refresh notification arrives',
    () async {
      final account = Accounts.main;
      final pending = controller.queryUnreadMsg();
      final request = await adapter.waitFor(0);
      Accounts.accountMode[AccountType.main.index] = const NoAccount();
      try {
        request.response.complete(_feed(reply: 4));
        await pending;
        expect(controller.msgUnReadCount.value, isNull);
      } finally {
        Accounts.accountMode[AccountType.main.index] = account;
      }
    },
  );

  test('changing selected categories discards the previous snapshot', () async {
    final pending = controller.queryUnreadMsg();
    final request = await adapter.waitFor(0);
    controller.msgUnReadTypes = {MsgUnReadType.at};
    request.response.complete(_feed(reply: 9));
    await pending;
    expect(controller.msgUnReadCount.value, isNull);
  });

  test(
    'hidden mode invalidates pending polls and does not start another request',
    () async {
      final pending = controller.queryUnreadMsg();
      final request = await adapter.waitFor(0);
      controller.msgBadgeMode = DynamicBadgeMode.hidden;
      await controller.queryUnreadMsg();
      request.response.complete(_feed(reply: 5));
      await pending;
      expect(controller.msgUnReadCount.value, isNull);
      expect(adapter.requests, hasLength(1));
    },
  );
}
