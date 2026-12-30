import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/painting.dart';

/// Keep the current and previous full-resolution sheets warm without letting a
/// sweep over many desktop cards displace ordinary covers in Flutter's LRU.
/// Only keys and sizes are stored here. Flutter still owns the image handles.
final class DesktopPreviewCache {
  final _idle = <CachedNetworkImageProvider, int>{};
  static const _limit = 12 * 1024 * 1024;

  VoidCallback listen(
    CachedNetworkImageProvider provider,
    ImageConfiguration configuration,
    ImageListener onImage,
  ) {
    final cache = PaintingBinding.instance.imageCache;
    final status = cache.statusForKey(provider);
    final idleSize = _idle.remove(provider);
    final stream = provider.resolve(configuration);
    // CachedNetworkImageProvider uses itself as a synchronous key. Never
    // claim an existing image loaded by another feature, or an active stream.
    if (status.untracked || (idleSize != null && !status.live)) {
      _watch(provider, stream.completer!);
    }
    final listener = ImageStreamListener(
      (image, synchronous) {
        _sizes[stream.completer!] = image.sizeBytes;
        onImage(image, synchronous);
      },
      onError: (Object _, StackTrace? _) {},
    );
    stream.addListener(listener);
    return () => stream.removeListener(listener);
  }

  final _sizes = Expando<int>();

  // This callback must not capture the widget. If the pointer leaves during a
  // download, Flutter's pending listener may outlive the preview itself.
  void _watch(CachedNetworkImageProvider key, ImageStreamCompleter completer) {
    completer.addOnLastListenerRemovedCallback(() {
      final cache = PaintingBinding.instance.imageCache;
      final state = cache.statusForKey(key);
      if (!state.keepAlive || state.live) return;
      final bytes = _sizes[completer];
      if (bytes == null || bytes > _limit) {
        // An abandoned decode never delivered a frame to any preview.
        cache.evict(key, includeLive: false);
        return;
      }
      _idle.removeWhere((provider, _) => !cache.containsKey(provider));
      _idle[key] = bytes;
      while (_idle.length > 2 ||
          _idle.values.reduce((a, b) => a + b) > _limit) {
        final oldest = _idle.keys.first;
        _idle.remove(oldest);
        final status = cache.statusForKey(oldest);
        if (status.keepAlive && !status.live) {
          cache.evict(oldest, includeLive: false);
        }
      }
    });
  }
}
