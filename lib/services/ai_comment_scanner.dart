import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/services/ai_comment_filter_settings.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_model.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';

/// A snapshot also invalidates work when a switch is changed and changed back.
@immutable
class AiCommentScanOptions {
  const AiCommentScanOptions({
    required this.enabled,
    required this.threshold,
    required this.scanReplies,
    required this.revision,
  });

  final bool enabled;
  final double threshold;
  final bool scanReplies;
  final int revision;
}

class AiCommentScanner {
  AiCommentScanner({
    required this.options,
    required this.available,
    required this.scores,
    this.prepare,
    this.persistCount,
    int initialCount = 0,
  }) : _hiddenCount = ValueNotifier(initialCount);

  static const hiddenCountKey = 'aiCommentHiddenCount';
  static const batchSize = 32;
  static const _cacheLimit = 512;
  static const _countedLimit = 4096;

  static final instance = AiCommentScanner(
    options: () => AiCommentScanOptions(
      enabled: AiCommentFilterSettings.enabled,
      threshold: AiCommentFilterSettings.threshold,
      scanReplies: AiCommentFilterSettings.scanReplies,
      revision: AiCommentFilterSettings.revision.value,
    ),
    available: () => OjinjinNanoModel.instance.isAvailable,
    prepare: OjinjinNanoModel.instance.refresh,
    scores: OjinjinNano.scores,
    initialCount: _initialCount(),
    persistCount: (count) => GStorage.setting.put(hiddenCountKey, count),
  );

  static int _initialCount() {
    final value = GStorage.setting.get(hiddenCountKey, defaultValue: 0);
    return value is int && value >= 0 ? value : 0;
  }

  final AiCommentScanOptions Function() options;
  final bool Function() available;
  final Future<List<double>> Function(List<String>) scores;
  final Future<void> Function()? prepare;
  final Future<void> Function(int)? persistCount;
  final ValueNotifier<int> _hiddenCount;
  final _cache = <String, double>{};
  final _counted = <String>{};
  Future<void> _tail = Future<void>.value();
  Future<void> _countWrites = Future<void>.value();

  ValueListenable<int> get hiddenCount => _hiddenCount;

  /// Runs before the fetched page is published, never from a row's build.
  /// AI-only empty pages keep the original cursor and do not fetch more pages.
  Future<void> filterMain(
    MainListReply response, {
    bool Function()? isCurrent,
  }) => _enqueue(isCurrent, () async {
    final roots = <ReplyInfo>[
      if (response.hasUpTop()) response.upTop,
      ...response.replies,
    ];
    final hidden = await _findHidden(
      roots,
      nested: false,
      isCurrent: isCurrent,
    );
    if (hidden == null ||
        isCurrent?.call() == false ||
        !_current(hidden.options)) {
      return;
    }
    if (response.hasUpTop() && hidden.ids.contains(response.upTop.id)) {
      response.clearUpTop();
    }
    response.replies.removeWhere((reply) => hidden.ids.contains(reply.id));
    _removeChildren(roots, hidden.ids);
    _record(hidden.identities);
  });

  /// The detail root remains structural data for the thread, but its header
  /// can be omitted independently of whether scanning child replies is enabled.
  Future<bool> filterDetail(
    ReplyInfo root, {
    Map<Int64, ReplyInfo>? removed,
    bool Function()? isCurrent,
  }) async {
    var rootHidden = false;
    await _enqueue(isCurrent, () async {
      final hidden = await _findHidden(
        [root],
        nested: false,
        isCurrent: isCurrent,
      );
      if (hidden == null ||
          isCurrent?.call() == false ||
          !_current(hidden.options)) {
        return;
      }
      rootHidden = hidden.ids.contains(root.id);
      _removeChildren([root], hidden.ids, removed: removed);
      _record(hidden.identities);
    });
    return rootHidden;
  }

  Future<void> filterReplies(
    List<ReplyInfo> replies, {
    required bool nested,
    Map<Int64, ReplyInfo>? removed,
    bool Function()? isCurrent,
  }) => _enqueue(isCurrent, () async {
    final hidden = await _findHidden(
      replies,
      nested: nested,
      isCurrent: isCurrent,
    );
    if (hidden == null ||
        isCurrent?.call() == false ||
        !_current(hidden.options)) {
      return;
    }
    replies.removeWhere((reply) {
      if (!hidden.ids.contains(reply.id)) return false;
      removed?[reply.id] = reply;
      return true;
    });
    _removeChildren(replies, hidden.ids, removed: removed);
    _record(hidden.identities);
  });

  // A native batch cannot be interrupted safely. Discard queued work before
  // touching the model, and stop active pages between batches instead.
  Future<void> _enqueue(
    bool Function()? isCurrent,
    Future<void> Function() action,
  ) {
    if (isCurrent?.call() == false || !options().enabled) return Future.value();
    final result = _tail.then<void>((_) {
      if (isCurrent?.call() != false) return action();
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<_ScanResult?> _findHidden(
    List<ReplyInfo> roots, {
    required bool nested,
    required bool Function()? isCurrent,
  }) async {
    final snapshot = options();
    if (!snapshot.enabled || (nested && !snapshot.scanReplies)) return null;
    try {
      await prepare?.call();
      if (isCurrent?.call() == false || !_current(snapshot)) return null;
      final comments = <ReplyInfo>[];
      void collect(ReplyInfo reply) {
        if (reply.content.message.trim().isNotEmpty) comments.add(reply);
        if (snapshot.scanReplies) {
          for (final child in reply.replies) {
            collect(child);
          }
        }
      }

      for (final root in roots) {
        collect(root);
      }

      final keys = <String, String>{};
      final commentKeys = <String>[];
      for (final reply in comments) {
        final text = reply.content.message;
        final key = sha256.convert(utf8.encode(text)).toString();
        commentKeys.add(key);
        if (!_cache.containsKey(key)) keys[key] = text;
      }
      final pending = keys.entries.toList(growable: false);
      final newScores = <String, double>{};
      for (var start = 0; start < pending.length; start += batchSize) {
        if (isCurrent?.call() == false || !_current(snapshot)) return null;
        final end = (start + batchSize).clamp(0, pending.length);
        final batch = pending.sublist(start, end);
        final values = await scores([for (final entry in batch) entry.value]);
        if (isCurrent?.call() == false ||
            values.length != batch.length ||
            values.any((value) => !value.isFinite || value < 0 || value > 1)) {
          return null;
        }
        for (var index = 0; index < batch.length; index++) {
          newScores[batch[index].key] = values[index];
        }
        // Give page gestures and frame callbacks a turn between native batches.
        await Future<void>.delayed(Duration.zero);
      }
      if (isCurrent?.call() == false || !_current(snapshot)) return null;
      final hidden = <Int64>{};
      final identities = <String>[];
      for (var index = 0; index < comments.length; index++) {
        final reply = comments[index];
        final key = commentKeys[index];
        final score = newScores[key] ?? _cache[key];
        if (score != null && score > snapshot.threshold) {
          hidden.add(reply.id);
          // Only IDs and hashes are retained for bounded session de-duplication.
          final identity = '${reply.type}:${reply.oid}:${reply.id}:$key';
          identities.add(identity);
        }
      }
      for (final entry in newScores.entries) {
        _cache.remove(entry.key);
        _cache[entry.key] = entry.value;
        if (_cache.length > _cacheLimit) _cache.remove(_cache.keys.first);
      }
      return _ScanResult(hidden, identities, snapshot);
    } catch (_) {
      // Model/download/native failures leave all original comments available.
      return null;
    }
  }

  void _record(List<String> identities) {
    var added = 0;
    for (final identity in identities) {
      if (_counted.add(identity)) added++;
      if (_counted.length > _countedLimit) _counted.remove(_counted.first);
    }
    if (added == 0) return;
    _hiddenCount.value += added;
    final count = _hiddenCount.value;
    // Serialize writes independently so storage cannot delay publishing a page.
    _countWrites = _countWrites.then((_) async {
      try {
        await persistCount?.call(count);
      } catch (_) {
        // Statistics persistence must not fail a fetched comments page.
      }
    });
  }

  bool _current(AiCommentScanOptions snapshot) {
    final current = options();
    return available() &&
        current.enabled &&
        current.revision == snapshot.revision &&
        current.threshold == snapshot.threshold &&
        current.scanReplies == snapshot.scanReplies;
  }

  static void _removeChildren(
    List<ReplyInfo> replies,
    Set<Int64> hidden, {
    Map<Int64, ReplyInfo>? removed,
  }) {
    for (final reply in replies) {
      reply.replies.removeWhere((child) {
        if (!hidden.contains(child.id)) return false;
        removed?[child.id] = child;
        return true;
      });
      _removeChildren(reply.replies, hidden, removed: removed);
    }
  }
}

class _ScanResult {
  const _ScanResult(this.ids, this.identities, this.options);
  final Set<Int64> ids;
  final List<String> identities;
  final AiCommentScanOptions options;
}
