import 'dart:math' as math;

/// A refresh creates a separate batch. Paging keeps the server's item order.
class DesktopRecommendationBatch<T> {
  final List<T> items = [];
  final Set<Object> _keys = {};
  int _appendRevision = 0;

  /// Changes only when a response adds items to this in-place list.
  int get appendRevision => _appendRevision;
  int nextPage = 0;
  double scrollOffset = 0;
}

/// Keeps desktop browsing history in memory and serializes feed requests.
class DesktopRecommendationSession<T> {
  DesktopRecommendationSession({
    required this.fetchPage,
    required this.itemKey,
    required this.onChanged,
    this.onFillStarted,
    this.historyLimit = 5,
    this.requestLimit = 12,
    this.requestSpacing = const Duration(milliseconds: 250),
  }) : assert(historyLimit > 0),
       assert(requestLimit > 0);

  final Future<List<T>> Function(int page) fetchPage;
  final Object? Function(T item) itemKey;
  final void Function() onChanged;
  final void Function()? onFillStarted;
  final int historyLimit;
  final int requestLimit;
  final Duration requestSpacing;

  /// May change while the first page is in flight as the viewport is laid out.
  int minimumItemCount = 24;

  int _screenCount = 12;
  bool _configured = false;

  Future<void> configureViewport({
    required int columns,
    required double viewportHeight,
    required double itemExtent,
  }) {
    if (_disposed ||
        columns < 1 ||
        !viewportHeight.isFinite ||
        !itemExtent.isFinite ||
        viewportHeight <= 0 ||
        itemExtent <= 0) {
      return Future.value();
    }
    final rows = (viewportHeight / itemExtent).clamp(1, 12).ceil();
    final count = (columns * rows).clamp(1, 120);
    if (_configured && count == _screenCount) return Future.value();
    _configured = true;
    _screenCount = count;
    minimumItemCount = (count * 2).clamp(12, 120);
    return fillTo(minimumItemCount);
  }

  Future<void> ensureBuffer({required bool nearEnd}) {
    if (items.length < minimumItemCount) return fillTo(minimumItemCount);
    return nearEnd ? fillTo(items.length + _screenCount) : Future.value();
  }

  Future<void> retryViewport({required bool keepHistory}) => retry(
    keepHistory: keepHistory,
    targetCount: math.max(minimumItemCount, items.length + _screenCount),
  );

  final List<DesktopRecommendationBatch<T>> _history = [];
  final List<T> _emptyItems = [];
  int _historyIndex = -1;
  int _revision = 0;
  bool _disposed = false;
  bool _loading = false;
  bool _refreshing = false;
  bool _historyEnabled = true;
  bool _prefetchEnabled = true;
  int? _resumeTarget;

  /// Explicit refreshes may still produce their first batch. Only speculative
  /// pages are deferred while the tab is hidden or the display is asleep.
  Future<void> setPrefetchEnabled(bool enabled) {
    _prefetchEnabled = enabled;
    final target = _resumeTarget;
    if (enabled && target != null && !_disposed && !_loading) {
      _resumeTarget = null;
      return fillTo(math.max(target, minimumItemCount));
    }
    return Future.value();
  }

  Future<void>? _operation;
  DateTime? _lastRequestAt;
  bool _retryRefresh = false;
  DesktopRecommendationBatch<T>? _pendingContinuation;

  Object? error;
  bool pausedOnEmpty = false;
  bool pausedOnLimit = false;

  bool get isLoading => _loading;
  bool get isRefreshing => _refreshing;
  bool get canGoBack => !_loading && _historyIndex > 0;
  bool get canGoForward =>
      !_loading && _historyIndex >= 0 && _historyIndex < _history.length - 1;
  int get historyLength => _history.length;
  DesktopRecommendationBatch<T>? get active =>
      _historyIndex < 0 ? null : _history[_historyIndex];
  List<T> get items => active?.items ?? _emptyItems;

  void setHistoryEnabled(bool enabled) {
    _historyEnabled = enabled;
    if (!enabled) keepOnlyCurrentBatch();
  }

  void keepOnlyCurrentBatch() {
    final current = active;
    _history
      ..clear()
      ..addAll([?current]);
    _historyIndex = current == null ? -1 : 0;
    _notify();
  }

  Future<void> refresh({required bool keepHistory}) {
    // A manual refresh supersedes speculative pagination. Keep the in-flight
    // HTTP request serialized and ignore its result after a reset or disposal.
    final pending = _operation;
    if (_loading && !_refreshing && pending != null) {
      final revision = ++_revision;
      return pending.then((_) {
        if (_isCurrent(revision)) return refresh(keepHistory: keepHistory);
      });
    }
    return _startFill(
      DesktopRecommendationBatch<T>(),
      targetCount: minimumItemCount,
      newBatch: true,
      keepHistory: keepHistory,
    );
  }

  Future<void> fillTo(int targetCount) {
    if (error != null || pausedOnEmpty || _pendingContinuation != null) {
      return Future.value();
    }
    final current = active;
    if (current == null) return Future.value();
    return _startFill(current, targetCount: targetCount);
  }

  Future<void> retry({required bool keepHistory, required int targetCount}) {
    if (_loading || _disposed) return Future.value();
    if (_pendingContinuation case final batch?) {
      return _startFill(
        batch,
        targetCount: targetCount,
        newBatch: true,
        keepHistory: keepHistory,
      );
    }
    final refreshAgain = _retryRefresh || active == null;
    error = null;
    pausedOnEmpty = false;
    return refreshAgain
        ? refresh(keepHistory: keepHistory)
        : fillTo(targetCount);
  }

  bool previous() {
    if (!canGoBack) return false;
    _historyIndex--;
    _clearFailure();
    _notify();
    return true;
  }

  bool next() {
    if (!canGoForward) return false;
    _historyIndex++;
    _clearFailure();
    _notify();
    return true;
  }

  /// Invalidates stale responses and waits before a new source can be queried.
  Future<void> reset() async {
    final pending = _operation;
    _revision++;
    _history.clear();
    _historyIndex = -1;
    _clearFailure();
    _notify();
    await pending;
  }

  void dispose() {
    _disposed = true;
    _revision++;
    _history.clear();
    _historyIndex = -1;
  }

  Future<void> _startFill(
    DesktopRecommendationBatch<T> batch, {
    required int targetCount,
    bool newBatch = false,
    bool keepHistory = true,
  }) {
    if (_loading || _disposed) return Future.value();
    if (!newBatch && batch.items.length >= targetCount) return Future.value();
    if (!newBatch && !_prefetchEnabled) {
      // Hidden scroll/resize callbacks must not toggle loading or start a
      // spacing timer. Resume the largest outstanding fill just once.
      _resumeTarget = math.max(_resumeTarget ?? 0, targetCount);
      return Future.value();
    }
    _loading = true;
    _refreshing = newBatch;
    _clearFailure();
    onFillStarted?.call();
    _operation = _fill(
      batch,
      targetCount: targetCount,
      newBatch: newBatch,
      keepHistory: keepHistory,
      revision: _revision,
    );
    return _operation!;
  }

  Future<void> _fill(
    DesktopRecommendationBatch<T> batch, {
    required int targetCount,
    required bool newBatch,
    required bool keepHistory,
    required int revision,
  }) async {
    bool committed = !newBatch;
    int emptyPages = 0;
    int requests = 0;
    _notify();
    try {
      while (_isCurrent(revision) &&
          requests < requestLimit &&
          batch.items.length < math.max(targetCount, minimumItemCount)) {
        final lastRequestAt = _lastRequestAt;
        if (lastRequestAt != null) {
          final remaining =
              requestSpacing - DateTime.now().difference(lastRequestAt);
          if (remaining > Duration.zero) await Future<void>.delayed(remaining);
        }
        if (!_isCurrent(revision)) return;
        if (!_prefetchEnabled && committed) {
          _resumeTarget = targetCount;
          return;
        }
        _lastRequestAt = DateTime.now();
        final response = await fetchPage(batch.nextPage);
        if (!_isCurrent(revision)) return;
        requests++;
        batch.nextPage++;
        final previousLength = batch.items.length;
        for (final item in response) {
          final key = itemKey(item);
          if (key == null || batch._keys.add(key)) batch.items.add(item);
        }
        if (batch.items.length > previousLength) {
          batch._appendRevision++;
          emptyPages = 0;
          if (!committed) {
            _commit(batch, keepHistory: keepHistory);
            committed = true;
          }
          // Publish each page so users can browse while the buffer fills.
          _notify();
        } else if (++emptyPages >= 2) {
          pausedOnEmpty = true;
          break;
        }
      }
      if (_isCurrent(revision) &&
          !pausedOnEmpty &&
          requests >= requestLimit &&
          batch.items.length < math.max(targetCount, minimumItemCount)) {
        pausedOnLimit = true;
      }
    } catch (exception) {
      if (_isCurrent(revision)) error = exception;
    } finally {
      if (_isCurrent(revision) && newBatch && !committed) {
        _retryRefresh = true;
        if (pausedOnEmpty || pausedOnLimit) _pendingContinuation = batch;
      }
      _loading = false;
      _refreshing = false;
      _operation = null;
      _notify();
    }
  }

  void _commit(
    DesktopRecommendationBatch<T> batch, {
    required bool keepHistory,
  }) {
    if (keepHistory && _historyEnabled) {
      if (_historyIndex < _history.length - 1) {
        _history.removeRange(_historyIndex + 1, _history.length);
      }
    } else {
      _history.clear();
    }
    _history.add(batch);
    if (_history.length > historyLimit) _history.removeAt(0);
    _historyIndex = _history.length - 1;
  }

  void _clearFailure() {
    error = null;
    pausedOnEmpty = false;
    pausedOnLimit = false;
    _retryRefresh = false;
    _pendingContinuation = null;
    _resumeTarget = null;
  }

  bool _isCurrent(int revision) => !_disposed && revision == _revision;

  void _notify() {
    if (!_disposed) onChanged();
  }
}
