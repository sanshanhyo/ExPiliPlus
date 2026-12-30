import 'dart:async';

/// The viewer count is presentation data, independent of playback heartbeats.
/// Keep the deadline across short focus changes without waking a hidden window.
class DesktopOnlinePoll {
  DesktopOnlinePoll(
    this._request, {
    required this.onValue,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const _interval = Duration(seconds: 10);
  final Future<String?> Function() _request;
  final void Function(String) onValue;
  final DateTime Function() _now;
  DateTime? _next;
  Timer? _timer;
  bool _foreground = false;
  bool _disposed = false;
  int _revision = 0;

  void setForeground(bool value) {
    if (_disposed || _foreground == value) return;
    _foreground = value;
    if (!value) {
      _invalidate();
      return;
    }
    final delay = _next?.difference(_now()) ?? Duration.zero;
    if (delay > Duration.zero && delay <= _interval) {
      _timer = Timer(delay, refresh);
    } else {
      unawaited(refresh());
    }
  }

  void _invalidate() {
    _revision++;
    _timer?.cancel();
    _timer = null;
  }

  /// Explicit episode changes take precedence over a previous slow request.
  Future<void> refresh() async {
    if (_disposed) return;
    _invalidate();
    if (!_foreground) {
      _next = null;
      return;
    }
    final revision = _revision;
    final deadline = _next = _now().add(_interval);
    try {
      final count = await _request();
      if (revision == _revision && count != null) onValue(count);
    } on Exception {
      // Optional information. Preserve the last value until the next poll.
    } finally {
      // Never overlap periodic work or rearm a superseded request. A slow
      // server gets a full interval before retrying, not a burst of catch-up.
      if (revision == _revision) {
        final now = _now();
        final remaining = deadline.difference(now);
        final delay = remaining > Duration.zero && remaining <= _interval
            ? remaining
            : _interval;
        _next = now.add(delay);
        _timer = Timer(delay, refresh);
      }
    }
  }

  void dispose() {
    _disposed = true;
    _invalidate();
  }
}
