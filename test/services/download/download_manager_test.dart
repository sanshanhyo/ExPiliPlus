import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/services/download/download_manager.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _Adapter implements HttpClientAdapter {
  late ResponseBody response;
  String? requestedRange;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedRange = options.headers['range'] as String?;
    return response;
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory temporary;
  late _Adapter adapter;
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    Request();
    Request.dio.interceptors.clear();
  });
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('download-integrity-');
    adapter = _Adapter();
    Request.dio.httpClientAdapter = adapter;
  });
  tearDown(() => temporary.delete(recursive: true));
  tearDownAll(Hive.close);

  Future<(DownloadManager, File, Object?)> download(
    int status,
    String body, {
    String? range,
    int? length,
    String existing = 'ABC',
  }) async {
    adapter.response = ResponseBody.fromString(
      body,
      status,
      headers: {
        'content-length': ['${length ?? body.length}'],
        if (range != null) 'content-range': [range],
      },
    );
    final file = File('${temporary.path}/video')..writeAsStringSync(existing);
    Object? error;
    final manager = DownloadManager(
      url: 'https://offline.invalid/video',
      path: file.path,
      onReceiveProgress: null,
      onDone: ([value]) => error = value,
    );
    await manager.task;
    return (manager, file, error);
  }

  test('200 replaces partial data when Range is ignored', () async {
    final (manager, file, error) = await download(200, 'ABCDEF');
    expect(adapter.requestedRange, 'bytes=3-');
    expect(file.readAsStringSync(), 'ABCDEF');
    expect(manager.status, DownloadStatus.completed);
    expect(error, isNull);
  });
  test('206 appends exactly the requested tail', () async {
    final (manager, file, error) = await download(
      206,
      'DEF',
      range: 'bytes 3-5/6',
    );
    expect(file.readAsStringSync(), 'ABCDEF');
    expect(manager.status, DownloadStatus.completed);
    expect(error, isNull);
  });
  test('wrong range leaves existing partial data intact', () async {
    final (manager, file, error) = await download(
      206,
      'BCDEF',
      range: 'bytes 1-5/6',
    );
    expect(file.readAsStringSync(), 'ABC');
    expect(manager.status, DownloadStatus.failDownload);
    expect(error, isNotNull);
  });
  test(
    'a valid shorter range is retained for retry and never marked complete',
    () async {
      final (manager, file, error) = await download(
        206,
        'D',
        range: 'bytes 3-3/6',
      );
      expect(file.readAsStringSync(), 'ABCD');
      expect(manager.status, DownloadStatus.failDownload);
      expect(error, isNotNull);
    },
  );
  test('416 error body is never appended or reported complete', () async {
    final (manager, file, error) = await download(416, 'range error');
    expect(file.readAsStringSync(), 'ABC');
    expect(manager.status, DownloadStatus.failDownload);
    expect(error, isNotNull);
  });
  test(
    '416 may confirm a complete local object with matching length',
    () async {
      final (manager, file, error) = await download(
        416,
        'range error',
        range: 'bytes */3',
      );
      expect(file.readAsStringSync(), 'ABC');
      expect(manager.status, DownloadStatus.completed);
      expect(error, isNull);
    },
  );
  test(
    'truncated response is retained for retry and fails completion',
    () async {
      final (manager, file, error) = await download(
        206,
        'D',
        range: 'bytes 3-5/6',
        length: 3,
      );
      expect(file.readAsStringSync(), 'ABCD');
      expect(manager.status, DownloadStatus.failDownload);
      expect(error, isNotNull);
    },
  );
  test(
    'pausing after headers never reports completion or appends data',
    () async {
      adapter.response = ResponseBody.fromString(
        'DEF',
        206,
        headers: {
          'content-length': ['3'],
          'content-range': ['bytes 3-5/6'],
        },
      );
      final file = File('${temporary.path}/video')..writeAsStringSync('ABC');
      late DownloadManager manager;
      Object? error;
      int callbacks = 0;
      manager = DownloadManager(
        url: 'https://offline.invalid/video',
        path: file.path,
        onReceiveProgress: (received, total) {
          if (received == 3) manager.cancel(isDelete: false);
        },
        onDone: ([value]) {
          callbacks++;
          error = value;
        },
      );
      await manager.task;
      expect(manager.status, DownloadStatus.pause);
      expect(callbacks, 1);
      expect(error, isNotNull);
      expect(file.readAsStringSync(), 'ABC');
    },
  );
}
