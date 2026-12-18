/// Identity belongs to a video or live controller, not to a particular view.
/// Moving a video to the mini player must not revoke its pending loads.
final class PlaybackSession {
  PlaybackSession({this.onRevoke});

  final void Function()? onRevoke;
  int _revision = 0;
  bool _active = true;

  bool get active => _active;

  /// A -> B -> A must reject work submitted during the first activation of A.
  bool Function() capture() {
    final revision = _revision;
    return () => _active && revision == _revision;
  }

  void _revoke() {
    _active = false;
    _revision++;
    onRevoke?.call();
  }
}

/// Only one route may drive the native player shared by the navigation stack.
final class PlaybackOwnership {
  PlaybackSession? _active;

  bool activate(PlaybackSession? next) {
    if (identical(next, _active)) return false;
    _active?._revoke();
    _active = next;
    if (next != null) next._active = true;
    return true;
  }

  bool Function() capture() {
    final session = _active;
    return session?.capture() ?? () => _active == null;
  }
}
