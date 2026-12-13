import 'dart:async';

/// Keeps a duplicate request waiting for the same result, and makes every
/// other request obsolete as soon as a newer target is selected.
class PlaybackRequest<T> {
  int _revision = 0;
  T? _target;
  Future<void>? _pending;

  bool get isPending => _pending != null;

  Future<void> run(T target, Future<void> Function(bool Function()) request) {
    if (_target == target && _pending != null) return _pending!;
    _target = target;
    final revision = ++_revision;
    bool isCurrent() => _revision == revision;
    return _pending =
        Future.microtask(() async {
          if (!isCurrent()) return;
          try {
            await request(isCurrent);
          } catch (_) {
            if (isCurrent()) rethrow;
          }
        }).whenComplete(() {
          if (isCurrent()) {
            _target = null;
            _pending = null;
          }
        });
  }

  void invalidate() {
    _revision++;
    _target = null;
    _pending = null;
  }
}
