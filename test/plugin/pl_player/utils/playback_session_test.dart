import 'dart:async';

import 'package:ex_piliplus/plugin/pl_player/utils/playback_retry.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/playback_session.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/source_load_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ownership survives mini restore but not another player route', () {
    final pool = PlaybackOwnership();
    final a = PlaybackSession();
    final b = PlaybackSession();
    pool.activate(a);
    final first = pool.capture();
    expect(pool.activate(a), isFalse);
    expect(first(), isTrue);
    pool.activate(b);
    expect(a.active, isFalse);
    expect(first(), isFalse);
    final second = pool.capture();
    pool.activate(a);
    expect(a.active, isTrue);
    expect(first(), isFalse);
    expect(second(), isFalse);
    final restored = pool.capture();
    pool.activate(null);
    expect(restored(), isFalse);
  });

  test('new owner wins when an older open is mid-flight', () async {
    final pool = PlaybackOwnership();
    final queue = SourceLoadQueue();
    final a = PlaybackSession();
    final b = PlaybackSession();
    final loaded = <String>[];
    final opening = Completer<void>();
    final started = Completer<void>();
    pool.activate(a);
    final current = pool.capture();
    final first = queue.run(() async {
      started.complete();
      await opening.future;
      if (current()) loaded.add('A');
    });
    await started.future;
    pool.activate(b);
    final next = pool.capture();
    final second = queue.run(() async {
      if (next()) loaded.add('B');
    });
    opening.complete();
    await Future.wait([first, second]);
    expect(loaded, ['B']);
  });

  testWidgets(
    'burst errors coalesce; pause and source changes cancel retries',
    (tester) async {
      final retry = PlaybackRetry()..reset(wantsPlay: true);
      final callbacks = <bool Function()>[];
      for (var i = 0; i < 10; i++) {
        retry.schedule(callbacks.add);
      }
      await tester.pump(const Duration(seconds: 3));
      expect(callbacks, hasLength(1));
      expect(callbacks.single(), isTrue);
      retry
        ..schedule(callbacks.add)
        ..reset(wantsPlay: false);
      expect(callbacks.single(), isFalse);
      retry.schedule(callbacks.add);
      await tester.pump(const Duration(seconds: 30));
      expect(callbacks, hasLength(1));
      retry
        ..resume()
        ..schedule(callbacks.add)
        ..reset(wantsPlay: true);
      await tester.pump(const Duration(seconds: 15));
      expect(callbacks, hasLength(1));
    },
  );

  testWidgets('bounded delays back off and reset after stable playback', (
    tester,
  ) async {
    final retry = PlaybackRetry()..resume();
    var count = 0;
    for (final delay in [3, 6, 12]) {
      final before = count;
      retry.schedule((_) => count++);
      await tester.pump(Duration(seconds: delay - 1));
      expect(count, before);
      await tester.pump(const Duration(seconds: 1));
      expect(count, before + 1);
    }
    retry.schedule((_) => count++);
    await tester.pump(const Duration(minutes: 1));
    expect(count, 3);
    retry
      ..onProgress(10)
      ..onProgress(21)
      ..schedule((_) => count++);
    await tester.pump(const Duration(seconds: 3));
    expect(count, 4);
  });
}
