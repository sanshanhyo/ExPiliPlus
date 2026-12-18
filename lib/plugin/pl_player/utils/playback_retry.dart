import 'dart:async';

/// A single cancellable retry budget for one source and one play intent.
/// A queued retry also carries a validity check, so it cannot restart a paused
/// or replaced stream while waiting for a previous native open to complete.
final class PlaybackRetry {
  Timer? _timer;
  int _epoch = 0;
  int _attempts = 0;
  bool _wantsPlay = false;
  bool get wantsPlay => _wantsPlay;
  int? _playingSince;

  static const _delays = [3, 6, 12];

  void reset({required bool wantsPlay}) {
    _timer?.cancel();
    _timer = null;
    _epoch++;
    _attempts = 0;
    _playingSince = null;
    _wantsPlay = wantsPlay;
  }

  void resume() {
    if (!_wantsPlay) reset(wantsPlay: true);
  }

  void onProgress(int seconds) {
    if (!_wantsPlay || _attempts == 0 && _timer == null) return;
    final start = _playingSince ??= seconds;
    if (seconds < start) {
      _playingSince = seconds;
    } else if (seconds - start >= 10) {
      reset(wantsPlay: true);
    }
  }

  bool Function() capture() {
    final epoch = _epoch;
    return () => epoch == _epoch && _wantsPlay;
  }

  void schedule(void Function(bool Function() valid) retry) {
    if (!_wantsPlay || _timer != null || _attempts >= _delays.length) return;
    _playingSince = null;
    final valid = capture();
    _timer = Timer(Duration(seconds: _delays[_attempts]), () {
      _timer = null;
      if (!valid()) return;
      _attempts++;
      retry(valid);
    });
  }
}
