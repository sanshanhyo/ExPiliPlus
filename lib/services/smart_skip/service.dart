import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:ex_piliplus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:ex_piliplus/grpc/dm.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/data.dart';
import 'package:ex_piliplus/models_new/video/video_detail/data.dart';
import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:flutter/foundation.dart' show compute;

class SmartSkipMetadata {
  const SmartSkipMetadata({
    this.chapters = const [],
    this.subtitles = const [],
    this.title = '',
    this.description = '',
    this.complete = true,
    this.durationMs = 0,
  });

  final List<SmartSkipCue> chapters;
  final List<Subtitle> subtitles;
  final String title;
  final String description;
  final bool complete;
  final int durationMs;
}

/// Keeps the current input window bounded while retaining detected ranges.
class SmartSkipSession {
  final _danmakuBySegment = <int, List<SmartSkipCue>>{};
  final _rangesByWindow = <int, List<SegmentItemModel>>{};
  SmartSkipMetadata? _metadata;
  bool _waitingForMediaDuration = false;

  bool get waitingForMediaDuration => _waitingForMediaDuration;

  int get retainedDanmakuSegmentCount => _danmakuBySegment.length;
  int get retainedDanmakuCount =>
      _danmakuBySegment.values.fold(0, (count, cues) => count + cues.length);

  List<SmartSkipCue> prepareWindow(int first, int last) {
    _danmakuBySegment.removeWhere((index, _) => index < first || index > last);
    return [for (final cues in _danmakuBySegment.values) ...cues];
  }

  bool hasSegment(int index) => _danmakuBySegment.containsKey(index);

  void addSegment(int index, List<SmartSkipCue> cues) {
    _danmakuBySegment.putIfAbsent(index, () => List.unmodifiable(cues));
  }

  List<SegmentItemModel> publish(
    int window,
    List<SegmentItemModel> ranges, {
    bool complete = false,
  }) {
    _rangesByWindow[window] = complete
        ? ranges
        : _merge(_rangesByWindow[window] ?? const [], ranges);
    var merged = <SegmentItemModel>[];
    for (final entry in _rangesByWindow.entries) {
      if (entry.key != window) merged = _merge(merged, entry.value);
    }
    return _merge(merged, _rangesByWindow[window]!);
  }

  static List<SegmentItemModel> _merge(
    List<SegmentItemModel> existing,
    List<SegmentItemModel> incoming,
  ) {
    final result = existing.toList();
    for (final range in incoming) {
      result
        ..removeWhere(
          (item) =>
              item.segment[0] < range.segment[1] &&
              range.segment[0] < item.segment[1],
        )
        ..add(range);
    }
    return result..sort((a, b) => a.segment[0].compareTo(b.segment[0]));
  }
}

/// Supplies the Bilibili inputs separately from the local detector.
class SmartSkipDataSource {
  const SmartSkipDataSource();

  Future<SmartSkipMetadata> loadMetadata({
    required int aid,
    required String bvid,
    required int cid,
    bool Function()? cancelled,
  }) async {
    final results = await Future.wait([
      VideoHttp.playInfo(bvid: bvid, cid: cid),
      VideoHttp.videoIntro(bvid: bvid),
    ]);
    final chapters = <SmartSkipCue>[];
    List<Subtitle> subtitles = const [];
    var title = '';
    var description = '';
    var durationMs = 0;
    var complete = results.every((result) => result.isSuccess);
    if (results[0] case Success<PlayInfoData>(:final response)) {
      chapters.addAll([
        for (final point in response.viewPoints ?? [])
          if (point.from != null && point.to != null && point.content != null)
            SmartSkipCue(
              startMs: point.from! * 1000,
              endMs: point.to == null ? null : point.to! * 1000,
              text: point.content!,
            ),
      ]);
      subtitles = response.subtitle?.subtitles ?? const [];
    }
    if (results[1] case Success<VideoDetailData>(:final response)) {
      title = response.title ?? '';
      description = response.desc ?? '';
      final page = response.pages?.where((page) => page.cid == cid).firstOrNull;
      durationMs =
          (page?.duration ??
              (response.cid == cid ? response.duration : null) ??
              0) *
          1000;
    }
    if (subtitles.isEmpty && cancelled?.call() != true) {
      final result = await DmGrpc.dmView(aid, cid);
      if (result case Success(:final response)) {
        subtitles = DmGrpc.dmViewToSubtitle(response) ?? const [];
      } else {
        complete = false;
      }
    }
    return SmartSkipMetadata(
      chapters: chapters,
      subtitles: subtitles,
      title: title,
      description: description,
      complete: complete && title.isNotEmpty && durationMs > 0,
      durationMs: durationMs,
    );
  }

  Future<List<SmartSkipCue>> loadSubtitle(Subtitle subtitle) =>
      SmartSkipService.subtitleCues(subtitle);

  Future<List<SmartSkipCue>> _fetchSubtitle(Subtitle subtitle) async {
    final url = subtitle.subtitleUrl;
    if (url == null || url.isEmpty) return const [];
    final normalizedUrl = url.startsWith('//') ? 'https:$url' : url;
    final response = await Request().get(
      normalizedUrl.replaceFirst('http://', 'https://'),
    );
    var data = response.data;
    if (data is String) data = jsonDecode(data);
    return SmartSkipService.parseSubtitleBody(data);
  }

  Future<List<SmartSkipCue>> loadDanmaku({
    required int cid,
    required int segmentIndex,
  }) async {
    final result = await SmartSkipService.danmakuSegment(
      cid: cid,
      segmentIndex: segmentIndex,
    );
    if (result case Success(:final response)) {
      return [
        for (final item in response.elems)
          SmartSkipCue(startMs: item.progress, text: item.content),
      ];
    }
    throw StateError('Danmaku segment unavailable');
  }
}

abstract final class SmartSkipService {
  static const _requestTimeout = Duration(seconds: 10);
  static const _danmakuSegmentMs = 360000;
  static const _maxCachedSegments = 32;
  static final _danmakuCache =
      <String, Future<LoadingState<DmSegMobileReply>>>{};
  static final _subtitleCache = <String, Future<List<SmartSkipCue>>>{};

  static Future<List<SegmentItemModel>> detectFallback({
    required String bvid,
    required int cid,
    int positionMs = 0,
    SmartSkipSession? session,
    bool Function()? cancelled,
    void Function(List<SegmentItemModel>)? onUpdate,
    int? Function()? playbackDurationMs,
    SmartSkipDataSource dataSource = const SmartSkipDataSource(),
  }) async {
    if (cancelled?.call() == true) return const [];
    final aid = IdUtils.bv2av(bvid);
    final state = session ?? SmartSkipSession();
    state._waitingForMediaDuration = false;
    SmartSkipMetadata metadata;
    try {
      metadata =
          state._metadata ??
          await dataSource
              .loadMetadata(
                aid: aid,
                bvid: bvid,
                cid: cid,
                cancelled: cancelled,
              )
              .timeout(_requestTimeout);
    } catch (_) {
      metadata = const SmartSkipMetadata(complete: false);
    }
    if (cancelled?.call() == true) return const [];
    final playbackDuration = playbackDurationMs?.call() ?? 0;
    final duration = playbackDuration > 0
        ? playbackDuration
        : metadata.durationMs;
    if (duration <= 0) {
      state._waitingForMediaDuration = true;
      return const [];
    }
    if (metadata.complete) state._metadata = metadata;
    return detectVideo(
      aid: aid,
      bvid: bvid,
      cid: cid,
      durationMs: duration,
      positionMs: positionMs,
      session: state,
      title: metadata.title,
      description: metadata.description,
      chapters: metadata.chapters,
      subtitles: metadata.subtitles,
      metadataLoaded: true,
      metadataComplete: metadata.complete,
      cancelled: cancelled,
      onUpdate: onUpdate,
      dataSource: dataSource,
    );
  }

  static Future<List<SmartSkipCue>> subtitleCues(Subtitle subtitle) {
    final url = subtitle.subtitleUrl;
    if (url == null || url.isEmpty) {
      return Future.error(StateError('Subtitle URL unavailable'));
    }
    final cached = _subtitleCache.remove(url);
    if (cached != null) {
      _subtitleCache[url] = cached;
      return cached;
    }
    final request = const SmartSkipDataSource()
        ._fetchSubtitle(subtitle)
        .timeout(_requestTimeout)
        .then<List<SmartSkipCue>>(
          (cues) {
            if (cues.isEmpty) _subtitleCache.remove(url);
            return cues;
          },
          onError: (Object error, StackTrace stack) {
            _subtitleCache.remove(url);
            return Future<List<SmartSkipCue>>.error(error, stack);
          },
        );
    _subtitleCache[url] = request;
    while (_subtitleCache.length > 8) {
      _subtitleCache.remove(_subtitleCache.keys.first);
    }
    return request;
  }

  /// Shares fetched segments with the danmaku renderer, including in-flight work.
  static Future<LoadingState<DmSegMobileReply>> danmakuSegment({
    required int cid,
    required int segmentIndex,
  }) {
    final key = '$cid:$segmentIndex';
    final cached = _danmakuCache.remove(key);
    if (cached != null) {
      _danmakuCache[key] = cached;
      return cached;
    }
    final request = DmGrpc.dmSegMobile(cid: cid, segmentIndex: segmentIndex)
        .timeout(_requestTimeout)
        .then<LoadingState<DmSegMobileReply>>(
          (result) {
            if (result is! Success<DmSegMobileReply>) _danmakuCache.remove(key);
            return result;
          },
          onError: (Object error, StackTrace stack) {
            _danmakuCache.remove(key);
            return Error(error.toString());
          },
        );
    _danmakuCache[key] = request;
    while (_danmakuCache.length > _maxCachedSegments) {
      _danmakuCache.remove(_danmakuCache.keys.first);
    }
    return request;
  }

  /// Collects the current window before publishing one reconciled result.
  /// Incomplete input keeps every inferred interval under manual confirmation.
  static Future<List<SegmentItemModel>> detectVideo({
    required int aid,
    required String bvid,
    required int cid,
    required int durationMs,
    int positionMs = 0,
    String title = '',
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<Subtitle> subtitles = const [],
    SmartSkipSession? session,
    bool metadataLoaded = false,
    bool metadataComplete = true,
    bool Function()? cancelled,
    void Function(List<SegmentItemModel>)? onUpdate,
    SmartSkipDataSource dataSource = const SmartSkipDataSource(),
  }) async {
    if (durationMs <= 0 || cancelled?.call() == true) return const [];
    final state = session ?? SmartSkipSession();
    final segmentCount = (durationMs / _danmakuSegmentMs).ceil();
    final window = math.max(0, positionMs) ~/ (_danmakuSegmentMs * 5);
    final firstSegment = math.max(1, window * 5);
    final lastSegment = math.min(firstSegment + 5, segmentCount);
    var chapterInput = chapters;
    var subtitleTracks = subtitles;
    var videoTitle = title;
    var videoDescription = description;
    List<SmartSkipCue> subtitleInput = const [];
    final danmakuInput = state.prepareWindow(firstSegment, lastSegment);
    List<SegmentItemModel> segments = const [];
    var inputComplete = metadataComplete;

    bool isCancelled() => cancelled?.call() == true;

    Future<void> update({bool complete = false}) async {
      if (isCancelled()) return;
      final detected = await detectRanges(
        durationMs: durationMs,
        title: videoTitle,
        description: videoDescription,
        chapters: chapterInput,
        subtitles: subtitleInput,
        danmaku: danmakuInput,
      );
      if (isCancelled()) return;
      final currentRanges = [
        for (final range in detected)
          SegmentItemModel.fromSmartSkip(
            cid: cid,
            durationMs: durationMs,
            startMs: range.startMs,
            endMs: range.endMs,
            autoEligible: range.autoEligible,
          ),
      ];
      segments = state.publish(window, currentRanges, complete: complete);
      if (!complete) {
        segments = [
          for (final item in segments)
            SegmentItemModel.fromNormalizedJson(item.toJson())
              ..autoEligible = false,
        ];
      }
      onUpdate?.call(segments);
    }

    if (!metadataLoaded) {
      try {
        final metadata =
            state._metadata ??
            await dataSource
                .loadMetadata(
                  aid: aid,
                  bvid: bvid,
                  cid: cid,
                  cancelled: isCancelled,
                )
                .timeout(_requestTimeout);
        if (isCancelled()) return const [];
        if (metadata.complete) state._metadata = metadata;
        inputComplete = inputComplete && metadata.complete;
        chapterInput = metadata.chapters;
        subtitleTracks = metadata.subtitles;
        if (videoTitle.isEmpty) videoTitle = metadata.title;
        if (videoDescription.isEmpty) videoDescription = metadata.description;
      } catch (_) {
        inputComplete = false;
        // Chapters passed by the caller and danmaku remain usable.
      }
    }
    if (isCancelled()) return const [];

    final track = selectSubtitle(subtitleTracks);
    if (track != null) {
      try {
        subtitleInput = await dataSource
            .loadSubtitle(track)
            .timeout(_requestTimeout);
        if (isCancelled()) return const [];
      } catch (_) {
        inputComplete = false;
        // A missing subtitle does not prevent chapter/danmaku detection.
      }
    }

    final pendingSegments = [
      for (var index = firstSegment; index <= lastSegment; index++)
        if (!state.hasSegment(index)) index,
    ];
    for (
      var start = 0;
      start < pendingSegments.length && !isCancelled();
      start += 2
    ) {
      final indices = pendingSegments.skip(start).take(2).toList();
      var failed = false;
      final batch = await Future.wait([
        for (final index in indices)
          dataSource
              .loadDanmaku(cid: cid, segmentIndex: index)
              .timeout(_requestTimeout)
              .then((cues) => (index: index, cues: cues, success: true))
              .catchError((Object _) {
                failed = true;
                return (index: index, cues: <SmartSkipCue>[], success: false);
              }),
      ]);
      if (isCancelled()) return const [];
      for (final result in batch) {
        if (result.success) {
          state.addSegment(result.index, result.cues);
          danmakuInput.addAll(result.cues);
        }
      }
      // Stop after an unavailable segment instead of repeatedly hitting a block.
      if (failed) {
        inputComplete = false;
        break;
      }
    }
    if (isCancelled()) return const [];
    await update(complete: inputComplete);
    return segments;
  }

  static List<SmartSkipCue> parseSubtitleBody(dynamic data) {
    if (data is! Map || data['body'] is! List) return const [];
    return [
      for (final line in data['body'] as List)
        if (line is Map &&
            line['from'] is num &&
            line['to'] is num &&
            (line['from'] as num).isFinite &&
            (line['to'] as num).isFinite &&
            (line['from'] as num) >= 0 &&
            (line['to'] as num) > (line['from'] as num) &&
            line['content'] is String)
          SmartSkipCue(
            startMs: ((line['from'] as num) * 1000).round(),
            endMs: ((line['to'] as num) * 1000).round(),
            text: line['content'] as String,
          ),
    ];
  }

  static Future<List<SmartSkipRange>> detectRanges({
    required int durationMs,
    String title = '',
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<SmartSkipCue> subtitles = const [],
    List<SmartSkipCue> danmaku = const [],
  }) => compute(_runDetector, (
    durationMs: durationMs,
    title: title,
    description: description,
    chapters: chapters,
    subtitles: subtitles,
    danmaku: danmaku,
  ));

  static Subtitle? selectSubtitle(List<Subtitle> tracks) {
    final ordered = tracks.indexed.toList()
      ..sort(
        (a, b) =>
            (a.$2.sourceIndex ?? a.$1).compareTo(b.$2.sourceIndex ?? b.$1),
      );
    for (final (_, track) in ordered) {
      if (track.lan == 'zh-CN' || track.lan == 'ai-zh') return track;
    }
    return ordered.firstOrNull?.$2;
  }
}

List<SmartSkipRange> _runDetector(
  ({
    int durationMs,
    String title,
    String description,
    List<SmartSkipCue> chapters,
    List<SmartSkipCue> subtitles,
    List<SmartSkipCue> danmaku,
  })
  inputs,
) => SmartSkipDetector.detect(
  durationMs: inputs.durationMs,
  title: inputs.title,
  description: inputs.description,
  chapters: inputs.chapters,
  subtitles: inputs.subtitles,
  danmaku: inputs.danmaku,
);
