import 'dart:async';
import 'dart:collection';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/member.dart';
import 'package:dio/dio.dart';

typedef FollowerCountRequest = Future<Object?> Function(
  int mid,
  CancelToken cancelToken,
);

/// Looks up only the counts needed by the current recommendation requests.
/// Unknown counts are omitted, so a failed lookup never hides an uploader.
class UpFollowerLookup {
  UpFollowerLookup({
    FollowerCountRequest? fetch,
    DateTime Function()? now,
    this.batchTimeout = const Duration(seconds: 2),
    this.requestTimeout = const Duration(seconds: 2),
    this.cacheTtl = const Duration(minutes: 30),
    this.failureTtl = const Duration(seconds: 30),
    this.maxCacheEntries = 512,
    this.maxConcurrentRequests = 4,
    this.maxPendingRequests = 64,
  }) : _fetch = fetch ?? _fetchFollowerCount,
       _now = now ?? DateTime.now,
       assert(batchTimeout > Duration.zero),
       assert(requestTimeout > Duration.zero),
       assert(cacheTtl > Duration.zero),
       assert(failureTtl > Duration.zero),
       assert(maxCacheEntries > 0),
       assert(maxConcurrentRequests > 0),
       assert(maxPendingRequests >= maxConcurrentRequests);

  static final instance = UpFollowerLookup();

  final FollowerCountRequest _fetch;
  final DateTime Function() _now;
  final Duration batchTimeout;
  final Duration requestTimeout;
  final Duration cacheTtl;
  final Duration failureTtl;
  final int maxCacheEntries;
  final int maxConcurrentRequests;
  final int maxPendingRequests;

  final _cache = LinkedHashMap<int, _CachedFollowerCount>();
  final _pending = <int, _FollowerRequest>{};
  final _queue = Queue<_FollowerRequest>();
  int _activeRequests = 0;

  static Future<Object?> _fetchFollowerCount(
    int mid,
    CancelToken cancelToken,
  ) async {
    final result = await MemberHttp.memberStat(
      mid: mid,
      cancelToken: cancelToken,
    );
    return switch (result) {
      Success(:final response) => response['follower'],
      _ => null,
    };
  }

  /// Returns known nonnegative counts within one bounded page wait.
  ///
  /// Overlapping pages share a pending UID. At the deadline, work with no
  /// remaining callers is cancelled, including queued work that never started.
  Future<Map<int, int>> getFollowerCounts(
    Iterable<int> mids, {
    Duration? timeout,
  }) async {
    final result = <int, int>{};
    final waiting = <_FollowerRequest>[];
    final wait = timeout ?? batchTimeout;
    for (final mid in mids.toSet()) {
      if (mid <= 0) continue;
      final cached = _cache.remove(mid);
      if (cached != null && cached.expiresAt.isAfter(_now())) {
        _cache[mid] = cached;
        if (cached.count != null) result[mid] = cached.count!;
        continue;
      }
      if (wait <= Duration.zero) continue;
      var request = _pending[mid];
      if (request == null) {
        if (_pending.length >= maxPendingRequests) continue;
        request = _FollowerRequest(mid);
        _pending[mid] = request;
        _queue.add(request);
      }
      request.callers++;
      waiting.add(request);
    }
    if (waiting.isEmpty) return result;

    _pump();
    try {
      await Future.wait(waiting.map((request) => request.done.future)).timeout(
        wait,
        onTimeout: () => <int?>[],
      );
      for (final request in waiting) {
        final count = request.count;
        if (count != null) result[request.mid] = count;
      }
      return result;
    } finally {
      for (final request in waiting) {
        request.callers--;
        if (request.callers == 0 && !request.done.isCompleted) {
          request.cancelToken?.cancel('Recommendation lookup deadline reached');
          _complete(request, null, cache: request.started);
        }
      }
    }
  }

  void _pump() {
    while (_activeRequests < maxConcurrentRequests && _queue.isNotEmpty) {
      final request = _queue.removeFirst();
      request.started = true;
      _activeRequests++;
      unawaited(_run(request));
    }
  }

  Future<void> _run(_FollowerRequest request) async {
    final token = request.cancelToken = CancelToken();
    final timer = Timer(requestTimeout, () {
      token.cancel('Uploader statistics request timed out');
      _complete(request, null, cache: true);
    });
    try {
      final value = await _fetch(request.mid, token);
      _complete(
        request,
        value is int && value >= 0 ? value : null,
        cache: true,
      );
    } catch (_) {
      _complete(request, null, cache: true);
    } finally {
      timer.cancel();
      // Cancellation may complete the page before the actual transport exits.
      // Hold this slot until then, so repeated timeouts cannot grow requests.
      _activeRequests--;
      _pump();
    }
  }

  void _complete(_FollowerRequest request, int? count, {required bool cache}) {
    if (request.done.isCompleted) return;
    request.count = count;
    if (identical(_pending[request.mid], request)) {
      _pending.remove(request.mid);
    }
    if (!request.started) _queue.remove(request);
    if (cache) {
      _cache.remove(request.mid);
      _cache[request.mid] = _CachedFollowerCount(
        count,
        _now().add(count == null ? failureTtl : cacheTtl),
      );
      while (_cache.length > maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
    }
    request.done.complete(count);
  }
}

class _FollowerRequest {
  _FollowerRequest(this.mid);

  final int mid;
  final done = Completer<int?>();
  CancelToken? cancelToken;
  int callers = 0;
  int? count;
  bool started = false;
}

class _CachedFollowerCount {
  const _CachedFollowerCount(this.count, this.expiresAt);

  final int? count;
  final DateTime expiresAt;
}
