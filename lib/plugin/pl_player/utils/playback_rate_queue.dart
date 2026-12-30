import 'package:yuri/plugin/pl_player/utils/source_load_queue.dart';

/// Coalesce rapid press/release events while mpv is still applying a rate.
/// A stale request must not publish temporary speed to the UI or media session.
final class PlaybackRateQueue {
  final _queue = SourceLoadQueue();
  int _revision = 0;

  void invalidate() {
    _revision++;
    _queue.discardPending();
  }

  Future<void> apply(
    double speed, {
    required double Function() current,
    required Future<void> Function(double) write,
    required void Function(double) publish,
  }) {
    invalidate();
    final revision = _revision;
    return _queue.run(() async {
      if (current() != speed) await write(speed);
      if (_revision == revision) publish(speed);
    });
  }
}
