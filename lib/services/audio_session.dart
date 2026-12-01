import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/models/play_status.dart';
import 'package:ex_piliplus/services/audio_focus_policy.dart';
import 'package:ex_piliplus/services/logger.dart';
import 'package:ex_piliplus/services/service_locator.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';

class AudioSessionHandler {
  AudioSessionHandler._(this.session)
    : _policy = AudioFocusPolicy(
        mixWithOthers: Platform.isAndroid && Pref.mixAudioWithOtherApps,
      );

  final AudioSession session;
  final AudioFocusPolicy _policy;
  bool _handlingInterruption = false;
  Future<bool> _focusUpdate = Future.value(true);

  bool get _isPlaying =>
      videoPlayerServiceHandler?.isPlaying?.call() ??
      (PlPlayerController.getPlayerStatusIfExists() == PlayerStatus.playing);

  static Future<AudioSessionHandler> create({AudioSession? session}) async {
    session ??= await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    final handler = AudioSessionHandler._(session).._listen();
    return handler;
  }

  /// Playback may have started while platform session initialization was slow.
  Future<void> synchronizePlayback() async {
    if (_isPlaying) await setActive(true);
  }

  Future<bool> setActive(bool active) {
    // The iOS plugin dispatches setActive to concurrent background threads.
    // Keep a late activation from completing after a subsequent pause.
    return _focusUpdate = _focusUpdate.then((_) => _setActive(active));
  }

  Future<bool> _setActive(bool active) async {
    try {
      if (!active) {
        if (!_handlingInterruption) {
          await _applyActions(_policy.deactivateManually());
        }
      } else if (!_policy.shouldRequestFocus) {
        return true;
      }
      return await session.setActive(active);
    } catch (error, stackTrace) {
      LoggerUtils.reportWarning(
        'Could not change audio session focus',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Future<void> updateMixWithOthers(bool value) async {
    if (!Platform.isAndroid) return;
    final transition = _policy.updateMixWithOthers(
      value,
      isPlaying: _isPlaying,
    );
    if (transition.releaseFocus) {
      await setActive(false);
    } else if (transition.requestFocus) {
      await setActive(true);
    }
    await _applyActions(transition.actions);
  }

  void _listen() {
    session.interruptionEventStream.listen((event) {
      unawaited(_handleInterruption(event));
    });

    // 耳机拔出暂停
    session.becomingNoisyEventStream.listen((_) {
      unawaited(_applyActions(_policy.handleBecomingNoisy()));
    });
  }

  Future<void> _handleInterruption(AudioInterruptionEvent event) {
    final actions = _policy.handleInterruption(
      begin: event.begin,
      kind: switch (event.type) {
        AudioInterruptionType.duck => AudioFocusInterruptionKind.duck,
        AudioInterruptionType.pause => AudioFocusInterruptionKind.pause,
        AudioInterruptionType.unknown => AudioFocusInterruptionKind.unknown,
      },
      isPlaying: _isPlaying,
    );
    return _applyActions(actions);
  }

  Future<void> _applyActions(List<AudioFocusAction> actions) async {
    for (final action in actions) {
      switch (action) {
        case AudioFocusAction.duck:
          await PlPlayerController.setAudioFocusVolumeMultiplierIfExists(0.5);
          break;
        case AudioFocusAction.unduck:
          await PlPlayerController.setAudioFocusVolumeMultiplierIfExists(1.0);
          break;
        case AudioFocusAction.pause:
          _handlingInterruption = true;
          try {
            await (videoPlayerServiceHandler?.onPause?.call() ??
                PlPlayerController.pauseIfExists(isInterrupt: true));
          } finally {
            _handlingInterruption = false;
          }
          break;
        case AudioFocusAction.pauseAndDeactivate:
          await (videoPlayerServiceHandler?.onPause?.call() ??
              PlPlayerController.pauseIfExists());
          break;
        case AudioFocusAction.resume:
          await (videoPlayerServiceHandler?.onPlay?.call() ??
              PlPlayerController.playIfExists());
          break;
      }
    }
  }
}
