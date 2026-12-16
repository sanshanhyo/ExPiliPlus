import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

class _Adapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions) respond;
  _Adapter(this.respond);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => respond(options);

  @override
  void close({bool force = false}) {}
}

class _Service extends DownloadService {
  Completer<bool>? preparation;
  Completer<void>? cancellationGate;
  final cancellationStarted = Completer<void>();
  int starts = 0;

  @override
  Future<void> cancelDownload({
    required bool isDelete,
    bool downloadNext = true,
  }) async {
    await super.cancelDownload(isDelete: isDelete, downloadNext: downloadNext);
    if (!cancellationStarted.isCompleted) cancellationStarted.complete();
    await cancellationGate?.future;
  }

  @override
  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
  }) async {
    starts++;
    entry.status = DownloadStatus.getDanmaku;
    return preparation == null ? true : await preparation!.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late _Service service;
  final streams = <StreamController<Uint8List>>[];

  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    await GStorage.setting.putAll({
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSponsorBlock: false,
    });
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: 'a' * 32,
    });
    Request();
    Request.dio.interceptors.clear();
    Request.dio.httpClientAdapter = _Adapter((options) async {
      if (options.uri.host == 'media.invalid') {
        final stream = StreamController<Uint8List>();
        streams.add(stream);
        return ResponseBody(
          stream.stream,
          206,
          headers: {
            'content-range': ['bytes 0-5/6'],
            'content-length': ['6'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({
          'code': 0,
          'data': {
            'quality': 16,
            'format': 'mp4',
            'durl': [
              {'url': 'https://media.invalid/video', 'size': 6, 'length': 1000},
            ],
          },
        }),
        200,
        headers: {
          'content-type': ['application/json'],
        },
      );
    });
  });
  tearDownAll(Hive.close);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('delete-page-');
    downloadPath = root.path;
    service = _Service()..cachePlayInfo = false;
  });
  tearDown(() async {
    await service.cancelDownload(isDelete: true, downloadNext: false);
    for (final stream in streams) {
      unawaited(stream.close());
    }
    streams.clear();
    await root.delete(recursive: true);
  });

  BiliDownloadEntryInfo entry(int cid, String page) {
    final pageDir = path.join(root.path, page);
    final entryDir = path.join(pageDir, 'c_$cid');
    Directory(entryDir).createSync(recursive: true);
    File(path.join(entryDir, 'cover.jpg')).writeAsStringSync('cover');
    return BiliDownloadEntryInfo.fromJson({
        'media_type': 1,
        'has_dash_audio': false,
        'is_completed': false,
        'total_bytes': 6,
        'downloaded_bytes': 0,
        'title': 'test',
        'type_tag': '16',
        'cover': '',
        'prefered_video_quality': 16,
        'quality_pithy_description': '',
        'guessed_total_bytes': 6,
        'total_time_milli': 1000,
        'danmaku_count': 0,
        'time_update_stamp': 1,
        'time_create_stamp': 1,
        'can_play_in_advance': false,
        'interrupt_transform_temp_file': false,
        'avid': cid,
        'bvid': 'BV$cid',
        'source': {'av_id': cid, 'cid': cid},
      }, entryDir)
      ..entryDirPath = entryDir
      ..pageDirPath = pageDir;
  }

  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 500; i++) {
      if (ready()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('Download did not reach expected state');
  }

  test('page deletion stops active stream and removes sibling queue before handoff', () async {
    final active = entry(1, 'season');
    final sibling = entry(2, 'season');
    final next = entry(3, 'other');
    service.waitDownloadQueue.addAll([active, sibling, next]);
    await service.queueDownload(active);
    await until(() => streams.length == 1);
    streams.first.add(Uint8List.fromList('ABC'.codeUnits));
    await until(() => active.downloadedBytes == 3);

    await service.deletePage(pageDirPath: path.join(active.pageDirPath, '.'));
    await until(() => service.curDownload.value == next);
    expect(Directory(active.pageDirPath).existsSync(), isFalse);
    expect(service.waitDownloadQueue, [next]);
    expect(service.curCid, next.cid);
    expect(service.starts, 2);
  });

  test(
    'deleting another page preserves the unrelated active transfer',
    () async {
      final active = entry(1, 'active');
      final removed = entry(2, 'removed');
      service.waitDownloadQueue.addAll([active, removed]);
      service.downloadList.add(removed);
      await service.queueDownload(active);
      await until(() => streams.length == 1);
      await service.deletePage(pageDirPath: removed.pageDirPath);
      streams.first.add(Uint8List.fromList('ABC'.codeUnits));
      await until(() => active.downloadedBytes == 3);
      expect(service.curDownload.value, same(active));
      expect(service.curCid, active.cid);
      expect(service.waitDownloadQueue, [active]);
      expect(service.downloadList, isEmpty);
      expect(Directory(removed.pageDirPath).existsSync(), isFalse);
    },
  );

  test('page deletion invalidates preparation without waiting on its network result', () async {
    final active = entry(1, 'season');
    service.preparation = Completer<bool>();
    service.waitDownloadQueue.add(active);
    final pending = service.queueDownload(active);
    await until(() => service.starts == 1);
    await service.deletePage(pageDirPath: active.pageDirPath);
    expect(service.curDownload.value, isNull);
    expect(service.waitDownloadQueue, isEmpty);
    expect(Directory(active.pageDirPath).existsSync(), isFalse);
    service.preparation!.complete(true);
    await pending;
    expect(streams, isEmpty);
    expect(Directory(active.pageDirPath).existsSync(), isFalse);
  });

  test('reload during stalled page deletion excludes that page and keeps other rows', () async {
    final active = entry(1, 'season');
    final completed = entry(2, 'season')..isCompleted = true;
    final unrelated = entry(3, 'other')..isCompleted = true;
    for (final item in [active, completed, unrelated]) {
      await File(path.join(item.entryDirPath, 'entry.json'))
          .writeAsString(jsonEncode(item.toJson()));
    }
    service.waitDownloadQueue.add(active);
    service.downloadList.addAll([completed, unrelated]);
    await service.queueDownload(active);
    await until(() => streams.length == 1);
    service.cancellationGate = Completer<void>();
    final deleting = service.deletePage(pageDirPath: active.pageDirPath);
    await service.cancellationStarted.future;
    expect(Directory(active.pageDirPath).existsSync(), isTrue);

    service.initDownloadList();
    await service.waitForInitialization;
    expect(service.downloadList.map((item) => item.cid), [unrelated.cid]);
    expect(service.waitDownloadQueue, isEmpty);

    // The second scan must retain the exclusion after the deletion completes.
    service.initDownloadList();
    final scanning = service.waitForInitialization;
    service.cancellationGate!.complete();
    await Future.wait([deleting, scanning]);
    service.cancellationGate = null;
    expect(Directory(active.pageDirPath).existsSync(), isFalse);
    expect(service.downloadList.map((item) => item.cid), [unrelated.cid]);
    expect(service.waitDownloadQueue, isEmpty);
  });
}
