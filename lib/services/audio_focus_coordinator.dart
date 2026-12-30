import 'package:yuri/services/audio_focus_policy.dart';

/// The policy and its playback side effects run in event order. Platform
/// focus changes need their own queue: a pause action can itself await one.
final class AudioFocusCoordinator {
  AudioFocusCoordinator({
    required bool mixWithOthers,
    required this.isPlaying,
    required this.owner,
    required this.perform,
    required this.changeFocus,
    required this.onError,
  }) : _policy = AudioFocusPolicy(mixWithOthers: mixWithOthers);

  final AudioFocusPolicy _policy;
  final bool Function() isPlaying;
  final Object? Function() owner;
  final Future<void> Function(AudioFocusAction action) perform;
  final Future<bool> Function(bool active) changeFocus;
  final void Function(Object error, StackTrace stackTrace) onError;

  Future<void> _events = Future.value();
  Future<bool> _focus = Future.value(true);
  Object? _interruptedOwner;
  bool _closed = false;

  Future<void> _enqueue(Future<void> Function() action) {
    return _events = _events.then((_) async {
      if (_closed) return;
      try {
        await action();
      } catch (error, stackTrace) {
        _policy.deactivateManually();
        _interruptedOwner = null;
        onError(error, stackTrace);
      }
    });
  }

  Future<void> _perform(List<AudioFocusAction> actions) async {
    for (final action in actions) {
      if (_closed) return;
      if (action == AudioFocusAction.pause) _interruptedOwner = owner();
      if (action == AudioFocusAction.resume) {
        final pausedOwner = _interruptedOwner;
        _interruptedOwner = null;
        if (pausedOwner != owner()) continue;
      }
      await perform(action);
    }
  }

  Future<void> interrupt({
    required bool begin,
    required AudioFocusInterruptionKind kind,
  }) => _enqueue(
    () => _perform(
      _policy.handleInterruption(
        begin: begin,
        kind: kind,
        isPlaying: isPlaying(),
      ),
    ),
  );

  Future<void> becomingNoisy() =>
      _enqueue(() => _perform(_policy.handleBecomingNoisy()));

  Future<void> updateMixWithOthers(bool value) => _enqueue(() async {
    final transition = _policy.updateMixWithOthers(
      value,
      isPlaying: isPlaying(),
    );
    if (transition.releaseFocus) {
      await setActive(false, interruption: true);
    } else if (transition.requestFocus) {
      await setActive(true);
    }
    await _perform(transition.actions);
  });

  Future<bool> setActive(bool active, {bool interruption = false}) {
    if (_closed) return Future.value(false);
    // Invalidate automatic resume at the time the user pauses, even if a
    // previous platform activation is still pending on another thread.
    final actions = !active && !interruption
        ? _policy.deactivateManually()
        : const <AudioFocusAction>[];
    if (!active && !interruption) _interruptedOwner = null;
    return _focus = _focus.then((_) async {
      if (_closed) return false;
      try {
        await _perform(actions);
        if (active && !_policy.shouldRequestFocus) return true;
        return await changeFocus(active);
      } catch (error, stackTrace) {
        onError(error, stackTrace);
        return false;
      }
    });
  }

  Future<void> close() async {
    _closed = true;
    await _events;
    await _focus;
  }
}
