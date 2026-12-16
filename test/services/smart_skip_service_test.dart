import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  final subtitleStarted = Completer<void>();
  final danmakuStarted = Completer<void>();
  Future<void>? danmakuBarrier;
  final loadedTracks = <String>[];
  int inFlight = 0;
  int maximumInFlight = 0;

  @override
  Future<SmartSkipMetadata> loadMetadata({
    required int aid,
    required String bvid,
    required int cid,
    bool Function()? cancelled,
  }) async {
    metadataCalls++;
    return metadata;
  }

  @override
  Future<List<SmartSkipCue>> loadSubtitle(Subtitle subtitle) {
    subtitleCalls++;
    loadedTracks.add(subtitle.lan);
    if (!subtitleStarted.isCompleted) subtitleStarted.complete();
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
      if (!danmakuStarted.isCompleted) danmakuStarted.complete();
      await (danmakuBarrier ?? Future<void>.delayed(Duration.zero));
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
  SmartSkipCue(startMs: 60000, endMs: 120000, text: '恰饭时间'),
  SmartSkipCue(startMs: 120000, text: '正文'),
];

void main() {
  Future<List<SegmentItemModel>> detect(
    _Source source, {
    int durationMs = 600000,
    int positionMs = 0,
    bool metadataLoaded = false,
    bool metadataComplete = true,
    List<SmartSkipCue> chapters = const [],
    List<Subtitle> subtitles = const [],
    String title = '',
    SmartSkipSession? session,
    bool Function()? cancelled,
    void Function(List<SegmentItemModel>)? onUpdate,
  }) => SmartSkipService.detectVideo(
    aid: 42,
    bvid: 'BV-test',
    cid: 84,
    durationMs: durationMs,
    positionMs: positionMs,
    chapters: chapters,
    subtitles: subtitles,
    title: title,
    session: session,
    metadataLoaded: metadataLoaded,
    metadataComplete: metadataComplete,
    cancelled: cancelled,
    onUpdate: onUpdate,
    dataSource: source,
  );

  test(
    'reuses supplied metadata and publishes only fully collected input',
    () async {
      final source = _Source();
      final snapshots = <List<SegmentItemModel>>[];
      final result = await detect(
        source,
        metadataLoaded: true,
        chapters: _chapters,
        onUpdate: (items) {
          if (snapshots.isEmpty) expect(source.requestedSegments, [1, 2]);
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

  test('local fallback can resume with a known playback duration', () async {
    final source = _Source()
      ..metadata = const SmartSkipMetadata(
        chapters: _chapters,
        complete: false,
      );
    final session = SmartSkipSession();
    int? playbackDuration;

    Future<List<SegmentItemModel>> scan() => SmartSkipService.detectFallback(
      bvid: 'BV1TfkWzgE9z',
      cid: 84,
      session: session,
      playbackDurationMs: () => playbackDuration,
      dataSource: source,
    );

    expect(await scan(), isEmpty);
    expect(session.waitingForMediaDuration, isTrue);
    expect(source.requestedSegments, isEmpty);

    playbackDuration = 600000;
    final result = await scan();
    expect(session.waitingForMediaDuration, isFalse);
    expect(result.single.segment, [60000, 120000]);
    expect(result.single.autoEligible, isFalse);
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
      await source.subtitleStarted.future;
      expect(source.subtitleCalls, 1);
      cancelled = true;
      subtitle.complete(const [
        SmartSkipCue(startMs: 60000, text: '下面插播一条广告'),
        SmartSkipCue(startMs: 120000, text: '广告结束'),
      ]);

      expect(await future, isEmpty);
      expect(source.requestedSegments, isEmpty);
      expect(snapshots, isEmpty);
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
      await source.subtitleStarted.future;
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
    'successive windows reuse inputs and retain old ranges after eviction',
    () async {
      final source = _Source();
      source.danmakuInput[1] = const [
        SmartSkipCue(startMs: 60000, text: '感谢甲方'),
        SmartSkipCue(startMs: 61000, text: '文案写得真好'),
        SmartSkipCue(startMs: 62000, text: '接广了'),
      ];
      final session = SmartSkipSession();
      await detect(
        source,
        durationMs: 7200000,
        metadataLoaded: true,
        chapters: _chapters,
        session: session,
      );
      expect(session.retainedDanmakuSegmentCount, 6);
      expect(session.retainedDanmakuCount, 3);
      source.requestedSegments.clear();
      final later = await detect(
        source,
        durationMs: 7200000,
        positionMs: 1800000,
        metadataLoaded: true,
        chapters: _chapters,
        session: session,
      );
      expect(source.requestedSegments, [7, 8, 9, 10]);
      expect(session.retainedDanmakuSegmentCount, 6);
      expect(session.retainedDanmakuCount, 0);
      expect(later.any((range) => range.segment[0] == 60000), isTrue);
      source.requestedSegments.clear();
      final restored = await detect(
        source,
        durationMs: 7200000,
        metadataLoaded: true,
        chapters: _chapters,
        session: session,
      );
      expect(source.requestedSegments, [1, 2, 3, 4]);
      expect(session.retainedDanmakuSegmentCount, 6);
      expect(session.retainedDanmakuCount, 3);
      expect(restored.any((range) => range.segment[0] == 60000), isTrue);
    },
  );

  test('subtitle selection follows upstream Chinese track ordering', () async {
    final source = _Source();
    await detect(
      source,
      metadataLoaded: true,
      subtitles: [
        Subtitle(id: 1, lan: 'zh-Hant'),
        Subtitle(id: 2, lan: 'ai-zh'),
        Subtitle(id: 3, lan: 'zh-CN'),
      ],
    );
    expect(source.loadedTracks, ['ai-zh']);
    final uiSorted = [
      Subtitle(id: 2, lan: 'ai-zh', isAi: true, sourceIndex: 0),
      Subtitle(id: 3, lan: 'zh-CN', sourceIndex: 1),
    ]..sort();
    expect(uiSorted.first.lan, 'zh-CN');
    expect(SmartSkipService.selectSubtitle(uiSorted)!.lan, 'ai-zh');

    expect(
      SmartSkipService.selectSubtitle([
        Subtitle(id: 1, lan: 'en'),
        Subtitle(id: 2, lan: 'ja'),
      ])!.lan,
      'en',
    );
  });

  test('subtitle parsing preserves millisecond boundaries and rejects malformed lines', () {
    final cues = SmartSkipService.parseSubtitleBody({
      'body': [
        {'from': 12.345, 'to': 13.789, 'content': '字幕'},
        {'from': double.infinity, 'to': 20, 'content': '非法'},
        {'from': 20, 'to': 19, 'content': '倒序'},
      ],
    });
    expect(cues, hasLength(1));
    expect(cues.single.startMs, 12345);
    expect(cues.single.endMs, 13789);
  });

  test('metadata title and description are reused across windows', () async {
    final source = _Source()
      ..metadata = const SmartSkipMetadata(
        title: '我的课程介绍',
        description: '00:00 开场\n01:00 广告\n02:00 正文',
      );
    final session = SmartSkipSession();
    final first = await detect(source, durationMs: 7200000, session: session);
    final later = await detect(
      source,
      durationMs: 7200000,
      positionMs: 1800000,
      session: session,
    );
    expect(source.metadataCalls, 1);
    expect(later.map((range) => range.uuid), first.map((range) => range.uuid));
    expect(first.single.segment, [60000, 120000]);
  });
  test('explicit-return conflict never publishes the subtitle-only automatic result', () async {
    final fixture = jsonDecode(
      File('test/fixtures/smart_skip/upstream_parity.json').readAsStringSync(),
    ) as Map;
    final sample = (fixture['cases'] as List).cast<Map>().firstWhere(
      (item) => item['name'] == 'explicit-return conflict',
    );
    final inputs = Map<String, dynamic>.from(sample['input'] as Map);
    final early = SmartSkipDetector.detectRaw({...inputs, 'danmaku': []});
    expect(
      early.any((range) => range['requiresConfirmation'] == false),
      isTrue,
    );
    final source = _Source()
      ..subtitleInput = SmartSkipService.parseSubtitleBody({
        'body': inputs['subtitles'],
      });
    source.danmakuInput[1] = [
      for (final item in inputs['danmaku'] as List)
        SmartSkipCue(
          startMs: ((item['time'] as num) * 1000).round(),
          text: item['textContent'] as String,
        ),
    ];
    final barrier = Completer<void>();
    source.danmakuBarrier = barrier.future;
    final published = <List<SegmentItemModel>>[];
    final future = detect(
      source,
      title: inputs['title'] as String,
      metadataLoaded: true,
      subtitles: [Subtitle(id: 1, lan: 'zh-CN')],
      onUpdate: published.add,
    );
    await source.danmakuStarted.future;
    expect(published, isEmpty);
    barrier.complete();
    final result = await future;
    expect(result, isNotEmpty);
    expect(result.every((range) => !range.autoEligible), isTrue);
    expect(published, hasLength(1));
    expect(published.single.every((range) => !range.autoEligible), isTrue);
  });
  test('failed reused metadata and incomplete fetched metadata keep automatic ranges manual', () async {
    final reused = await detect(
      _Source(),
      metadataLoaded: true,
      metadataComplete: false,
      chapters: _chapters,
    );
    expect(reused.single.autoEligible, isFalse);
    final source = _Source()
      ..metadata = const SmartSkipMetadata(
        chapters: _chapters,
        title: '测试视频',
        complete: false,
      );
    final fetched = await detect(source);
    expect(fetched.single.autoEligible, isFalse);
  });
}
