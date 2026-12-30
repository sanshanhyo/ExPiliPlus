import 'package:synchronized/synchronized.dart';

/// Opening, flushing and closing own the same set of Hive handles. In
/// particular a shutdown requested while opening must wait for *all* opens.
final class StorageLifecycle {
  StorageLifecycle({
    required this.openBoxes,
    required this.closeBoxes,
    required this.flushBoxes,
    required this.compactBoxes,
    required this.reportCleanupError,
  });

  final Future<void> Function() openBoxes;
  final Future<void> Function() closeBoxes;
  final Future<void> Function() flushBoxes;
  final Future<void> Function() compactBoxes;
  final void Function(Object, StackTrace) reportCleanupError;
  final _lock = Lock();
  bool _opened = false;

  Future<void> open() => _lock.synchronized(() async {
    if (_opened) return;
    try {
      await openBoxes();
      _opened = true;
    } catch (error, stack) {
      // Never let a secondary cleanup error hide the failed box or its stack.
      try {
        await closeBoxes();
      } catch (cleanup, trace) {
        reportCleanupError(cleanup, trace);
      }
      Error.throwWithStackTrace(error, stack);
    }
  });

  Future<void> flush() => _lock.synchronized(() async {
    if (_opened) await flushBoxes();
  });

  Future<void> close({bool compact = false}) => _lock.synchronized(() async {
    if (!_opened) return;
    // Preserve pending writes before optional compaction. If flushing fails,
    // leave the original files intact and still drain Hive's own close queue.
    try {
      await flushBoxes();
      if (compact) await compactBoxes();
    } catch (error, stack) {
      reportCleanupError(error, stack);
    }
    await closeBoxes();
    _opened = false;
  });
}
