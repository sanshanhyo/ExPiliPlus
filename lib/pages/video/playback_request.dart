import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;

/// Keeps a duplicate request waiting for the same result, and makes every
/// other request obsolete as soon as a newer target is selected.
class PlaybackRequest<T> {
  int _revision = 0;
  T? _target;
  CancelToken? _token;
  Future<void>? _pending;

  bool get isPending => _pending != null;

  Future<void> run(T target, Future<void> Function(bool Function()) request) {
    return runCancelable(target, (isCurrent, _) => request(isCurrent));
  }

  Future<void> runCancelable(
    T target,
    Future<void> Function(bool Function(), CancelToken) request,
  ) {
    if (_target == target && _pending != null) return _pending!;
    _target = target;
    final revision = ++_revision;
    _token?.cancel();
    final token = _token = CancelToken();
    bool isCurrent() => _revision == revision;
    return _pending =
        Future.microtask(() async {
          if (!isCurrent()) return;
          try {
            await request(isCurrent, token);
          } catch (_) {
            if (isCurrent()) rethrow;
          }
        }).whenComplete(() {
          if (isCurrent()) {
            _token = null;
            _target = null;
            _pending = null;
          }
        });
  }

  void invalidate() {
    _revision++;
    _token?.cancel();
    _token = null;
    _target = null;
    _pending = null;
  }
}
