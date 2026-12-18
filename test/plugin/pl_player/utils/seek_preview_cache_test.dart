import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ex_piliplus/plugin/pl_player/utils/seek_preview_cache.dart';
import 'package:ex_piliplus/common/widgets/cropped_image.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/video_shot_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingList extends ListBase<int> {
  _CountingList(this.length);

  @override
  final int length;
  int reads = 0;

  @override
  set length(int length) => throw UnsupportedError('read only');

  @override
  int operator [](int index) {
    reads++;
    return index * 2;
  }

  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('read only');
}

ui.Image _image([int size = 16]) {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF223344), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(size, size);
  picture.dispose();
  return image;
}

Future<ui.Image?> _request(
  SeekPreviewCache cache,
  String url,
  Future<ui.Image?> Function(String) loader,
) {
  final result = Completer<ui.Image?>();
  cache.acquire(url, loader, result.complete);
  return result.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('binary lookup matches the old timestamp and sentinel behavior', () {
    for (final times in [
      <int>[],
      [0],
      [0, 0, 1, 2, 2, 4, 8, 80],
    ]) {
      for (var t = -1; t < 100; t++) {
        expect(
          seekPreviewIndex(times, t),
          math.max(0, times.where((value) => value <= t).length - 2),
        );
      }
    }
  });

  test('100k timestamps, 100 seeks: measure lookup work on the same data', () {
    final times = _CountingList(100000);
    final targets = List.generate(100, (i) => i * 1993);
    final old = [
      for (final t in targets)
        math.max(0, times.where((item) => item <= t).length - 2),
    ];
    final before = times.reads;
    times.reads = 0;
    expect([for (final t in targets) seekPreviewIndex(times, t)], old);
    expect(before, 10000000);
    expect(times.reads, lessThanOrEqualTo(1700));
    debugPrint(
      'seek_preview_timestamp_reads before=$before after=${times.reads}',
    );
  });

  test('shared in-flight load, active handles survive LRU eviction', () async {
    final cache = SeekPreviewCache(maxBytes: 2048);
    var loads = 0;
    Future<ui.Image?> loader(String _) async {
      loads++;
      return _image();
    }

    final handles = await Future.wait([
      _request(cache, 'a', loader),
      _request(cache, 'a', loader),
    ]);
    expect(loads, 1);
    expect(identical(handles.first, handles.last), isFalse);
    expect(handles.first!.isCloneOf(handles.last!), isTrue);
    (await _request(cache, 'b', loader))!.dispose();
    (await _request(cache, 'a', loader))!.dispose();
    (await _request(cache, 'c', loader))!.dispose();
    (await _request(cache, 'a', loader))!.dispose();
    expect(loads, 3);
    for (var i = 3; i < 48; i++) {
      (await _request(cache, 'sheet-$i', loader))!.dispose();
      expect(cache.bytes, lessThanOrEqualTo(2048));
    }
    expect(loads, 48);
    expect(cache.length, 2);
    expect(cache.bytes, 2048);
    debugPrint(
      'seek_preview_decoded_bytes before=${48 * 1024} after=${cache.bytes} (2-sheet test budget)',
    );
    cache.clear();
    expect(cache.bytes, 0);
    for (final image in handles) {
      expect(image!.debugDisposed, isFalse);
      image.dispose();
    }
  });

  test('late decode after reset cannot publish to a new request', () async {
    final cache = SeekPreviewCache();
    final old = Completer<ui.Image?>();
    var obsolete = false;
    cache
      ..acquire('same', (_) => old.future, (_) => obsolete = true)
      ..clear();
    final fresh = await _request(cache, 'same', (_) async => _image());
    final stale = _image();
    old.complete(stale);
    await Future<void>.delayed(Duration.zero);
    expect(stale.debugDisposed, isTrue);
    expect(obsolete, isFalse);
    expect(cache.length, 1);
    fresh!.dispose();
    cache.clear();
  });

  test(
    'oversize and failed loads do not occupy the budget or block retries',
    () async {
      final cache = SeekPreviewCache(maxBytes: 1);
      expect(await _request(cache, 'u', (_) async => null), isNull);
      expect(
        await _request(cache, 'u', (_) async => throw StateError('load')),
        isNull,
      );
      final big = await _request(cache, 'u', (_) async => _image());
      expect(big!.debugDisposed, isFalse);
      expect(cache.length, 0);
      big.dispose();
    },
  );

  testWidgets(
    'late sheet cannot replace an active preview and reentry shares work',
    (tester) async {
      final requests = <String, Completer<ui.Image?>>{};
      final cache = SeekPreviewCache();
      Future<ui.Image?> load(String url) {
        expect(requests.containsKey(url), isFalse);
        return (requests[url] = Completer<ui.Image?>()).future;
      }

      Future<void> hover(String url) => tester.pumpWidget(
        Center(
          child: VideoShotImage(
            imageCache: cache,
            url: url,
            load: load,
            x: 0,
            y: 0,
            imgXSize: 8,
            imgYSize: 8,
            height: 32,
            onSetSize: (_, _) {},
            isMounted: () => true,
          ),
        ),
      );
      await hover('a');
      await hover('b');
      await tester.pumpWidget(const SizedBox.shrink());
      await hover('b');
      final b = _image(24);
      requests['b']!.complete(b);
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<CroppedImage>(find.byType(CroppedImage))
            .image
            .isCloneOf(b),
        isTrue,
      );
      requests['a']!.complete(_image(16));
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<CroppedImage>(find.byType(CroppedImage))
            .image
            .isCloneOf(b),
        isTrue,
      );
      await hover('a');
      expect(
        tester.widget<CroppedImage>(find.byType(CroppedImage)).image.width,
        16,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      cache.clear();
    },
  );

  test('rapid scrolling drops abandoned work before decoding', () async {
    final cache = SeekPreviewCache();
    final requests = <String, Completer<ui.Image?>>{};
    Future<ui.Image?> loader(String url) =>
        (requests[url] = Completer<ui.Image?>()).future;
    void discard(ui.Image? image) => image?.dispose();
    cache
      ..acquire('a', loader, discard)
      ..acquire('b', loader, discard);
    for (var i = 0; i < 100; i++) {
      cache.acquire('abandoned-$i', loader, discard)();
    }
    cache.acquire('current', loader, discard);
    expect(requests.keys, ['a', 'b']);
    requests['a']!.complete(_image());
    await Future<void>.delayed(Duration.zero);
    expect(requests.keys, ['a', 'b', 'current']);
    requests['b']!.complete(null);
    requests['current']!.complete(null);
    await Future<void>.delayed(Duration.zero);
    cache.clear();
  });
}
