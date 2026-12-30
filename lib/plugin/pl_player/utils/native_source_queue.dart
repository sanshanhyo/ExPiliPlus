import 'package:yuri/plugin/pl_player/utils/source_load_queue.dart';

/// A player can only have one native media transition in progress. A new
/// request invalidates its predecessor immediately, even before it gets a turn.
final class NativeSourceQueue {
  NativeSourceQueue({this.onRetiredError});

  final void Function(Object error, StackTrace stackTrace)? onRetiredError;
  final _queue = SourceLoadQueue();
  int _revision = 0;
  Future<void>? _closing;

  bool get processing => _queue.processing;
  bool get closed => _closing != null;

  Future<void> replace(
    Future<void> Function(NativeSourceLoad load) operation, {
    required bool Function() isCurrent,
  }) {
    if (closed || !isCurrent()) return Future.value();
    _revision++;
    _queue.discardPending();
    return runCurrent(operation, isCurrent: isCurrent);
  }

  /// Retries share the source revision. Cancelling automatic playback during a
  /// retry must leave the newly opened media available for manual playback.
  Future<void> runCurrent(
    Future<void> Function(NativeSourceLoad load) operation, {
    required bool Function() isCurrent,
  }) {
    final revision = _revision;
    final load = NativeSourceLoad._(
      () => !closed && _revision == revision && isCurrent(),
    );
    return _queue.run(() async {
      if (!load.isCurrent()) return;
      try {
        await operation(load);
      } catch (error, stackTrace) {
        // The retired route can no longer present an error. Keep diagnostics
        // without allowing a late failure to escape an unawaited route load.
        if (load.isCurrent() || onRetiredError == null) rethrow;
        onRetiredError!(error, stackTrace);
      } finally {
        // mpv.open cannot be cancelled. Unload before a successor can open,
        // except on close, where dispose itself stops and unloads the player.
        if (!closed && !load.isCurrent() && load._stop != null) {
          await _retire(load._stop!);
        }
      }
    });
  }

  /// Detach the player synchronously at the caller. The native handle remains
  /// valid until the operation using it has completely unwound.
  Future<void> close(Future<void> Function() release) =>
      _closing ??= _queue.close().then((_) => _retire(release));

  Future<void> _retire(Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stackTrace) {
      if (onRetiredError == null) rethrow;
      onRetiredError!(error, stackTrace);
    }
  }
}

final class NativeSourceLoad {
  NativeSourceLoad._(this.isCurrent);

  final bool Function() isCurrent;
  Future<void> Function()? _stop;

  Future<void> open({
    required Future<void> Function() openPaused,
    required Future<void> Function() stop,
  }) async {
    if (!isCurrent()) return;
    _stop = stop;
    await openPaused();
  }
}
