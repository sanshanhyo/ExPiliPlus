import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class DelayedService extends DownloadService {
  final gates = <Completer<bool>>[];
  @override
  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
  }) {
    entry.status = DownloadStatus.getDanmaku;
    final gate = Completer<bool>();
    gates.add(gate);
    return gate.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late DelayedService service;
  late BiliDownloadEntryInfo entry;
  var requests = 0;
  Completer<Map<String, dynamic>>? response;

  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: 'a' * 32,
    });
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) async {
          requests++;
          h.resolve(Response(requestOptions: o, data: await response!.future));
        },
      ),
    );
  });
  tearDownAll(Hive.close);

  BiliDownloadEntryInfo makeEntry() {
    final data = {
      'media_type': 1,
      'has_dash_audio': false,
      'is_completed': false,
      'total_bytes': 6,
      'downloaded_bytes': 3,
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
      'avid': 1,
      'bvid': 'BV1',
    };

    data['source'] = {'av_id': 1, 'cid': 1};
    return BiliDownloadEntryInfo.fromJson(data, dir.path)
      ..entryDirPath = dir.path
      ..pageDirPath = dir.path;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pause-prep-');
    service = DelayedService();
    entry = makeEntry();
    requests = 0;
    response = Completer();
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> until(bool Function() ready) async {
    for (var i = 0; i < 100; i++) {
      if (ready()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('Preparation did not reach expected phase');
  }

  test('pause invalidates pending danmaku without further requests', () async {
    final pending = service.queueDownload(entry);
    await until(() => service.gates.isNotEmpty);
    await service.cancelDownload(isDelete: false, downloadNext: false);
    expect(entry.status, DownloadStatus.pause);
    service.gates.single.complete(true);
    await pending;
    expect(requests, 0);
    expect(entry.status, DownloadStatus.pause);
  });

  test('late play URL error cannot replace a paused state', () async {
    final pending = service.queueDownload(entry);
    await until(() => service.gates.isNotEmpty);
    service.gates.single.complete(true);
    await until(() => requests > 0);
    await service.cancelDownload(isDelete: false, downloadNext: false);
    response!.complete({'code': -1, 'message': 'offline'});
    await pending;
    expect(entry.status, DownloadStatus.pause);
    expect(service.curDownload.value, same(entry));
    expect(File('${dir.path}/16/index.json').existsSync(), isFalse);
  });

  test('same-entry resume is not changed by obsolete preparation', () async {
    final first = service.queueDownload(entry);
    await until(() => service.gates.isNotEmpty);
    await service.cancelDownload(isDelete: false, downloadNext: false);
    final resumed = service.queueDownload(entry);
    service.gates.first.complete(true);
    await first;
    await until(() => service.gates.length == 2);
    expect(requests, 0);
    expect(entry.status, DownloadStatus.getDanmaku);
    await service.cancelDownload(isDelete: false, downloadNext: false);
    service.gates.last.complete(true);
    await resumed;
    expect(requests, 0);
    expect(entry.status, DownloadStatus.pause);
  });
}
