import 'dart:async';

import 'package:ex_piliplus/pages/video/playback_request.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/source_load_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'rapid episode changes cancel stale HTTP, preserving duplicate loads',
    () async {
      final requests = PlaybackRequest<int>();
      var cancelled = 0;
      final operations = <Future<void>>[];
      for (var id = 0; id < 100; id++) {
        final entered = Completer<void>();
        final operation = requests.runCancelable(id, (current, token) async {
          entered.complete();
          await token.whenCancel;
          expect(current(), isFalse);
          cancelled++;
        });
        operations.add(operation);
        await entered.future;
        expect(
          requests.runCancelable(id, (_, _) async => fail('duplicate')),
          same(operation),
        );
      }
      requests.invalidate();
      await Future.wait(operations);
      expect(cancelled, 100);
      expect(requests.isPending, isFalse);
    },
  );

  test(
    'only the latest episode applies even if its predecessor replies later',
    () async {
      final requests = PlaybackRequest<({String bvid, int cid})>();
      final first = Completer<String>();
      final second = Completer<String>();
      final applied = <String>[];
      final pendingFirst = requests.run((bvid: 'first', cid: 1), (
        isCurrent,
      ) async {
        final response = await first.future;
        if (isCurrent()) applied.add(response);
      });
      await Future<void>.delayed(Duration.zero);

      final pendingSecond = requests.run((bvid: 'second', cid: 2), (
        isCurrent,
      ) async {
        final response = await second.future;
        if (isCurrent()) applied.add(response);
      });
      second.complete('second');
      await pendingSecond;
      expect(requests.isPending, isFalse);
      first.complete('first');
      await pendingFirst;
      expect(applied, ['second']);
    },
  );

  test('stale supplemental errors do not clear a current retry', () async {
    final requests = PlaybackRequest<int>();
    final supplement = Completer<void>();
    final entered = Completer<void>();
    final blocked = requests.run(1, (isCurrent) async {
      entered.complete();
      await supplement.future;
    });
    await entered.future;

    requests.invalidate();
    expect(requests.isPending, isFalse);
    final current = Completer<void>();
    final retry = requests.run(1, (_) => current.future);
    supplement.completeError(StateError('old request failed'));
    await blocked;
    expect(requests.isPending, isTrue);
    current.complete();
    await retry;
    expect(requests.isPending, isFalse);
  });

  test(
    'duplicate targets share a request and the current error is returned',
    () async {
      final requests = PlaybackRequest<String>();
      var calls = 0;
      final first = requests.run('current', (_) async {
        calls++;
        throw StateError('current request failed');
      });
      final duplicate = requests.run('current', (_) {
        calls++;
        return Future<void>.value();
      });
      expect(identical(first, duplicate), isTrue);
      await expectLater(first, throwsStateError);
      expect(requests.isPending, isFalse);
      expect(calls, 1);
    },
  );

  test(
    'native loading can skip queued sources and ignore superseded callbacks',
    () async {
      final requests = PlaybackRequest<int>();
      final native = SourceLoadQueue();
      final opening = Completer<void>();
      final started = Completer<void>();
      final opened = <int>[];
      final published = <int>[];

      Future<void> select(int id) => requests.run(
        id,
        (isCurrent) => native.run(() async {
          if (!isCurrent()) return;
          opened.add(id);
          if (id == 1) {
            started.complete();
            await opening.future;
          }
          if (isCurrent()) published.add(id);
        }),
      );

      final a = select(1);
      await started.future;
      final b = select(2);
      await Future<void>.delayed(Duration.zero);
      final c = select(3);
      opening.complete();
      await Future.wait([a, b, c]);
      expect(opened, [1, 3]);
      expect(published, [3]);
    },
  );
}
