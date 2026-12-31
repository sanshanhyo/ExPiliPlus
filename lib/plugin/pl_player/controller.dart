import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:convert' show ascii;
import 'dart:io' show Platform;
import 'dart:math' show max, min, Random;

import 'package:yuri/common/assets.dart';
import 'package:yuri/http/browser_ua.dart';
import 'package:yuri/http/constants.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/common/audio_normalization.dart';
import 'package:yuri/models/common/super_resolution_type.dart';
import 'package:yuri/models/common/video/video_type.dart';
import 'package:yuri/models/user/danmaku_rule.dart';
import 'package:yuri/models/video/play/url.dart';
import 'package:yuri/models_new/video/video_shot/data.dart';
import 'package:yuri/pages/danmaku/danmaku_model.dart';
import 'package:yuri/pages/sponsor_block/block_mixin.dart';
import 'package:yuri/plugin/pl_player/models/data_source.dart';
import 'package:yuri/plugin/pl_player/models/data_status.dart';
import 'package:yuri/plugin/pl_player/models/double_tap_type.dart';
import 'package:yuri/plugin/pl_player/models/duration.dart';
import 'package:yuri/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:yuri/plugin/pl_player/models/heart_beat_type.dart';
import 'package:yuri/plugin/pl_player/models/play_repeat.dart';
import 'package:yuri/plugin/pl_player/models/play_status.dart';
import 'package:yuri/plugin/pl_player/models/video_fit_type.dart';
import 'package:yuri/plugin/pl_player/utils/desktop_system_pip.dart';
import 'package:yuri/plugin/pl_player/utils/fullscreen.dart';
import 'package:yuri/plugin/pl_player/utils/playback_quality.dart';
import 'package:yuri/plugin/pl_player/utils/playback_retry.dart';
import 'package:yuri/plugin/pl_player/utils/playback_rate_queue.dart';
import 'package:yuri/plugin/pl_player/utils/playback_session.dart';
import 'package:yuri/plugin/pl_player/utils/seek_preview_cache.dart';
import 'package:yuri/plugin/pl_player/utils/media_uri.dart';
import 'package:yuri/plugin/pl_player/utils/native_source_queue.dart';
import 'package:yuri/services/desktop_watch_history.dart';
import 'package:yuri/services/logger.dart';
import 'package:yuri/services/lua/lua_invocation.dart';
import 'package:yuri/services/lua/lua_av.dart';
import 'package:yuri/services/lua/lua_media.dart';
import 'package:yuri/services/lua/lua_command_contract.dart';
import 'package:yuri/services/download/download_service.dart';
import 'package:yuri/plugin/pl_player/utils/lua_audio_probe.dart';
import 'package:yuri/plugin/pl_player/utils/lua_frame_probe.dart';
import 'package:yuri/services/lua/lua_playback.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/service_locator.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/android/android_helper.dart';
import 'package:yuri/utils/android/bindings.g.dart';
import 'package:yuri/utils/asset_utils.dart';
import 'package:yuri/utils/desktop/window_controller.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/device_utils.dart';
import 'package:yuri/utils/desktop_window_size.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/box_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/native_geometry_ext.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/image_utils.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:yuri/plugin/pl_player/utils/danmaku_options.dart';
import 'package:yuri/utils/ios/pip_helper.dart';

import 'package:archive/archive.dart' show getCrc32;
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show DeviceOrientation, HapticFeedback, KeyDownEvent;

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:native_device_orientation/native_device_orientation.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi show Size, Rectangle;
import 'package:path/path.dart' as path;
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

typedef PlayCallback = Future<void>? Function();
typedef PlayOwner = ({String tag, Type? type});

enum PlPlayerExplicitAction { playback, seek, playbackRate }

class PlPlayerController with BlockConfigMixin, AudioNormalizationMixin {
  final Set<void Function(PlPlayerExplicitAction)> _explicitActionListeners =
      {};

  void addExplicitActionListener(
    void Function(PlPlayerExplicitAction action) listener,
  ) => _explicitActionListeners.add(listener);

  void removeExplicitActionListener(
    void Function(PlPlayerExplicitAction action) listener,
  ) => _explicitActionListeners.remove(listener);

  void notifyExplicitAction(PlPlayerExplicitAction action) {
    _luaRequest++;
    if (action == PlPlayerExplicitAction.seek) _luaLoop.clear();
    for (final listener in _explicitActionListeners.toList()) {
      listener(action);
    }
  }

  Player? _videoPlayerController;
  VideoController? _videoController;
  final RxInt _videoSourceGeneration = 0.obs;
  bool get isInitialVideoSource => _videoSourceGeneration.value == 1;
  double _audioFocusVolumeMultiplier = 1.0;

  static PlPlayerController? _instance;

  /// The application mini player owns the existing player until another
  /// playback page acquires one or the user closes the floating player.
  static VoidCallback? closeDesktopMiniPlayer;

  PlayerStatus playerStatus = .paused;

  final Rx<DataStatus> dataStatus = Rx(.none);

  Duration? seekToPos;
  bool hasToasted = false;
  final RxBool isSeeking = false.obs;

  final RxInt position = RxInt(0);
  final RxInt seekPosition = RxInt(0);
  int get progress =>
      isSeeking.value && hoverDx == null ? seekPosition.value : position.value;

  int get positionInMilliseconds =>
      videoPlayerController?.state.position.inMilliseconds ?? 0;

  final RxInt buffered = RxInt(0);

  final RxInt duration = RxInt(0);

  int durationInMilliseconds = 0;

  void updateDuration(Duration value) {
    duration.value = value.inSeconds;
    durationInMilliseconds = value.inMilliseconds;
  }

  int _playerCount = 0;

  double? _heldBaseRate;
  double get lastPlaybackSpeed => _heldBaseRate ?? playbackSpeed;
  final RxDouble _playbackSpeed = Pref.playSpeedDefault.obs;
  late final RxDouble _longPressSpeed = Pref.longPressSpeedDefault.obs;

  final RxDouble volume = RxDouble(
    PlatformUtils.isDesktop ? Pref.desktopVolume : 1.0,
  );
  final setSystemBrightness = Pref.setSystemBrightness;

  final RxDouble brightness = (-1.0).obs;

  final RxBool showControls = false.obs;

  final RxBool showBrightnessStatus = false.obs;

  final RxBool longPressStatus = false.obs;

  final RxBool controlsLock = false.obs;

  final RxBool isFullScreen = false.obs;
  bool isLive = false;

  bool _isVertical = false;

  final Rx<VideoFitType> videoFit = Rx(.contain);

  late final RxBool continuePlayInBackground =
      Pref.continuePlayInBackground.obs;

  bool _autoPlay = false;

  // 记录历史记录
  int? _aid;
  String? _bvid;
  int? cid;
  int? _epid;
  int? _seasonId;
  int? _pgcType;
  VideoType _videoType = VideoType.ugc;
  int _heartDuration = 0;
  int? width;
  int? height;

  late final tryLook = !Accounts.get(AccountType.video).isLogin && Pref.p1080;

  late DataSource dataSource;

  Timer? _timer;

  Box setting = GStorage.setting;

  // final Durations durations;

  String get bvid => _bvid!;

  /// 视频播放速度
  double get playbackSpeed => _playbackSpeed.value;

  // 长按倍速
  double get longPressSpeed => _longPressSpeed.value;

  /// [videoPlayerController] instance of Player
  Player? get videoPlayerController => _videoPlayerController;

  /// [videoController] instance of Player
  VideoController? get videoController => _videoController;

  final RxBool _muted = false.obs;
  bool get isMuted => _muted.value;
  set isMuted(bool value) => _muted.value = value;

  /// 听视频
  late final RxBool onlyPlayAudio = false.obs;

  /// 镜像
  late final RxBool flipX = false.obs;

  late final RxBool flipY = false.obs;

  final RxBool isBuffering = true.obs;

  /// 全屏方向
  // ignore: unnecessary_getters_setters
  bool get isVertical => _isVertical;

  set isVertical(bool value) {
    _isVertical = value;
  }

  /// 弹幕开关
  late final RxBool enableShowDanmaku = Pref.enableShowDanmaku.obs;
  late final RxBool enableShowLiveDanmaku = Pref.enableShowLiveDanmaku.obs;
  RxBool get enableShowDanmakuAdaptive =>
      isLive ? enableShowLiveDanmaku : enableShowDanmaku;

  late final bool autoPiP = Pref.autoPiP;
  bool get isPipMode =>
      (Platform.isAndroid && AndroidHelper.isPipMode) ||
      (PlatformUtils.isDesktop && isDesktopPip);
  late bool isDesktopPip = false;
  late nativeapi.Rectangle _lastWindowBounds;
  static nativeapi.Rectangle? _lastPipBounds;

  nativeapi.Rectangle _adjustPipBounds(
    nativeapi.Rectangle lastRect,
    nativeapi.Size size,
    double aspectRatio,
  ) {
    final lastSize = lastRect.size;
    final lastOrientation = lastSize.orientation;
    final orientation = size.orientation;

    if (lastOrientation != orientation) {
      final double width, height;
      switch (orientation) {
        case .portrait:
          if (lastSize.width > size.height) {
            height = min(lastSize.width, _lastWindowBounds.size.height);
            width = height * aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
        case .landscape:
          if (lastSize.height > size.width) {
            width = lastSize.height;
            height = width / aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
      }

      return _lastPipBounds = nativeapi.Rectangle(
        x: lastRect.x,
        y: lastRect.y,
        width: width,
        height: height,
      );
    }
    return _lastPipBounds = nativeapi.Rectangle(
      x: lastRect.x,
      y: lastRect.y,
      width: lastSize.width,
      height: lastSize.width / aspectRatio,
    );
  }

  bool updatePipBounds(Window window) {
    if (isDesktopPip) {
      _lastPipBounds = window.bounds;
      return true;
    }
    return false;
  }

  late final showWindowTitleBar = Pref.showWindowTitleBar;
  late final RxBool isAlwaysOnTop = false.obs;
  void setAlwaysOnTop(bool value, {Window? window}) {
    window ??= WindowController.instance.window;
    if (window == null) return;

    isAlwaysOnTop.value = value;
    window.isAlwaysOnTop = value;
  }

  void exitDesktopPip() {
    final window = WindowController.instance.window;
    if (window == null) return;

    isDesktopPip = false;
    if (showWindowTitleBar) window.titleBarStyle = .normal;
    window
      ..minimumSize = nativeapi.Size(
        width: DesktopWindowSize.minimumSize.width,
        height: DesktopWindowSize.minimumSize.height,
      )
      ..bounds = _lastWindowBounds
      ..aspectRatio = 0;
    setAlwaysOnTop(false, window: window);
  }

  void enterDesktopPip() {
    final window = WindowController.instance.window;
    if (window == null) return;

    if (isFullScreen.value) return;

    isDesktopPip = true;

    _lastWindowBounds = window.bounds;

    if (showWindowTitleBar) window.titleBarStyle = .hidden;

    const shortSide = 280.0;
    const minShortSide = 160.0;
    final nativeapi.Size size;
    final nativeapi.Size minimumSize;
    final state = videoPlayerController!.state;
    int width = state.width;
    int height = state.height;
    if (width == 0) width = this.width ?? 16;
    if (height == 0) height = this.height ?? 9;
    final aspectRatio = width / height;
    if (height > width) {
      size = nativeapi.Size(width: shortSide, height: shortSide / aspectRatio);
      minimumSize = nativeapi.Size(
        width: minShortSide,
        height: minShortSide / aspectRatio,
      );
    } else {
      size = nativeapi.Size(width: shortSide * aspectRatio, height: shortSide);
      minimumSize = nativeapi.Size(
        width: minShortSide * aspectRatio,
        height: minShortSide,
      );
    }

    window.minimumSize = minimumSize;
    setAlwaysOnTop(true, window: window);
    if (_lastPipBounds != null) {
      window.bounds = _adjustPipBounds(_lastPipBounds!, size, aspectRatio);
    } else {
      window.contentSize = size;
    }
    window.aspectRatio = aspectRatio;
  }

  void toggleDesktopPip() {
    if (isDesktopPip) {
      exitDesktopPip();
    } else {
      enterDesktopPip();
    }
  }

  late bool _isAutoEnterPip = false;
  bool get isAutoEnterPip => _isAutoEnterPip;

  static bool get _isCurrVideoPage {
    final routing = Get.routing;
    if (routing.route is! GetPageRoute) {
      return false;
    }
    return _isVideoPage(routing.current);
  }

  static bool _isVideoPage(String routeName) {
    return routeName == '/videoV' || routeName == '/liveRoom';
  }

  void enterPip({bool autoEnter = false}) {
    if (videoPlayerController case NativePlayer(:final state)) {
      if (Platform.isIOS) {
        if (videoController?.id.value case final textureId?) {
          IOSPipHelper.enter(
            textureId,
            width: state.width == 0 ? width : state.width,
            height: state.height == 0 ? height : state.height,
            autoEnter: autoEnter,
            state: _iosPipState(state),
          );
        }
        return;
      }
      PageUtils.enterPip(
        autoEnter: autoEnter,
        width: state.width == 0 ? width : state.width,
        height: state.height == 0 ? height : state.height,
        isLive: isLive,
        isPlaying: playerStatus.isPlaying,
      );
    }
  }

  void _disableAutoEnterPip() {
    if (_isAutoEnterPip) {
      if (Platform.isIOS) {
        IOSPipHelper.disableAutoEnter();
      } else {
        PiliAndroidHelper.disableAutoEnterPip();
      }
    }
  }

  Map<String, Object> _iosPipState(PlayerState state, [Duration? position]) {
    return {
      'isPlaying': playerStatus.isPlaying,
      'isBuffering': isBuffering.value,
      'isLive': isLive,
      'position': (position ?? state.position).inMilliseconds,
      'duration': durationInMilliseconds,
      'speed': state.rate,
    };
  }

  void _updateIOSPip([Duration? position]) {
    if (Platform.isIOS && IOSPipHelper.needsUpdate) {
      if (_videoPlayerController case final player?) {
        IOSPipHelper.update(_iosPipState(player.state, position));
      }
    }
  }

  // 弹幕相关配置
  late final enableTapDm = PlatformUtils.isMobile && Pref.enableTapDm;
  late RuleFilter filters = Pref.danmakuFilterRule;
  // 关联弹幕控制器
  DanmakuController<DanmakuExtra>? danmakuController;
  bool showDanmaku = true;
  Set<int> dmState = <int>{};
  late final mergeDanmaku = Pref.mergeDanmaku;
  late final String midHash = getCrc32(
    ascii.encode(Accounts.main.mid.toString()),
    0,
  ).toRadixString(16);
  late final RxDouble danmakuOpacity = Pref.danmakuOpacity.obs;

  late List<double> speedList = Pref.speedList;
  late bool enableAutoLongPressSpeed = Pref.enableAutoLongPressSpeed;
  late final showControlDuration = Pref.enableLongShowControl
      ? const Duration(seconds: 30)
      : const Duration(seconds: 3);
  // 字幕
  late double subtitleFontScale = Pref.subtitleFontScale;
  late double subtitleFontScaleFS = Pref.subtitleFontScaleFS;
  late int subtitlePaddingH = Pref.subtitlePaddingH;
  int? tmpSubtitlePaddingB;
  late int subtitlePaddingB = Pref.subtitlePaddingB;
  late double subtitleBgOpacity = Pref.subtitleBgOpacity;
  final bool showVipDanmaku = Pref.showVipDanmaku; // loop unswitching
  late double subtitleStrokeWidth = Pref.subtitleStrokeWidth;
  late int subtitleFontWeight = Pref.subtitleFontWeight;

  // settings
  late final showFSActionItem = Pref.showFSActionItem;
  late final enableShrinkVideoSize = Pref.enableShrinkVideoSize;
  late final darkVideoPage = Pref.darkVideoPage;
  late final enableSlideVolumeBrightness = Pref.enableSlideVolumeBrightness;
  late final enableSlideFS = Pref.enableSlideFS;
  late final enableScrollVolume = Pref.enableScrollVolume;
  late final enableDragSubtitle = Pref.enableDragSubtitle;
  late final fastForBackwardInSeconds = Pref.fastForBackwardDuration;
  late final fastForBackwardDuration = Duration(
    seconds: fastForBackwardInSeconds,
  );

  late final horizontalSeasonPanel = Pref.horizontalSeasonPanel;
  late final preInitPlayer = Pref.preInitPlayer;
  late final showRelatedVideo = Pref.showRelatedVideo;
  late final showVideoReply = Pref.showVideoReply;
  late final showBangumiReply = Pref.showBangumiReply;
  late final reverseFromFirst = Pref.reverseFromFirst;
  late final horizontalPreview = Pref.horizontalPreview;
  late final showDmChart = Pref.showDmChart;
  late final showViewPoints = Pref.showViewPoints;
  late final showFsScreenshotBtn = Pref.showFsScreenshotBtn;
  late final showFsGifBtn = Pref.showFsGifBtn;
  late final showFsLockBtn = Pref.showFsLockBtn;
  late final keyboardControl = Pref.keyboardControl;
  late final uiScale = Pref.uiScale;

  late final bool autoEnterFullScreen = Pref.autoEnterFullScreen;
  late final bool autoExitFullscreen = Pref.autoExitFullscreen;
  late final bool autoPlayEnable = Pref.autoPlayEnable;
  late final bool enableVerticalExpand = Pref.enableVerticalExpand;
  late final bool pipNoDanmaku = Pref.pipNoDanmaku;

  late final bool tempPlayerConf = Pref.tempPlayerConf;

  late int? cacheVideoQa = PlaybackQuality.networkAware
      ? null
      : PlaybackQuality.standard.video;
  late int cacheAudioQa = PlaybackQuality.standard.audio;
  bool enableHeart = true;
  late final String? hwdec = Pref.enableHA ? Pref.hardwareDecoding : null;

  late final progressType = Pref.btmProgressBehavior;
  late final enableQuickDouble = Pref.enableQuickDouble;
  late final fullScreenGestureReverse = Pref.fullScreenGestureReverse;

  late final isRelative = Pref.useRelativeSlide;
  late final offset = isRelative
      ? Pref.sliderDuration / 100
      : Pref.sliderDuration * 1000;

  num get sliderScale => isRelative ? durationInMilliseconds * offset : offset;

  // 播放顺序相关
  late PlayRepeat playRepeat = Pref.playRepeat;

  TextStyle get subTitleStyle => TextStyle(
    height: 1.5,
    fontSize:
        16 * (isFullScreen.value ? subtitleFontScaleFS : subtitleFontScale),
    letterSpacing: 0.1,
    wordSpacing: 0.1,
    color: Colors.white,
    fontWeight: FontWeight.values[subtitleFontWeight],
    backgroundColor: subtitleBgOpacity == 0
        ? null
        : Colors.black.withValues(alpha: subtitleBgOpacity),
  );

  late final Rx<SubtitleViewConfiguration> subtitleConfig = getSubConfig.obs;

  SubtitleViewConfiguration get getSubConfig {
    final subTitleStyle = this.subTitleStyle;
    return SubtitleViewConfiguration(
      style: subTitleStyle,
      strokeStyle: subtitleBgOpacity == 0
          ? subTitleStyle.copyWith(
              color: null,
              background: null,
              backgroundColor: null,
              foreground: Paint()
                ..color = Colors.black
                ..style = PaintingStyle.stroke
                ..strokeWidth = subtitleStrokeWidth,
            )
          : null,
      padding: EdgeInsets.only(
        left: subtitlePaddingH.toDouble(),
        right: subtitlePaddingH.toDouble(),
        bottom: subtitlePaddingB.toDouble(),
      ),
      textScaleFactor: 1,
    );
  }

  void updateSubtitleStyle() {
    subtitleConfig.value = getSubConfig;
  }

  void onUpdatePadding(EdgeInsets padding) {
    tmpSubtitlePaddingB = null;
    subtitlePaddingB = padding.bottom.round().clamp(0, 200);
    updateSubtitleStyle();
    putSubtitleSettings();
  }

  static PlPlayerController? get instance => _instance;

  static bool instanceExists() {
    return _instance != null;
  }

  static void setPlayCallBack(
    PlayCallback? playCallBack, {
    PlayOwner? playOwner,
    PlaybackSession? session,
  }) {
    if (_ownership.activate(session)) {
      final player = _instance;
      player?._resetTemporaryRate();
      player?.cancelRetry();
      player?._loadedOwner = null;
      // A covered session cannot leave an outstanding wake lock if the next
      // view only shows a poster and never starts playback.
      if (player?.playerStatus.isPlaying ?? false) {
        player!._startWakeLockTimer();
      }
    }
    _playCallBack = playCallBack;
    _playOwner = playOwner;
  }

  static final _ownership = PlaybackOwnership();
  static PlayOwner? _playOwner;
  static PlayOwner? get playOwner => _playOwner;
  static PlayCallback? _playCallBack;

  static Future<void>? playIfExists() {
    return _playCallBack?.call();
  }

  // try to get PlayerStatus
  static PlayerStatus? getPlayerStatusIfExists() {
    return _instance?.playerStatus;
  }

  static Future<void>? pauseIfExists({
    bool notify = true,
    bool isInterrupt = false,
  }) {
    if (_instance?.playerStatus.isPlaying ?? false) {
      return _instance?.pause(notify: notify, isInterrupt: isInterrupt);
    }
    _instance?.cancelRetry();
    return null;
  }

  static Future<void>? seekToIfExists(Duration position) {
    return _instance?.seekTo(position);
  }

  static double? getVolumeIfExists() {
    return _instance?.volume.value;
  }

  static Future<void>? setVolumeIfExists(
    double volumeNew, {
    bool showIndicator = true,
  }) {
    return _instance?.setVolume(volumeNew, showIndicator: showIndicator);
  }

  static Future<void> setAudioFocusVolumeMultiplierIfExists(
    double multiplier,
  ) async {
    await _instance?._setAudioFocusVolumeMultiplier(multiplier);
  }

  Box video = GStorage.video;

  bool visible = true;

  DeviceOrientation? _orientation;
  late final checkIsAutoRotate = Platform.isAndroid && mode != .gravity;
  StreamSubscription<OrientationParams>? _orientationListener;

  void _stopOrientationListener() {
    _orientationListener?.cancel();
    _orientationListener = null;
  }

  void _onOrientationChanged(OrientationParams param) {
    _orientation = param.orientation;
    if (Platform.isIOS && !visible) return;
    if (controlsLock.value) return;
    final orientation = param.orientation;
    final isFullScreen = this.isFullScreen.value;
    if (checkIsAutoRotate &&
        param.isAutoRotate != true &&
        (!isFullScreen ||
            _isVertical ||
            orientation == .portraitUp ||
            orientation == .portraitDown)) {
      return;
    }
    switch (orientation) {
      case .portraitUp:
        if (!horizontalScreen && !_isVertical && isFullScreen) {
          if (!isManualFS) {
            triggerFullScreen(status: false, orientation: orientation);
          }
        } else {
          portraitUpMode();
        }
      case .portraitDown:
        if (!horizontalScreen) return;
        portraitDownMode();
      case .landscapeLeft:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeLeftMode();
        }
      case .landscapeRight:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeRightMode();
        }
    }
  }

  // 添加一个私有构造函数
  PlPlayerController._() {
    if (PlatformUtils.isMobile && !DeviceUtils.isChromeOS) {
      _orientationListener = NativeDeviceOrientationPlatform.instance
          .onOrientationChanged(
            checkIsAutoRotate: checkIsAutoRotate,
            angleDegrees: Platform.isAndroid ? Pref.angleDegrees : null,
          )
          .listen(_onOrientationChanged);
    }

    if (!Accounts.heartbeat.isLogin || Pref.historyPause) {
      enableHeart = false;
    }

    if (Platform.isAndroid && autoPiP) {
      if (DeviceUtils.sdkInt < 31) {
        final func = Runnable.implement($Runnable(run: _onUserLeaveHint));
        AndroidHelper$ToDart.onUserLeaveHint = func;
        func.release();
      } else {
        _isAutoEnterPip = true;
      }
    } else if (Platform.isIOS && autoPiP && IOSPipHelper.isAvailable) {
      _isAutoEnterPip = true;
    }
  }

  void _onUserLeaveHint() {
    if (playerStatus.isPlaying && _isCurrVideoPage) {
      enterPip();
    }
  }

  // 获取实例 传参
  static PlPlayerController getInstance({bool isLive = false}) {
    closeDesktopMiniPlayer?.call();
    // 如果实例尚未创建，则创建一个新实例
    return (_instance ??= PlPlayerController._())
      ..isLive = isLive
      .._playerCount += 1;
  }

  final _sourceLoads = NativeSourceQueue(
    onRetiredError: (error, stackTrace) => LoggerUtils.reportWarning(
      'Could not retire video source',
      error: error,
      stackTrace: stackTrace,
    ),
  );
  final _retry = PlaybackRetry();
  bool Function()? _loadedOwner;

  void cancelRetry() => _retry.reset(wantsPlay: false);

  bool get _ownsSource => _loadedOwner?.call() ?? false;

  bool get processing => _sourceLoads.processing;
  bool _changingSource = false;

  bool matchesPlaybackSource(String bvid, int cid) =>
      _ownsSource &&
      !_changingSource &&
      dataStatus.loaded &&
      _bvid == bvid &&
      this.cid == cid;

  int _luaRequest = 0;
  String _luaTitle = '';
  String _luaSession = '';
  final _luaLoop = LuaLoop();
  final _luaProgress = LuaProgressGate();
  Object? _pendingLuaAction;

  bool get _luaPlayable =>
      _ownsSource &&
      !_sourceLoads.closed &&
      !_changingSource &&
      !isLive &&
      !isFileSource &&
      dataStatus.loaded &&
      _videoPlayerController != null &&
      _luaSession.isNotEmpty;

  Map<String, Object?> get _luaPosition => {
    'session': _luaSession,
    'positionMs': positionInMilliseconds,
    'durationMs': durationInMilliseconds,
    'playing': _videoPlayerController?.state.playing == true,
    'speed': playbackSpeed,
    'fullscreen': isFullScreen.value,
  };

  void _emitLuaPlayback(String event) {
    if (LuaService.instance.hasHook('event') && _luaPlayable) {
      LuaService.instance.emit(event, _luaPosition);
    }
  }

  static final _avBudget = LuaAvBudget();

  String? _localAudio() {
    final source = dataSource;
    if (source is FileSource) {
      return source.audioSource ?? (source.isMp4 ? source.videoSource : null);
    }
    if (_aid == null || cid == null || !Get.isRegistered<DownloadService>()) {
      return null;
    }
    for (final entry in Get.find<DownloadService>().downloadList) {
      if (entry.avid != _aid ||
          entry.ep != null ||
          !entry.isCompleted ||
          entry.pageData?.cid != cid ||
          entry.typeTag == null) {
        continue;
      }
      if (entry.mediaType != 1 && !entry.hasDashAudio) continue;
      return path.join(
        entry.entryDirPath,
        entry.typeTag!,
        entry.mediaType == 1
            ? PathUtils.videoNameType1
            : PathUtils.audioNameType2,
      );
    }
    return null;
  }

  Future<Object?> _luaAv(LuaInvocation call) async {
    final op = luaCommandOperations[call.method]!;
    final token = _luaSession;
    final backend = _videoPlayerController;
    final videoRevision = Accounts.revisionFor(AccountType.video);
    final plain =
        _videoType == VideoType.ugc && _epid == null && _seasonId == null;
    final local = call.permissions.contains('media.local');
    bool current() =>
        call.active &&
        token.isNotEmpty &&
        token == _luaSession &&
        videoRevision == Accounts.revisionFor(AccountType.video) &&
        _ownsSource &&
        !_sourceLoads.closed &&
        !_changingSource &&
        !isLive &&
        (!isFileSource || local && plain) &&
        dataStatus.loaded &&
        identical(_videoPlayerController, backend);
    final snapshot = call.method == 'player.media';
    if (backend == null ||
        !call.permissions.containsAll(op.permissions) ||
        op.interactive && !call.interactive ||
        !current() ||
        (!snapshot || call.args.containsKey('session')) &&
            call.args['session'] != token) {
      throw StateError('media unavailable');
    }
    final dims = backend.state.videoParams;
    final w = dims.w ?? backend.state.width, h = dims.h ?? backend.state.height;
    final frame =
        plain &&
        !onlyPlayAudio.value &&
        w > 0 &&
        h > 0 &&
        w <= 4096 &&
        h <= 4096 &&
        w * h <= 4096 * 2160 &&
        call.permissions.containsAll(
          luaCommandOperations['player.frame']!.permissions,
        );
    final audio =
        !plain ||
            !call.permissions.containsAll(
              luaCommandOperations['player.audio']!.permissions,
            )
        ? null
        : _localAudio();
    if (snapshot) {
      bool? muted;
      try {
        muted = switch (backend.getProperty('mute')) {
          'yes' => true,
          'no' => false,
          _ => null,
        };
      } on Object {
        /* Optional backend property. */
      }
      return luaAvSnapshot(
        state: backend.state,
        session: token,
        positionMs: positionInMilliseconds,
        durationMs: durationInMilliseconds,
        audioCandidate: audio != null,
        frameCandidate: frame,
        muted: muted,
      );
    }
    if (call.method == 'player.frame') {
      if (!frame) return {'available': false, 'reason': 'unsupported'};
      return _avBudget.sample(
        frame: true,
        load: () async {
          final image = await probeLuaFrame(backend, current);
          if (image == null || !current()) return null;
          return LuaMedia.consumeFrame(call, image);
        },
      );
    }
    if (audio == null) {
      return {
        'available': false,
        'reason': plain ? 'noLocalAudio' : 'unsupported',
      };
    }
    return _avBudget.sample(
      frame: false,
      load: () async {
        final result = await probeLuaAudio(audio, positionInMilliseconds);
        return current() ? result : null;
      },
    );
  }

  static Future<Object?> runLuaCommand(LuaInvocation call) async {
    final player = _instance;
    if (player != null &&
        const {
          'player.media',
          'player.frame',
          'player.audio',
        }.contains(call.method)) {
      return player._luaAv(call);
    }
    if (!call.active ||
        !call.permissions.contains('video.read') ||
        player == null ||
        !player._luaPlayable) {
      throw StateError('No active streaming video');
    }
    final revision = LuaService.instance.revision;
    if (call.method == 'player.snapshot') {
      final range = player._luaLoop.rangeFor(call.scriptId, revision);
      return {
        ...player._luaPosition,
        'title': player._luaTitle,
        if (player.width != null) 'width': player.width!,
        if (player.height != null) 'height': player.height!,
        'bufferedMs': player.buffered.value * 1000,
        'buffering': player.isBuffering.value,
        if (range != null) ...{
          'loopStartMs': range.startMs,
          'loopEndMs': range.endMs,
        },
      };
    }
    final args = call.args;
    if (!call.interactive ||
        !call.permissions.contains('player.control') ||
        player._luaSession != args['session'] ||
        player.longPressStatus.value ||
        player.isSeeking.value) {
      return false;
    }
    switch (call.method) {
      case 'player.play':
        await player.play(hideControls: false);
      case 'player.pause':
        await player.pause();
      case 'player.speed':
        final rate = args['speed'];
        if (rate is! num || !rate.isFinite || rate < .25 || rate > 4) {
          return false;
        }
        await player.setPlaybackSpeed(rate.toDouble());
      case 'player.seek':
        final ms = args['positionMs'];
        if (ms is! int || ms < 0 || ms > player.durationInMilliseconds) {
          return false;
        }
        player._luaLoop.clear();
        await player.seekTo(Duration(milliseconds: ms));
      case 'player.loop':
        final start = args['startMs'], end = args['endMs'];
        if (start == null && end == null) {
          player._luaLoop.update(
            call.scriptId,
            revision,
            false,
            player.durationInMilliseconds,
          );
        } else {
          if (start is! int ||
              end is! int ||
              start < 0 ||
              end > player.durationInMilliseconds ||
              end - start < 1000) {
            return false;
          }
          player._luaLoop.update(
            call.scriptId,
            revision,
            args,
            player.durationInMilliseconds,
          );
        }
      default:
        throw const FormatException('Unknown playback action');
    }
    return call.active &&
        player._luaPlayable &&
        player._luaSession == args['session'];
  }

  static Future<void> onLuaShortcutButton(String id) async {
    await _instance?.runLuaButton(id);
  }

  Future<void> runLuaButton(String id) =>
      _luaEvent('click', hook: 'button', target: id);

  Future<void> runLuaMenu(String id) =>
      _luaEvent('menu', hook: 'playerMenu', target: id);

  void _sampleLua(Duration position) {
    if (isLive ||
        isFileSource ||
        !playerStatus.isPlaying ||
        isSeeking.value ||
        longPressStatus.value) {
      return;
    }
    final service = LuaService.instance;
    if (_luaLoop.active) {
      final jump = _luaLoop.advance(position.inMilliseconds, service.revision);
      if (jump != null) {
        unawaited(seekTo(jump));
        return;
      }
    }
    if (_pendingLuaAction == null && service.hasHook('progress')) {
      unawaited(
        _luaProgress.sample(() => _luaEvent('progress', hook: 'progress')),
      );
    }
  }

  Future<void> _luaEvent(
    String event, {
    String hook = 'player',
    String? target,
  }) async {
    if (!LuaService.supported ||
        !_ownsSource ||
        _changingSource ||
        isLive ||
        isFileSource) {
      return;
    }
    final service = LuaService.instance;
    final scripts = service.active(hook);
    if (scripts.isEmpty) return;
    final progress = hook == 'progress';
    final request = progress ? _luaRequest : ++_luaRequest;
    final revision = service.revision;
    final account = Accounts.revisionFor(AccountType.video);
    final owner = _ownership.capture();
    final source = dataSource;
    final marker = Object();
    if (!progress) _pendingLuaAction = marker;
    final budget = Stopwatch()..start();

    bool current() =>
        request == _luaRequest &&
        revision == service.revision &&
        account == Accounts.revisionFor(AccountType.video) &&
        owner() &&
        _ownsSource &&
        !_sourceLoads.closed &&
        !_changingSource &&
        identical(source, dataSource) &&
        !longPressStatus.value &&
        (!progress ||
            (playerStatus.isPlaying &&
                !isSeeking.value &&
                budget.elapsedMilliseconds < 800));
    try {
      for (final script in scripts) {
        if (target != null && script.id != target) continue;
        if (!current()) return;
        final range = _luaLoop.rangeFor(script.id, revision);
        final positionMs = positionInMilliseconds;
        final raw = await service.call(
          script.id,
          hook,
          {
            'title': _luaTitle,
            'duration': duration.value,
            'durationMs': durationInMilliseconds,
            'position': positionMs / 1000,
            'positionMs': positionMs,
            'session': _luaSession,
            if (range != null) ...{
              'loopStartMs': range.startMs,
              'loopEndMs': range.endMs,
            },
            'playing': _videoPlayerController?.state.playing == true,
            'speed': playbackSpeed,
            'event': event,
          },
          stillCurrent: current,
          interactive: target != null,
        );
        if (!current()) return;
        if (raw is! Map || !script.permissions.contains('player.control')) {
          continue;
        }
        _luaLoop.update(
          script.id,
          revision,
          raw['loop'],
          durationInMilliseconds,
        );
        final command = LuaPlaybackCommand.parse(
          raw,
          Duration(milliseconds: durationInMilliseconds),
        );
        await command.apply(
          current: current,
          rate: setPlaybackSpeed,
          jump: seekTo,
          playback: (resume) => resume ? play(hideControls: false) : pause(),
          notify: (text) => SmartDialog.showToast('${script.name}  $text'),
        );
      }
    } catch (_) {
      // A transport failure must not stop the video or surface stale actions.
    } finally {
      if (identical(_pendingLuaAction, marker)) _pendingLuaAction = null;
    }
  }

  // offline
  bool get isFileSource => dataSource is FileSource;

  // 初始化资源
  Future<void> setDataSource(
    DataSource dataSource, {
    bool isLive = false,
    bool autoplay = true,
    // 初始化播放位置
    Duration? seekTo,
    // 初始化播放速度
    double speed = 1.0,
    int? width,
    int? height,
    Duration? duration,
    // 方向
    bool? isVertical,
    // 记录历史记录
    int? aid,
    String? bvid,
    int? cid,
    int? epid,
    int? seasonId,
    int? pgcType,
    VideoType? videoType,
    VoidCallback? onInit,
    String? Function()? publicTitle,
    bool reportOpen = true,
    Volume? volume,
    bool autoFullScreenFlag = false,
    int? rotate,
    bool Function()? isCurrent,
  }) {
    if (_playerCount == 0 || !(isCurrent?.call() ?? true)) {
      return Future<void>.value();
    }
    _luaRequest++;
    _luaProgress.reset();
    _luaLoop.clear();
    _pendingLuaAction = null;
    final ownsPlayer = _ownership.capture();
    _resetTemporaryRate();
    cancelRetry();
    bool stillSelected() =>
        _playerCount != 0 && ownsPlayer() && (isCurrent?.call() ?? true);
    return _sourceLoads.replace((load) async {
      final canOpen = load.isCurrent;
      try {
        // Native pause/open events can still refer to the previous media source.
        _changingSource = true;
        if (_videoPlayerController?.state.playing == true) {
          await pause(notify: false);
          if (!canOpen()) return;
        }

        this.isLive = isLive;
        _videoType = videoType ?? VideoType.ugc;
        this.width = width;
        this.height = height;
        this.dataSource = dataSource;
        _loadedOwner = load.isCurrent;
        _retry.reset(wantsPlay: autoplay);
        _autoPlay = autoplay;
        // 初始化数据加载状态
        dataStatus.value = DataStatus.loading;
        // 初始化全屏方向
        _isVertical = isVertical ?? false;
        _aid = aid;
        _bvid = bvid;
        this.cid = cid;
        _epid = epid;
        _seasonId = seasonId;
        _pgcType = pgcType;

        if (showSeekPreview) {
          _clearPreview();
        }
        cancelLongPressTimer();
        // 配置Player 音轨、字幕等等
        await _createVideoController(
          dataSource,
          seekTo,
          volume,
          rotate,
          load,
        );

        if (!canOpen()) return;

        updateDuration(duration ?? _videoPlayerController!.state.duration);
        position.value = buffered.value = seekTo?.inSeconds ?? 0;

        await _initializePlayer();
        if (!canOpen()) return;
        _loadedOwner = ownsPlayer;
        _changingSource = false;
        dataStatus.value = .loaded;

        if (autoFullScreenFlag && autoEnterFullScreen) {
          triggerFullScreen(status: true);
        }

        onInit?.call();
        if (_autoPlay && canOpen() && _retry.wantsPlay) {
          playIfExists();
        }
        if (LuaService.supported && canOpen() && !isLive) {
          final random = Random();
          _luaSession = List.generate(
            4,
            (_) => random.nextInt(1 << 30).toRadixString(36),
          ).join('-');
          _luaTitle = '';
          if (isFileSource) return;
          try {
            final title = publicTitle?.call();
            if (title != null) {
              _luaTitle = String.fromCharCodes(title.runes.take(256));
            }
          } catch (_) {
            // Some providers have no title until their metadata arrives.
          }
          if (reportOpen) {
            _emitLuaPlayback('player.open');
            unawaited(_luaEvent('open'));
          }
        }
      } catch (err, stackTrace) {
        if (canOpen()) {
          _changingSource = false;
          dataStatus.value = DataStatus.error;
        }
        if (kDebugMode) {
          debugPrint(stackTrace.toString());
          debugPrint('plPlayer err:  $err');
        }
      }
    }, isCurrent: stillSelected);
  }

  String? shadersDirPath;
  Future<String> get copyShadersToExternalDirectory async {
    if (shadersDirPath != null) {
      return shadersDirPath!;
    }

    return shadersDirPath = await AssetUtils.getOrCopy(
      'assets/shaders',
      Assets.mpvAnime4KShaders.followedBy(Assets.mpvAnime4KShadersLite),
      path.join(appSupportDirPath, 'anime_shaders'),
    );
  }

  late final isAnim = _pgcType == 1 || _pgcType == 4;
  late final Rx<SuperResolutionType> superResolutionType =
      (isAnim ? Pref.superResolutionType : SuperResolutionType.disable).obs;
  Future<void> setShader([SuperResolutionType? type, NativePlayer? pp]) async {
    if (type == null) {
      type = superResolutionType.value;
    } else {
      superResolutionType.value = type;
      if (isAnim && !tempPlayerConf) {
        setting.put(SettingBoxKey.superResolutionType, type.index);
      }
    }
    pp ??= _videoPlayerController!;
    switch (type) {
      case SuperResolutionType.disable:
        return pp.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      case SuperResolutionType.efficiency:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShadersLite,
          ),
        ]);
      case SuperResolutionType.quality:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShaders,
          ),
        ]);
    }
  }

  Future<Player> _initPlayer() async {
    assert(_videoPlayerController == null);
    _videoSourceGeneration.value = 0;
    final opt = {
      'video-sync': Pref.videoSync,
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
    };
    final autosync = Pref.autosync;
    if (autosync != '0') {
      opt['autosync'] = autosync;
    }

    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? .warn : .error,
        options: opt,
      ),
    );

    try {
      // >100% 的音量走 af 增益+限幅，避免直接放大 mpv volume 导致削波
      await setVolumeCapped(
        player,
        (PlatformUtils.isMobile ? Pref.playerVolume / 100 : volume.value) *
            _audioFocusVolumeMultiplier,
      );

      assert(_videoController == null);

      _videoController = await VideoController.create(
        player,
        configuration: VideoControllerConfiguration(
          enableHardwareAcceleration: hwdec != null,
          androidAttachSurfaceAfterVideoParameters: false,
          hwdec: hwdec,
        ),
      );

      if (Platform.isAndroid) {
        // Avoid sizing the surface using mpv's idle window between media loads.
        player.setProperty('force-window', 'no');
      }

      player.setMediaHeader(
        userAgent: BrowserUa.pc,
        referer: HttpString.baseUrl,
      );

      _startListeners(player);

      return player;
    } catch (_) {
      // Ownership is only transferred to _videoPlayerController on success.
      _videoController = null;
      await player.dispose();
      rethrow;
    }
  }

  Map<String, String>? _buffer;
  Map<String, String> get buffer =>
      _buffer ??= Pref.initBuffer(_playbackSpeed.value);
  Map<String, String>? _liveBuffer;
  Map<String, String> get liveBuffer => _liveBuffer ??= Pref.initLiveBuffer();

  // 配置播放器
  Future<void> _createVideoController(
    DataSource dataSource,
    Duration? seekTo,
    Volume? volume,
    int? rotate,
    NativeSourceLoad load,
  ) async {
    isBuffering.value = false;
    _heartDuration = 0;
    danmakuController?.clear();

    var player = _videoPlayerController;

    if (player == null) {
      player = await _initPlayer();
      if (_playerCount == 0) {
        _removeListeners();
        _videoController = null;
        await player.dispose();
        return;
      }
      _videoPlayerController = player;
      if (isAnim && superResolutionType.value != .disable) {
        await setShader();
      }
    }

    final Map<String, String> extras = {
      if (dataSource is FileSource)
        'cache': 'no'
      else if (isLive)
        ...liveBuffer
      else
        ...buffer,
      'video-rotate': ?rotate?.toString(),
    };

    final audio = dataSource.audioSource;
    if (audio != null && audio.isNotEmpty) {
      audioFilterExtras(volume, map: extras);
    }
    if (!load.isCurrent()) return;
    assert(!isLive || seekTo == null);
    await _openPaused(
      load,
      player,
      Media(
        mediaUri(dataSource.videoSource, audio, audioOnly: onlyPlayAudio.value),
        start: seekTo,
        extras: extras.isEmpty ? null : extras,
      ),
    );
  }

  Future<void> _openPaused(NativeSourceLoad load, Player player, Media media) =>
      load.open(
        openPaused: () {
          _videoSourceGeneration.value++;
          return player.open(media, play: false);
        },
        stop: player.stop,
      );

  Future<void>? refreshPlayer() {
    if (!_ownsSource || isFileSource) return null;
    _retry.reset(wantsPlay: true);
    return _reopenSource(_retry.capture());
  }

  Future<void> _reopenSource(bool Function() valid) {
    return _sourceLoads.runCurrent((load) async {
      final player = _videoPlayerController;
      if (!valid() ||
          _changingSource ||
          player == null ||
          player.current.isEmpty) {
        return;
      }
      var media = player.current.last;
      if (!isLive) media = media.copyWith(start: player.state.position);
      await _openPaused(load, player, media);
      if (valid() && load.isCurrent()) await player.play();
    }, isCurrent: () => _ownsSource);
  }

  void _scheduleRetry() {
    _retry.schedule((valid) async {
      if (!_ownsSource || !valid()) return;
      if (!isLive) {
        if (!isBuffering.value || buffered.value != 0) return;
        if (Get.context case final context?) {
          SmartDialog.showToast(
            context.l10n.playerVideoOpenFailedRetrying,
            displayTime: const Duration(milliseconds: 500),
          );
        }
      }
      try {
        await _reopenSource(valid);
      } catch (error) {
        if (kDebugMode) debugPrint('Refresh playback failed: $error');
        if (valid()) _scheduleRetry();
      }
    });
  }

  // 开始播放
  Future<void> _initializePlayer() async {
    if (_instance == null) return;
    // 设置倍速
    if (_videoPlayerController != null) {
      final speed = isLive ? 1.0 : playbackSpeed;
      if (_videoPlayerController!.state.rate != speed) {
        await setPlaybackSpeed(speed);
      }
    }
    _initVideoFit();
  }

  List<StreamSubscription>? _subscriptions;
  final Set<ValueChanged<Duration>> _positionListeners = {};
  final Set<ValueChanged<PlayerStatus>> _statusListeners = {};

  Timer? _wakeLockTimer;

  void _startWakeLockTimer() {
    _wakeLockTimer?.cancel();
    _wakeLockTimer = Timer(
      const Duration(milliseconds: 500),
      _stopWakeLock,
    );
  }

  void _stopWakeLockTimer() {
    _wakeLockTimer?.cancel();
    _wakeLockTimer = null;
  }

  void _stopWakeLock() {
    WakelockPlus.disable();
    _updatePlaybackState(debugLabel: 'onVideoPaused');
  }

  void _updatePlaybackState({Duration? position, String? debugLabel}) {
    videoPlayerServiceHandler?.onUpdateState(
      playerStatus,
      isBuffering.value,
      isLive,
      position: position ?? _videoPlayerController!.state.position,
      speed: playbackSpeed,
      debugLabel: debugLabel,
    );
    _updateIOSPip(position);
  }

  /// 播放事件监听
  void _startListeners(NativePlayer player) {
    assert(_subscriptions == null);
    final stream = player.stream;
    _subscriptions = [
      /// playing
      stream.playing.listen((bool playing) {
        if (_changingSource || !_ownsSource) return;
        if (playing) {
          playerStatus = .playing;
          _stopWakeLockTimer();
          _updatePlaybackState();
          WakelockPlus.enable();

          if (_isAutoEnterPip) {
            if (_isCurrVideoPage) {
              enterPip(autoEnter: true);
            } else {
              _disableAutoEnterPip();
            }
          }
        } else {
          playerStatus = .paused;
          _startWakeLockTimer();
          _disableAutoEnterPip();
          _updateIOSPip();
        }

        _emitLuaPlayback(playing ? 'player.play' : 'player.pause');
        for (final element in _statusListeners) {
          element(playing ? .playing : .paused);
        }

        final seconds = videoPlayerController!.state.position.inSeconds;
        if (seconds != 0) {
          makeHeartBeat(seconds, type: .status);
        }
      }),

      ///completed
      stream.completed.listen((bool completed) {
        if (_changingSource || !_ownsSource) return;
        if (completed) {
          playerStatus = .completed;
          _emitLuaPlayback('player.completed');
          unawaited(_luaEvent('end'));
          _startWakeLockTimer();

          for (final element in _statusListeners) {
            element(.completed);
          }

          makeHeartBeat(-1, type: .completed);
        }
      }),

      /// position
      stream.position.listen((Duration position) {
        if (_changingSource || !_ownsSource) return;
        final posInSeconds = position.inSeconds;
        _retry.onProgress(posInSeconds);
        if (LuaService.supported) _sampleLua(position);

        if (posInSeconds != this.position.value) {
          if (posInSeconds == 0 && playerStatus.isPlaying) {
            _updatePlaybackState(position: position);
          }

          this.position.value = posInSeconds;

          makeHeartBeat(posInSeconds);
        }

        for (final element in _positionListeners) {
          element(position);
        }
      }),
      stream.duration.listen((Duration duration) {
        if (!_ownsSource) return;
        updateDuration(duration);
        _updateIOSPip();
      }),
      stream.buffer.listen((Duration buffer) {
        if (!_ownsSource) return;
        buffered.value = buffer.inSeconds;
      }),
      stream.buffering.listen((bool buffering) {
        if (!_ownsSource) return;
        isBuffering.value = buffering;
        if (!playerStatus.isCompleted) {
          _stopWakeLockTimer();
          _updatePlaybackState();
        }
      }),
      if (kDebugMode)
        stream.log.listen(((PlayerLog log) {
          if (log.level == 'error' || log.level == 'fatal') {
            Utils.reportError('${log.level}: ${log.prefix}: ${log.text}', null);
          } else {
            debugPrint(log.toString());
          }
        })),
      stream.error.listen((String event) {
        if (!_ownsSource) return;
        if (dataSource is FileSource &&
            event.startsWith("Failed to open file")) {
          return;
        }
        if (event.startsWith("Failed to open https://") ||
            event.startsWith("Can not open external file https://") ||
            event.startsWith('tcp: ffurl_read returned ')) {
          _scheduleRetry();
        } else if (isLive) {
          return;
        } else if (event.startsWith('Could not open codec')) {
          SmartDialog.showToast(
            Get.context!.l10n.playerDecoderLoadFailed(event),
          );
        } else if (!onlyPlayAudio.value) {
          if (event.startsWith("error running") ||
              event.startsWith("Failed to open .") ||
              event.startsWith("Cannot open") ||
              event.startsWith("Can not open")) {
            return;
          }
          Utils.reportError(event);
          // SmartDialog.showToast('视频加载错误, $event');
        }
      }),
    ];
  }

  /// 移除事件监听
  void _removeListeners() {
    _subscriptions?.forEach((e) => e.cancel());
    _subscriptions?.clear();
    _subscriptions = null;
  }

  /// 跳转至指定位置
  Future<void> seekTo(Duration position, {bool isSeek = true}) async {
    if (_playerCount == 0) return;

    position = position < Duration.zero ? Duration.zero : position;
    _heartDuration = position.inSeconds;

    danmakuController?.clear();
    try {
      final session = _luaSession;
      await _videoPlayerController?.seek(position);
      if (session == _luaSession) _emitLuaPlayback('player.seek');
      _updateIOSPip(position);
    } catch (e) {
      if (kDebugMode) debugPrint('seek failed: $e');
    }
  }

  Future<void> seek(Duration position, {bool isSeek = false}) =>
      seekTo(position, isSeek: isSeek);

  /// Seek after a direct user action and publish it to any active room binding.
  Future<void> seekToFromUser(Duration position, {bool isSeek = true}) async {
    _luaLoop.clear();
    await seekTo(position, isSeek: isSeek);
    notifyExplicitAction(PlPlayerExplicitAction.seek);
  }

  final _rates = PlaybackRateQueue();

  void _resetTemporaryRate() {
    _rates.invalidate();
    if (_heldBaseRate != null) {
      longPressStatus.value = false;
      _playbackSpeed.value = lastPlaybackSpeed;
      _heldBaseRate = null;
    }
  }

  Future<void> setPlaybackSpeed(double speed) {
    if (longPressStatus.value) longPressStatus.value = false;
    return _applyRate(speed);
  }

  Future<void> _applyRate(double speed) {
    final player = _videoPlayerController;
    if (player == null) return Future.value();
    return _rates.apply(
      speed,
      current: () => player.state.rate,
      write: player.setRate,
      publish: _publishRate,
    );
  }

  void _publishRate(double speed) {
    if (!longPressStatus.value) _heldBaseRate = null;
    if (!isLive) {
      if (_playbackSpeed.value == speed) return;
      _playbackSpeed.value = speed;
      if (!longPressStatus.value) _emitLuaPlayback('player.speedChanged');
    }
    _updatePlaybackState();
    if (danmakuController != null) {
      try {
        danmakuController?.updateOption(
          danmakuController!.option.copyWith(
            duration: DanmakuOptions.danmakuDuration / speed,
            staticDuration: DanmakuOptions.danmakuStaticDuration / speed,
          ),
        );
      } catch (_) {}
    }
  }

  /// Change speed from a user control and publish the stable selected rate.
  Future<void> setPlaybackSpeedFromUser(double speed) async {
    final previousSpeed = playbackSpeed;
    await setPlaybackSpeed(speed);
    if (playbackSpeed != previousSpeed) {
      notifyExplicitAction(PlPlayerExplicitAction.playbackRate);
    }
  }

  /// 播放视频
  Future<void> play({bool repeat = false, bool hideControls = true}) async {
    if (_playerCount == 0 || !_ownsSource) return;
    final ownsPlayer = _ownership.capture();
    _retry.resume();
    final wantsPlay = _retry.capture();
    // 播放时自动隐藏控制条
    if (hideControls) controls = false;
    // repeat为true，将从头播放
    if (repeat) {
      await seekTo(Duration.zero);
    }

    if (!ownsPlayer() || !wantsPlay()) return;
    await _videoPlayerController?.play();
    if (!ownsPlayer() || !wantsPlay()) return;

    audioSessionHandler?.setActive(true);

    playerStatus = .playing;
  }

  /// 暂停播放
  Future<void> pause({bool notify = true, bool isInterrupt = false}) async {
    cancelRetry();
    final ownsPlayer = _ownership.capture();
    await _videoPlayerController?.pause();
    if (!ownsPlayer()) return;
    playerStatus = .paused;

    // 主动暂停时让出音频焦点
    if (!isInterrupt) {
      audioSessionHandler?.setActive(false);
    }
  }

  bool tripling = false;

  final Set<Object> _desktopControlHolders = {};
  bool get desktopControlsHeld => _desktopControlHolders.isNotEmpty;

  void holdDesktopControls(Object owner, bool held) {
    if (held) {
      if (_desktopControlHolders.add(owner)) controls = true;
    } else if (_desktopControlHolders.remove(owner) && !desktopControlsHeld) {
      hideTaskControls();
    }
  }

  /// 隐藏控制条
  void hideTaskControls() {
    _timer?.cancel();
    _timer = Timer(showControlDuration, () {
      if (!isSeeking.value &&
          !tripling &&
          hoverDx == null &&
          !desktopControlsHeld) {
        controls = false;
      }
      _timer = null;
    });
  }

  void onSeekStart(int seekFrom) {
    seekPosition.value = seekFrom;
    isSeeking.value = true;
  }

  void onSeekEnd() {
    hidePreviewIfNeeded();
    hasToasted = false;
    isSeeking.value = false;
    hideTaskControls();
  }

  final RxBool volumeIndicator = false.obs;
  Timer? volumeTimer;
  bool volumeInterceptEventStream = false;

  double get _basePlayerVolume => PlatformUtils.isMobile
      ? Pref.playerVolume
      : (isMuted ? 0 : volume.value * 100);

  Future<void> toggleDesktopMute() async {
    final player = videoPlayerController;
    if (player == null) return;
    isMuted = !isMuted;
    await setVolumeCapped(
      player,
      (isMuted ? 0.0 : volume.value) * _audioFocusVolumeMultiplier,
    );
  }

  Future<void> _setAudioFocusVolumeMultiplier(double multiplier) async {
    final value = multiplier.clamp(0.0, 1.0).toDouble();
    if (_audioFocusVolumeMultiplier == value) return;
    _audioFocusVolumeMultiplier = value;
    await setVolumeCapped(
      _videoPlayerController,
      _basePlayerVolume / 100 * value,
    );
  }

  final double maxVolume = PlatformUtils.isDesktop ? Pref.maxVolume : 1.0;
  Future<void> setVolume(double volume, {bool showIndicator = true}) async {
    if (this.volume.value != volume || (PlatformUtils.isDesktop && isMuted)) {
      this.volume.value = volume;
      try {
        if (PlatformUtils.isDesktop) {
          isMuted = false;
          await setVolumeCapped(
            _videoPlayerController,
            volume * _audioFocusVolumeMultiplier,
          );
        } else {
          FlutterVolumeController.updateShowSystemUI(false);
          await FlutterVolumeController.setVolume(volume);
        }
      } catch (err) {
        if (kDebugMode) debugPrint(err.toString());
      }
    }
    if (showIndicator) {
      volumeIndicator.value = true;
    }
    volumeInterceptEventStream = true;
    volumeTimer?.cancel();
    volumeTimer = Timer(const Duration(milliseconds: 200), () {
      volumeIndicator.value = false;
      volumeInterceptEventStream = false;
      if (PlatformUtils.isDesktop) {
        setting.put(SettingBoxKey.desktopVolume, volume.toPrecision(3));
      }
    });
  }

  /// Toggle Change the videofit accordingly
  void toggleVideoFit(VideoFitType value) {
    _prefFit = videoFit.value = value;
    video.put(VideoBoxKey.cacheVideoFit, value.index);
  }

  /// 读取fit
  var _prefFit = VideoFitType.values[Pref.cacheVideoFit];
  void _initVideoFit() {
    if (_prefFit == .fill && _isVertical) {
      videoFit.value = .contain;
    } else {
      videoFit.value = _prefFit;
    }
  }

  /// 设置后台播放
  void setBackgroundPlay(bool val) {
    videoPlayerServiceHandler?.enableBackgroundPlay = val;
    if (!tempPlayerConf) {
      setting.put(SettingBoxKey.enableBackgroundPlay, val);
    }
  }

  set controls(bool visible) {
    showControls.value = visible;
    _timer?.cancel();
    if (visible) {
      hideTaskControls();
    }
  }

  Timer? longPressTimer;
  void cancelLongPressTimer() {
    longPressTimer?.cancel();
    longPressTimer = null;
  }

  Future<void> setLongPressStatus(bool val) async {
    if (longPressStatus.value == val) return;
    if (val) {
      if (isLive ||
          controlsLock.value ||
          !playerStatus.isPlaying ||
          !_ownsSource ||
          _changingSource) {
        return;
      }
      _heldBaseRate ??= playbackSpeed;
      longPressStatus.value = true;
      if (PlatformUtils.isMobile) feedBack(HapticFeedback.mediumImpact);
    } else {
      // Always unwind an accepted hold, even if controls locked meanwhile.
      longPressStatus.value = false;
      if (PlatformUtils.isMobile) feedBack(HapticFeedback.selectionClick);
    }
    final speed = val
        ? (enableAutoLongPressSpeed ? lastPlaybackSpeed * 2 : longPressSpeed)
        : lastPlaybackSpeed;
    try {
      await _applyRate(speed);
    } catch (error) {
      if (kDebugMode) debugPrint('Temporary playback speed failed: $error');
      if (val && longPressStatus.value) await setLongPressStatus(false);
    }
  }

  bool get isCompleted =>
      videoPlayerController!.state.completed ||
      durationInMilliseconds - positionInMilliseconds <= 50;

  // 双击播放、暂停
  Future<void> onDoubleTapCenter() async {
    if (!isLive && isCompleted) {
      await play(repeat: true, hideControls: false);
    } else if (videoPlayerController!.state.playing) {
      await pause();
    } else {
      await play(hideControls: false);
    }
    notifyExplicitAction(PlPlayerExplicitAction.playback);
  }

  final RxBool mountSeekBackwardButton = false.obs;
  final RxBool mountSeekForwardButton = false.obs;

  void onDoubleTapSeekBackward() {
    mountSeekBackwardButton.value = true;
  }

  void onDoubleTapSeekForward() {
    mountSeekForwardButton.value = true;
  }

  void onForward(Duration duration) {
    unawaited(
      onForwardBackward(videoPlayerController!.state.position + duration),
    );
  }

  void onBackward(Duration duration) {
    unawaited(
      onForwardBackward(videoPlayerController!.state.position - duration),
    );
  }

  void multiBackwardStart([_]) {
    isSeeking.value = true;
    seekPosition.value = max(0, seekPosition.value - fastForBackwardInSeconds);
  }

  void multiBackwardEnd() {
    if (isSeeking.value) {
      isSeeking.value = false;
      onForwardBackward(Duration(seconds: seekPosition.value));
    } else {
      onBackward(fastForBackwardDuration);
    }
  }

  Future<void> onForwardBackward(Duration duration) async {
    await seekTo(
      duration.clamp(Duration.zero, videoPlayerController!.state.duration),
      isSeek: false,
    );
    await play();
    notifyExplicitAction(PlPlayerExplicitAction.seek);
  }

  void doubleTapFuc(DoubleTapType type) {
    if (PlatformUtils.isMobile) feedBack();
    if (!enableQuickDouble) {
      unawaited(onDoubleTapCenter());
      return;
    }
    switch (type) {
      case DoubleTapType.left:
        // 双击左边区域 👈
        onDoubleTapSeekBackward();
        break;
      case DoubleTapType.center:
        unawaited(onDoubleTapCenter());
        break;
      case DoubleTapType.right:
        // 双击右边区域 👈
        onDoubleTapSeekForward();
        break;
    }
  }

  /// 关闭控制栏
  void onLockControl(bool val) {
    feedBack();
    controlsLock.value = val;
    if (!val && showControls.value) {
      showControls.refresh();
    }
    controls = !val;
  }

  void _setFullScreen(bool val) {
    isFullScreen.value = val;
    _emitLuaPlayback('player.fullscreenChanged');
    updateSubtitleStyle();
  }

  double screenRatio = 0.0;
  bool isManualFS = true;
  late final FullScreenMode mode = Pref.fullScreenMode;
  late final horizontalScreen = Pref.horizontalScreen;
  late final removeSafeArea = Pref.removeSafeArea;

  Future<void>? changeOrientation({
    required bool isVertical,
    DeviceOrientation? orientation,
  }) {
    if (orientation == null && (mode == .none || mode == .gravity)) {
      return null;
    }
    if (orientation == null &&
        (mode == .vertical ||
            (mode == .auto && isVertical) ||
            (mode == .ratio && (isVertical || screenRatio < kScreenRatio)))) {
      return portraitUpMode();
    } else {
      // https://github.com/flutter/flutter/issues/73651
      // https://github.com/flutter/flutter/issues/183708
      if (Platform.isAndroid) {
        if ((orientation ?? _orientation) == .landscapeRight) {
          return landscapeRightMode();
        } else {
          return landscapeLeftMode();
        }
      } else {
        if (orientation == .landscapeLeft) {
          return landscapeLeftMode();
        } else {
          return landscapeRightMode();
        }
      }
    }
  }

  // 全屏
  bool _fsProcessing = false;
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    if (isDesktopPip) return;
    if (isFullScreen.value == status) return;

    if (_fsProcessing) return;
    _fsProcessing = true;
    this.isManualFS = isManualFS;
    try {
      if (status) {
        if (PlatformUtils.isMobile) {
          hideSystemBar();
          await changeOrientation(
            isVertical: isVertical,
            orientation: orientation,
          );
        } else {
          enterDesktopFullScreen(inAppFullScreen: inAppFullScreen);
        }
      } else {
        if (PlatformUtils.isMobile) {
          if (!removeSafeArea) {
            showSystemBar();
          }
          if (orientation == null && mode == .none) {
            return;
          }
          await resetScreenRotation();
        } else {
          exitDesktopFullScreen();
        }
      }
    } finally {
      _setFullScreen(status);
      _fsProcessing = false;
    }
  }

  void addPositionListener(ValueChanged<Duration> listener) {
    if (_playerCount == 0) return;
    _positionListeners.add(listener);
  }

  void removePositionListener(ValueChanged<Duration> listener) =>
      _positionListeners.remove(listener);

  void addStatusLister(ValueChanged<PlayerStatus> listener) {
    if (_playerCount == 0) return;
    _statusListeners.add(listener);
  }

  void removeStatusLister(ValueChanged<PlayerStatus> listener) =>
      _statusListeners.remove(listener);

  // 记录播放记录
  Future<void>? makeHeartBeat(
    int progress, {
    HeartBeatType type = .playing,
    bool isManual = false,
    dynamic aid,
    dynamic bvid,
    dynamic cid,
    dynamic epid,
    dynamic seasonId,
    dynamic pgcType,
    VideoType? videoType,
  }) {
    if (_changingSource ||
        isLive ||
        !enableHeart ||
        progress == 0 ||
        (playerStatus.isPaused && !isManual)) {
      return null;
    }

    Future<void> send() {
      final recordedAid = aid ?? _aid;
      final recordedBvid = bvid ?? _bvid;
      final recordedCid = cid ?? this.cid;
      final recordedEpisode = epid ?? _epid;
      final recordedType = videoType ?? _videoType;
      if ((PlatformUtils.isDesktop ||
              DesktopWatchHistory.instance.mobileListening) &&
          !Pref.historyPause) {
        final account = Accounts.heartbeat;
        if (account.isLogin) {
          final key = switch (recordedType) {
            VideoType.ugc => desktopWatchHistoryKey(
              aid: recordedAid is int ? recordedAid : null,
              bvid: recordedBvid is String ? recordedBvid : null,
            ),
            VideoType.pgc when recordedEpisode is int => desktopWatchHistoryKey(
              episodeId: recordedEpisode,
            ),
            _ => null,
          };
          if (key != null) {
            DesktopWatchHistory.instance.updateFromPlayback(
              mid: account.mid,
              key: key,
              cid: recordedCid is int ? recordedCid : null,
              progress: progress,
              duration: duration.value,
            );
          }
        }
      }
      return VideoHttp.heartBeat(
        aid: recordedAid,
        bvid: recordedBvid,
        cid: recordedCid,
        progress: progress,
        epid: recordedEpisode,
        seasonId: seasonId ?? _seasonId,
        subType: pgcType ?? _pgcType,
        videoType: recordedType,
      );
    }

    switch (type) {
      case .playing:
        if (progress - _heartDuration >= 5) {
          _heartDuration = progress;
          return send();
        }
      case .status:
        if (progress - _heartDuration >= 2) {
          _heartDuration = progress;
          return send();
        }
      case .completed:
        if (playerStatus.isCompleted &&
            (durationInMilliseconds - positionInMilliseconds) <= 1000) {
          progress = -1;
        }
        return send();
    }
    return null;
  }

  void setPlayRepeat(PlayRepeat type) {
    playRepeat = type;
    if (!tempPlayerConf) video.put(VideoBoxKey.playRepeat, type.index);
  }

  void putSubtitleSettings() {
    setting.putAllNE({
      SettingBoxKey.subtitleFontScale: subtitleFontScale,
      SettingBoxKey.subtitleFontScaleFS: subtitleFontScaleFS,
      SettingBoxKey.subtitlePaddingH: subtitlePaddingH,
      SettingBoxKey.subtitlePaddingB: subtitlePaddingB,
      SettingBoxKey.subtitleBgOpacity: subtitleBgOpacity,
      SettingBoxKey.subtitleStrokeWidth: subtitleStrokeWidth,
      SettingBoxKey.subtitleFontWeight: subtitleFontWeight,
    });
  }

  bool _isCloseAll = false;
  bool get isCloseAll => _isCloseAll;

  Future<void>? resetScreenRotation() {
    if (horizontalScreen) {
      return fullMode();
    } else {
      return portraitUpMode();
    }
  }

  void onCloseAll() {
    _isCloseAll = true;
    dispose();
    Get.until((route) => route.isFirst);
  }

  void dispose() {
    if (_sourceLoads.closed) return;
    // 每次减1，最后销毁
    resetScreenRotation();
    cancelLongPressTimer();
    if (!_isCloseAll && _playerCount > 1) {
      _playerCount -= 1;
      _heartDuration = 0;
      return;
    }

    _playerCount = 0;
    _resetTemporaryRate();
    cancelRetry();
    _loadedOwner = null;
    final retiringPlayer = _videoPlayerController;
    unawaited(
      _sourceLoads.close(() async {
        await retiringPlayer?.dispose();
      }),
    );
    if (removeSafeArea) {
      showSystemBar();
    }
    danmakuController = null;
    _stopOrientationListener();
    _disableAutoEnterPip();
    setPlayCallBack(null);
    dmState.clear();
    if (showSeekPreview) {
      _clearPreview();
    }
    _desktopControlHolders.clear();
    if (Platform.isAndroid) {
      AndroidHelper$ToDart.onUserLeaveHint = null;
    } else if (Platform.isIOS) {
      IOSPipHelper.dispose();
    } else if (Platform.isMacOS) {
      DesktopSystemPictureInPicture.stopIfAttached(this);
    }
    _timer?.cancel();
    // _position.close();
    // _playerEventSubs?.cancel();
    // _sliderPosition.close();
    // _sliderTempPosition.close();
    // _isSliderMoving.close();
    // _duration.close();
    // _buffered.close();
    // _showControls.close();
    // _controlsLock.close();

    // playerStatus.close();
    // dataStatus.close();

    if (PlatformUtils.isDesktop && isAlwaysOnTop.value) {
      WindowController.instance.window?.isAlwaysOnTop = false;
    }

    _removeListeners();
    _positionListeners.clear();
    _statusListeners.clear();
    _stopWakeLockTimer();
    WakelockPlus.disable();
    if (kDebugMode) {
      debugPrint('dispose player');
    }
    _videoPlayerController = null;
    _videoController = null;
    _instance = null;
    // A video-to-audio handoff can finish disposing the outgoing route
    // after the audio session has already published its media metadata.
    if (videoPlayerServiceHandler?.onPlay == null) {
      videoPlayerServiceHandler?.clear();
    }
  }

  static void updatePlayCount() {
    if (_instance?._playerCount == 1) {
      _instance?.dispose();
    } else {
      _instance?._playerCount -= 1;
    }
  }

  void setContinuePlayInBackground() {
    continuePlayInBackground.toggle();
    if (!tempPlayerConf) {
      setting.put(
        SettingBoxKey.continuePlayInBackground,
        continuePlayInBackground.value,
      );
    }
  }

  void setOnlyPlayAudio() {
    onlyPlayAudio.toggle();
    videoPlayerController?.setVideoTrack(onlyPlayAudio.value ? .no() : .auto());
  }

  late final previewCache = SeekPreviewCache();
  LoadingState<VideoShotData>? videoShot;
  CancelToken? _videoShotRequest;
  double? hoverDx;
  late final RxBool showPreview = false.obs;
  late final showSeekPreview = Pref.showSeekPreview;
  late final previewIndex = RxnInt();

  void updatePreviewIndex(int seconds) {
    if (videoShot == null) {
      videoShot = LoadingState.loading();
      unawaited(getVideoShot());
      return;
    }
    if (videoShot case Success(:final response)
        when response.image.isNotEmpty && response.totalPerImage > 0) {
      final index = seekPreviewIndex(response.index, seconds);
      if (previewIndex.value != index) {
        previewIndex.value = index;
      } else if (hoverDx != null) {
        previewIndex.refresh();
      }
      showPreview.value = true;
    }
  }

  void hidePreviewIfNeeded() {
    if (showSeekPreview) {
      hidePreview();
    }
  }

  void hidePreview() {
    hoverDx = null;
    showPreview.value = false;
  }

  void _clearPreview() {
    _videoShotRequest?.cancel();
    _videoShotRequest = null;
    hidePreview();
    previewIndex.value = null;
    videoShot = null;
    previewCache.clear();
  }

  Future<void> getVideoShot() async {
    final cid = this.cid;
    if (cid == null || cid <= 0) {
      videoShot = const Error(null);
      return;
    }
    _videoShotRequest?.cancel();
    final request = _videoShotRequest = CancelToken();
    try {
      final result = await VideoHttp.videoshot(
        bvid: bvid,
        cid: cid,
        cancelToken: request,
      );
      if (!identical(_videoShotRequest, request)) return;
      videoShot = result;
      if (PlatformUtils.isDesktop && (hoverDx != null || isSeeking.value)) {
        updatePreviewIndex(seekPosition.value);
      }
    } catch (error) {
      if (identical(_videoShotRequest, request)) {
        videoShot = Error(error.toString());
      }
    } finally {
      if (identical(_videoShotRequest, request)) {
        _videoShotRequest = null;
      }
    }
  }

  int _screenshotState = 0;
  Future<void> takeScreenshot() async {
    SmartDialog.showToast(Get.context!.l10n.playerTakingScreenshot);
    final image = await videoPlayerController?.screenshot();
    if (image != null) {
      SmartDialog.showToast(Get.context!.l10n.playerTapPreviewToSaveScreenshot);
      showGlassDialog(
        context: Get.context!,
        requestFocus: true,
        builder: (context) {
          Future<void> save() async {
            if (_screenshotState > 1) return;
            _screenshotState = 2;
            final bytes = await image.toByteData(format: .png);
            if (bytes != null) {
              final time = DurationUtils.formatDuration(
                positionInMilliseconds / 1000,
              ).replaceAll(':', '-');
              ImageUtils.saveByteImg(
                bytes: bytes.buffer.asUint8List(),
                fileName: 'screenshot_${cid}_$time',
              );
            }
            Get.back();
          }

          return Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              final confirmed = PlatformUtils.isDesktop
                  ? DesktopShortcut.screenshot.matches(event) ||
                        DesktopShortcut.enter.matches(event, useDefault: true)
                  : event is KeyDownEvent &&
                        (event.logicalKey == .keyS ||
                            event.logicalKey == .enter ||
                            event.logicalKey == .numpadEnter);
              if (!confirmed) return .ignored;
              unawaited(save());
              return .handled;
            },
            child: GestureDetector(
              onTap: save,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: min(MediaQuery.widthOf(context) / 3, 350),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          width: 5,
                          color: ColorScheme.of(context).surface,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: RawImage(image: image),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
      image.dispose();
    } else {
      SmartDialog.showToast(Get.context!.l10n.playerScreenshotFailed);
    }
    _screenshotState = 0;
  }

  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) {
      if (closeDesktopMiniPlayer != null && identical(this, _instance)) return;
      DesktopSystemPictureInPicture.stopIfAttached(this);
      if (playerStatus.isPlaying) {
        pause();
      }

      setPlayCallBack(null);

      if (Platform.isAndroid && _playerCount <= 1) {
        _disableAutoEnterPip();
        if (!setSystemBrightness) {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      }

      return;
    }

    if (controlsLock.value) {
      onLockControl(false);
      return;
    }
    if (isDesktopPip) {
      exitDesktopPip();
      return;
    }
    if (isFullScreen.value) {
      triggerFullScreen(status: false);
      return;
    }
    Get.back();
  }
}
