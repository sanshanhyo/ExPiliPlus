import 'dart:async' show unawaited;
import 'dart:io';

import 'package:ex_piliplus/build_config.dart';
import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/common/widgets/back_detector.dart';
import 'package:ex_piliplus/common/widgets/custom_toast.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/route_aware_mixin.dart';
import 'package:ex_piliplus/common/widgets/scale_app.dart';
import 'package:ex_piliplus/common/widgets/scroll_behavior.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/theme/theme_color_type.dart';
import 'package:ex_piliplus/pages/home/widgets/desktop_search_bar.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:ex_piliplus/pages/onboarding/entry.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_composer.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_mini_player.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/desktop_system_pip.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/fullscreen.dart';
import 'package:ex_piliplus/router/app_pages.dart';
import 'package:ex_piliplus/router/desktop_page_route.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/services/app_locale_controller.dart';
import 'package:ex_piliplus/services/app_font_manager.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/services/logger.dart';
import 'package:ex_piliplus/services/service_locator.dart';
import 'package:ex_piliplus/services/startup_journal.dart';
import 'package:ex_piliplus/services/native_startup.dart';
import 'package:ex_piliplus/services/startup_recovery.dart';
import 'package:ex_piliplus/pages/root/startup_recovery_page.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/cache_manager.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:ex_piliplus/utils/desktop_window_size.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi show Size;
import 'package:ex_piliplus/utils/desktop/calc_window_position.dart';
import 'package:ex_piliplus/utils/device_utils.dart';
import 'package:ex_piliplus/utils/extension/core_palettes_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/json_file_handler.dart';
import 'package:ex_piliplus/utils/max_screen_size.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/ios/pip_helper.dart';

import 'package:catcher_2/catcher_2.dart';
import 'package:collection/collection.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

WebViewEnvironment? webViewEnvironment;

EdgeInsets? tmpPadding;

Future<void> _initDownPath() async {
  if (PlatformUtils.isDesktop) {
    final customDownPath = Pref.downloadPath;
    if (customDownPath != null && customDownPath.isNotEmpty) {
      try {
        final dir = Directory(customDownPath);
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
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
  tmpDirPath = (await getTemporaryDirectory()).path;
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
  final nativeStartup = Platform.isAndroid ? (NativeStartup()..start()) : null;
  await _initAppPath();
  StartupRecoveryController? startup;
  var settingsReady = false;
  var appMounted = false;
  if (Platform.isAndroid) {
    Future<void> flushUserData() async {
      if (!settingsReady) {
        // A failed open can leave only some boxes available. Close those via
        // Hive's registry without touching uninitialized late-final fields.
        await Hive.close();
        return;
      }
      await Future.wait([
        if (GStorage.setting.isOpen) GStorage.setting.flush(),
        if (GStorage.userInfo.isOpen) GStorage.userInfo.flush(),
        if (GStorage.historyWord.isOpen) GStorage.historyWord.flush(),
        if (GStorage.localCache.isOpen) GStorage.localCache.flush(),
        if (GStorage.video.isOpen) GStorage.video.flush(),
        if (GStorage.watchProgress.isOpen) GStorage.watchProgress.flush(),
        if (Accounts.account.isOpen) Accounts.account.flush(),
        if (GStorage.reply case final reply? when reply.isOpen) reply.flush(),
      ]);
    }

    startup = StartupRecoveryController(
      onReady: nativeStartup?.ready,
      journal: StartupJournal(
        File(path.join(appSupportDirPath, 'startup_recovery.json')),
      ),
      restartApp: () async {
        await flushUserData();
        await const MethodChannel(
          'io.github.sanshanhyo.expiliplus/startup_recovery',
        ).invokeMethod<void>('restart');
      },
      closeApp: () async {
        await flushUserData();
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
      onSettingsReady: () => settingsReady = true,
      onAppMounted: () => appMounted = true,
    );
  } on StartupInterrupted {
    // A detected root failure has already persisted recovery and owns the UI.
  } catch (error, stack) {
    if (startup == null) rethrow;
    await startup.fail(error, stack);
  }
}

Future<void> _initializeApp({
  required bool useScaledBinding,
  required StartupRecoveryController? startup,
  required VoidCallback onSettingsReady,
  required VoidCallback onAppMounted,
}) async {
  await startup?.stage('media');
  MediaKit.ensureInitialized();
  await startup?.stage('storage');
  try {
    await GStorage.init();
    await OnboardingEntry.prepare();
  } catch (e, stackTrace) {
    if (kDebugMode) {
      debugPrint('GStorage init error: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
    if (startup != null) rethrow;
    await Utils.copyText(e.toString(), needToast: false);
    exit(0);
  }
  onSettingsReady();
  await startup?.settingsReady(GStorage.setting);
  if (PlatformUtils.isDesktop) {
    DesktopShortcutBindings.attachToStore(GStorage.setting);
  }
  await startup?.stage('font');
  await AppFontManager.init();
  if (useScaledBinding) {
    ScaledWidgetsFlutterBinding.instance.scaleFactor = Pref.uiScale;
  }
  await startup?.stage('cache');
  await Future.wait([
    _initDownPath(),
    _initTmpPath(),
    CacheManager.ensureInitialized(),
  ]);
  Get
    ..lazyPut(AccountService.new)
    ..lazyPut(DownloadService.new);
  HttpOverrides.global = _CustomHttpOverrides();

  await startup?.stage('platform');
  if (PlatformUtils.isMobile) {
    if (Platform.isAndroid) MaxScreenSize.init();
    setupServiceLocator();
    await Future.wait([
      if (Pref.horizontalScreen) ?fullMode() else ?portraitUpMode(),
      if (Platform.isIOS) IOSPipHelper.init(),
    ]);
  } else if (Platform.isWindows) {
    if (await WebViewEnvironment.getAvailableVersion() != null) {
      webViewEnvironment = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: path.join(appSupportDirPath, 'flutter_inappwebview'),
        ),
      );
    }
  } else if (Platform.isMacOS || Platform.isLinux) {
    setupServiceLocator();
  }

  Request();
  Request.setCookie();
  RequestUtils.syncHistoryStatus();

  SmartDialog.config.toast = SmartConfigToast(displayType: .onlyRefresh);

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

  await startup?.stage('theme');
  if (Pref.dynamicColor) {
    await MyApp.initPlatformState();
  }

  await startup?.stage('interface');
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
      'Upstream Version': BuildConfig.upstreamVersion,
      'Release Build': BuildConfig.releaseBuild,
      'Build Time': DateFormatUtils.format(
        BuildConfig.buildTime,
        format: DateFormatUtils.longFormatDs,
      ),
      'Commit Hash': BuildConfig.commitHash,
      'MPV Api Version':
          '${NativePlayer.apiVersion >> 16}.${NativePlayer.apiVersion & 0xFFFF}',
    };
    final fileHandler = await JsonFileHandler.init();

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

  static ColorScheme? _light, _dark;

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

  static (ThemeData, ThemeData) getAllTheme() {
    final dynamicColor = _light != null && _dark != null && Pref.dynamicColor;
    final ColorScheme lightScheme;
    final ColorScheme darkScheme;
    if (dynamicColor) {
      lightScheme = _light!;
      darkScheme = _dark!;
    } else {
      final brandColor =
          Pref.customThemeColor ?? colorThemeTypes[Pref.customColor].color;
      final variant = Pref.schemeVariant;
      lightScheme = brandColor.asColorSchemeSeed(variant, .light);
      darkScheme = brandColor.asColorSchemeSeed(variant, .dark);
    }
    return (
      ThemeUtils.lightTheme = ThemeUtils.getThemeData(
        colorScheme: lightScheme,
        isDynamic: dynamicColor,
      ),
      ThemeUtils.darkTheme = ThemeUtils.getThemeData(
        isDark: true,
        colorScheme: darkScheme,
        isDynamic: dynamicColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (light, dark) = getAllTheme();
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
          FlutterSmartDialog.observer,
        ],
        scrollBehavior: PlatformUtils.isDesktop
            ? const CustomScrollBehavior()
            : null,
      ),
    );
  }

  static Widget _builder(BuildContext context, Widget? child) {
    final uiScale = Pref.uiScale;
    final mediaQuery = MediaQuery.of(context);
    final textScaler = TextScaler.linear(Pref.defaultTextScale);
    if (uiScale != 1.0) {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          size: mediaQuery.size / uiScale,
          padding: tmpPadding ?? mediaQuery.padding / uiScale,
          viewInsets: mediaQuery.viewInsets / uiScale,
          viewPadding: tmpPadding ?? mediaQuery.viewPadding / uiScale,
          devicePixelRatio: mediaQuery.devicePixelRatio * uiScale,
        ),
        child: child!,
      );
    } else {
      child = MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: textScaler,
          padding: tmpPadding,
          viewPadding: tmpPadding,
        ),
        child: child!,
      );
    }
    if (Platform.isWindows) {
      child = ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 1),
        child: SizedBox.expand(child: child),
      );
    }
    if (PlatformUtils.isDesktop) {
      Get.rootController.defaultTransition = DesktopMotion.pageTransition(
        Pref.pageTransition,
        reduceMotion: mediaQuery.disableAnimations,
      );
      return BackDetector(
        onBack: _onBack,
        child: DesktopMiniPlayerHost(child: child),
      );
    }
    return child;
  }

  /// from [DynamicColorBuilderState.initPlatformState]
  static Future<bool> initPlatformState() async {
    if (_light != null || _dark != null) return true;
    // Platform messages may fail, so we use a try/catch PlatformException.
    try {
      final corePalette = await DynamicColorPlugin.getCorePalette();

      if (corePalette != null) {
        if (kDebugMode) {
          debugPrint('dynamic_color: Core palette detected.');
        }
        _light = corePalette.toColorScheme();
        _dark = corePalette.toColorScheme(brightness: Brightness.dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain core palette.');
      }
    }

    try {
      final Color? accentColor = await DynamicColorPlugin.getAccentColor();

      if (accentColor != null) {
        if (kDebugMode) {
          debugPrint('dynamic_color: Accent color detected.');
        }
        final variant = Pref.schemeVariant;
        _light = accentColor.asColorSchemeSeed(variant, .light);
        _dark = accentColor.asColorSchemeSeed(variant, .dark);
        return true;
      }
    } on PlatformException {
      if (kDebugMode) {
        debugPrint('dynamic_color: Failed to obtain accent color.');
      }
    }
    if (kDebugMode) {
      debugPrint('dynamic_color: Dynamic color not detected on this device.');
    }
    GStorage.setting.put(SettingBoxKey.dynamicColor, false);
    return false;
  }
}

class _CustomHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // ..maxConnectionsPerHost = 32
    /// The default value is 15 seconds.
    //   ..idleTimeout = const Duration(seconds: 15);
    if (kDebugMode || Pref.badCertificateCallback) {
      client.badCertificateCallback = (cert, host, port) => true;
    }
    return client;
  }
}
