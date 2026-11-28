/// Serializes source changes so player creation, media opening and metadata
/// updates belong to the same load.
class SourceLoadQueue {
  Future<void> _tail = Future<void>.value();
  int _pending = 0;
  bool _closed = false;

  bool get processing => _pending != 0;

  Future<void> run(Future<void> Function() load) {
    if (_closed) return Future<void>.value();

    _pending += 1;
    final result = _tail.then((_) async {
      if (!_closed) await load();
    });
    // Keep the queue usable after a failed load while preserving the error for
    // the caller that submitted it.
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result.whenComplete(() => _pending -= 1);
  }

  /// Pending loads cannot recreate the native player after final disposal.
  void close() => _closed = true;
}
