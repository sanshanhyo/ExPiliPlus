import 'package:yuri/services/logger.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/network_type_service.dart';
import 'package:yuri/services/service_locator.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';

/// Desktop close events and root disposal may both run on the way out.
/// Stop services that can still write preferences before releasing the boxes.
final appShutdown = AppShutdown(
  stopServices: [
    if (LuaService.supported) LuaService.instance.shutdown,
    disposeAudioSession,
    if (PlatformUtils.isMobile) NetworkTypeService.stop,
  ],
  closeStorage: () => GStorage.close(compact: PlatformUtils.isDesktop),
  report: (error, stack) => LoggerUtils.reportWarning(
    'Application shutdown failed',
    error: error,
    stackTrace: stack,
  ),
);

final class AppShutdown {
  AppShutdown({
    required this.stopServices,
    required this.closeStorage,
    required this.report,
    this.serviceTimeout = const Duration(seconds: 3),
  });

  final Duration serviceTimeout;
  final List<Future<void> Function()> stopServices;
  final Future<void> Function() closeStorage;
  final void Function(Object, StackTrace) report;
  Future<void>? _pending;

  Future<void> run() => _pending ??= Future<void>.microtask(() async {
    // A missing platform reply must not prevent the local database flush.
    // Never time out a Hive write or close operation.
    await Future.wait(
      stopServices.map((stop) => _guard(() => stop().timeout(serviceTimeout))),
    );
    await _guard(closeStorage);
  });

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stack) {
      report(error, stack);
    }
  }
}
