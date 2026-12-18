import 'dart:ui' as ui;

/// Preserve the videoshot API's leading timestamp (+1 sentinel) convention.
/// Returns max(0, (number of timestamps <= seconds) - 2).
int seekPreviewIndex(List<int> timestamps, int seconds) {
  var low = 0;
  var high = timestamps.length;
  while (low < high) {
    final mid = low + ((high - low) >> 1);
    if (timestamps[mid] <= seconds) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low > 2 ? low - 2 : 0;
}

typedef PreviewLoader = Future<ui.Image?> Function(String url);
typedef PreviewReceiver = void Function(ui.Image? image);

final class _SheetRequest {
  _SheetRequest(this.load);
  final PreviewLoader load;
  final receivers = <PreviewReceiver>[];
  bool started = false;
}

/// Owns each decoded sprite sheet once. Consumers receive cloned ui.Image
/// handles, which share the underlying pixels but survive LRU eviction.
final class SeekPreviewCache {
  SeekPreviewCache({this.maxBytes = 32 * 1024 * 1024});

  final int maxBytes;
  final _images = <String, ui.Image>{};
  final _pending = <String, _SheetRequest>{};
  int _decoding = 0;
  int _bytes = 0;
  int get bytes => _bytes;
  int get length => _images.length;

  static int _weight(ui.Image image) => image.width * image.height * 4;

  /// The returned callback releases the subscriber, not the acquired image.
  /// An active load can be shared if the pointer re-enters the same sheet.
  void Function() acquire(
    String url,
    PreviewLoader load,
    PreviewReceiver receive,
  ) {
    final cached = _images.remove(url);
    if (cached != null) {
      _images[url] = cached;
      receive(cached.clone());
      return _ignore;
    }
    final request = _pending.putIfAbsent(url, () => _SheetRequest(load));
    request.receivers.add(receive);
    _drain();
    return () {
      if (!identical(_pending[url], request)) return;
      request.receivers.remove(receive);
      if (request.receivers.isEmpty && !request.started) {
        _pending.remove(url);
      }
    };
  }

  static void _ignore() {}

  void _drain() {
    if (_decoding >= 2) return;
    for (final entry in _pending.entries) {
      final request = entry.value;
      if (request.started) continue;
      request.started = true;
      _decoding++;
      _decode(entry.key, request);
      if (_decoding >= 2) break;
    }
  }

  Future<void> _decode(String url, _SheetRequest request) async {
    ui.Image? image;
    try {
      image = await Future.sync(() => request.load(url));
    } catch (_) {
      // A failed sheet must never poison a future hover over the same URL.
    }
    _decoding--;
    if (!identical(_pending[url], request)) {
      image?.dispose();
      _drain();
      return;
    }
    _pending.remove(url);
    _drain();
    if (image == null) {
      for (final receive in request.receivers) {
        receive(null);
      }
      return;
    }
    final weight = _weight(image);
    if (weight <= maxBytes) {
      while (_bytes + weight > maxBytes) {
        final evicted = _images.remove(_images.keys.first)!;
        _bytes -= _weight(evicted);
        evicted.dispose();
      }
      _images[url] = image;
      _bytes += weight;
    }
    for (final receive in request.receivers) {
      receive(image.clone());
    }
    if (weight > maxBytes) image.dispose();
  }

  void clear() {
    for (final request in _pending.values) {
      request.receivers.clear();
    }
    _pending.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    _bytes = 0;
  }
}
