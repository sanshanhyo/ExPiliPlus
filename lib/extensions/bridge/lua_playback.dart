/// A script may describe a small set of bounded transport controls. It never
/// receives the actual player, a video URL, a path, or an account object.
final class LuaPlaybackCommand {
  const LuaPlaybackCommand._({this.speed, this.seek, this.play, this.toast});

  final double? speed;
  final Duration? seek;
  final bool? play;
  final String? toast;

  factory LuaPlaybackCommand.parse(Object? raw, Duration duration) {
    if (raw is! Map) return const LuaPlaybackCommand._();
    final rate = raw['speed'];
    final seconds = raw['seek'];
    final message = raw['toast'];
    return LuaPlaybackCommand._(
      speed: rate is num && rate.isFinite && rate >= .25 && rate <= 4
          ? rate.toDouble()
          : null,
      seek: seconds is num && seconds.isFinite && duration > Duration.zero
          ? Duration(
              milliseconds:
                  (seconds.clamp(0, duration.inMilliseconds / 1000) * 1000)
                      .round(),
            )
          : null,
      play: raw['play'] is bool ? raw['play'] as bool : null,
      toast: message is String && message.trim().isNotEmpty
          ? String.fromCharCodes(message.runes.take(80))
                .replaceAll(
                  RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]'),
                  ' ',
                )
                .trim()
          : null,
    );
  }

  Future<void> apply({
    required bool Function() current,
    required Future<void> Function(double speed) rate,
    required Future<void> Function(Duration value) jump,
    required Future<void> Function(bool play) playback,
    required void Function(String text) notify,
  }) async {
    if (speed != null && current()) await rate(speed!);
    if (seek != null && current()) await jump(seek!);
    if (play != null && current()) await playback(play!);
    if (toast != null && toast!.isNotEmpty && current()) notify(toast!);
  }
}

/// An A/B range belongs exclusively to the plugin and session that set it.
/// Seeking at B is handled by the host, not a script invoked every frame.
typedef LuaLoopRange = ({int startMs, int endMs});

class LuaLoop {
  LuaLoopRange? _range;
  String? _owner;
  int? _revision;
  bool _rewinding = false;

  void clear() {
    _range = null;
    _owner = null;
    _revision = null;
    _rewinding = false;
  }

  bool get active => _range != null;

  LuaLoopRange? rangeFor(String id, int revision) =>
      _owner == id && _revision == revision ? _range : null;

  void update(String id, int revision, Object? value, int durationMs) {
    if (value == false && id == _owner) {
      clear();
      return;
    }
    if (value is! Map) return;
    final start = value['startMs'];
    final end = value['endMs'];
    if (start is! int ||
        end is! int ||
        start < 0 ||
        end < 1000 ||
        end > durationMs ||
        start > end - 1000) {
      return;
    }
    final range = (startMs: start, endMs: end);
    if (rangeFor(id, revision) == range) return;
    _range = range;
    _owner = id;
    _revision = revision;
    _rewinding = false;
  }

  Duration? advance(int milliseconds, int revision) {
    final range = _range;
    if (range == null) return null;
    if (_revision != revision) {
      clear();
      return null;
    }
    if (milliseconds < range.endMs) {
      _rewinding = false;
      return null;
    }
    if (_rewinding) return null;
    _rewinding = true;
    return Duration(milliseconds: range.startMs);
  }
}

/// One progress delivery at a time; lagging helpers never queue stale ticks.
class LuaProgressGate {
  final Stopwatch _clock = Stopwatch();
  int _generation = 0;
  bool _busy = false;

  void reset() {
    _generation++;
    _clock
      ..stop()
      ..reset();
    _busy = false;
  }

  Future<void> sample(Future<void> Function() dispatch) async {
    if (_busy || (_clock.isRunning && _clock.elapsedMilliseconds < 1000)) {
      return;
    }
    final generation = _generation;
    _busy = true;
    _clock
      ..reset()
      ..start();
    try {
      await dispatch();
    } finally {
      if (_generation == generation) _busy = false;
    }
  }
}
