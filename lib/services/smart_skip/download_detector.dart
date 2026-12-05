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
  static Future<List<SegmentItemModel>> detect(
    BiliDownloadEntryInfo entry,
  ) async {
    if (entry.pageData == null) return entry.segments ?? [];
    final track = SmartSkipService.selectSubtitle(entry.subtitles ?? const []);
    return compute(_detectDownload, (
      cid: entry.cid,
      durationMs: entry.totalTimeMilli,
      title: entry.title,
      description: entry.description,
      subtitlePath: track?.toPath(entry.entryDirPath),
      danmakuPath: path.join(entry.entryDirPath, PathUtils.danmakuName),
      chapters: [
        for (final point in entry.viewPoints ?? [])
          if (point.from != null && point.to != null && point.content != null)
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
  })
  input,
) {
  var subtitles = <SmartSkipCue>[];
  if (input.subtitlePath case final subtitlePath?) {
    try {
      final file = File(subtitlePath);
      if (file.existsSync()) {
        subtitles = SmartSkipService.parseSubtitleBody(
          jsonDecode(file.readAsStringSync()),
        );
      }
    } on FormatException {
      // Chapters and danmaku remain usable with an incomplete subtitle.
    } on FileSystemException {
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
    }
  } on FileSystemException {
    // Chapters and subtitles can still provide evidence.
  } on InvalidProtocolBufferException {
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
        autoEligible: range.autoEligible,
      ),
  ];
}
