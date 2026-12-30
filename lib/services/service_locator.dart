import 'package:yuri/services/audio_handler.dart';
import 'package:yuri/services/audio_service_startup.dart';
import 'package:yuri/services/audio_session.dart';
import 'package:yuri/services/logger.dart';

VideoPlayerServiceHandler? videoPlayerServiceHandler;
AudioSessionHandler? audioSessionHandler;
Future<void>? _audioShutdown;

/// Final application shutdown must not wait for a platform channel that may
/// never connect. A session completing afterwards disposes itself on arrival.
Future<void> disposeAudioSession() {
  final session = audioSessionHandler;
  audioSessionHandler = null;
  return _audioShutdown ??= session?.dispose() ?? Future.value();
}

final _audioStartup = AudioServiceStartup(
  initializeMediaService: () async {
    // Pages can attach callbacks and publish playback before Android connects.
    // The same handler and its replaying streams are then attached to the
    // platform, preserving those callbacks and the latest media state.
    final handler = videoPlayerServiceHandler ??= VideoPlayerServiceHandler();
    await initAudioService(handler);
  },
  initializeAudioSession: () async {
    final handler = await AudioSessionHandler.create();
    if (_audioShutdown != null) {
      await handler.dispose();
      return;
    }
    audioSessionHandler = handler;
    await handler.synchronizePlayback();
  },
  onError: (service, error, stackTrace) {
    LoggerUtils.reportWarning(
      'Could not initialize $service',
      error: error,
      stackTrace: stackTrace,
    );
  },
);

void setupServiceLocator() {
  if (_audioShutdown == null) _audioStartup.start();
}
