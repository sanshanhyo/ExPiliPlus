import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:ex_piliplus/services/audio_handler.dart';
import 'package:ex_piliplus/services/audio_session.dart';
import 'package:ex_piliplus/services/service_locator.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _MemoryBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAudioSession implements AudioSession {
  final calls = <bool>[];
  Completer<bool>? nextResult;

  @override
  Future<void> configure(AudioSessionConfiguration configuration) async {}

  @override
  Stream<AudioInterruptionEvent> get interruptionEventStream =>
      const Stream.empty();

  @override
  Stream<void> get becomingNoisyEventStream => const Stream.empty();

  @override
  Future<bool> setActive(
    bool active, {
    AVAudioSessionSetActiveOptions? avAudioSessionSetActiveOptions,
    AndroidAudioFocusGainType? androidAudioFocusGainType,
    AndroidAudioAttributes? androidAudioAttributes,
    bool? androidWillPauseWhenDucked,
    AudioSessionConfiguration fallbackConfiguration =
        const AudioSessionConfiguration.music(),
  }) {
    calls.add(active);
    final pending = nextResult;
    nextResult = null;
    return pending?.future ?? Future.value(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    GStorage.setting = _MemoryBox();
    videoPlayerServiceHandler = VideoPlayerServiceHandler();
  });

  test('idle initialization leaves audio focus untouched', () async {
    videoPlayerServiceHandler!.isPlaying = () => false;
    final session = _FakeAudioSession();
    final handler = await AudioSessionHandler.create(session: session);

    await handler.synchronizePlayback();

    expect(session.calls, isEmpty);
  });

  test(
    'a pause waits for late initial activation and takes effect last',
    () async {
      videoPlayerServiceHandler!.isPlaying = () => true;
      final activation = Completer<bool>();
      final session = _FakeAudioSession()..nextResult = activation;
      final handler = await AudioSessionHandler.create(session: session);

      final initialFocus = handler.synchronizePlayback();
      await Future<void>.delayed(Duration.zero);
      final pausedFocus = handler.setActive(false);
      await Future<void>.delayed(Duration.zero);

      expect(session.calls, [true]);
      activation.complete(true);
      await initialFocus;
      expect(await pausedFocus, isTrue);
      expect(session.calls, [true, false]);
    },
  );

  test('failed focus activation does not poison later requests', () async {
    final activation = Completer<bool>();
    final session = _FakeAudioSession()..nextResult = activation;
    final handler = await AudioSessionHandler.create(session: session);

    final failedFocus = handler.setActive(true);
    await Future<void>.delayed(Duration.zero);
    activation.completeError(StateError('audio focus unavailable'));

    expect(await failedFocus, isFalse);
    expect(await handler.setActive(false), isTrue);
    expect(session.calls, [true, false]);
  });
}
