/// Deduplicates only the incoming page while the desktop feed and its author
/// rules are unchanged. The current feed owns the rows; this index stores no
/// previous pages or copies of their models.
final class DesktopPageIndex<T> {
  DesktopPageIndex({required this.idOf, required this.isBlocked});

  final String? Function(T item) idOf;
  final bool Function(T item, Set<int> blocked) isBlocked;

  Set<String> _ids = {};
  Set<int> _blocked = const {};
  List<T>? _rows;
  int _length = 0;

  void clear() {
    _rows = null;
    _length = 0;
    _ids = {};
    _blocked = const {};
  }

  List<T> merge(List<T>? previous, List<T> page, Set<int> blocked) {
    // A manual deletion changes length in place. A block can also arrive
    // while loading, before the controller has applied it to the old feed.
    if (previous == null ||
        !identical(previous, _rows) ||
        previous.length != _length ||
        blocked.length != _blocked.length ||
        !_blocked.containsAll(blocked)) {
      _ids = {};
      _blocked = blocked.isEmpty ? const {} : Set.of(blocked);
      _rows = <T>[];
      if (previous != null) _append(previous);
    }
    _append(page);
    _length = _rows!.length;
    return _rows!;
  }

  void _append(List<T> page) {
    final rows = _rows!;
    for (final item in page) {
      if (isBlocked(item, _blocked)) continue;
      final id = idOf(item);
      if (id == null || id.isEmpty || _ids.add(id)) rows.add(item);
    }
  }
}
