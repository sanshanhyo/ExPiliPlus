import 'dart:async';

import 'package:ex_piliplus/services/audio_service_startup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a pending media connection does not block session initialization',
    () async {
      final mediaConnection = Completer<void>();
      var sessionReady = false;
      var mediaCalls = 0;
      var sessionCalls = 0;
      final errors = <Object>[];
      final startup = AudioServiceStartup(
        initializeMediaService: () {
          mediaCalls++;
          return mediaConnection.future;
        },
        initializeAudioSession: () async {
          sessionCalls++;
          sessionReady = true;
        },
        onError: (_, error, _) => errors.add(error),
      );

      startup
        ..start()
        ..start();
      await Future<void>.delayed(Duration.zero);

      expect(sessionReady, isTrue);
      expect(mediaConnection.isCompleted, isFalse);
      expect(mediaCalls, 1);
      expect(sessionCalls, 1);

      mediaConnection.complete();
      await Future<void>.delayed(Duration.zero);
      startup.start();
      expect(mediaCalls, 1);
      expect(sessionCalls, 1);
      expect(errors, isEmpty);
    },
  );

  test(
    'late failures are handled without starting another native init',
    () async {
      final mediaConnection = Completer<void>();
      final sessionConnection = Completer<void>();
      final errors = <(String, Object)>[];
      var mediaCalls = 0;
      final startup = AudioServiceStartup(
        initializeMediaService: () {
          mediaCalls++;
          return mediaConnection.future;
        },
        initializeAudioSession: () => sessionConnection.future,
        onError: (service, error, _) => errors.add((service, error)),
      )..start();

      final mediaError = StateError('service disconnected');
      final sessionError = StateError('audio session unavailable');
      mediaConnection.completeError(mediaError);
      sessionConnection.completeError(sessionError);
      await Future<void>.delayed(Duration.zero);
      startup.start();

      expect(errors, [
        ('media service', mediaError),
        ('audio session', sessionError),
      ]);
      expect(mediaCalls, 1);
    },
  );

  test('a synchronous media setup failure still starts the session', () async {
    final errors = <Object>[];
    var sessionReady = false;
    final error = StateError('service construction failed');
    AudioServiceStartup(
      initializeMediaService: () => throw error,
      initializeAudioSession: () async => sessionReady = true,
      onError: (_, error, _) => errors.add(error),
    ).start();
    await Future<void>.delayed(Duration.zero);

    expect(sessionReady, isTrue);
    expect(errors, [error]);
  });
}
