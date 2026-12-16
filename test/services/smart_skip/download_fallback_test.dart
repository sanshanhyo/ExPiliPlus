import 'dart:io';

import 'package:ex_piliplus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/view_point.dart';
import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:ex_piliplus/services/smart_skip/download_detector.dart';
import 'package:ex_piliplus/services/smart_skip/fallback.dart';
import 'package:ex_piliplus/services/smart_skip/service.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

class _Metadata extends SmartSkipDataSource {
  const _Metadata({this.title = '测试视频', this.unavailable = false});
  final String title;
  final bool unavailable;

  @override
  Future<SmartSkipMetadata> loadMetadata({
    required int aid,
    required String bvid,
    required int cid,
    bool Function()? cancelled,
  }) async {
    if (unavailable) throw StateError('metadata unavailable');
    return SmartSkipMetadata(
      title: title,
      durationMs: 120000,
      chapters: const [SmartSkipCue(startMs: 10000, endMs: 30000, text: '广告')],
    );
  }
}

SegmentItemModel _community() => SegmentItemModel(
  category: 'sponsor',
  segment: [10000, 30000],
  uuid: 'community',
  actionType: 'skip',
);

SegmentItemModel _local({int start = 40000}) => SegmentItemModel.fromSmartSkip(
  cid: 2,
  durationMs: 120000,
  startMs: start,
  endMs: start + 10000,
  autoEligible: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('disabled local fallback excludes saved local ranges after a mirror failure', () async {
    var calls = 0;
    final community = _community();
    final result = await SmartSkipFallback.resolveDownload(
      mirror: const Error('offline'),
      cached: [community, _local()],
      localEnabled: () => false,
      detectLocal: () async {
        calls++;
        return [_local()];
      },
    );
    expect(result, [community]);
    expect(calls, 0);
  });

  test('successful empty mirror and empty local result clear stale download segments', () async {
    final result = await SmartSkipFallback.resolveDownload(
      mirror: const Success<List<SegmentItemModel>>([]),
      cached: [_community(), _local()],
      detectLocal: () async => [],
    );
    expect(result, isEmpty);
  });

  test(
    'unavailable mirror preserves cached community and local fallback',
    () async {
      var calls = 0;
      final result = await SmartSkipFallback.resolveDownload(
        mirror: const Error('offline'),
        cached: [_community(), _local()],
        detectLocal: () async {
          calls++;
          return [];
        },
      );
      expect(result.map((item) => item.uuid), [
        'community',
        'local:2:40000:50000',
      ]);
      expect(calls, 0);
    },
  );

  test(
    'fresh local results replace overlapping cached local results',
    () async {
      final cached = _local()..autoEligible = false;
      final fresh = _local(start: 45000);
      final result = await SmartSkipFallback.resolveDownload(
        mirror: const Error('offline'),
        cached: [cached],
        detectLocal: () async => [fresh],
      );
      expect(result.single, same(fresh));
    },
  );

  test('local analysis failure retains the existing local backup', () async {
    final cached = _local();
    final result = await SmartSkipFallback.resolveDownload(
      mirror: const Error('offline'),
      cached: [cached],
      detectLocal: () async => throw StateError('unavailable'),
    );
    expect(result.single, same(cached));
  });

  test('old local algorithm caches require confirmation while community caches retain policy', () {
    final json = _local().toJson()..remove('detectorVersion');
    final old = SegmentItemModel.fromNormalizedJson(json);
    expect(old.isLocal, isTrue);
    expect(old.autoEligible, isFalse);
    final current = SegmentItemModel.fromNormalizedJson(_local().toJson());
    expect(current.autoEligible, isTrue);
    expect(
      SegmentItemModel.fromNormalizedJson(_community().toJson()).autoEligible,
      isTrue,
    );
  });

  group('offline inputs', () {
    late Directory directory;
    setUp(
      () async =>
          directory = await Directory.systemTemp.createTemp('mirror-skip-'),
    );
    tearDown(() => directory.delete(recursive: true));

    BiliDownloadEntryInfo entry({String title = '测试视频'}) =>
        BiliDownloadEntryInfo(
          isCompleted: true,
          totalBytes: 1,
          downloadedBytes: 1,
          title: title,
          cover: '',
          preferedVideoQuality: 80,
          guessedTotalBytes: 1,
          totalTimeMilli: 120000,
          danmakuCount: 0,
          avid: 1,
          bvid: 'BV1test',
          pageData: PageInfo(cid: 2, page: 1, hasAlias: false, tid: 0),
        )..entryDirPath = directory.path;

    test(
      'missing danmaku and subtitles still provide manual chapter fallback',
      () async {
        final result = await SmartSkipDownloadDetector.detectFallback(
          entry(),
          dataSource: const _Metadata(),
        );
        expect(result.single.segment, [10000, 30000]);
        expect(result.single.autoEligible, isFalse);
      },
    );

    test(
      'missing title keeps an otherwise complete inferred range manual',
      () async {
        await File(path.join(directory.path, PathUtils.danmakuName))
            .writeAsBytes(DmSegMobileReply().writeToBuffer());
        final result = await SmartSkipDownloadDetector.detectFallback(
          entry(title: ''),
          dataSource: const _Metadata(title: ''),
        );
        expect(result.single.autoEligible, isFalse);
      },
    );

    test('missing stored subtitle never enables automatic fallback', () async {
      await File(path.join(directory.path, PathUtils.danmakuName))
          .writeAsBytes(DmSegMobileReply().writeToBuffer());
      final saved = entry()
        ..subtitles = [Subtitle(id: 1, lan: 'zh-CN').toLocal(directory.path)];
      final result = await SmartSkipDownloadDetector.detectFallback(
        saved,
        dataSource: const _Metadata(),
      );
      expect(result.single.segment, [10000, 30000]);
      expect(result.single.autoEligible, isFalse);
    });

    test(
      'unavailable metadata still uses cached chapters conservatively',
      () async {
        final saved = entry()
          ..viewPoints = [
            ViewPoint(type: 2, from: 10, to: 30, content: '广告'),
          ];
        final result = await SmartSkipDownloadDetector.detectFallback(
          saved,
          dataSource: const _Metadata(unavailable: true),
        );
        expect(result.single.segment, [10000, 30000]);
        expect(result.single.autoEligible, isFalse);
      },
    );
  });
}
