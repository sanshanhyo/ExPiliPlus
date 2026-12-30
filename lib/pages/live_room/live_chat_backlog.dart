import 'dart:collection';

/// Buffer unread arrivals separately so the rows being read never move.
/// A slow reader or backgrounded room still counts every arrival.
class LiveChatBacklog<T> {
  LiveChatBacklog(this.capacity) : assert(capacity > 0);

  final int capacity;
  final _queue = ListQueue<T>();
  int _arrivals = 0;

  int get length => _queue.length;
  int get unread => _arrivals;

  void add(T message) {
    if (_queue.length == capacity) _queue.removeFirst();
    _queue.addLast(message);
    _arrivals++;
  }

  /// Publish only while following the live edge. Compact in batches and
  /// report replacements too, even when the visible list length is unchanged.
  bool flushTo(List<T> target, {required bool following, int trimAfter = 0}) {
    if (!following || _queue.isEmpty) return false;
    final excess = target.length + _queue.length - capacity;
    if (excess > trimAfter) target.removeRange(0, excess);
    target.addAll(_queue);
    clear();
    return true;
  }

  void clear() {
    _queue.clear();
    _arrivals = 0;
  }
}
