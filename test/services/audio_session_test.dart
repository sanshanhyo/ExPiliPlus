import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:yuri/services/audio_handler.dart';
import 'package:yuri/services/audio_session.dart';
import 'package:yuri/services/service_locator.dart';
import 'package:yuri/utils/storage.dart';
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

  final interruptions = StreamController<AudioInterruptionEvent>.broadcast(
    sync: true,
  );
  final noisy = StreamController<void>.broadcast(sync: true);

  @override
  Stream<AudioInterruptionEvent> get interruptionEventStream =>
      interruptions.stream;

  @override
  Stream<void> get becomingNoisyEventStream => noisy.stream;

  void interrupt(bool begin) => interruptions.add(
    AudioInterruptionEvent(begin, AudioInterruptionType.pause),
  );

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
  });

  setUp(() {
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

  test(
    'interruption end waits for pause and its nested focus update',
    () async {
      final session = _FakeAudioSession();
      final handler = await AudioSessionHandler.create(session: session);
      final pause = Completer<void>();
      final started = Completer<void>();
      final resumed = Completer<void>();
      final events = <String>[];
      videoPlayerServiceHandler!.isPlaying = () => true;
      videoPlayerServiceHandler!.onInterruptionPause = () async {
        started.complete();
        await pause.future;
        await handler.setActive(false, interruption: true);
        events.add('pause');
      };
      videoPlayerServiceHandler!.onPlay = () async {
        await handler.setActive(true);
        events.add('resume');
        resumed.complete();
      };

      session.interrupt(true);
      await started.future;
      session.interrupt(false);
      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
      pause.complete();
      await resumed.future;
      expect(session.calls, [false, true]);
      expect(events, ['pause', 'resume']);
      await handler.dispose();
    },
  );

  test('headphone removal during a pause cancels automatic resume', () async {
    final session = _FakeAudioSession();
    final handler = await AudioSessionHandler.create(session: session);
    final pause = Completer<void>();
    final events = <String>[];
    videoPlayerServiceHandler!.isPlaying = () => true;
    videoPlayerServiceHandler!.onInterruptionPause = () => pause.future;
    videoPlayerServiceHandler!.onPause = () async => events.add('noisy');
    videoPlayerServiceHandler!.onPlay = () async => events.add('resume');
    session.interrupt(true);
    session.noisy.add(null);
    session.interrupt(false);
    await Future<void>.delayed(Duration.zero);
    expect(events, isEmpty);
    pause.complete();
    await Future<void>.delayed(Duration.zero);
    expect(events, ['noisy']);
    await handler.dispose();
  });

  test('manual pause while focus is busy invalidates pending resume', () async {
    final session = _FakeAudioSession();
    final handler = await AudioSessionHandler.create(session: session);
    final gate = Completer<bool>();
    session.nextResult = gate;
    final initial = handler.setActive(true);
    var resumed = false;
    videoPlayerServiceHandler!.isPlaying = () => true;
    videoPlayerServiceHandler!.onInterruptionPause = () async {};
    videoPlayerServiceHandler!.onPlay = () async => resumed = true;
    session.interrupt(true);
    await Future<void>.delayed(Duration.zero);
    final manual = handler.setActive(false);
    session.interrupt(false);
    await Future<void>.delayed(Duration.zero);
    gate.complete(true);
    await Future.wait([initial, manual]);
    expect(resumed, isFalse);
    expect(session.calls, [true, false]);
    await handler.dispose();
  });

  test('a new playback owner cannot inherit a previous interruption', () async {
    final session = _FakeAudioSession();
    final handler = await AudioSessionHandler.create(session: session);
    final events = <String>[];
    videoPlayerServiceHandler!.isPlaying = () => true;
    videoPlayerServiceHandler!.onPause = () async => events.add('paused');
    videoPlayerServiceHandler!.onPlay = () async => events.add('resumed first');
    session.interrupt(true);
    await Future<void>.delayed(Duration.zero);
    videoPlayerServiceHandler!.onPlay = () async =>
        events.add('resumed second');
    session.interrupt(false);
    await Future<void>.delayed(Duration.zero);
    expect(events, ['paused']);
    await handler.dispose();
  });

  test(
    'shutdown cancels subscriptions and drops queued interruptions',
    () async {
      final session = _FakeAudioSession();
      final handler = await AudioSessionHandler.create(session: session);
      var paused = false;
      videoPlayerServiceHandler!.isPlaying = () => true;
      videoPlayerServiceHandler!.onPause = () async => paused = true;
      session.interrupt(true);
      final done = handler.dispose();
      expect(handler.dispose(), same(done));
      await done;
      expect(session.noisy.hasListener, isFalse);
      expect(session.interruptions.hasListener, isFalse);
      expect(await handler.setActive(true), isFalse);
      expect(paused, isFalse);
    },
  );
}
