import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/grpc/bilibili/app/listener/v1.pb.dart';
import 'package:ex_piliplus/pages/audio/controller.dart';
import 'package:fixnum/fixnum.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/pages/sponsor_block/block_mixin.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';

class _MemoryBox implements Box<dynamic> {
  final _values = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values.containsKey(key) ? _values[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async => _values[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final Future<List<Map<String, dynamic>>> Function(int cid) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(await respond(options.queryParameters['cid'] as int)),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _Config with BlockConfigMixin {
  @override
  bool get enableSponsorBlock => true;
  @override
  bool get enableBlock => true;
}

class _Controller extends GetxController with BlockMixin {
  @override
  final blockConfig = _Config();
  final published = <List<SegmentItemModel>>[];
  final localStarted = Completer<void>();
  final localResult = Completer<List<SegmentItemModel>>();
  int localCalls = 0;
  bool Function()? localCancelled;

  @override
  Future<void>? seekTo(Duration duration) => null;

  @override
  Player? get player => null;
  @override
  bool get isUgc => true;
  @override
  bool get autoPlay => false;
  @override
  int get timeLength => 100000;
  @override
  bool get preInitPlayer => false;
  @override
  int get currPosInMilliseconds => 0;

  @override
  void handleSBData(List<SegmentItemModel> list, {bool replace = false}) {
    published.add(List.of(list));
  }

  @override
  Future<List<SegmentItemModel>> detectLocalSponsorSegments({
    required String bvid,
    required int cid,
    required int positionMs,
    required bool Function() cancelled,
  }) {
    localCalls++;
    localCancelled = cancelled;
    if (!localStarted.isCompleted) localStarted.complete();
    return localResult.future;
  }
}

class _PendingAudioAdapter implements HttpClientAdapter {
  final requested = Completer<void>();
  final response = Completer<ResponseBody>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requested.complete();
    return response.future;
  }

  @override
  void close({bool force = false}) {}
}

class _AudioController extends AudioController {
  final config = _Config();
  int resetCalls = 0;
  int communityQueries = 0;
  @override
  BlockConfigMixin get blockConfig => config;
  @override
  void resetBlock() {
    resetCalls++;
    super.resetBlock();
  }

  @override
  Future<void> querySponsorBlock({
    required String bvid,
    required int cid,
  }) async {
    communityQueries++;
  }
}

class _PositionStream implements PlayerStream {
  _PositionStream(this.position);
  @override
  final Stream<Duration> position;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WindowPlayer implements Player {
  final positions = StreamController<Duration>.broadcast(sync: true);
  @override
  late final PlayerStream stream = _PositionStream(positions.stream);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WindowController extends _Controller {
  final fakePlayer = _WindowPlayer();
  @override
  Player get player => fakePlayer;
  final firstScan = Completer<List<SegmentItemModel>>();
  final secondScan = Completer<List<SegmentItemModel>>();
  final secondStarted = Completer<void>();

  @override
  Future<List<SegmentItemModel>> detectLocalSponsorSegments({
    required String bvid,
    required int cid,
    required int positionMs,
    required bool Function() cancelled,
  }) {
    localCalls++;
    if (localCalls == 1) {
      localStarted.complete();
      return firstScan.future;
    }
    secondStarted.complete();
    return secondScan.future;
  }
}

Map<String, dynamic> _remote(int cid) => {
  'cid': cid.toString(),
  'category': 'sponsor',
  'actionType': 'skip',
  'segment': [10, 20],
  'UUID': 'mirror:$cid',
  'videoDuration': 100,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    await GStorage.setting.put(SettingBoxKey.retryCount, 0);
    Request();
    Request.dio.interceptors.clear();
  });

  test(
    'the playback query publishes a mirror hit without starting local analysis',
    () async {
      Request.dio.httpClientAdapter = _Adapter((cid) async => [_remote(cid)]);
      final controller = _Controller();
      addTearDown(controller.onClose);
      await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);
      expect(controller.localCalls, 0);
      expect(controller.published.single.single.uuid, 'mirror:123');
    },
  );

  test(
    'changing parts during fallback prevents stale local publication',
    () async {
      Request.dio.httpClientAdapter = _Adapter(
        (cid) async => cid == 123 ? [] : [_remote(cid)],
      );
      final controller = _Controller();
      addTearDown(controller.onClose);
      final firstPart = controller.querySponsorBlock(
        bvid: 'BV1TfkWzgE9z',
        cid: 123,
      );
      await controller.localStarted.future;
      expect(controller.localCalls, 1);
      await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 456);
      expect(controller.localCancelled!(), isTrue);
      controller.localResult.complete([
        SegmentItemModel.fromSmartSkip(
          cid: 123,
          durationMs: 100000,
          startMs: 30000,
          endMs: 40000,
          autoEligible: true,
        ),
      ]);
      await firstPart;
      expect(controller.published, hasLength(1));
      expect(controller.published.single.single.uuid, 'mirror:456');
    },
  );

  test(
    'changing parts during the mirror request prevents its stale publication',
    () async {
      final pending = Completer<List<Map<String, dynamic>>>();
      final requested = Completer<void>();
      Request.dio.httpClientAdapter = _Adapter((cid) {
        if (cid == 123) {
          requested.complete();
          return pending.future;
        }
        return Future.value([_remote(cid)]);
      });
      final controller = _Controller();
      addTearDown(controller.onClose);
      final firstPart = controller.querySponsorBlock(
        bvid: 'BV1TfkWzgE9z',
        cid: 123,
      );
      await requested.future;
      await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 456);
      pending.complete([_remote(123)]);
      await firstPart;
      expect(controller.localCalls, 0);
      expect(controller.published, hasLength(1));
      expect(controller.published.single.single.uuid, 'mirror:456');
    },
  );
  test('a late previous window cannot erase a newer window result', () async {
    Request.dio.httpClientAdapter = _Adapter((_) async => []);
    final controller = _WindowController();
    addTearDown(() async {
      controller.onClose();
      await controller.fakePlayer.positions.close();
    });
    final initial = controller.querySponsorBlock(
      bvid: 'BV1TfkWzgE9z',
      cid: 123,
    );
    await controller.localStarted.future;
    controller.fakePlayer.positions.add(const Duration(minutes: 31));
    await controller.secondStarted.future;
    controller.secondScan.complete([
      SegmentItemModel.fromSmartSkip(
        cid: 123,
        durationMs: 2000000,
        startMs: 1860000,
        endMs: 1870000,
        autoEligible: true,
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    controller.firstScan.complete([
      SegmentItemModel.fromSmartSkip(
        cid: 123,
        durationMs: 2000000,
        startMs: 30000,
        endMs: 40000,
        autoEligible: true,
      ),
    ]);
    await initial;
    expect(controller.published.last.single.segment, [1860000, 1870000]);
  });
  test(
    'audio switching from UGC to another item type resets old skip state',
    () async {
      final adapter = _PendingAudioAdapter();
      Request.dio.httpClientAdapter = adapter;
      final controller = _AudioController()
        ..itemType = 1
        ..index = 0
        ..playlist = [
          DetailItem(
            item: PlayItem(itemType: 1, oid: Int64(1), subId: [Int64(123)]),
          ),
          DetailItem(
            item: PlayItem(itemType: 2, oid: Int64(2), subId: [Int64(456)]),
          ),
        ]
        ..playIndex(1);
      await adapter.requested.future;
      expect(controller.isUgc, isFalse);
      expect(controller.resetCalls, 1);
      expect(controller.communityQueries, 0);
    },
  );
}
