import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/view_point.dart';
import 'package:ex_piliplus/services/smart_skip/download_detector.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('smart-skip-download-');
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  BiliDownloadEntryInfo entry() => BiliDownloadEntryInfo(
    isCompleted: true,
    totalBytes: 10,
    downloadedBytes: 10,
    title: '测试视频',
    cover: '',
    preferedVideoQuality: 80,
    guessedTotalBytes: 10,
    totalTimeMilli: 120000,
    danmakuCount: 0,
    avid: 1,
    bvid: 'BV1test',
    pageData: PageInfo(cid: 2, page: 1, hasAlias: false, tid: 0),
  )..entryDirPath = directory.path;

  List<ViewPoint> chapters() => [
    ViewPoint(type: 2, from: 10, to: 30, content: '广告'),
    ViewPoint(type: 2, from: 30, to: 120, content: '继续正文'),
  ];

  test(
    'old download entries discard service segments and preserve new metadata',
    () {
      final original = entry()
        ..segments = [
          SegmentItemModel(
            category: 'sponsor',
            segment: [10000, 30000],
            uuid: 'old-service-id',
          ),
          SegmentItemModel(
            category: 'sponsor',
            segment: [31000, 39000],
            uuid: 'simplified',
            source: 'biliSmartSkip',
          ),
          SegmentItemModel.fromSmartSkip(
            cid: 2,
            durationMs: 120000,
            startMs: 40000,
            endMs: 50000,
            autoEligible: false,
          ),
        ];
      final json = original.toJson()..remove('description');
      final loaded = BiliDownloadEntryInfo.fromJson(json, directory.path);
      expect(loaded.description, isEmpty);
      expect(loaded.segments, hasLength(1));
      expect(loaded.segments!.single.source, 'biliSmartSkip');
      expect(loaded.segments!.single.autoEligible, isFalse);
      expect(loaded.segments!.single.segment, [40000, 50000]);

      json.remove('page_data');
      final pgc = BiliDownloadEntryInfo.fromJson(json, directory.path);
      expect(pgc.segments, hasLength(3));
    },
  );

  test('local chapters survive corrupt subtitle and danmaku files', () async {
    final saved = entry()..viewPoints = chapters();
    final track = Subtitle(id: 1, lan: 'zh-CN').toLocal(directory.path);
    saved.subtitles = [track];
    final subtitleFile = File(track.toPath(directory.path));
    await subtitleFile.create(recursive: true);
    await subtitleFile.writeAsString('{broken');
    await File(path.join(directory.path, PathUtils.danmakuName))
        .writeAsBytes([0xff]);

    final result = await SmartSkipDownloadDetector.detect(saved);
    expect(result, hasLength(1));
    expect(result.single.segment, [10000, 30000]);
    expect(result.single.cid, '2');
    expect(result.single.source, 'biliSmartSkip');
  });

  test(
    'all view point types with chapter boundaries match upstream inputs',
    () async {
      final saved = entry()
        ..viewPoints = [
          ViewPoint(type: 1, from: 10, to: 30, content: '广告'),
        ];
      expect((await SmartSkipDownloadDetector.detect(saved)).single.segment, [
        10000,
        30000,
      ]);
    },
  );

  test('download metadata serializes description for offline detection', () {
    final saved = entry();
    final json = saved.toJson()..['description'] = '00:10 广告 00:30 正文';
    final loaded = BiliDownloadEntryInfo.fromJson(json, directory.path);
    expect(loaded.description, '00:10 广告 00:30 正文');
    expect(
      jsonDecode(jsonEncode(loaded.toJson()))['description'],
      loaded.description,
    );
  });
}
