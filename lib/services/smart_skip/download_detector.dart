import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:ex_piliplus/services/smart_skip/service.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:path/path.dart' as path;
import 'package:protobuf/protobuf.dart' show InvalidProtocolBufferException;

/// Reads downloaded inputs and performs detection in a background isolate.
abstract final class SmartSkipDownloadDetector {
  static Future<List<SegmentItemModel>> detectFallback(
    BiliDownloadEntryInfo entry, {
    bool Function()? cancelled,
    SmartSkipDataSource dataSource = const SmartSkipDataSource(),
  }) async {
    if (entry.pageData == null || cancelled?.call() == true) return const [];
    SmartSkipMetadata metadata;
    try {
      metadata = await dataSource
          .loadMetadata(
            aid: entry.avid,
            bvid: entry.bvid,
            cid: entry.cid,
            cancelled: cancelled,
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      metadata = const SmartSkipMetadata(complete: false);
    }
    if (cancelled?.call() == true) return const [];
    var complete =
        metadata.complete &&
        (entry.title.isNotEmpty || metadata.title.isNotEmpty);
    List<SmartSkipCue> subtitles = const [];
    final track = SmartSkipService.selectSubtitle(metadata.subtitles);
    if (track != null) {
      try {
        final saved = entry.subtitles
            ?.where((item) => item.id == track.id && item.lan == track.lan)
            .firstOrNull;
        if (saved == null ||
            !File(saved.toPath(entry.entryDirPath)).existsSync()) {
          subtitles = await dataSource
              .loadSubtitle(track)
              .timeout(const Duration(seconds: 10));
        }
      } catch (_) {
        complete = false;
      }
    }
    if (cancelled?.call() == true) return const [];
    final ranges = await detect(
      entry,
      metadata: metadata,
      fallbackSubtitles: subtitles,
      complete: complete,
    );
    return cancelled?.call() == true ? const [] : ranges;
  }

  static Future<List<SegmentItemModel>> detect(
    BiliDownloadEntryInfo entry, {
    SmartSkipMetadata? metadata,
    List<SmartSkipCue> fallbackSubtitles = const [],
    bool complete = true,
  }) async {
    if (entry.pageData == null) return entry.segments ?? [];
    final track = SmartSkipService.selectSubtitle(entry.subtitles ?? const []);
    return compute(_detectDownload, (
      cid: entry.cid,
      durationMs: entry.totalTimeMilli > 0
          ? entry.totalTimeMilli
          : metadata?.durationMs ?? 0,
      title: entry.title.isNotEmpty ? entry.title : metadata?.title ?? '',
      description: entry.description.isNotEmpty
          ? entry.description
          : metadata?.description ?? '',
      subtitlePath: track?.toPath(entry.entryDirPath),
      danmakuPath: path.join(entry.entryDirPath, PathUtils.danmakuName),
      fallbackSubtitles: fallbackSubtitles,
      complete:
          complete &&
          (entry.title.isNotEmpty || metadata?.title.isNotEmpty == true),
      chapters:
          metadata != null &&
              (metadata.chapters.isNotEmpty || metadata.complete)
          ? metadata.chapters
          : [
              for (final point in entry.viewPoints ?? [])
                if (point.from != null &&
                    point.to != null &&
                    point.content != null)
                  SmartSkipCue(
                    startMs: point.from! * 1000,
                    endMs: point.to! * 1000,
                    text: point.content!,
                  ),
            ],
    ));
  }
}

List<SegmentItemModel> _detectDownload(
  ({
    int cid,
    int durationMs,
    String title,
    String description,
    String? subtitlePath,
    String danmakuPath,
    List<SmartSkipCue> chapters,
    List<SmartSkipCue> fallbackSubtitles,
    bool complete,
  })
  input,
) {
  var subtitles = input.fallbackSubtitles;
  var complete = input.complete;
  if (input.subtitlePath case final subtitlePath?) {
    try {
      final file = File(subtitlePath);
      if (file.existsSync()) {
        subtitles = SmartSkipService.parseSubtitleBody(
          jsonDecode(file.readAsStringSync()),
        );
      } else if (input.fallbackSubtitles.isEmpty) {
        complete = false;
      }
    } on FormatException {
      if (input.fallbackSubtitles.isEmpty) complete = false;
      // Chapters and danmaku remain usable with an incomplete subtitle.
    } on FileSystemException {
      if (input.fallbackSubtitles.isEmpty) complete = false;
      // Chapters and danmaku remain usable with an unavailable subtitle.
    }
  }

  final danmaku = <SmartSkipCue>[];
  try {
    final file = File(input.danmakuPath);
    if (file.existsSync()) {
      final reply = DmSegMobileReply.fromBuffer(file.readAsBytesSync());
      danmaku.addAll([
        for (final item in reply.elems)
          SmartSkipCue(startMs: item.progress, text: item.content),
      ]);
    } else {
      complete = false;
    }
  } on FileSystemException {
    complete = false;
    // Chapters and subtitles can still provide evidence.
  } on InvalidProtocolBufferException {
    complete = false;
    // An incomplete old file must not prevent local detection.
  }

  return [
    for (final range in SmartSkipDetector.detect(
      durationMs: input.durationMs,
      title: input.title,
      description: input.description,
      chapters: input.chapters,
      subtitles: subtitles,
      danmaku: danmaku,
    ))
      SegmentItemModel.fromSmartSkip(
        cid: input.cid,
        durationMs: input.durationMs,
        startMs: range.startMs,
        endMs: range.endMs,
        autoEligible: complete && range.autoEligible,
      ),
  ];
}
