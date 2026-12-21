import 'dart:async';

/// Schedule the next tick only after the current request has completed.
/// A stopped or replaced session must never schedule work from a late reply.
class LiveServiceTimer {
  Timer? _timer;
  Object? _session;

  bool get running => _session != null;

  void start(Future<Duration?> Function() request) {
    if (running) return;
    final session = _session = Object();
    Future<void> tick() async {
      Duration? delay;
      try {
        delay = await request();
      } finally {
        if (_session == session) {
          if (delay == null || delay <= Duration.zero) {
            stop();
          } else {
            _timer = Timer(delay, tick);
          }
        }
      }
    }

    unawaited(tick());
  }

  void stop() {
    _session = null;
    _timer?.cancel();
    _timer = null;
  }
}
