import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/plugin/pl_player/utils/media_uri.dart';
import 'package:yuri/plugin/pl_player/utils/native_source_queue.dart';
import 'package:yuri/plugin/pl_player/utils/playback_session.dart';

void main() {
  test(
    'a blocked native open retains only the latest pending source',
    () async {
      final queue = NativeSourceQueue();
      final entered = Completer<void>();
      final gate = Completer<void>();
      final opened = <int>[];
      final first = queue.replace((load) async {
        await load.open(
          openPaused: () {
            entered.complete();
            return gate.future;
          },
          stop: () async => opened.add(-1),
        );
      }, isCurrent: () => true);
      await entered.future;
      var retired = 0;
      final pending = <Future<void>>[];
      for (var i = 0; i < 2000; i++) {
        final operation = queue.replace((_) async {
          opened.add(i);
        }, isCurrent: () => true);
        pending.add(operation.then<void>((_) => retired++));
      }
      await Future<void>.delayed(Duration.zero);
      expect(retired, 1999);
      expect(opened, isEmpty);
      expect(queue.processing, isTrue);
      gate.complete();
      await Future.wait([first, ...pending]);
      expect(opened, [-1, 1999]);
      expect(queue.processing, isFalse);
    },
  );

  test('retries for the same revision retain their FIFO ordering', () async {
    final queue = NativeSourceQueue();
    final calls = <int>[];
    final a = queue.replace((_) async => calls.add(1), isCurrent: () => true);
    final b = queue.runCurrent(
      (_) async => calls.add(2),
      isCurrent: () => true,
    );
    final c = queue.runCurrent(
      (_) async => calls.add(3),
      isCurrent: () => true,
    );
    await Future.wait([a, b, c]);
    expect(calls, [1, 2, 3]);
  });

  test(
    'retired failures are reported without blocking the next load',
    () async {
      final errors = <Object>[];
      final queue = NativeSourceQueue(
        onRetiredError: (error, _) => errors.add(error),
      );
      final openError = StateError('open');
      final stopError = StateError('stop');
      final releaseError = StateError('release');
      var selected = true;
      await queue.replace((load) async {
        await load.open(
          openPaused: () {
            selected = false;
            return Future<void>.error(openError);
          },
          stop: () async => throw stopError,
        );
      }, isCurrent: () => selected);
      var committed = false;
      await queue.replace((load) async {
        committed = load.isCurrent();
      }, isCurrent: () => true);
      await queue.close(() async => throw releaseError);
      expect(committed, isTrue);
      expect(errors, [openError, stopError, releaseError]);
    },
  );

  test(
    'a stale native open is unloaded before the latest source starts',
    () async {
      final queue = NativeSourceQueue();
      final entered = Completer<void>();
      final release = Completer<void>();
      String? nativeMedia;
      final events = <String>[];

      Future<void> select(String id) => queue.replace((load) async {
        await load.open(
          openPaused: () async {
            expect(nativeMedia, isNull);
            if (id == 'A') {
              entered.complete();
              await release.future;
            }
            nativeMedia = id;
            events.add('opened $id');
          },
          stop: () async {
            events.add('unloaded $nativeMedia');
            nativeMedia = null;
          },
        );
        if (load.isCurrent()) events.add('published $id');
      }, isCurrent: () => true);

      final a = select('A');
      await entered.future;
      final b = select('B');
      final c = select('C');
      release.complete();
      await Future.wait([a, b, c]);
      expect(events, ['opened A', 'unloaded A', 'opened C', 'published C']);
      expect(nativeMedia, 'C');
      expect(queue.processing, isFalse);
    },
  );

  test('a covered route rolls back an open even without a successor', () async {
    final owner = PlaybackOwnership()..activate(PlaybackSession());
    final queue = NativeSourceQueue();
    final started = Completer<void>();
    final release = Completer<void>();
    var stopped = false;
    final run = queue.replace((load) async {
      await load.open(
        openPaused: () async {},
        stop: () async => stopped = true,
      );
      started.complete();
      await release.future; // post-open rate adjustment
    }, isCurrent: owner.capture());
    await started.future;
    owner.activate(null);
    release.complete();
    await run;
    expect(stopped, isTrue);
  });

  test(
    'closing waits for native open and disposes once, dropping pending work',
    () async {
      final queue = NativeSourceQueue();
      final started = Completer<void>();
      final release = Completer<void>();
      final events = <String>[];
      final run = queue.runCurrent((load) async {
        await load.open(
          openPaused: () async {
            started.complete();
            await release.future;
            events.add('opened');
          },
          stop: () async => fail('dispose already unloads media'),
        );
        if (load.isCurrent()) events.add('played');
      }, isCurrent: () => true);
      await started.future;
      final next = queue.replace(
        (_) async => fail('queued'),
        isCurrent: () => true,
      );
      final closing = queue.close(() async => events.add('disposed'));
      expect(queue.close(() async => fail('disposed twice')), same(closing));
      expect(events, isEmpty);
      release.complete();
      await Future.wait([run, next, closing]);
      await queue.replace(
        (_) async => fail('recreated'),
        isCurrent: () => true,
      );
      expect(events, ['opened', 'disposed']);
    },
  );

  test('retry pause does not unload the current media', () async {
    final queue = NativeSourceQueue();
    var play = true;
    var opened = false;
    await queue.runCurrent((load) async {
      await load.open(
        openPaused: () async {
          opened = true;
          play = false;
        },
        stop: () async => fail('manual resume must remain available'),
      );
      if (play && load.isCurrent()) fail('cancelled retry played');
    }, isCurrent: () => true);
    expect(opened, isTrue);
  });

  test('a failed operation does not block final native release', () async {
    final queue = NativeSourceQueue();
    var released = false;
    await expectLater(
      queue.replace(
        (_) async => throw StateError('init'),
        isCurrent: () => true,
      ),
      throwsStateError,
    );
    await queue.close(() async => released = true);
    expect(released, isTrue);
  });

  test('EDL uses UTF-8 byte lengths and preserves single-track sources', () {
    expect(mediaUri('v', null, audioOnly: false), 'v');
    expect(mediaUri('v', '', audioOnly: true), 'v');
    expect(mediaUri('v', 'a', audioOnly: true), 'a');
    expect(
      mediaUri('视;频', '音', audioOnly: false),
      'edl://!no_clip;!no_chapters;%7%视;频;!new_stream;!no_clip;!no_chapters;%3%音',
    );
  });
}
