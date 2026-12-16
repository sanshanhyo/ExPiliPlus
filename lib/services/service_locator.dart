import 'package:ex_piliplus/services/audio_handler.dart';
import 'package:ex_piliplus/services/audio_service_startup.dart';
import 'package:ex_piliplus/services/audio_session.dart';
import 'package:ex_piliplus/services/logger.dart';

VideoPlayerServiceHandler? videoPlayerServiceHandler;
AudioSessionHandler? audioSessionHandler;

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
  _audioStartup.start();
}
