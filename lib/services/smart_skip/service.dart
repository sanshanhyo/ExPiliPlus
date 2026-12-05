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
import 'package:ex_piliplus/services/smart_skip/detector.dart';

class SmartSkipMetadata {
  const SmartSkipMetadata({
    this.chapters = const [],
    this.subtitles = const [],
  });

  final List<SmartSkipCue> chapters;
  final List<Subtitle> subtitles;
}

/// Supplies the Bilibili inputs separately from the local detector.
class SmartSkipDataSource {
  const SmartSkipDataSource();

  Future<SmartSkipMetadata> loadMetadata({
    required int aid,
    required String bvid,
    required int cid,
  }) async {
    final result = await VideoHttp.playInfo(bvid: bvid, cid: cid);
    final chapters = <SmartSkipCue>[];
    List<Subtitle> subtitles = const [];
    if (result case Success(:final response)) {
      chapters.addAll([
        for (final point in response.viewPoints ?? [])
          if (point.type == 2 && point.from != null && point.content != null)
            SmartSkipCue(
              startMs: point.from! * 1000,
              endMs: point.to == null ? null : point.to! * 1000,
              text: point.content!,
            ),
      ]);
      subtitles = response.subtitle?.subtitles ?? const [];
    }
    if (subtitles.isEmpty) {
      final result = await DmGrpc.dmView(aid, cid);
      if (result case Success(:final response)) {
        subtitles = DmGrpc.dmViewToSubtitle(response) ?? const [];
      }
    }
    return SmartSkipMetadata(chapters: chapters, subtitles: subtitles);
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
    if (data is! Map || data['body'] is! List) return const [];
    return [
      for (final line in data['body'] as List)
        if (line is Map &&
            line['from'] is num &&
            line['to'] is num &&
            (line['from'] as num).isFinite &&
            (line['to'] as num).isFinite &&
            line['content'] is String)
          SmartSkipCue(
            startMs: ((line['from'] as num) * 1000).round(),
            endMs: ((line['to'] as num) * 1000).round(),
            text: line['content'] as String,
          ),
    ];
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

  static Future<List<SmartSkipCue>> subtitleCues(Subtitle subtitle) {
    final url = subtitle.subtitleUrl;
    if (url == null || url.isEmpty) return Future.value(const []);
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

  /// Publishes chapter/subtitle results before scanning danmaku in pairs.
  /// A caller changing media cancels further scheduling through [cancelled].
  static Future<List<SegmentItemModel>> detectVideo({
    required int aid,
    required String bvid,
    required int cid,
    required int durationMs,
    int positionMs = 0,
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<Subtitle> subtitles = const [],
    List<SmartSkipCue> danmaku = const [],
    Set<int>? scannedDanmakuSegments,
    bool metadataLoaded = false,
    bool Function()? cancelled,
    void Function(List<SegmentItemModel>)? onUpdate,
    void Function(int index, List<SmartSkipCue> cues)? onDanmakuSegment,
    SmartSkipDataSource dataSource = const SmartSkipDataSource(),
  }) async {
    if (durationMs <= 0 || cancelled?.call() == true) return const [];
    var chapterInput = chapters;
    var subtitleTracks = subtitles;
    List<SmartSkipCue> subtitleInput = const [];
    final danmakuInput = [...danmaku];
    List<SegmentItemModel> segments = const [];
    String? previousSignature;

    bool isCancelled() => cancelled?.call() == true;

    void update() {
      if (isCancelled()) return;
      final detected = SmartSkipDetector.detect(
        durationMs: durationMs,
        description: description,
        chapters: chapterInput,
        subtitles: subtitleInput,
        danmaku: danmakuInput,
      );
      segments = [
        for (final range in detected)
          SegmentItemModel.fromSmartSkip(
            cid: cid,
            durationMs: durationMs,
            startMs: range.startMs,
            endMs: range.endMs,
            autoEligible: range.autoEligible,
          ),
      ];
      final signature = segments
          .map((item) => '${item.uuid}:${item.autoEligible}')
          .join(',');
      if (signature != previousSignature) {
        previousSignature = signature;
        onUpdate?.call(segments);
      }
    }

    update();
    if (!metadataLoaded) {
      try {
        final metadata = await dataSource
            .loadMetadata(aid: aid, bvid: bvid, cid: cid)
            .timeout(_requestTimeout);
        if (isCancelled()) return const [];
        chapterInput = metadata.chapters;
        subtitleTracks = metadata.subtitles;
        update();
      } catch (_) {
        // Chapters passed by the caller and danmaku remain usable.
      }
    }
    if (isCancelled()) return const [];

    final orderedTracks = subtitleTracks.toList()..sort();
    if (orderedTracks.isNotEmpty) {
      try {
        subtitleInput = await dataSource
            .loadSubtitle(orderedTracks.first)
            .timeout(_requestTimeout);
        if (isCancelled()) return const [];
        update();
      } catch (_) {
        // A missing subtitle does not prevent chapter/danmaku detection.
      }
    }

    final segmentCount = (durationMs / _danmakuSegmentMs).ceil();
    final window = math.max(0, positionMs) ~/ (_danmakuSegmentMs * 5);
    final firstSegment = math.max(1, window * 5);
    final lastSegment = math.min(firstSegment + 5, segmentCount);
    final pendingSegments = [
      for (var index = firstSegment; index <= lastSegment; index++)
        if (scannedDanmakuSegments?.contains(index) != true) index,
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
          final evidence = result.cues
              .where((cue) => SmartSkipDetector.isDanmakuEvidence(cue.text))
              .toList();
          danmakuInput.addAll(evidence);
          scannedDanmakuSegments?.add(result.index);
          onDanmakuSegment?.call(result.index, evidence);
        }
      }
      update();
      // Stop after an unavailable segment instead of repeatedly hitting a block.
      if (failed) break;
    }
    return isCancelled() ? const [] : segments;
  }
}
