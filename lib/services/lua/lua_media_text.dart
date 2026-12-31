import 'dart:math' as math;

import 'package:yuri/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/smart_skip/detector.dart';

/// Process remote, public text only. A script may remove a line or change its
/// text, never its timing, attribution, click target, or renderer options.
final class LuaMediaText {
  LuaMediaText(this.service);

  final LuaService service;
  static const batchSize = 96;
  static const _wholeBudget = Duration(seconds: 2);

  Future<List<DanmakuElem>> filter(
    List<DanmakuElem> entries,
    bool Function() current,
  ) => _batches<DanmakuElem>(
    'danmaku',
    entries,
    current,
    (entry) {
      // Advanced danmaku are encoded commands, not ordinary text.
      if (entry.mode >= 7 || entry.content.length > 512) return null;
      return {
        'text': entry.content,
        'time': entry.progress,
        'type': entry.mode,
        'color': entry.color,
      };
    },
    (entry, result) => result == false ? null : entry,
    (result) => result is bool,
  );

  /// Null cancels a retired track. An empty string hides a valid track.
  /// A script may disable itself during processing or while encoding VTT.
  Future<String?> encodeTrack(
    List<SmartSkipCue> original,
    int revision,
    bool Function() current,
    Future<String> Function(List<SmartSkipCue>) encode,
  ) async {
    if (!current()) return null;
    final selected = revision == service.revision
        ? await transform(original, current)
        : original;
    if (!current()) return null;
    if (revision == service.revision) {
      if (selected.isEmpty) return '';
      final result = await encode(selected);
      if (!current()) return null;
      if (revision == service.revision || identical(selected, original)) {
        return result;
      }
    }
    final fallback = await encode(original);
    return current() ? fallback : null;
  }

  Future<List<SmartSkipCue>> transform(
    List<SmartSkipCue> entries,
    bool Function() current,
  ) => _batches<SmartSkipCue>(
    'subtitle',
    entries,
    current,
    (entry) => entry.text.length > 512
        ? null
        : {
            'text': entry.text,
            'start': entry.startMs,
            'end': entry.endMs ?? entry.startMs,
          },
    (entry, result) {
      final text = result as String;
      if (text == entry.text) return entry;
      if (text.trim().isEmpty) return null;
      if (!_safeText(text)) return entry;
      return SmartSkipCue(
        startMs: entry.startMs,
        endMs: entry.endMs,
        text: text.trim(),
      );
    },
    (result) => result is String,
  );

  // Only plain cue text is allowed. In particular no new WebVTT timestamps,
  // tags, ASS overrides or extra cue separators may be injected.
  static final _reserved = RegExp(
    r'[<>\\{}\x00-\x09\x0b-\x1f\x7f\u2028-\u202e\u2066-\u2069]',
  );

  static bool _safeText(String text) =>
      text.length <= 512 &&
      !_reserved.hasMatch(text) &&
      text.indexOf('\n') == text.lastIndexOf('\n');

  Future<List<T>> _batches<T extends Object>(
    String hook,
    List<T> entries,
    bool Function() current,
    Map<String, Object>? Function(T) expose,
    T? Function(T, Object?) apply,
    bool Function(Object?) accepts,
  ) async {
    if (entries.isEmpty || !current()) return entries;
    final scripts = service.active(hook);
    if (scripts.isEmpty) return entries;
    final revision = service.revision;
    bool valid() => current() && service.revision == revision;
    final budget = Stopwatch()..start();
    var values = entries;
    for (final script in scripts) {
      final out = <T>[];
      for (var start = 0; start < values.length; start += batchSize) {
        if (!valid()) return entries;
        final remaining = _wholeBudget - budget.elapsed;
        if (remaining <= Duration.zero) return entries;
        final end = math.min(values.length, start + batchSize);
        final batch = values.sublist(start, end);
        final items = batch.map(expose).toList();
        final data = items.nonNulls.toList();
        if (data.isEmpty) {
          out.addAll(batch);
          continue;
        }
        final results = await service
            .call(script.id, hook, {
              'items': data,
            }, stillCurrent: valid)
            .timeout(remaining, onTimeout: () => null);
        if (!valid() ||
            results is! List ||
            results.length != data.length ||
            !results.every(accepts)) {
          return entries;
        }
        var at = 0;
        for (var i = 0; i < items.length; i++) {
          final original = batch[i];
          final next = items[i] == null
              ? original
              : apply(original, results[at++]);
          if (next != null) out.add(next);
        }
      }
      values = out;
    }
    return valid() ? values : entries;
  }
}
