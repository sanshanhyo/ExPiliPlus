import 'dart:async';

import 'package:ex_piliplus/plugin/pl_player/utils/source_load_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'concurrent first loads share the player and keep metadata with media',
    () async {
      final queue = SourceLoadQueue();
      final initialization = Completer<Object>();
      var playerCreations = 0;
      Object? player;
      String? metadata;
      final opened = <(Object, String, String?)>[];

      Future<void> load(String source) => queue.run(() async {
        metadata = source;
        if (player == null) {
          playerCreations += 1;
          player = await initialization.future;
        }
        opened.add((player!, source, metadata));
      });

      final first = load('first');
      final second = load('second');
      expect(queue.processing, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(playerCreations, 1);
      expect(metadata, 'first');
      expect(opened, isEmpty);

      final nativePlayer = Object();
      initialization.complete(nativePlayer);
      await Future.wait([first, second]);

      expect(playerCreations, 1);
      expect(opened, [
        (nativePlayer, 'first', 'first'),
        (nativePlayer, 'second', 'second'),
      ]);
      expect(queue.processing, isFalse);
    },
  );

  test('the next load waits for media opening to finish', () async {
    final queue = SourceLoadQueue();
    final opening = Completer<void>();
    final events = <String>[];
    final first = queue.run(() async {
      events.add('opening first');
      await opening.future;
      events.add('opened first');
    });
    final second = queue.run(() async {
      events.add('opening second');
    });

    await Future<void>.delayed(Duration.zero);
    expect(events, ['opening first']);
    expect(queue.processing, isTrue);
    opening.complete();
    await Future.wait([first, second]);
    expect(events, ['opening first', 'opened first', 'opening second']);
    expect(queue.processing, isFalse);
  });

  test('a failed load reports its error and allows a queued retry', () async {
    final queue = SourceLoadQueue();
    final failure = StateError('native initialization failed');
    var retried = false;
    final first = queue.run(() async => throw failure);
    final firstResult = expectLater(first, throwsA(same(failure)));
    final second = queue.run(() async {
      retried = true;
    });

    await firstResult;
    await second;
    expect(retried, isTrue);
    expect(queue.processing, isFalse);
  });

  test(
    'final disposal settles pending loads without recreating a player',
    () async {
      final queue = SourceLoadQueue();
      final opening = Completer<void>();
      final entered = Completer<void>();
      var queuedLoads = 0;
      final first = queue.run(() async {
        entered.complete();
        await opening.future;
      });
      final pending = queue.run(() async {
        queuedLoads += 1;
      });
      await entered.future;
      queue.close();
      await queue.run(() async {
        queuedLoads += 1;
      });
      opening.complete();
      await Future.wait([first, pending]);

      expect(queuedLoads, 0);
      expect(queue.processing, isFalse);
    },
  );
}
