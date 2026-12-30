import 'dart:async';
import 'dart:collection';

/// Serializes source changes so player creation, media opening and metadata
/// updates belong to the same load.
class SourceLoadQueue {
  final _pending = Queue<_SourceLoad>();
  Future<void>? _draining;
  bool _closed = false;

  bool get processing => _draining != null;

  Future<void> run(Future<void> Function() load) {
    if (_closed) return Future<void>.value();
    final task = _SourceLoad(load);
    _pending.addLast(task);
    _draining ??= Future<void>.microtask(_drain);
    return task.result.future;
  }

  /// Drop only work which has not touched the player. The in-flight operation
  /// must still finish (including any native rollback) before the next open.
  void discardPending() {
    while (_pending.isNotEmpty) {
      _pending.removeFirst().result.complete();
    }
  }

  Future<void> _drain() async {
    while (_pending.isNotEmpty) {
      final task = _pending.removeFirst();
      try {
        await task.load();
        task.result.complete();
      } catch (error, stackTrace) {
        task.result.completeError(error, stackTrace);
      }
    }
    _draining = null;
  }

  /// Pending loads cannot recreate the native player after final disposal.
  Future<void> close() {
    _closed = true;
    discardPending();
    return _draining ?? Future<void>.value();
  }
}

final class _SourceLoad {
  _SourceLoad(this.load);

  final Future<void> Function() load;
  final result = Completer<void>();
}
