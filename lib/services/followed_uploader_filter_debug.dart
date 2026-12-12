/// A single comments-page visit reports only its first successful loaded batch.
/// The presenter is attached by the page, so late responses cannot notify a
/// page that has already been closed.
class FollowedUploaderFilterDebug {
  FollowedUploaderFilterDebug({required this.enabled});

  final bool Function() enabled;
  void Function(int)? _presenter;
  int? _pendingCount;
  bool _completed = false;
  bool _disposed = false;

  void attach(void Function(int) presenter) {
    if (_disposed) return;
    _presenter = presenter;
    _present();
  }

  void detach(void Function(int) presenter) {
    if (_presenter == presenter) _presenter = null;
  }

  /// IDs must describe loaded comments only, including loaded descendants of
  /// hidden comments. Server totals may include replies that were never loaded.
  void completeInitialPage(Iterable<int> Function() hiddenIds) {
    if (_disposed || _completed) return;
    _completed = true;
    if (!enabled()) return;
    _pendingCount = hiddenIds().where((id) => id > 0).toSet().length;
    _present();
  }

  void _present() {
    final count = _pendingCount;
    final presenter = _presenter;
    if (count == null || presenter == null) return;
    _pendingCount = null;
    if (enabled()) presenter(count);
  }

  void dispose() {
    _disposed = true;
    _presenter = null;
    _pendingCount = null;
  }
}
