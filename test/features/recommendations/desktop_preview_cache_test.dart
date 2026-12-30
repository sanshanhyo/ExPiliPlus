import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/features/recommendations/desktop_preview_cache.dart';

class _Sheet extends CachedNetworkImageProvider {
  const _Sheet(super.url, this.load);

  final Future<ImageInfo> Function() load;

  @override
  ImageStreamCompleter loadImage(
    CachedNetworkImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(load());
}

ImageInfo _image([int width = 1600, int height = 900]) {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF202040), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(width, height);
  picture.dispose();
  return ImageInfo(image: image);
}

void _dispose(ImageInfo image, bool _) => image.dispose();

VoidCallback _original(_Sheet provider) {
  final stream = provider.resolve(ImageConfiguration.empty);
  const listener = ImageStreamListener(_dispose);
  stream.addListener(listener);
  return () => stream.removeListener(listener);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => PaintingBinding.instance.imageCache.clear());

  testWidgets('retain adjacent sheets without replacing other cached images', (
    tester,
  ) async {
    final cache = PaintingBinding.instance.imageCache;
    const bytes = 1600 * 900 * 4;
    Future<(int, int)> run({required bool bounded}) async {
      cache.clear();
      await tester.pump();
      final sheets = DesktopPreviewCache();
      var loads = 0;
      for (final id in [...List.generate(12, (i) => i), 10, 11, 10, 11]) {
        final key = _Sheet('sheet-$id', () async {
          loads++;
          return _image();
        });
        final release = bounded
            ? sheets.listen(key, ImageConfiguration.empty, _dispose)
            : _original(key);
        await tester.pump();
        release();
        await tester.pump();
      }
      expect(cache.liveImageCount, 0);
      return (cache.currentSizeBytes, loads);
    }

    final original = await run(bounded: false);
    final optimized = await run(bounded: true);
    expect(original, (12 * bytes, 12));
    expect(optimized, (2 * bytes, 12));
    debugPrint(
      'Preview 12 sheets + 4 revisits (bytes, loads): $original -> $optimized',
    );
  });

  testWidgets('a shared sheet is released only after the last listener', (
    tester,
  ) async {
    final cache = PaintingBinding.instance.imageCache;
    final sheets = DesktopPreviewCache();
    final large = _Sheet('shared', () async => _image(2048, 1600));
    final release = sheets.listen(large, ImageConfiguration.empty, _dispose);
    final releaseOther = _original(large);
    await tester.pump();
    release();
    expect(cache.statusForKey(large).live, isTrue);
    expect(cache.statusForKey(large).keepAlive, isTrue);
    releaseOther();
    expect(cache.statusForKey(large).untracked, isTrue);
    await tester.pump();
  });

  testWidgets('a late image after hover cancellation is not retained', (
    tester,
  ) async {
    final cache = PaintingBinding.instance.imageCache;
    final sheets = DesktopPreviewCache();
    final result = Completer<ImageInfo>();
    final key = _Sheet('late', () => result.future);
    final release = sheets.listen(key, ImageConfiguration.empty, _dispose);
    release();
    expect(cache.statusForKey(key).pending, isTrue);
    result.complete(_image(64, 64));
    await tester.pump();
    expect(cache.statusForKey(key).untracked, isTrue);
  });

  testWidgets('byte budget and pre-existing unrelated images are respected', (
    tester,
  ) async {
    final cache = PaintingBinding.instance.imageCache;
    final sheets = DesktopPreviewCache();
    final existing = _Sheet('existing', () async => _image(32, 32));
    final off = _original(existing);
    await tester.pump();
    off();
    for (final key in [
      existing,
      ...List.generate(
        3,
        (i) => _Sheet('large-$i', () async => _image(1600, 1000)),
      ),
    ]) {
      final release = sheets.listen(key, ImageConfiguration.empty, _dispose);
      await tester.pump();
      release();
      await tester.pump();
    }
    expect(cache.statusForKey(existing).keepAlive, isTrue);
    expect(cache.currentSizeBytes, 32 * 32 * 4 + 1600 * 1000 * 4);
  });
}
