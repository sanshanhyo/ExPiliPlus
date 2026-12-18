import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/grpc/bilibili/app/listener/v1.pb.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/pages/audio/controller.dart';
import 'package:fixnum/fixnum.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/view_point.dart';
import 'package:ex_piliplus/pages/sponsor_block/block_mixin.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';

class _MemoryBox implements Box<dynamic> {
  final _values = <dynamic, dynamic>{};
  final _events = StreamController<BoxEvent>.broadcast(sync: true);

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values.containsKey(key) ? _values[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    _values[key] = value;
    _events.add(BoxEvent(key, value, false));
  }

  @override
  Future<void> delete(dynamic key) async {
    _values.remove(key);
    _events.add(BoxEvent(key, null, true));
  }

  @override
  Stream<BoxEvent> watch({dynamic key}) =>
      _events.stream.where((event) => key == null || event.key == key);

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

class _UnavailableAdapter implements HttpClientAdapter {
  final requests = <Uri>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    if (options.path.contains('/bilibili.community.service.dm.')) {
      return ResponseBody.fromBytes(
        Uint8List(5),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/grpc'],
          'Grpc-Status': ['0'],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'code': -1, 'message': 'unavailable', 'data': {}}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Config with BlockConfigMixin {
  _Config({this.communityEnabled = true});
  final bool? communityEnabled;
  @override
  bool get enableSponsorBlock => communityEnabled ?? Pref.enableSponsorBlock;
  @override
  bool get enableBlock => true;
}

class _Controller extends GetxController with BlockMixin {
  _Controller({bool? communityEnabled = true, this.recordOnly = true})
    : blockConfig = _Config(communityEnabled: communityEnabled);
  final bool recordOnly;
  @override
  final _Config blockConfig;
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
    if (!recordOnly) super.handleSBData(list, replace: replace);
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

class _PgcController extends _Controller {
  _PgcController() : super(communityEnabled: false, recordOnly: false);
  @override
  bool get isUgc => false;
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

  setUp(() async {
    await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, true);
    await GStorage.setting.put(SettingBoxKey.blockExtraServers, <String>[]);
    await GStorage.setting.delete(SettingBoxKey.blockSettings);
  });

  test('both sources disabled perform no query or local scan', () async {
    await GStorage.setting.delete(SettingBoxKey.enableBiliSmartSkip);
    var mirrorCalls = 0;
    Request.dio.httpClientAdapter = _Adapter((cid) async {
      mirrorCalls++;
      return [];
    });
    final controller = _Controller(communityEnabled: false);
    addTearDown(controller.onClose);
    await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);
    expect(mirrorCalls, 0);
    expect(controller.localCalls, 0);
    expect(controller.published, isEmpty);
  });

  test('community-only mode does not scan missing videos locally', () async {
    await GStorage.setting.delete(SettingBoxKey.enableBiliSmartSkip);
    var mirrorCalls = 0;
    Request.dio.httpClientAdapter = _Adapter((cid) async {
      mirrorCalls++;
      return [];
    });
    final controller = _Controller();
    addTearDown(controller.onClose);
    await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);
    expect(mirrorCalls, SponsorBlockServers.builtIn.length);
    expect(controller.localCalls, 0);
  });

  test(
    'local-only mode scans without contacting the community server',
    () async {
      var mirrorCalls = 0;
      Request.dio.httpClientAdapter = _Adapter((cid) async {
        mirrorCalls++;
        return [];
      });
      final controller = _Controller(communityEnabled: false);
      controller.localResult.complete([_local()]);
      addTearDown(controller.onClose);
      await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);
      expect(mirrorCalls, 0);
      expect(controller.localCalls, 1);
      expect(controller.published.last.single.isLocal, isTrue);
    },
  );

  test(
    'an active disabled video starts local detection when opted in',
    () async {
      await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, false);
      var mirrorCalls = 0;
      Request.dio.httpClientAdapter = _Adapter((cid) async {
        mirrorCalls++;
        return [];
      });
      final controller = _Controller(communityEnabled: false);
      addTearDown(controller.onClose);
      await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);
      expect(controller.localCalls, 0);
      controller.localResult.complete([_local()]);
      await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, true);
      await controller.localStarted.future;
      await Future<void>.delayed(Duration.zero);
      expect(controller.localCalls, 1);
      expect(mirrorCalls, 0);
      expect(controller.published.last.single.isLocal, isTrue);
    },
  );

  test(
    'downloads with both sources disabled perform no network or local work',
    () async {
      await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, false);
      await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, false);
      await GStorage.setting.put(
        SettingBoxKey.blockExtraServers,
        ['https://explicit-extra.example'],
      );
      final adapter = _UnavailableAdapter();
      Request.dio.httpClientAdapter = adapter;
      final entry = _downloadEntry()..segments = [_local()];
      final service = DownloadService();
      expect(await service.updateUgcSegments(entry), isTrue);
      expect(adapter.requests, isEmpty);
      expect(entry.segments!.single.isLocal, isTrue);
    },
  );

  test(
    'local-only downloads detect saved chapters without querying the mirror',
    () async {
      await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, false);
      final adapter = _UnavailableAdapter();
      Request.dio.httpClientAdapter = adapter;
      final directory = await Directory.systemTemp.createTemp('skip-optin-');
      addTearDown(() => directory.delete(recursive: true));
      final entry = _downloadEntry()
        ..entryDirPath = directory.path
        ..viewPoints = [ViewPoint(type: 2, from: 10, to: 30, content: '广告')];
      final service = DownloadService();
      expect(await service.updateUgcSegments(entry), isTrue);
      expect(
        adapter.requests.where((uri) => uri.path.endsWith('/skipSegments')),
        isEmpty,
      );
      expect(entry.segments!.single.isLocal, isTrue);
      expect(entry.segments!.single.autoEligible, isFalse);
    },
  );

  test('disabling the community source cancels its response while local detection continues', () async {
    await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, true);
    var mirrorCalls = 0;
    final mirrorRequested = Completer<void>();
    final pendingMirror = Completer<List<Map<String, dynamic>>>();
    Request.dio.httpClientAdapter = _Adapter((cid) {
      mirrorCalls++;
      if (!mirrorRequested.isCompleted) mirrorRequested.complete();
      return pendingMirror.future;
    });
    final controller = _Controller(communityEnabled: null);
    addTearDown(controller.onClose);
    controller.localResult.complete([_local()]);
    final query = controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);
    await mirrorRequested.future;
    await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, false);
    await controller.localStarted.future;
    await Future<void>.delayed(Duration.zero);
    pendingMirror.complete([_remote(123)]);
    await query;
    expect(mirrorCalls, SponsorBlockServers.builtIn.length);
    expect(controller.localCalls, 1);
    expect(controller.published.last.single.isLocal, isTrue);
  });

  test('disabling local detection invalidates its pending result', () async {
    Request.dio.httpClientAdapter = _Adapter((cid) async => []);
    final controller = _Controller();
    addTearDown(controller.onClose);
    final query = controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);
    await controller.localStarted.future;
    await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, false);
    expect(controller.localCancelled!(), isTrue);
    controller.localResult.complete([_local()]);
    await query;
    expect(
      controller.published.expand((list) => list).where((item) => item.isLocal),
      isEmpty,
    );
  });

  test(
    'disabled local caches stay hidden while community segments remain visible',
    () async {
      await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, false);
      final controller = _Controller(recordOnly: false);
      addTearDown(controller.onClose);
      controller.handleSBData([
        SegmentItemModel.fromJson(_remote(123)),
        _local(),
      ]);
      expect(controller.segmentProgressList, hasLength(1));
      await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, true);
      expect(controller.segmentProgressList, hasLength(2));
      await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, false);
      expect(controller.segmentProgressList, hasLength(1));
    },
  );

  test('each source switch filters only its own cached segments', () async {
    await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, true);
    final controller = _Controller(communityEnabled: null, recordOnly: false);
    addTearDown(controller.onClose);
    controller.handleSBData([
      SegmentItemModel.fromJson(_remote(123)),
      _local(),
    ]);
    expect(controller.segmentProgressList, hasLength(2));
    await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, false);
    expect(controller.segmentProgressList, hasLength(1));
    await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, false);
    expect(controller.segmentProgressList, isEmpty);
    await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, true);
    expect(controller.segmentProgressList, hasLength(1));
  });

  test(
    'PGC clip information remains available with both UGC sources disabled',
    () async {
      await GStorage.setting.put(SettingBoxKey.enableBiliSmartSkip, false);
      final controller = _PgcController();
      addTearDown(controller.onClose);
      controller.handleSBData([
        SegmentItemModel(
          category: 'intro',
          segment: [10000, 20000],
          uuid: 'pgc',
        ),
      ]);
      expect(controller.segmentProgressList, hasLength(1));
    },
  );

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
    'disabled community category does not suppress enabled local analysis',
    () async {
      await GStorage.setting.put(SettingBoxKey.blockSettings, [
        for (final type in SegmentType.values)
          (type == SegmentType.sponsor ? SkipType.disable : SkipType.skipOnce)
              .index,
      ]);
      Request.dio.httpClientAdapter = _Adapter((cid) async => [_remote(cid)]);
      final controller = _Controller(recordOnly: false);
      addTearDown(controller.onClose);
      final local = SegmentItemModel.fromSmartSkip(
        cid: 123,
        durationMs: 100000,
        startMs: 12000,
        endMs: 18000,
        autoEligible: false,
      );
      controller.localResult.complete([local]);

      await controller.querySponsorBlock(bvid: 'BV1TfkWzgE9z', cid: 123);

      expect(controller.localCalls, 1);
      expect(controller.published.last, contains(local));
      expect(controller.segmentProgressList.single.start, 0.12);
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

SegmentItemModel _local() => SegmentItemModel.fromSmartSkip(
  cid: 123,
  durationMs: 100000,
  startMs: 30000,
  endMs: 40000,
  autoEligible: true,
);

BiliDownloadEntryInfo _downloadEntry() => BiliDownloadEntryInfo(
  isCompleted: true,
  totalBytes: 1,
  downloadedBytes: 1,
  title: '测试视频',
  cover: '',
  preferedVideoQuality: 80,
  guessedTotalBytes: 1,
  totalTimeMilli: 100000,
  danmakuCount: 0,
  avid: 1,
  bvid: 'BV1TfkWzgE9z',
  pageData: PageInfo(cid: 123, page: 1, hasAlias: false, tid: 0),
);
