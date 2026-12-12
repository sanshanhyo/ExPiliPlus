import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Only visible following-list data is accepted. A missing or incomplete list
/// cannot establish that an author does not follow one of the selected UIDs.
class VisibleFollowingPage {
  const VisibleFollowingPage(this.mids, {this.total});

  final List<int> mids;
  final int? total;
}

class FollowedUploaderScope {
  const FollowedUploaderScope({required this.account, required this.targets});

  /// The active account object, or null while signed out.
  final Object? account;
  final Set<int> targets;
}

typedef VisibleFollowingRequest = Future<VisibleFollowingPage?> Function(
  int authorMid,
  int page,
  CancelToken cancelToken,
);

/// Bounded checks shared by loading pages and mounted comments. Unknown
/// authors remain visible once the short page preparation deadline expires.
class FollowedUploaderFilter {
  FollowedUploaderFilter({
    required this.scope,
    required this.fetch,
    DateTime Function()? now,
    this.maxConcurrent = 2,
    this.maxPending = 32,
    this.maxRequestsPerMinute = 40,
    this.maxCacheEntries = 512,
    this.requestTimeout = const Duration(seconds: 2),
    this.cacheTtl = const Duration(minutes: 30),
    this.unknownTtl = const Duration(seconds: 30),
  }) : now = now ?? DateTime.now,
       assert(maxConcurrent > 0),
       assert(maxPending >= maxConcurrent),
       assert(maxRequestsPerMinute > 0),
       assert(maxCacheEntries > 0);

  static const pageSize = 50;
  static const maxPages = 2;

  final FollowedUploaderScope Function() scope;
  final VisibleFollowingRequest fetch;
  final DateTime Function() now;
  final int maxConcurrent;
  final int maxPending;
  final int maxRequestsPerMinute;
  final int maxCacheEntries;
  final Duration requestTimeout;
  final Duration cacheTtl;
  final Duration unknownTtl;

  final _changes = StreamController<int?>.broadcast(sync: true);
  final _cache = <int, _CachedMatch>{};
  final _pending = <int, _AuthorCheck>{};
  final _queue = Queue<_AuthorCheck>();
  final _observers = <int, int>{};
  final _requests = Queue<DateTime>();
  FollowedUploaderScope? _scope;
  int _generation = 0;
  int _active = 0;
  bool _disposed = false;

  /// null denotes an account or settings change, otherwise the changed author.
  Stream<int?> get changes => _changes.stream;

  bool get enabled => _syncScope();

  int get scopeVersion {
    _syncScope();
    return _generation;
  }

  bool isHidden(int mid) {
    if (!_syncScope() || mid <= 0) return false;
    final cached = _cached(mid);
    return cached?.matched == true;
  }

  bool hasCachedResult(int mid) =>
      !_syncScope() || mid <= 0 || _cached(mid) != null;

  /// Use one short deadline for a page, never one deadline per author. Checks
  /// beyond this deadline can still populate the shared cache in the background.
  Future<void> prepare(
    Iterable<int> authors, {
    Duration wait = const Duration(milliseconds: 250),
    int maxAuthors = 8,
  }) async {
    if (!_syncScope()) return;
    final mids = authors
        .where((mid) => mid > 0)
        .toSet()
        .take(maxAuthors)
        .toList();
    if (mids.isEmpty || mids.every((mid) => _cached(mid) != null)) return;
    observe(mids);
    final pending = [
      for (final mid in mids)
        if (_pending[mid] case final check?) check.done.future,
    ];
    final completed = Future.wait(pending)
        .then<void>((_) {})
        .whenComplete(() => unobserve(mids));
    if (pending.isEmpty) {
      await completed;
    } else {
      final deadline = Completer<void>();
      final timer = Timer(wait, deadline.complete);
      try {
        await Future.any<void>([completed, deadline.future]);
      } finally {
        timer.cancel();
      }
    }
  }

  /// Register only authors currently rendered, including inline reply previews.
  /// Repeated authors and overlapping pages share one request.
  void observe(Iterable<int> authors) {
    final mids = authors.toSet()..removeWhere((mid) => mid <= 0);
    for (final mid in mids) {
      _observers[mid] = (_observers[mid] ?? 0) + 1;
    }
    recheck(mids);
  }

  /// Reconsider the same mounted authors on an explicit page refresh, without
  /// adding observer references or bypassing cache TTL and network budgets.
  void recheck(Iterable<int> authors) {
    if (!_syncScope()) return;
    _enqueue(authors);
    _pump();
  }

  void unobserve(Iterable<int> authors) {
    for (final mid in authors.toSet()) {
      final count = _observers[mid];
      if (count == null) continue;
      if (count > 1) {
        _observers[mid] = count - 1;
      } else {
        _observers.remove(mid);
        final pending = _pending.remove(mid);
        if (pending != null) {
          pending.token.cancel('Comment is no longer visible');
          _queue.remove(pending);
          if (!pending.done.isCompleted) pending.done.complete();
        }
      }
    }
  }

  /// Called when the selected UIDs or active account changes.
  void refresh() {
    if (!_syncScope()) return;
    _enqueue(_observers.keys);
    _pump();
  }

  void _enqueue(Iterable<int> mids) {
    for (final mid in mids) {
      if (_cached(mid) != null || _pending.containsKey(mid)) continue;
      if (_pending.length >= maxPending) break;
      final check = _AuthorCheck(mid, _generation);
      _pending[mid] = check;
      _queue.add(check);
    }
  }

  _CachedMatch? _cached(int mid) {
    final cached = _cache.remove(mid);
    if (cached == null || !cached.expiresAt.isAfter(now())) return null;
    _cache[mid] = cached;
    return cached;
  }

  bool _syncScope() {
    if (_disposed) return false;
    final next = scope();
    final previous = _scope;
    if (previous == null ||
        !identical(previous.account, next.account) ||
        !setEquals(previous.targets, next.targets)) {
      _generation++;
      _scope = next;
      _cache.clear();
      for (final check in _pending.values) {
        check.token.cancel('Comment filter settings changed');
        if (!check.done.isCompleted) check.done.complete();
      }
      _pending.clear();
      _queue.clear();
      // Never notify listeners synchronously from a row's build.
      scheduleMicrotask(() {
        if (!_disposed) _changes.add(null);
      });
    }
    return next.account != null && next.targets.isNotEmpty;
  }

  void _pump() {
    if (!_syncScope()) return;
    while (_active < maxConcurrent && _queue.isNotEmpty) {
      final check = _queue.removeFirst();
      if (!_current(check)) continue;
      _active++;
      unawaited(_run(check));
    }
  }

  bool _current(_AuthorCheck check) =>
      !_disposed &&
      check.generation == _generation &&
      identical(_pending[check.mid], check) &&
      !check.token.isCancelled;

  bool _takeRequestBudget() {
    final cutoff = now().subtract(const Duration(minutes: 1));
    while (_requests.isNotEmpty && !_requests.first.isAfter(cutoff)) {
      _requests.removeFirst();
    }
    if (_requests.length >= maxRequestsPerMinute) return false;
    _requests.add(now());
    return true;
  }

  Future<void> _run(_AuthorCheck check) async {
    bool? matched;
    try {
      var received = 0;
      for (var page = 1; page <= maxPages; page++) {
        if (!_syncScope() || !_current(check) || !_takeRequestBudget()) return;
        final timer = Timer(requestTimeout, () {
          check.timedOut = true;
          check.token.cancel('Visible following lookup timed out');
        });
        VisibleFollowingPage? result;
        try {
          // Keep the concurrency slot until the transport actually exits.
          result = await fetch(check.mid, page, check.token);
        } finally {
          timer.cancel();
        }
        if (!_syncScope() || !_current(check) || result == null) return;
        if (result.mids.any(_scope!.targets.contains)) {
          matched = true;
          return;
        }
        received += result.mids.length;
        final total = result.total;
        if (total != null && total >= 0 && received >= total) {
          matched = false;
          return;
        }
        if (result.mids.length < pageSize) return;
      }
    } catch (_) {
      // Privacy, authentication, rate limits and transport failures are unknown.
    } finally {
      if (_syncScope() && _current(check)) {
        _pending.remove(check.mid);
        _cache[check.mid] = _CachedMatch(
          matched,
          now().add(matched == null ? unknownTtl : cacheTtl),
        );
        while (_cache.length > maxCacheEntries) {
          _cache.remove(_cache.keys.first);
        }
        if (matched == true) _changes.add(check.mid);
      } else if (identical(_pending[check.mid], check)) {
        _pending.remove(check.mid);
        if (check.timedOut) {
          _cache[check.mid] = _CachedMatch(null, now().add(unknownTtl));
        }
      }
      if (!check.done.isCompleted) check.done.complete();
      _active--;
      _pump();
    }
  }

  void dispose() {
    _disposed = true;
    for (final check in _pending.values) {
      check.token.cancel('Comment filter disposed');
      if (!check.done.isCompleted) check.done.complete();
    }
    _pending.clear();
    _queue.clear();
    _observers.clear();
    unawaited(_changes.close());
  }
}

class _AuthorCheck {
  _AuthorCheck(this.mid, this.generation);

  final int mid;
  final int generation;
  final token = CancelToken();
  final done = Completer<void>();
  bool timedOut = false;
}

class _CachedMatch {
  const _CachedMatch(this.matched, this.expiresAt);

  final bool? matched;
  final DateTime expiresAt;
}
