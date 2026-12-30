import 'dart:async' show StreamSubscription, unawaited;
import 'dart:io' show Platform;

import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/plugin/pl_player/models/play_status.dart';
import 'package:yuri/services/audio_focus_coordinator.dart';
import 'package:yuri/services/audio_focus_policy.dart';
import 'package:yuri/services/logger.dart';
import 'package:yuri/services/service_locator.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';

class AudioSessionHandler {
  AudioSessionHandler._(this.session);

  final AudioSession session;
  late final _focus = AudioFocusCoordinator(
    mixWithOthers: Platform.isAndroid && Pref.mixAudioWithOtherApps,
    isPlaying: () => _isPlaying,
    owner: () =>
        videoPlayerServiceHandler?.onPlay ?? PlPlayerController.playOwner,
    perform: _perform,
    changeFocus: session.setActive,
    onError: _reportError,
  );
  late final StreamSubscription<AudioInterruptionEvent> _interruptions;
  late final StreamSubscription<void> _noisy;
  Future<void>? _closing;

  static void _reportError(Object error, StackTrace stackTrace) {
    LoggerUtils.reportWarning(
      'Could not update audio focus',
      error: error,
      stackTrace: stackTrace,
    );
  }

  bool get _isPlaying =>
      videoPlayerServiceHandler?.isPlaying?.call() ??
      (PlPlayerController.getPlayerStatusIfExists() == PlayerStatus.playing);

  static Future<AudioSessionHandler> create({AudioSession? session}) async {
    session ??= await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    return AudioSessionHandler._(session).._listen();
  }

  /// Playback may have started while platform session initialization was slow.
  Future<void> synchronizePlayback() async {
    if (_isPlaying) await setActive(true);
  }

  Future<bool> setActive(bool active, {bool interruption = false}) =>
      _focus.setActive(active, interruption: interruption);

  Future<void> updateMixWithOthers(bool value) async {
    if (Platform.isAndroid) await _focus.updateMixWithOthers(value);
  }

  void _listen() {
    _interruptions = session.interruptionEventStream.listen((event) {
      unawaited(
        _focus.interrupt(
          begin: event.begin,
          kind: switch (event.type) {
            AudioInterruptionType.duck => AudioFocusInterruptionKind.duck,
            AudioInterruptionType.pause => AudioFocusInterruptionKind.pause,
            AudioInterruptionType.unknown => AudioFocusInterruptionKind.unknown,
          },
        ),
      );
    }, onError: _reportError);
    _noisy = session.becomingNoisyEventStream.listen((_) {
      unawaited(_focus.becomingNoisy());
    }, onError: _reportError);
  }

  Future<void> dispose() => _closing ??= Future.wait<void>([
    _focus.close(),
    _interruptions.cancel(),
    _noisy.cancel(),
  ]).then((_) {});

  Future<void> _perform(AudioFocusAction action) async {
    final service = videoPlayerServiceHandler;
    switch (action) {
      case AudioFocusAction.duck:
        await PlPlayerController.setAudioFocusVolumeMultiplierIfExists(0.5);
      case AudioFocusAction.unduck:
        await PlPlayerController.setAudioFocusVolumeMultiplierIfExists(1.0);
      case AudioFocusAction.pause:
        await (service?.onInterruptionPause?.call() ??
            service?.onPause?.call() ??
            PlPlayerController.pauseIfExists(isInterrupt: true));
      case AudioFocusAction.pauseAndDeactivate:
        await (service?.onPause?.call() ?? PlPlayerController.pauseIfExists());
      case AudioFocusAction.resume:
        await (service?.onPlay?.call() ?? PlPlayerController.playIfExists());
    }
  }
}
