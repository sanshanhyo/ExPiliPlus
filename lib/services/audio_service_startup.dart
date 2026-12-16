import 'dart:async' show unawaited;

/// Starts optional platform audio integration without holding up the app UI.
///
/// AudioService supports a single initialization per process. In particular, a
/// slow connection must keep using its original attempt and handler.
class AudioServiceStartup {
  AudioServiceStartup({
    required this.initializeMediaService,
    required this.initializeAudioSession,
    required this.onError,
  });

  final Future<void> Function() initializeMediaService;
  final Future<void> Function() initializeAudioSession;
  final void Function(String service, Object error, StackTrace stackTrace)
  onError;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    unawaited(_initialize('media service', initializeMediaService));
    unawaited(_initialize('audio session', initializeAudioSession));
  }

  Future<void> _initialize(
    String service,
    Future<void> Function() initialize,
  ) async {
    try {
      await initialize();
    } catch (error, stackTrace) {
      onError(service, error, stackTrace);
    }
  }
}
