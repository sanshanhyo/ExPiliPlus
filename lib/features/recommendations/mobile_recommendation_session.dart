import 'dart:async';

/// Mobile pagination has no backwards history. A refresh can append the
/// previous screen, while a reload must forget it (source/account change).
class MobileRecommendationSession<T> {
  int _revision = 0;
  bool _disposed = false;
  Future<void>? _pending;
  bool paused = false;
  int nextPage = 0;

  bool get isLoading => _pending != null;

  /// Reset immediately, then drain the old request. Only the most recent
  /// reset may start its replacement, even for A -> B -> A.
  Future<bool> reset() async {
    final revision = ++_revision;
    nextPage = 0;
    paused = false;
    await _pending;
    return !_disposed && revision == _revision;
  }

  void dispose() {
    _disposed = true;
    _revision++;
  }

  Future<void> load({
    required bool refresh,
    required bool filterEnabled,
    required bool Function() stillCurrent,
    required Future<List<T>> Function(int page) fetch,
    required Future<List<T>> Function(List<T>) filter,
    required List<T>? Function() previous,
    required void Function(List<T> items, int? boundary) publish,
    required void Function(Object error) onError,
  }) async {
    if (_disposed || isLoading || (!refresh && paused)) return;
    final revision = _revision;
    bool current() => !_disposed && revision == _revision && stillCurrent();
    final done = Completer<void>();
    _pending = done.future;
    final firstPage = nextPage;
    try {
      var items = <T>[];
      // Empty unfiltered pages keep the cursor. With filtering we consume
      // each page, but never issue an unlimited chain of refill requests.
      for (var attempt = 0; attempt < (filterEnabled ? 3 : 1); attempt++) {
        final response = await fetch(nextPage);
        if (!current()) return;
        if (filterEnabled || response.isNotEmpty) nextPage++;
        items = await filter(response);
        if (!current()) return;
        if (items.isNotEmpty || !filterEnabled) break;
      }
      int? boundary;
      if (refresh && firstPage == 0 && items.isNotEmpty) {
        final old = previous();
        if (old != null && old.isNotEmpty) {
          final retained = await filter(
            old.length > 200 ? old.take(50).toList() : old,
          );
          if (!current()) return;
          if (retained.isNotEmpty) {
            boundary = items.length;
            items = [...items, ...retained];
          }
        }
      }
      paused = filterEnabled && items.isEmpty;
      publish(items, boundary);
    } catch (error) {
      if (current()) onError(error);
    } finally {
      _pending = null;
      done.complete();
    }
  }
}
