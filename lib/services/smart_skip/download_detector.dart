import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:path/path.dart' as path;
import 'package:protobuf/protobuf.dart' show InvalidProtocolBufferException;

/// Runs detection exclusively against metadata saved with the download.
abstract final class SmartSkipDownloadDetector {
  static Future<List<SegmentItemModel>> detect(
    BiliDownloadEntryInfo entry,
  ) async {
    if (entry.pageData == null) return entry.segments ?? [];

    final subtitles = <SmartSkipCue>[];
    final tracks = [...?entry.subtitles]..sort();
    for (final track in tracks) {
      final file = File(track.toPath(entry.entryDirPath));
      if (!file.existsSync()) continue;
      try {
        final data = jsonDecode(await file.readAsString());
        final body = data is Map ? data['body'] : null;
        if (body is! List) continue;
        for (final cue in body) {
          if (cue is! Map) continue;
          final from = cue['from'];
          final to = cue['to'];
          final content = cue['content'];
          if (from is! num ||
              to is! num ||
              !from.isFinite ||
              !to.isFinite ||
              content is! String ||
              from < 0 ||
              to <= from) {
            continue;
          }
          subtitles.add(
            SmartSkipCue(
              startMs: (from * 1000).round(),
              endMs: (to * 1000).round(),
              text: content,
            ),
          );
        }
        if (subtitles.isNotEmpty) break;
      } on FormatException {
        continue;
      } on FileSystemException {
        continue;
      }
    }

    final danmaku = <SmartSkipCue>[];
    final danmakuFile = File(
      path.join(entry.entryDirPath, PathUtils.danmakuName),
    );
    if (danmakuFile.existsSync()) {
      try {
        final reply = DmSegMobileReply.fromBuffer(
          await danmakuFile.readAsBytes(),
        );
        danmaku.addAll(
          reply.elems.map(
            (item) => SmartSkipCue(
              startMs: item.progress,
              text: item.content,
            ),
          ),
        );
      } on FileSystemException {
        // Chapters and subtitles can still provide usable evidence.
      } on InvalidProtocolBufferException {
        // An incomplete old danmaku file must not prevent local detection.
      }
    }

    return SmartSkipDetector.detect(
          durationMs: entry.totalTimeMilli,
          description: entry.description,
          chapters: [
            for (final point in entry.viewPoints ?? [])
              if (point.type == 2 &&
                  point.from != null &&
                  point.content != null)
                SmartSkipCue(
                  startMs: point.from! * 1000,
                  endMs: point.to == null ? null : point.to! * 1000,
                  text: point.content!,
                ),
          ],
          subtitles: subtitles,
          danmaku: danmaku,
        )
        .map(
          (range) => SegmentItemModel.fromSmartSkip(
            cid: entry.cid,
            durationMs: entry.totalTimeMilli,
            startMs: range.startMs,
            endMs: range.endMs,
            autoEligible: range.autoEligible,
          ),
        )
        .toList();
  }
}
