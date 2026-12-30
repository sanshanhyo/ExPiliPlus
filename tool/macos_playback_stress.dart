// Run via tool/macos_playback_stress.sh. Uses local, silent video and a null
// video sink. No window, network requests, account data or system audio output.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:yuri/plugin/pl_player/utils/native_source_queue.dart';

Future<void> _until(bool Function() predicate, String step) async {
  final clock = Stopwatch()..start();
  while (!predicate()) {
    if (clock.elapsed > const Duration(seconds: 4)) {
      fail('Timed out waiting for $step');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  test('macOS libmpv opens, replaces, seeks and disposes local media', () async {
    final fixtures = Platform.environment['YURI_PLAYBACK_FIXTURES']!;
    MediaKit.ensureInitialized(
      libmpv: Platform.environment['LIBMPV_LIBRARY_PATH']!,
    );
    final errors = <String>[];
    var decodes = 0;
    var releases = 0;
    for (var cycle = 0; cycle < 4; cycle++) {
      final player = await Player.create(
        configuration: const PlayerConfiguration(
          vo: 'null',
          options: {'ao': 'null', 'vid': 'auto', 'hwdec': 'no', 'audio': 'no'},
        ),
      );
      final subscription = player.stream.error.listen(errors.add);
      final queue = NativeSourceQueue();
      Future<void> release() async {
        releases++;
        await subscription.cancel();
        await player.dispose();
      }

      Future<void> open(int width, {Completer<void>? started}) {
        return queue.replace((load) async {
          await load.open(
            openPaused: () {
              final result = player.open(
                Media('$fixtures/$width.mp4'),
                play: false,
              );
              started?.complete();
              return result;
            },
            stop: player.stop,
          );
          if (load.isCurrent()) await player.play();
        }, isCurrent: () => true);
      }

      try {
        for (final width in [320, 480, 320, 480]) {
          await open(width);
          await _until(
            () =>
                player.state.width == width &&
                player.state.position.inMilliseconds >= 80,
            'decoding $width',
          );
          await player.pause();
          await player.seek(const Duration(seconds: 1));
          await _until(
            () => player.state.position.inMilliseconds >= 900,
            'seek',
          );
          decodes++;
        }
        final entered = Completer<void>();
        final original = open(320, started: entered);
        await entered.future;
        await Future.wait([
          original,
          for (var i = 0; i < 50; i++) open(i.isEven ? 480 : 320),
        ]);
        await _until(
          () =>
              player.state.width == 320 &&
              player.state.position.inMilliseconds >= 80,
          'latest replacement',
        );
        decodes++;
        final retiring = Completer<void>();
        final last = open(480, started: retiring);
        await retiring.future;
        await Future.wait([last, queue.close(release), queue.close(release)]);
        expect(queue.processing, isFalse);
      } finally {
        await queue.close(release);
      }
      stdout.writeln(
        'cycle=$cycle decoded=$decodes released=$releases rss=${ProcessInfo.currentRss}',
      );
    }
    // NativePlayer uses a five-second delayed mpv_terminate_destroy.
    await Future<void>.delayed(const Duration(seconds: 6));
    stdout.writeln('afterNativeRelease rss=${ProcessInfo.currentRss}');
    expect(errors, isEmpty);
    expect(decodes, 20);
    expect(releases, 4);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
