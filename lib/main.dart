import 'package:yuri/pages/audio/mobile_audio_session.dart';
import 'package:yuri/common/widgets/visual_effects.dart';

import 'dart:async' show unawaited;
import 'dart:io';

import 'package:yuri/account/account_bootstrap.dart';
import 'package:yuri/app/startup_pipeline.dart';
import 'package:yuri/build_config.dart';
import 'package:yuri/common/constants.dart';
import 'package:yuri/common/widgets/back_detector.dart';
import 'package:yuri/common/widgets/custom_toast.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/route_aware_mixin.dart';
import 'package:yuri/common/widgets/scale_app.dart';
import 'package:yuri/common/widgets/scroll_behavior.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/home/widgets/desktop_search_bar.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/pages/onboarding/entry.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_composer.dart';
import 'package:yuri/pages/video/widgets/desktop_mini_player.dart';
import 'package:yuri/plugin/pl_player/utils/desktop_system_pip.dart';
import 'package:yuri/plugin/pl_player/utils/fullscreen.dart';
import 'package:yuri/router/app_pages.dart';
import 'package:yuri/router/desktop_page_route.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/services/app_locale_controller.dart';
import 'package:yuri/services/app_font_manager.dart';
import 'package:yuri/services/app_theme.dart';
import 'package:yuri/services/app_webview_environment.dart';
import 'package:yuri/services/download/download_service.dart';
import 'package:yuri/plugin/pl_player/controller.dart' show PlPlayerController;
import 'package:yuri/services/lua/lua_app_bridge.dart';
import 'package:yuri/services/lua/lua_input.dart';
import 'package:yuri/services/lua/lua_library.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/logger.dart';
import 'package:yuri/services/service_locator.dart';
import 'package:yuri/services/startup_journal.dart';
import 'package:yuri/services/native_startup.dart';
import 'package:yuri/services/startup_recovery.dart';
import 'package:yuri/pages/root/startup_recovery_page.dart';
import 'package:yuri/utils/cache_manager.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/desktop_window_size.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi show Size;
import 'package:yuri/utils/desktop/calc_window_position.dart';
import 'package:yuri/utils/desktop/frame_profile.dart';
import 'package:yuri/utils/json_file_handler.dart';
import 'package:yuri/utils/max_screen_size.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/request_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/theme_utils.dart';
import 'package:yuri/utils/ios/pip_helper.dart';

import 'package:catcher_2/catcher_2.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

Future<void> _initDownPath() async {
  if (PlatformUtils.isDesktop) {
    final customDownPath = Pref.downloadPath;
    if (customDownPath != null && customDownPath.isNotEmpty) {
      try {
        await Directory(customDownPath).create(recursive: true);
        downloadPath = customDownPath;
      } catch (e) {
        downloadPath = defDownloadPath;
        await GStorage.setting.delete(SettingBoxKey.downloadPath);
        if (kDebugMode) {
          debugPrint('download path error: $e');
        }
      }
    } else {
      downloadPath = defDownloadPath;
    }
  } else if (Platform.isAndroid) {
    final externalStorageDirPath = (await getExternalStorageDirectory())?.path;
    downloadPath = externalStorageDirPath != null
        ? path.join(externalStorageDirPath, PathUtils.downloadDir)
        : defDownloadPath;
  } else {
    downloadPath = defDownloadPath;
  }
}

Future<void> _initTmpPath() async {
  final directory = await getTemporaryDirectory();
  tmpDirPath = directory.path;
  if (PlatformUtils.isDesktop) {
    await CacheManager.ensureInitialized(temporaryDirectory: directory);
  }
}

Future<void> _initAppPath() async {
  appSupportDirPath = (await getApplicationSupportDirectory()).path;
}

KeyEventResult _onKeyEvent(KeyEvent event) {
  if (!PlatformUtils.isDesktop) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
  } else {
    if (DesktopShortcutBindings.isRecording) return KeyEventResult.ignored;
    if (!DesktopShortcut.escape.matches(event) || isComposingDesktopText) {
      return KeyEventResult.ignored;
    }
    final hasModalOverlay =
        SmartDialog.checkExist() || Get.routing.route is PopupRoute<dynamic>;
    if (!hasModalOverlay) {
      if (DesktopSearchBar.handleEscape() case final result?) return result;
      if (DesktopReplyComposer.handleEscape() case final result?) return result;
      if (isEditingDesktopText) {
        FocusManager.instance.primaryFocus?.unfocus();
        return KeyEventResult.handled;
      }
      if (DesktopSystemPictureInPicture.stopIfActive()) {
        return KeyEventResult.handled;
      }
    }
    if (DesktopMiniPlayerHost.canReceiveEscape(
      hasModalOverlay: hasModalOverlay,
    )) {
      return KeyEventResult.ignored;
    }
  }
  MyApp._onBack();
  return KeyEventResult.handled;
}

Future<void> main() => startApp();

/// Initializes and launches the app.
///
/// Integration tests install [IntegrationTestWidgetsFlutterBinding] before
/// calling this function, so they skip the production binding while sharing
/// the same app startup path.
Future<void> startApp({bool useScaledBinding = true}) async {
  if (useScaledBinding) ScaledWidgetsFlutterBinding.ensureInitialized();
  if (kProfileMode && useScaledBinding && PlatformUtils.isDesktop) {
    startDesktopFrameProfile();
  }
  final nativeStartup = Platform.isAndroid ? (NativeStartup()..start()) : null;
  await _initAppPath();
  StartupRecoveryController? startup;
  var appMounted = false;
  if (Platform.isAndroid) {
    startup = StartupRecoveryController(
      onReady: nativeStartup?.ready,
      journal: StartupJournal(
        File(path.join(appSupportDirPath, 'startup_recovery.json')),
      ),
      restartApp: () async {
        await GStorage.flush();
        await const MethodChannel(
          'io.github.sanshanhyo.expiliplus/startup_recovery',
        ).invokeMethod<void>('restart');
      },
      closeApp: () async {
        await GStorage.flush();
        exit(0);
      },
    );
    startupRecoveryController = startup;
    startup.status.addListener(() {
      final status = startup!.status.value;
      if (!appMounted &&
          (status == StartupRecoveryStatus.reopen ||
              status == StartupRecoveryStatus.blocked ||
              status == StartupRecoveryStatus.unavailable)) {
        runApp(StartupRecoveryPage(controller: startup));
      }
    });
    final requestFile = File(
      path.join(appSupportDirPath, 'startup_recovery_request.json'),
    );
    String? recoveryRequestId;
    try {
      recoveryRequestId = await readNativeRecoveryRequest(requestFile);
    } catch (error, stack) {
      LoggerUtils.reportWarning(
        'Could not read native recovery request',
        error: error,
        stackTrace: stack,
      );
    }
    await startup.begin(
      BuildConfig.commitHash,
      recoveryRequestId: recoveryRequestId,
    );
    // Delete only after durable acknowledgement. A repeated ID remains bounded.
    if (recoveryRequestId != null) {
      try {
        if (startup.journal.decision.stage.isNotEmpty) {
          await requestFile.delete();
        }
      } catch (error, stack) {
        LoggerUtils.reportWarning(
          'Could not acknowledge native recovery request',
          error: error,
          stackTrace: stack,
        );
      }
    }
    if (startup.status.value == StartupRecoveryStatus.blocked) return;
  }
  try {
    await _initializeApp(
      useScaledBinding: useScaledBinding,
      startup: startup,
      onAppMounted: () => appMounted = true,
    );
  } on StartupInterrupted {
    // A detected root failure has already persisted recovery and owns the UI.
  } catch (error, stack) {
    if (startup == null) {
      if (!appMounted) {
        try {
          await GStorage.close();
        } catch (cleanup, trace) {
          LoggerUtils.reportWarning(
            'Could not release startup storage',
            error: cleanup,
            stackTrace: trace,
          );
        }
        // A production desktop bootstrap has no mounted window to recover
        // into. Report a failed process instead of silently exiting as success.
        if (PlatformUtils.isDesktop && useScaledBinding) exit(1);
      }
      rethrow;
    }
    await startup.fail(error, stack);
  }
}

Future<void> _initializeApp({
  required bool useScaledBinding,
  required StartupRecoveryController? startup,
  required VoidCallback onAppMounted,
}) {
  JsonFileHandler? desktopLog;
  Future<void> prepareDesktopLog() async {
    if (Pref.enableLog) desktopLog = await JsonFileHandler.init();
  }

  return StartupPipeline(
    media: MediaKit.ensureInitialized,
    storage: () => _initializeStorage(startup),
    font: () => _initializeFonts(useScaledBinding),
    cache: () => _initializeCache(
      desktopLog: PlatformUtils.isDesktop ? prepareDesktopLog : null,
    ),
    platform: _initializePlatform,
    theme: () async {
      if (Pref.dynamicColor) await AppTheme.loadPlatformColors();
    },
    interface: () => _mountApp(startup, onAppMounted, desktopLog),
  ).run(
    desktop: PlatformUtils.isDesktop,
    beforeStage: startup?.stage,
    onFailure: (stage, error, stack) {
      if (startup == null) {
        LoggerUtils.reportWarning(
          'Startup failed during ${stage.name}',
          error: error,
          stackTrace: stack,
        );
      }
    },
  );
}

Future<void> _initializeStorage(StartupRecoveryController? startup) async {
  await openStartupStorage(GStorage.init, desktop: PlatformUtils.isDesktop);
  await OnboardingEntry.prepare();
  await startup?.settingsReady(GStorage.setting);
  if (LuaService.supported) await LuaService.instance.init(appSupportDirPath);
  StudioLayout.attach(GStorage.setting);
  if (StudioLayout.mobile && LuaService.supported) {
    await LuaService.instance.migrateHomePins(StudioLayout.migrateHomePins);
  }
  if (PlatformUtils.isDesktop) {
    DesktopShortcutBindings.attachToStore(GStorage.setting);
  }
}

Future<void> _initializeFonts(bool useScaledBinding) async {
  await AppFontManager.init();
  if (useScaledBinding) {
    ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
  }
}

Future<void> _initializeCache({Future<void> Function()? desktopLog}) async {
  await Future.wait([
    _initDownPath(),
    _initTmpPath(),
    if (!PlatformUtils.isDesktop) CacheManager.ensureInitialized(),
    if (desktopLog != null) desktopLog(),
  ]);
  Get
    ..lazyPut(AccountService.new)
    ..lazyPut(DownloadService.new);
  HttpOverrides.global = _CustomHttpOverrides();
}

Future<void> _initializePlatform() async {
  if (PlatformUtils.isMobile) {
    if (Platform.isAndroid) MaxScreenSize.init();
    setupServiceLocator();
    await Future.wait([
      if (Pref.horizontalScreen) ?fullMode() else ?portraitUpMode(),
      if (Platform.isIOS) IOSPipHelper.init(),
    ]);
  } else if (Platform.isWindows) {
    await AppWebViewEnvironment.initialize(appSupportDirPath);
  } else if (Platform.isMacOS || Platform.isLinux) {
    setupServiceLocator();
  }

  Request();
  AccountBootstrap.initialize();
  if (LuaService.supported) {
    bindLuaLibrary();
    LuaAppBridge.instance.install();
    await LuaInput.instance.attach(
      appSupportDirPath,
      onButton: PlPlayerController.onLuaShortcutButton,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => LuaService.instance.ready());
  }
  RequestUtils.syncHistoryStatus();

  SmartDialog.config.toast = SmartConfigToast(displayType: .onlyRefresh);
  SmartDialog.config.loading = SmartConfigLoading(
    maskWidget: const DelayedFeedback(
      child: ColoredBox(color: Color(0x36000000)),
    ),
  );

  FocusManager.instance.addEarlyKeyEventHandler(_onKeyEvent);
  if (Platform.isMacOS) DesktopShortcutScope.installMacOSMenuHandler();

  if (PlatformUtils.isMobile) {
    SystemChrome.setEnabledSystemUIMode(.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        statusBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
    );
    if (Platform.isAndroid) {
      FlutterDisplayMode.supported.then((mode) {
        final String? storageDisplay = GStorage.setting.get(
          SettingBoxKey.displayMode,
        );
        DisplayMode? displayMode;
        if (storageDisplay != null) {
          displayMode = mode.firstWhereOrNull(
            (e) => e.toString() == storageDisplay,
          );
        }
        FlutterDisplayMode.setPreferredMode(displayMode ?? DisplayMode.auto);
      });
    } else {
      ScreenBrightnessPlatform.instance.setAutoReset(false);
    }
  }
}

Future<void> _mountApp(
  StartupRecoveryController? startup,
  VoidCallback onAppMounted,
  JsonFileHandler? desktopLog,
) async {
  startup?.captureLaunchConfiguration();
  final app = startup == null
      ? const MyApp()
      : StartupRecoveryHost(
          controller: startup,
          child: const MyApp(),
        );

  if (Pref.enableLog) {
    // 异常捕获 logo记录
    final customParameters = {
      'Version': BuildConfig.versionName,
      'Release Build': BuildConfig.releaseBuild,
      'Build Time': DateFormatUtils.format(
        BuildConfig.buildTime,
        format: DateFormatUtils.longFormatDs,
      ),
      'Commit Hash': BuildConfig.commitHash,
      'MPV Api Version':
          '${NativePlayer.apiVersion >> 16}.${NativePlayer.apiVersion & 0xFFFF}',
    };
    final fileHandler = PlatformUtils.isDesktop
        ? desktopLog
        : await JsonFileHandler.init();

    Catcher2(
      [?fileHandler, const ConsoleHandler()],
      app,
      logger: logger,
      customParameters: customParameters,
    );
  } else {
    runApp(app);
  }
  onAppMounted();

  if (PlatformUtils.isDesktop) {
    final window = WindowManager.instance.getCurrent();
    if (window != null) {
      final showTitleBar = Pref.showWindowTitleBar;
      // macOS 隐藏标题栏时改用 contentUnderTitleBar，保持窗口可拖动
      final useContentUnderTitleBar = Platform.isMacOS && !showTitleBar;
      window
        ..titleBarStyle = useContentUnderTitleBar || showTitleBar
            ? .normal
            : .hidden
        ..isWindowControlButtonsVisible = true
        ..bounds = calcWindowBounds()
        ..minimumSize = nativeapi.Size(
          width: DesktopWindowSize.minimumSize.width,
          height: DesktopWindowSize.minimumSize.height,
        )
        ..isVisibleInTaskbar = true
        ..title = Constants.appName;
      if (useContentUnderTitleBar) window.setContentUnderTitleBar(true);
      if (Pref.isWindowMaximized) window.maximize();
      void show([_]) => window
        ..focus()
        ..show();
      switch (WidgetsBinding.instance.schedulerPhase) {
        case .idle || .postFrameCallbacks:
          WidgetsBinding.instance.scheduleFrameCallback(show);
        case .transientCallbacks || .midFrameMicrotasks || .persistentCallbacks:
          WidgetsBinding.instance.addPostFrameCallback(show);
      }
    }
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static void _onBack() {
    if (SmartDialog.checkExist()) {
      SmartDialog.dismiss();
      return;
    }

    if (PlatformUtils.isDesktop) {
      final navigator = Get.key.currentState;
      if (navigator != null) unawaited(navigator.maybePop());
      return;
    }

    final route = Get.routing.route;
    if (route is GetPageRoute) {
      if (route.popDisposition == .doNotPop) {
        route.onPopInvokedWithResult(false, null);
        return;
      }
    }

    final navigator = Get.key.currentState;
    if (navigator?.canPop() ?? false) {
      navigator!.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final (light, dark) = AppTheme.resolve();
    return ValueListenableBuilder<Locale?>(
      valueListenable: AppLocaleController.locale,
      builder: (_, locale, _) => AppMaterialApp(
        title: Constants.appName,
        theme: light,
        darkTheme: dark,
        themeMode: ThemeUtils.themeMode = Pref.themeMode,
        localizationsDelegates: appLocalizationsDelegates,
        locale: locale,
        fallbackLocale: AppLocaleController.fallbackLocale,
        supportedLocales: AppLocalizations.supportedLocales,
        localeResolutionCallback: AppLocaleController.resolve,
        initialRoute: '/',
        getPages: Routes.getPages,
        defaultTransition: PlatformUtils.isDesktop
            ? DesktopMotion.pageTransition(
                Pref.pageTransition,
                reduceMotion: WidgetsBinding
                    .instance
                    .platformDispatcher
                    .accessibilityFeatures
                    .disableAnimations,
              )
            : Pref.pageTransition,
        builder: FlutterSmartDialog.init(
          toastBuilder: CustomToast.new,
          loadingBuilder: LoadingWidget.new,
          notifyStyle: const FlutterSmartNotifyStyle(
            warningBuilder: NotifyWarning.new,
          ),
          builder: _builder,
        ),
        navigatorObservers: [
          routeObserver,
          if (LuaService.supported) LuaAppBridge.instance,
          if (PlatformUtils.isMobile) MobileAudioSession.instance,
          FlutterSmartDialog.observer,
        ],
        scrollBehavior: PlatformUtils.isDesktop
            ? const CustomScrollBehavior()
            : null,
      ),
    );
  }

  static Widget _builder(BuildContext context, Widget? child) =>
      buildAppViewport(context, child!, desktop: PlatformUtils.isDesktop);

  @visibleForTesting
  static Widget buildAppViewport(
    BuildContext context,
    Widget child, {
    required bool desktop,
  }) {
    final uiScale = Pref.uiScale;
    final mediaQuery = MediaQuery.of(context);
    final textScaler = TextScaler.linear(Pref.defaultTextScale);
    // Merge motion preferences inside the scaled MediaQuery, so descendants
    // and dialog overlays never read stale system-only accessibility flags.
    if (LuaService.supported) child = LuaViewport(child: child);
    if (!desktop) child = VisualEffectsHost(child: child);
    if (uiScale != 1.0) {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          size: mediaQuery.size / uiScale,
          padding: systemBarTransitionPadding ?? mediaQuery.padding / uiScale,
          viewInsets: mediaQuery.viewInsets / uiScale,
          viewPadding:
              systemBarTransitionPadding ?? mediaQuery.viewPadding / uiScale,
          devicePixelRatio: mediaQuery.devicePixelRatio * uiScale,
        ),
        child: child,
      );
    } else {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          padding: systemBarTransitionPadding,
          viewPadding: systemBarTransitionPadding,
        ),
        child: child,
      );
    }
    if (Platform.isWindows) {
      child = ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 1),
        child: SizedBox.expand(child: child),
      );
    }
    if (desktop) {
      Get.rootController.defaultTransition = DesktopMotion.pageTransition(
        Pref.pageTransition,
        reduceMotion: mediaQuery.disableAnimations,
      );
      return BackDetector(
        onBack: _onBack,
        child: StudioCardScope(child: DesktopMiniPlayerHost(child: child)),
      );
    }
    final landscape = mediaQuery.orientation == Orientation.landscape;
    if (StudioLayout.landscape != landscape) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          StudioLayout.applyOrientation(MediaQuery.orientationOf(context) == Orientation.landscape);
        }
      });
    }
    return StudioCardScope(child: child);
  }
}

class _CustomHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // ..maxConnectionsPerHost = 32
    /// The default value is 15 seconds.
    //   ..idleTimeout = const Duration(seconds: 15);
    if (Pref.badCertificateCallback) {
      client.badCertificateCallback = (cert, host, port) => true;
    }
    return client;
  }
}
