import 'dart:async';
import 'dart:ui' show FlutterView;

import 'package:ex_piliplus/services/logger.dart';
import 'package:ex_piliplus/services/startup_configuration.dart';
import 'package:ex_piliplus/services/startup_journal.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:hive_ce/hive.dart';

enum StartupRecoveryStatus {
  starting,
  healthy,
  recovering,
  reopen,
  blocked,
  unavailable,
}

StartupRecoveryController? startupRecoveryController;

/// Coordinates a single Android process. A recovery always starts in a fresh
/// process, because Hive, Get controllers and native plugins cannot be reset by
/// calling main a second time in the current isolate.
class StartupRecoveryController with WidgetsBindingObserver {
  StartupRecoveryController({
    required this.journal,
    required this.restartApp,
    this.closeApp,
    this.onReady,
    Future<void>? firstFrameRasterized,
    this.stabilityWindow = const Duration(seconds: 2),
  }) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _knownBackground =
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.paused;
    WidgetsBinding.instance.addObserver(this);
    (firstFrameRasterized ??
            WidgetsBinding.instance.waitUntilFirstFrameRasterized)
        .then((_) {
          if (_disposed) return;
          _rasterized = true;
          _scheduleHealthy();
        });
  }

  final StartupJournal journal;
  final Future<void> Function() restartApp;
  final Future<void> Function()? closeApp;
  final void Function(String kind)? onReady;
  final Duration stabilityWindow;
  final status = ValueNotifier(StartupRecoveryStatus.starting);
  StartupDecision? _decision;
  Map<String, Object?>? _candidate;
  Box<dynamic>? _settings;
  Timer? _healthyTimer;
  ErrorWidgetBuilder? _previousErrorBuilder;
  ErrorWidgetBuilder? _errorBuilder;
  bool _rootPainted = false;
  bool _recoveryReadyReported = false;
  bool _rasterized = false;
  bool _foreground = true;
  bool _knownBackground = false;
  bool _handlingFailure = false;
  bool _disposed = false;
  bool _disabled = false;
  bool _restartPending = false;
  bool _restartInvoked = false;
  Route<dynamic>? _startupRoute;
  bool get active =>
      !_disposed &&
      !_handlingFailure &&
      status.value == StartupRecoveryStatus.starting;

  Future<void> begin(String buildId, {String? recoveryRequestId}) async {
    try {
      _decision = await journal.begin(
        buildId: buildId,
        recoveryRequestId: recoveryRequestId,
      );
    } catch (error, stack) {
      _disableTracking(error, stack);
      return;
    }
    try {
      await journal.setForeground(
        !_knownBackground,
        attemptId: _decision!.attemptId,
      );
    } catch (error, stack) {
      _disableTracking(error, stack);
      return;
    }
    if (_decision!.mode == StartupMode.blocked) {
      _handlingFailure = true;
      status.value = StartupRecoveryStatus.blocked;
    }
    _installErrorProbe();
  }

  Future<void> stage(String name) async {
    if (_disabled) return;
    if (!active) throw const StartupInterrupted();
    try {
      await journal.recordStage(name, attemptId: _decision!.attemptId);
    } catch (error, stack) {
      _disableTracking(error, stack);
      return;
    }
    if (!active) throw const StartupInterrupted();
  }

  Future<void> settingsReady(Box<dynamic> settings) async {
    if (_disabled) return;
    _settings = settings;
    if (_decision!.mode == StartupMode.recover) {
      await StartupConfiguration.restore(settings, _decision!.lastKnownGood);
    }
    if (!active) throw const StartupInterrupted();
    // Capture before startup modules use these settings. main refreshes it
    // after their normalizations, still before any interactive UI is mounted.
    _candidate = StartupConfiguration.capture(settings);
  }

  void captureLaunchConfiguration() {
    final settings = _settings;
    if (active && settings != null) {
      _candidate = StartupConfiguration.capture(settings);
    }
  }

  void _installErrorProbe() {
    _previousErrorBuilder = ErrorWidget.builder;
    _errorBuilder = (details) {
      if (!active) return _previousErrorBuilder!(details);
      return _StartupErrorExtent(
        onLayout: (size, viewport, route) {
          // A child card's error must not reset the application's settings.
          // Count only an error replacement occupying most of the root view.
          if (viewport.isEmpty || size.isEmpty) return;
          if (route != null &&
              (_startupRoute != null
                  ? !identical(route, _startupRoute)
                  : !route.isFirst)) {
            return;
          }
          if (size.width >= viewport.width * .95 &&
              size.height >= viewport.height * .9) {
            unawaited(
              fail(details.exception, details.stack ?? StackTrace.current),
            );
          }
        },
        child: _previousErrorBuilder!(details),
      );
    };
    ErrorWidget.builder = _errorBuilder!;
  }

  void rootPainted() {
    if (!active) return;
    _rootPainted = true;
    _scheduleHealthy();
  }

  void recoveryPainted() {
    if (!_disposed &&
        (status.value == StartupRecoveryStatus.blocked ||
            status.value == StartupRecoveryStatus.reopen ||
            status.value == StartupRecoveryStatus.unavailable)) {
      if (!_recoveryReadyReported) {
        _recoveryReadyReported = true;
        onReady?.call('recovery');
      }
    }
  }

  void attachStartupRoute(Route<dynamic>? route) {
    _startupRoute ??= route;
  }

  void _scheduleHealthy() {
    if (!active ||
        !_rootPainted ||
        !_rasterized ||
        !_foreground ||
        (!_disabled && _candidate == null) ||
        _healthyTimer != null) {
      return;
    }
    _healthyTimer = Timer(stabilityWindow, () async {
      _healthyTimer = null;
      if (!active || !_foreground) return;
      try {
        if (!_disabled) {
          await journal.markHealthy(
            attemptId: _decision!.attemptId,
            startupConfig: _candidate!,
          );
        }
        if (!active) return;
        status.value = StartupRecoveryStatus.healthy;
        onReady?.call('healthy');
        _removeHooks();
      } catch (error, stack) {
        _disableTracking(error, stack);
      }
    });
  }

  Future<void> fail(Object error, StackTrace stack) async {
    if (_disposed ||
        _handlingFailure ||
        (!_disabled && status.value == StartupRecoveryStatus.healthy)) {
      return;
    }
    _handlingFailure = true;
    _healthyTimer?.cancel();
    status.value = StartupRecoveryStatus.recovering;
    LoggerUtils.reportWarning(
      'Startup did not complete',
      error: error,
      stackTrace: stack,
    );
    if (_disabled) {
      status.value = StartupRecoveryStatus.unavailable;
      return;
    }
    try {
      final decision = _decision;
      if (decision == null) throw StateError('Startup journal is unavailable');
      _decision = await journal.recordFailure(attemptId: decision.attemptId);
      if (_disposed) return;
      if (_decision!.mode == StartupMode.normal) {
        // A healthy record can commit before this callback. Restore only after
        // the journal has committed a scheduled recovery intent.
        status.value = StartupRecoveryStatus.healthy;
        onReady?.call('healthy');
        _removeHooks();
        return;
      }
      if (_decision!.mode == StartupMode.blocked) {
        status.value = StartupRecoveryStatus.blocked;
        return;
      }
      final settings = _settings;
      if (settings != null && settings.isOpen) {
        await StartupConfiguration.restore(settings, _decision!.lastKnownGood);
      }
      _restartPending = true;
      await _restart();
    } catch (failure, failureStack) {
      LoggerUtils.reportWarning(
        'Could not finish startup recovery',
        error: failure,
        stackTrace: failureStack,
      );
      if (!_disposed) status.value = StartupRecoveryStatus.reopen;
    }
  }

  Future<void> _restart() async {
    // Keep the scheduled recovery marker if Android refuses a foreground
    // restart. The next ordinary launch will still restore before reading UI
    // settings, and the independent recovery page remains actionable now.
    if (_foreground && !_restartInvoked) {
      _restartInvoked = true;
      try {
        await restartApp();
      } catch (error, stack) {
        LoggerUtils.reportWarning(
          'Could not restart for safe startup',
          error: error,
          stackTrace: stack,
        );
      }
    }
    if (!_disposed) status.value = StartupRecoveryStatus.reopen;
  }

  Future<void> retry() async {
    if (_disposed || status.value == StartupRecoveryStatus.recovering) return;
    status.value = StartupRecoveryStatus.recovering;
    try {
      if (_decision?.mode == StartupMode.blocked) {
        _decision = await journal.retryRecovery();
      }
      _restartPending = true;
      _restartInvoked = false;
      await _restart();
    } catch (error, stack) {
      LoggerUtils.reportWarning(
        'Could not prepare a safe startup retry',
        error: error,
        stackTrace: stack,
      );
      status.value = StartupRecoveryStatus.reopen;
    }
  }

  Future<void> close() async {
    if (status.value == StartupRecoveryStatus.recovering) return;
    status.value = StartupRecoveryStatus.recovering;
    try {
      await closeApp?.call();
    } catch (error, stack) {
      LoggerUtils.reportWarning(
        'Could not close after startup recovery',
        error: error,
        stackTrace: stack,
      );
    }
    if (!_disposed) status.value = StartupRecoveryStatus.reopen;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    final updateJournal =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused;
    if (updateJournal) _knownBackground = !_foreground;
    if (_foreground && _restartPending && !_restartInvoked) {
      unawaited(_restart());
    }
    if (!active) return;
    _healthyTimer?.cancel();
    _healthyTimer = null;
    final decision = _decision;
    if (decision != null && updateJournal) {
      unawaited(
        journal
            .setForeground(_foreground, attemptId: decision.attemptId)
            .catchError((Object error, StackTrace stack) {
              LoggerUtils.reportWarning(
                'Could not update startup lifecycle',
                error: error,
                stackTrace: stack,
              );
            }),
      );
    }
    _scheduleHealthy();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _healthyTimer?.cancel();
    _removeHooks();
    status.dispose();
  }

  void _disableTracking(Object error, StackTrace stack) {
    if (_disposed) return;
    LoggerUtils.reportWarning(
      'Startup bookkeeping is unavailable',
      error: error,
      stackTrace: stack,
    );
    _disabled = true;
    _healthyTimer?.cancel();
    _healthyTimer = null;
    if (_errorBuilder == null) _installErrorProbe();
    _scheduleHealthy();
    final decision = _decision;
    if (decision != null) {
      unawaited(
        journal
            .setForeground(false, attemptId: decision.attemptId)
            .catchError((Object _, StackTrace _) {}),
      );
    }
  }

  void _removeHooks() {
    WidgetsBinding.instance.removeObserver(this);
    if (identical(ErrorWidget.builder, _errorBuilder)) {
      ErrorWidget.builder = _previousErrorBuilder!;
    }
  }
}

class StartupInterrupted implements Exception {
  const StartupInterrupted();
}

/// Reports a painted startup target, rather than merely a State being created.
class StartupReady extends SingleChildRenderObjectWidget {
  const StartupReady({
    required this.controller,
    required super.child,
    this.recovery = false,
    super.key,
  });
  final StartupRecoveryController controller;
  final bool recovery;

  @override
  RenderObject createRenderObject(BuildContext context) {
    if (!recovery) controller.attachStartupRoute(ModalRoute.of(context));
    return _StartupReadyRender(controller, recovery);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderObject renderObject,
  ) {
    (renderObject as _StartupReadyRender)
      ..controller = controller
      ..recovery = recovery;
  }
}

class _StartupReadyRender extends RenderProxyBox {
  _StartupReadyRender(this.controller, this.recovery);
  StartupRecoveryController controller;
  bool recovery;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (recovery || controller.active) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) =>
            recovery ? controller.recoveryPainted() : controller.rootPainted(),
      );
    }
  }
}

class _StartupErrorExtent extends SingleChildRenderObjectWidget {
  const _StartupErrorExtent({required this.onLayout, required super.child});
  final void Function(Size size, Size viewport, Route<dynamic>? route) onLayout;
  @override
  RenderObject createRenderObject(BuildContext context) => _StartupErrorRender(
    onLayout,
    View.of(context),
    ModalRoute.of(context),
  );
}

class _StartupErrorRender extends RenderProxyBox {
  _StartupErrorRender(this.onLayout, this.view, this.route);
  final void Function(Size, Size, Route<dynamic>?) onLayout;
  final FlutterView view;
  final Route<dynamic>? route;
  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final actualSize = size;
    final renderView = RendererBinding.instance.renderViews
        .where((renderView) => renderView.flutterView == view)
        .firstOrNull;
    final viewport =
        renderView?.size ?? view.physicalSize / view.devicePixelRatio;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onLayout(actualSize, viewport, route);
    });
  }
}
