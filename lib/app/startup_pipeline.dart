import 'dart:async';
import 'dart:io';

typedef StartupAction = FutureOr<void> Function();

/// Names and order are persisted in Android's recovery journal.
enum StartupStage { media, storage, font, cache, platform, theme, interface }

final class StartupPipeline {
  const StartupPipeline({
    required this.media,
    required this.storage,
    required this.font,
    required this.cache,
    required this.platform,
    required this.theme,
    required this.interface,
  });

  final StartupAction media;
  final StartupAction storage;
  final StartupAction font;
  final StartupAction cache;
  final StartupAction platform;
  final StartupAction theme;
  final StartupAction interface;

  Future<void> run({
    bool desktop = false,
    Future<void> Function(String)? beforeStage,
    void Function(StartupStage, Object, StackTrace)? onFailure,
  }) async {
    Future<void> execute(StartupStage stage) async {
      if (beforeStage != null) await beforeStage(stage.name);
      final action = switch (stage) {
        .media => media,
        .storage => storage,
        .font => font,
        .cache => cache,
        .platform => platform,
        .theme => theme,
        .interface => interface,
      };
      try {
        await action();
      } catch (error, stack) {
        onFailure?.call(stage, error, stack);
        rethrow;
      }
    }

    // A recovery journal requires strictly ordered stage transitions.
    if (!desktop || beforeStage != null) {
      for (final stage in StartupStage.values) {
        await execute(stage);
      }
      return;
    }

    await execute(.media);
    await execute(.storage);
    // These use separate resources and all read the now-open settings box.
    // Wait for every sibling on failure before bootstrap closes that box.
    await Future.wait<void>([
      execute(.font),
      execute(.cache),
      execute(.theme),
    ]);
    await execute(.platform);
    await execute(.interface);
  }
}

/// Only retry transient file access during open, before account restoration,
/// onboarding writes or plugin registration. Android owns its restart policy.
Future<void> openStartupStorage(
  Future<void> Function() open, {
  required bool desktop,
  Duration retryDelay = const Duration(milliseconds: 150),
}) async {
  try {
    await open();
  } on FileSystemException {
    if (!desktop) rethrow;
    await Future<void>.delayed(retryDelay);
    await open();
  }
}
