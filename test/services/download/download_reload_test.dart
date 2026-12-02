import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

void main() {
  late Directory temporary;
  late DownloadService service;
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('download-reload-');
    downloadPath = path.join(temporary.path, 'first');
    service = DownloadService();
  });
  tearDown(() => temporary.delete(recursive: true));
  tearDownAll(Hive.close);

  Future<BiliDownloadEntryInfo> writeEntry(
    String root,
    String name, {
    bool completed = false,
  }) async {
    final dir = Directory(path.join(root, 'page', name));
    await dir.create(recursive: true);
    final data = {
      'media_type': 1,
      'has_dash_audio': false,
      'is_completed': completed,
      'total_bytes': 6,
      'downloaded_bytes': 3,
      'title': name,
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
    await File(path.join(dir.path, 'entry.json'))
        .writeAsString(jsonEncode(data));
    return BiliDownloadEntryInfo.fromJson(data, dir.path)
      ..entryDirPath = dir.path
      ..pageDirPath = dir.parent.path;
  }

  test('repeated reload does not duplicate pending entries', () async {
    await writeEntry(downloadPath, 'pending');
    service.initDownloadList();
    await service.waitForInitialization;
    service.initDownloadList();
    await service.waitForInitialization;
    expect(service.waitDownloadQueue.map((e) => e.title), ['pending']);
  });

  test(
    'only latest directory scan publishes its completed and pending entries',
    () async {
      final firstRoot = downloadPath;
      final secondRoot = path.join(temporary.path, 'second');
      await writeEntry(firstRoot, 'old');
      await writeEntry(secondRoot, 'new');
      await writeEntry(secondRoot, 'finished', completed: true);
      service.initDownloadList();
      final oldScan = service.waitForInitialization;
      downloadPath = secondRoot;
      service.initDownloadList();
      await Future.wait([oldScan, service.waitForInitialization]);
      expect(service.waitDownloadQueue.map((e) => e.title), ['new']);
      expect(service.downloadList.map((e) => e.title), ['finished']);
    },
  );

  test(
    'directory changes retain the active owner but drop old waiting items',
    () async {
      final active = await writeEntry(downloadPath, 'active');
      await writeEntry(downloadPath, 'old-waiting');
      service.initDownloadList();
      await service.waitForInitialization;
      service.curDownload.value = active;
      final secondRoot = path.join(temporary.path, 'second');
      await writeEntry(secondRoot, 'new-waiting');
      downloadPath = secondRoot;
      service.initDownloadList();
      await service.waitForInitialization;
      expect(service.waitDownloadQueue.map((e) => e.title).toSet(), {
        'active',
        'new-waiting',
      });
      expect(service.curDownload.value, same(active));
    },
  );

  test(
    'newly enqueued current-directory objects survive an in-flight scan',
    () async {
      final entry = await writeEntry(downloadPath, 'new');
      service.initDownloadList();
      service.waitDownloadQueue.add(entry);
      await service.waitForInitialization;
      expect(service.waitDownloadQueue, hasLength(1));
      expect(service.waitDownloadQueue.single, same(entry));
    },
  );
  test('reload removes completed entries deleted from disk', () async {
    final entry = await writeEntry(downloadPath, 'finished', completed: true);
    service.initDownloadList();
    await service.waitForInitialization;
    expect(service.downloadList, hasLength(1));
    await Directory(entry.entryDirPath).delete(recursive: true);
    service.initDownloadList();
    await service.waitForInitialization;
    expect(service.downloadList, isEmpty);
  });
}
