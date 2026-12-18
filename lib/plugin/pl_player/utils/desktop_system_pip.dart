import 'dart:async';
import 'dart:io' show Platform;

import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

/// Connects macOS Picture in Picture to the same media_kit player and texture.
abstract final class DesktopSystemPictureInPicture {
  static const _channel = MethodChannel(
    'io.github.sanshanhyo.expiliplus/desktop_pip',
  );
  static _PictureInPicturePlayback? _current;
  static int _requestId = 0;

  /// Returns false if the platform window could not start and the caller can
  /// fall back to the legacy floating window.
  static Future<bool> toggle(PlPlayerController owner) async {
    if (!Platform.isMacOS) return false;
    if (stopIfActive()) return true;

    final player = owner.videoPlayerController;
    final textureId = owner.videoController?.id.value;
    if (player == null || textureId == null || owner.onlyPlayAudio.value) {
      return false;
    }

    final session = _PictureInPicturePlayback(
      ++_requestId,
      owner,
      player,
      textureId,
    );
    _current = session;
    _channel.setMethodCallHandler(_handle);
    var started = false;
    try {
      started =
          await _channel.invokeMethod<bool>('start', {
            'id': session.id,
            'textureId': textureId,
            ..._stateArguments(session.state),
          }) ??
          false;
    } on MissingPluginException {
      // Existing builds and other platforms can keep using the legacy window.
    } on PlatformException catch (error) {
      if (kDebugMode) {
        debugPrint('Unable to start macOS Picture in Picture: $error');
      }
    }

    if (!identical(_current, session) || session.stopping) return true;
    if (!session.isAttached) {
      stopIfActive();
      return true;
    }
    if (!started) {
      _clear(session);
      return false;
    }

    session.timer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      unawaited(_refresh(session));
    });
    unawaited(_refresh(session));
    return true;
  }

  static bool stopIfAttached(PlPlayerController owner) =>
      identical(_current?.owner, owner) && stopIfActive();

  static bool stopIfActive() {
    final session = _current;
    if (session == null) return false;
    if (!session.stopping) {
      session.stopping = true;
      session.timer?.cancel();
      unawaited(_stop(session));
    }
    return true;
  }

  static Future<void> _stop(_PictureInPicturePlayback session) async {
    try {
      await _channel.invokeMethod<void>('stop', {'id': session.id});
    } on MissingPluginException {
      // The platform window is unavailable.
    } on PlatformException catch (error) {
      if (kDebugMode) {
        debugPrint('Unable to stop macOS Picture in Picture: $error');
      }
    } finally {
      _clear(session);
    }
  }

  static void _clear(_PictureInPicturePlayback session) {
    session.timer?.cancel();
    if (identical(_current, session)) _current = null;
  }

  static Future<void> _handle(MethodCall call) async {
    final session = _current;
    final arguments = call.arguments;
    if (session == null || arguments is! Map || arguments['id'] != session.id) {
      return;
    }
    if (call.method == 'stopped') {
      _clear(session);
      return;
    }
    // Native controls can be pressed again before the previous player command
    // completes. Apply each requested state after the previous command settles.
    session.pendingControl = session.pendingControl.then((_) async {
      if (!identical(_current, session) ||
          session.stopping ||
          !session.isAttached) {
        return;
      }
      try {
        await _control(session, call.method, arguments);
      } catch (error) {
        if (kDebugMode) {
          debugPrint('macOS Picture in Picture control failed: $error');
        }
      }
      await _refresh(session);
    });
    await session.pendingControl;
  }

  static Future<void> _control(
    _PictureInPicturePlayback session,
    String method,
    Map<dynamic, dynamic> arguments,
  ) async {
    final owner = session.owner;
    switch (method) {
      case 'setPlaying':
        final playing = arguments['playing'];
        if (playing is bool && session.state.playing != playing) {
          await owner.onDoubleTapCenter();
        }
      case 'skip':
        final offset = arguments['offset'];
        final state = session.state;
        if (offset is int && !state.live && state.duration > 0) {
          final milliseconds = (state.position + offset).clamp(
            0,
            state.duration,
          );
          await owner.seekToFromUser(Duration(milliseconds: milliseconds));
        }
    }
  }

  static Future<void> _refresh(_PictureInPicturePlayback session) async {
    if (!identical(_current, session) || session.stopping || session.updating) {
      return;
    }
    if (!session.isAttached) {
      stopIfActive();
      return;
    }
    final state = session.state;
    if (state == session.lastState) return;
    session
      ..lastState = state
      ..updating = true;
    try {
      await _channel.invokeMethod<void>('update', {
        'id': session.id,
        ..._stateArguments(state),
      });
    } on MissingPluginException {
      _clear(session);
    } on PlatformException catch (error) {
      if (kDebugMode) {
        debugPrint('Unable to update macOS Picture in Picture: $error');
      }
      if (identical(_current, session)) stopIfActive();
    } finally {
      session.updating = false;
    }
  }

  static Map<String, Object> _stateArguments(_PlaybackState state) => {
    'playing': state.playing,
    'buffering': state.buffering,
    'live': state.live,
    'duration': state.duration,
    'position': state.position,
    'speed': state.speed,
  };
}

typedef _PlaybackState = ({
  bool playing,
  bool buffering,
  bool live,
  int duration,
  int position,
  double speed,
});

final class _PictureInPicturePlayback {
  _PictureInPicturePlayback(this.id, this.owner, this.player, this.textureId);

  final int id;
  final PlPlayerController owner;
  final Player player;
  final int textureId;
  Timer? timer;
  Future<void> pendingControl = Future.value();
  _PlaybackState? lastState;
  bool stopping = false;
  bool updating = false;

  bool get isAttached =>
      identical(owner.videoPlayerController, player) &&
      owner.videoController?.id.value == textureId &&
      !owner.onlyPlayAudio.value;

  _PlaybackState get state {
    final current = player.state;
    final duration = current.duration.inMilliseconds;
    return (
      playing: current.playing && !current.completed,
      buffering: current.buffering,
      live: owner.isLive,
      duration: duration > 0 ? duration : owner.durationInMilliseconds,
      position: current.position.inMilliseconds,
      speed: current.rate,
    );
  }
}
