import 'dart:async';

import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:ex_piliplus/services/smart_skip/service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Source extends SmartSkipDataSource {
  SmartSkipMetadata metadata = const SmartSkipMetadata();
  List<SmartSkipCue> subtitleInput = const [];
  Future<List<SmartSkipCue>>? subtitleFuture;
  final Map<int, List<SmartSkipCue>> danmakuInput = {};
  final Set<int> failedSegments = {};
  final List<int> requestedSegments = [];
  int metadataCalls = 0;
  int subtitleCalls = 0;
  int inFlight = 0;
  int maximumInFlight = 0;

  @override
  Future<SmartSkipMetadata> loadMetadata({
    required int aid,
    required String bvid,
    required int cid,
  }) async {
    metadataCalls++;
    return metadata;
  }

  @override
  Future<List<SmartSkipCue>> loadSubtitle(Subtitle subtitle) {
    subtitleCalls++;
    return subtitleFuture ?? Future.value(subtitleInput);
  }

  @override
  Future<List<SmartSkipCue>> loadDanmaku({
    required int cid,
    required int segmentIndex,
  }) async {
    requestedSegments.add(segmentIndex);
    inFlight++;
    if (inFlight > maximumInFlight) maximumInFlight = inFlight;
    try {
      await Future<void>.delayed(Duration.zero);
      if (failedSegments.contains(segmentIndex)) {
        throw StateError('unavailable');
      }
      return danmakuInput[segmentIndex] ?? const [];
    } finally {
      inFlight--;
    }
  }
}

const _chapters = [
  SmartSkipCue(startMs: 0, text: '开场'),
  SmartSkipCue(startMs: 60000, text: '恰饭时间'),
  SmartSkipCue(startMs: 120000, text: '正文'),
];

void main() {
  Future<List<SegmentItemModel>> detect(
    _Source source, {
    int durationMs = 600000,
    int positionMs = 0,
    bool metadataLoaded = false,
    List<SmartSkipCue> chapters = const [],
    List<Subtitle> subtitles = const [],
    List<SmartSkipCue> danmaku = const [],
    Set<int>? scanned,
    bool Function()? cancelled,
    void Function(List<SegmentItemModel>)? onUpdate,
    void Function(int, List<SmartSkipCue>)? onDanmakuSegment,
  }) => SmartSkipService.detectVideo(
    aid: 42,
    bvid: 'BV-test',
    cid: 84,
    durationMs: durationMs,
    positionMs: positionMs,
    chapters: chapters,
    subtitles: subtitles,
    danmaku: danmaku,
    scannedDanmakuSegments: scanned,
    metadataLoaded: metadataLoaded,
    cancelled: cancelled,
    onUpdate: onUpdate,
    onDanmakuSegment: onDanmakuSegment,
    dataSource: source,
  );

  test(
    'reuses supplied metadata and publishes chapters before network work',
    () async {
      final source = _Source();
      final snapshots = <List<SegmentItemModel>>[];
      final result = await detect(
        source,
        metadataLoaded: true,
        chapters: _chapters,
        onUpdate: (items) {
          if (snapshots.isEmpty) expect(source.requestedSegments, isEmpty);
          snapshots.add(items);
        },
      );

      expect(source.metadataCalls, 0);
      expect(source.requestedSegments, [1, 2]);
      expect(result.single.segment, [60000, 120000]);
      expect(result.single.source, 'biliSmartSkip');
      expect(result.single.cid, '84');
      expect(snapshots, hasLength(1));
    },
  );

  test('does no work for cancelled or invalid media', () async {
    final source = _Source();
    expect(await detect(source, cancelled: () => true), isEmpty);
    expect(await detect(source, durationMs: 0), isEmpty);
    expect(source.metadataCalls, 0);
    expect(source.requestedSegments, isEmpty);
  });

  test(
    'media cancellation discards a pending subtitle and stops scheduling',
    () async {
      final source = _Source();
      final subtitle = Completer<List<SmartSkipCue>>();
      source.subtitleFuture = subtitle.future;
      var cancelled = false;
      final snapshots = <List<SegmentItemModel>>[];
      final future = detect(
        source,
        metadataLoaded: true,
        subtitles: [Subtitle(id: 1, lan: 'zh-CN')],
        cancelled: () => cancelled,
        onUpdate: snapshots.add,
      );
      await Future<void>.delayed(Duration.zero);
      expect(source.subtitleCalls, 1);
      cancelled = true;
      subtitle.complete(const [
        SmartSkipCue(startMs: 60000, text: '下面插播一条广告'),
        SmartSkipCue(startMs: 120000, text: '广告结束'),
      ]);

      expect(await future, isEmpty);
      expect(source.requestedSegments, isEmpty);
      expect(snapshots, hasLength(1));
      expect(snapshots.single, isEmpty);
    },
  );

  test(
    'missing subtitles preserve chapters and allow danmaku detection',
    () async {
      final source = _Source();
      final subtitle = Completer<List<SmartSkipCue>>();
      source.subtitleFuture = subtitle.future;
      final future = detect(
        source,
        metadataLoaded: true,
        chapters: _chapters,
        subtitles: [Subtitle(id: 1, lan: 'zh-CN')],
      );
      subtitle.completeError(StateError('subtitle unavailable'));
      final result = await future;

      expect(result.single.segment, [60000, 120000]);
      expect(source.requestedSegments, [1, 2]);
    },
  );

  test('danmaku errors stop the scan after the current pair', () async {
    final source = _Source()..failedSegments.add(1);
    final result = await detect(
      source,
      durationMs: 4 * 60 * 60 * 1000,
      metadataLoaded: true,
      chapters: _chapters,
    );

    expect(source.requestedSegments, [1, 2]);
    expect(source.maximumInFlight, 2);
    expect(result.single.segment, [60000, 120000]);
  });

  test('long videos scan at most six segments with concurrency two', () async {
    final source = _Source();
    await detect(
      source,
      durationMs: 4 * 60 * 60 * 1000,
      metadataLoaded: true,
    );

    expect(source.requestedSegments, [1, 2, 3, 4, 5, 6]);
    expect(source.maximumInFlight, 2);
  });

  test('resume and seeking scan near the current playback position', () async {
    final source = _Source();
    await detect(
      source,
      durationMs: 4 * 60 * 60 * 1000,
      positionMs: 2 * 60 * 60 * 1000,
      metadataLoaded: true,
    );

    expect(source.requestedSegments, [20, 21, 22, 23, 24, 25]);
  });

  test(
    'successive windows reuse scanned segments and keep earlier evidence',
    () async {
      final source = _Source();
      source.danmakuInput[1] = const [
        SmartSkipCue(startMs: 60000, text: '空降 02:00'),
        SmartSkipCue(startMs: 120000, text: '感谢指挥部'),
      ];
      final scanned = <int>{};
      final collected = <SmartSkipCue>[];
      final first = await detect(
        source,
        durationMs: 2 * 60 * 60 * 1000,
        metadataLoaded: true,
        scanned: scanned,
        onDanmakuSegment: (_, cues) => collected.addAll(cues),
      );
      source.requestedSegments.clear();
      final second = await detect(
        source,
        durationMs: 2 * 60 * 60 * 1000,
        positionMs: 30 * 60 * 1000,
        metadataLoaded: true,
        danmaku: collected,
        scanned: scanned,
        onDanmakuSegment: (_, cues) => collected.addAll(cues),
      );

      expect(source.requestedSegments, [7, 8, 9, 10]);
      expect(second.single.uuid, first.single.uuid);
      expect(second.single.segment, first.single.segment);
      expect(second.single.autoEligible, isFalse);
    },
  );
}
