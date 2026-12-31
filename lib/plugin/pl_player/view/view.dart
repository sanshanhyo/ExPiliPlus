import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/custom_icon.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/desktop_motion_surface.dart';
import 'package:yuri/common/widgets/disabled_icon.dart';
import 'package:yuri/common/widgets/gesture/immediate_tap_gesture_recognizer.dart';
import 'package:yuri/common/widgets/gesture/mouse_interactive_viewer.dart';
import 'package:yuri/common/widgets/gesture/player_gesture_recognizer.dart';
import 'package:yuri/common/widgets/loading_widget.dart';
import 'package:yuri/common/widgets/pair.dart';
import 'package:yuri/common/widgets/player_bar.dart';
import 'package:yuri/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:yuri/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:yuri/common/widgets/view_safe_area.dart';
import 'package:yuri/models/common/super_resolution_type.dart';
import 'package:yuri/models/common/video/base_quality.dart';
import 'package:yuri/models/video/play/url.dart';
import 'package:yuri/models_new/video/video_detail/episode.dart' as ugc;
import 'package:yuri/pages/common/common_intro_controller.dart';
import 'package:yuri/pages/danmaku/danmaku_model.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/studio/studio_media_geometry.dart';
import 'package:yuri/pages/live_room/widgets/bottom_control.dart'
    as live_bottom;
import 'package:yuri/pages/video/controller.dart';
import 'package:yuri/pages/video/introduction/pgc/controller.dart';
import 'package:yuri/pages/video/introduction/ugc/controller.dart';
import 'package:yuri/pages/video/widgets/desktop_danmaku_bar.dart';
import 'package:yuri/plugin/pl_player/widgets/popup_menu_text.dart';
import 'package:yuri/pages/video/widgets/header_control.dart';
import 'package:yuri/pages/video/widgets/time_battery_mixin.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/plugin/pl_player/models/bottom_control_type.dart';
import 'package:yuri/plugin/pl_player/models/data_status.dart';
import 'package:yuri/plugin/pl_player/models/double_tap_type.dart';
import 'package:yuri/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:yuri/plugin/pl_player/models/gesture_type.dart';
import 'package:yuri/plugin/pl_player/models/video_fit_type.dart';
import 'package:yuri/plugin/pl_player/view/ios_video_texture.dart';
import 'package:yuri/plugin/pl_player/widgets/app_bar_ani.dart';
import 'package:yuri/plugin/pl_player/widgets/backward_seek.dart';
import 'package:yuri/plugin/pl_player/widgets/bottom_control.dart';
import 'package:yuri/plugin/pl_player/widgets/common_btn.dart';
import 'package:yuri/plugin/pl_player/widgets/desktop_playback_actions.dart';
import 'package:yuri/plugin/pl_player/widgets/desktop_playback_context_menu.dart';
import 'package:yuri/plugin/pl_player/widgets/desktop_playback_controls.dart';
import 'package:yuri/plugin/pl_player/widgets/forward_seek.dart';
import 'package:yuri/plugin/pl_player/widgets/gif_converter.dart';
import 'package:yuri/plugin/pl_player/widgets/gif_converter_base.dart';
import 'package:yuri/plugin/pl_player/widgets/gif_record_dialog.dart';
import 'package:yuri/plugin/pl_player/widgets/mpv_convert_webp.dart';
import 'package:yuri/plugin/pl_player/widgets/play_pause_btn.dart';
import 'package:yuri/plugin/pl_player/widgets/video_time_range_editor.dart';
import 'package:yuri/utils/android/bindings.g.dart';
import 'package:yuri/plugin/pl_player/utils/playback_quality.dart';
import 'package:yuri/plugin/pl_player/widgets/video_shot_image.dart';
import 'package:yuri/utils/desktop/window_controller.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/theme_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/image_utils.dart';
import 'package:yuri/utils/mobile_observer.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:yuri/utils/ios/pip_helper.dart';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:collection/collection.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderProxyBox, SemanticsConfiguration;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';

part 'widgets.dart';

class PLVideoPlayer extends StatefulWidget {
  const PLVideoPlayer({
    required this.maxWidth,
    required this.maxHeight,
    required this.plPlayerController,
    this.videoDetailController,
    this.introController,
    required this.headerControl,
    this.bottomControl,
    this.danmuWidget,
    this.showEpisodes,
    this.showViewPoints,
    this.onMinimize,
    this.fill = Colors.black,
    this.alignment = Alignment.center,
    super.key,
  });

  final double maxWidth;
  final double maxHeight;
  final PlPlayerController plPlayerController;
  final VideoDetailController? videoDetailController;
  final CommonIntroController? introController;
  final Widget headerControl;
  final Widget? bottomControl;
  final Widget? danmuWidget;
  final ugc.ShowEpisodes? showEpisodes;
  final VoidCallback? showViewPoints;
  final VoidCallback? onMinimize;
  final Color fill;
  final Alignment alignment;

  @override
  State<PLVideoPlayer> createState() => _PLVideoPlayerState();
}

class _PLVideoPlayerState extends State<PLVideoPlayer>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late AnimationController _animationController;
  late VideoController videoController;
  late final CommonIntroController introController = widget.introController!;
  PgcIntroController get pgcController => introController as PgcIntroController;
  UgcIntroController get ugcController => introController as UgcIntroController;
  late final videoDetailController = widget.videoDetailController!;

  final _playerKey = GlobalKey();
  final _videoKey = GlobalKey();
  final _desktopControlsKey = GlobalKey();
  final _mobileControlsKey = GlobalKey();
  bool _paddingUpdatePending = false;

  void _scheduleSubtitlePadding() {
    if (_paddingUpdatePending) return;
    _paddingUpdatePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _paddingUpdatePending = false;
      if (mounted) _updateSubtitlePadding();
    });
  }

  final _desktopSettingsKey = GlobalKey();
  final _menuControlHolder = Object();
  final _danmakuControlHolder = Object();

  bool get usesDesktopControls =>
      PlatformUtils.isDesktop &&
      widget.videoDetailController != null &&
      !plPlayerController.isDesktopPip;

  HeaderControlState? get _videoHeader =>
      videoDetailController.headerCtrKey.currentState is HeaderControlState
      ? videoDetailController.headerCtrKey.currentState as HeaderControlState
      : null;

  void _holdMenuControls() {
    if (usesDesktopControls) {
      plPlayerController.holdDesktopControls(_menuControlHolder, true);
    }
  }

  void _releaseMenuControls() =>
      plPlayerController.holdDesktopControls(_menuControlHolder, false);

  final RxDouble _brightnessValue = 0.0.obs;
  final RxBool _brightnessIndicator = false.obs;
  Timer? _brightnessTimer;

  late FullScreenMode mode;

  late final RxBool showRestoreScaleBtn = false.obs;

  GestureType? _gestureType;
  Offset? _initialFocalPoint;

  bool _pauseDueToPauseUponEnteringBackgroundMode = false;

  StreamSubscription? _brightnessListener;
  void _onBrightnessChanged(double value) {
    if (mounted && _gestureType != .left) {
      _brightnessValue.value = value;
    }
  }

  void _getSystemBrightness() {
    ScreenBrightnessPlatform.instance.system.then((res) {
      if (mounted) {
        _brightnessValue.value = res;
      }
    });
  }

  void _getAppBrightness() {
    ScreenBrightnessPlatform.instance.application.then((res) {
      if (mounted) {
        _brightnessValue.value = res;
      }
    });
  }

  void _onVolumeChanged(double value) {
    if (mounted && !plPlayerController.volumeInterceptEventStream) {
      plPlayerController.volume.value = value;
      if (Platform.isIOS && !FlutterVolumeController.showSystemUI) {
        plPlayerController
          ..volumeIndicator.value = true
          ..volumeTimer?.cancel()
          ..volumeTimer = Timer(
            const Duration(milliseconds: 800),
            () {
              if (mounted) {
                plPlayerController.volumeIndicator.value = false;
              }
            },
          );
      }
    }
  }

  void _getCurrVolume() {
    FlutterVolumeController.getVolume().then((res) {
      if (mounted) {
        plPlayerController.volume.value = res!;
      }
    });
  }

  StreamSubscription? _controlsListener;
  StreamSubscription<int>? _subtitleSelectionListener;

  bool get _showsDesktopFullscreenComposer =>
      usesDesktopControls &&
      isFullScreen &&
      !videoDetailController.isFileSource &&
      Pref.showDesktopDanmakuBar;

  void _updateSubtitlePadding() {
    if (widget.videoDetailController?.vttSubtitlesIndex.value != 0 &&
        widget.videoDetailController != null &&
        plPlayerController.showControls.value &&
        !plPlayerController.controlsLock.value) {
      _adjustSubPaddingIfNeeded();
    } else {
      _resetSubPaddingIfNeeded();
    }
  }

  // Control events may arrive while the player is deactivated during a
  // route handoff. Only read inherited motion settings while active.
  bool _reduceControlMotion = false;

  void _onControlChanged(bool val) {
    final visible = val && !plPlayerController.controlsLock.value;

    if ((widget.headerControl.key as GlobalKey<TimeBatteryMixin>).currentState
        case final state?) {
      if (state.mounted) {
        state.getBatteryLevelIfNeeded();
        state.provider
          ?..startIfNeeded()
          ..muted = !visible;
        if (visible) {
          state.startClock();
        } else {
          state.stopClock();
        }
      }
    }

    if (_reduceControlMotion) {
      _animationController.value = visible ? 1 : 0;
    } else if (visible) {
      _animationController.forward();
    } else {
      _animationController.reverse();
    }

    _updateSubtitlePadding();
  }

  void _adjustSubPaddingIfNeeded() {
    var minPadding = 70;
    if (StudioLayout.mobile) {
      final box = _mobileControlsKey.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        minPadding = MobileStudioControlStrip.subtitleClearance(box.size.height)
            .round();
      }
    }
    if (usesDesktopControls) {
      if (widget.maxWidth < 696) minPadding += 32;
      if (_showsDesktopFullscreenComposer) {
        minPadding += widget.maxWidth < 520 ? 40 : 8;
      }
      minPadding = math.min(minPadding, (widget.maxHeight * 0.55).round());
    }
    final player = plPlayerController;
    final originalPadding =
        player.tmpSubtitlePaddingB ?? player.subtitlePaddingB;
    final adjustedPadding = math.max(originalPadding, minPadding);
    if (player.subtitlePaddingB != adjustedPadding) {
      plPlayerController
        ..tmpSubtitlePaddingB = originalPadding == adjustedPadding
            ? null
            : originalPadding
        ..subtitlePaddingB = adjustedPadding
        ..updateSubtitleStyle();
    }
  }

  void _resetSubPaddingIfNeeded() {
    if (plPlayerController.tmpSubtitlePaddingB != null) {
      plPlayerController
        ..subtitlePaddingB = plPlayerController.tmpSubtitlePaddingB!
        ..updateSubtitleStyle()
        ..tmpSubtitlePaddingB = null;
    }
  }

  @override
  void initState() {
    super.initState();
    addObserverMobile(this);

    _controlsListener = plPlayerController.showControls.listen(
      _onControlChanged,
    );
    if (PlatformUtils.isDesktop || StudioLayout.mobile) {
      _subtitleSelectionListener = widget
          .videoDetailController
          ?.vttSubtitlesIndex
          .listen((_) {
            _updateSubtitlePadding();
          });
    }

    _transformationController = TransformationController();

    _animationController = AnimationController(
      vsync: this,
      duration: PlatformUtils.isDesktop
          ? DesktopMotion.enter
          : const Duration(milliseconds: 100),
      reverseDuration: PlatformUtils.isDesktop ? DesktopMotion.exit : null,
      value:
          plPlayerController.showControls.value &&
              !plPlayerController.controlsLock.value
          ? 1
          : 0,
    );
    videoController = plPlayerController.videoController!;

    if (PlatformUtils.isMobile) {
      Future.microtask(() {
        try {
          FlutterVolumeController.updateShowSystemUI(true);
          _getCurrVolume();
          FlutterVolumeController.addListener(
            _onVolumeChanged,
            // The plugin defaults to ambient and overwrites AVAudioSession.
            // Keep media playback audible regardless of listener/mpv init order.
            category: AudioSessionCategory.playback,
            emitOnStart: false,
          );
        } catch (_) {}

        try {
          if (Platform.isIOS || plPlayerController.setSystemBrightness) {
            _getSystemBrightness();
            _brightnessListener = ScreenBrightnessPlatform
                .instance
                .onSystemScreenBrightnessChanged
                .listen(_onBrightnessChanged);
          } else {
            _getAppBrightness();
            _brightnessListener = ScreenBrightnessPlatform
                .instance
                .onApplicationScreenBrightnessChanged
                .listen(_onBrightnessChanged);
          }
        } catch (_) {}
      });
    }

    if (plPlayerController.enableTapDm) {
      _tapGestureRecognizer = ImmediateTapGestureRecognizer(
        onTapDown: plPlayerController.enableShowDanmakuAdaptive.value
            ? _onTapDown
            : null,
        onTapUp: _onTapUp,
        onTapCancel: _removeDmAction,
      );

      _danmakuListener = plPlayerController.enableShowDanmakuAdaptive.listen((
        value,
      ) {
        if (!value) _removeDmAction();
        _tapGestureRecognizer.onTapDown = value ? _onTapDown : null;
      });
    } else {
      _tapGestureRecognizer = ImmediateTapGestureRecognizer(onTapUp: _onTapUp);
    }

    _doubleTapGestureRecognizer = DoubleTapGestureRecognizer()
      ..onDoubleTapDown = _onDoubleTapDown;

    _scaleGestureRecognizer = PlayerScaleGestureRecognizer(
      debugOwner: this,
      dragStartBehavior: .start,
      allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
      trackpadScrollToScaleFactor: const Offset(
        0,
        -1 / kDefaultMouseScrollToScaleFactor,
      ),
      trackpadScrollCausesScale: false,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Keep playing in the PiP window.
    if (Platform.isIOS && IOSPipHelper.isActive) return;
    if (!plPlayerController.continuePlayInBackground.value) {
      if (const <AppLifecycleState>[.paused, .detached].contains(state)) {
        final player = plPlayerController.videoPlayerController;
        if (player != null && player.state.playing) {
          _pauseDueToPauseUponEnteringBackgroundMode = true;
          plPlayerController.pause();
        }
      } else {
        if (_pauseDueToPauseUponEnteringBackgroundMode) {
          _pauseDueToPauseUponEnteringBackgroundMode = false;
          plPlayerController.play();
        }
      }
    }
  }

  Future<void> setBrightness(double value) async {
    _brightnessValue.value = value;
    try {
      if (Platform.isIOS || plPlayerController.setSystemBrightness) {
        await ScreenBrightnessPlatform.instance.setSystemScreenBrightness(
          value,
        );
      } else {
        await ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
          value,
        );
      }
    } catch (_) {}
    _brightnessIndicator.value = true;
    _brightnessTimer?.cancel();
    _brightnessTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted) {
        _brightnessIndicator.value = false;
      }
    });
    plPlayerController.brightness.value = value;
  }

  @override
  void dispose() {
    removeObserverMobile(this);
    _danmakuListener?.cancel();
    _tapGestureRecognizer.dispose();
    _longPressRecognizer?.dispose();
    _doubleTapGestureRecognizer.dispose();
    _scaleGestureRecognizer.dispose();
    _brightnessListener?.cancel();
    _releaseMenuControls();
    plPlayerController.holdDesktopControls(_danmakuControlHolder, false);
    _resetSubPaddingIfNeeded();
    _controlsListener?.cancel();
    _subtitleSelectionListener?.cancel();
    _animationController.dispose();
    _transformationController.dispose();
    _removeDmAction();
    if (PlatformUtils.isMobile) {
      FlutterVolumeController.removeListener();
    }
    super.dispose();
  }

  Future<void> _chooseDesktopOption<T>(
    T current,
    List<(T, String)> options,
    ValueChanged<T> onSelected,
  ) async {
    final box =
        _desktopSettingsKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final offset = box.localToGlobal(Offset.zero, ancestor: overlay);
    _holdMenuControls();
    try {
      final selected = await showGlassMenu<T>(
        context: context,
        popUpAnimationStyle: desktopPopupAnimationStyle(context),
        position: RelativeRect.fromSize(offset & box.size, overlay.size),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        items: [
          for (final (value, label) in options)
            CheckedPopupMenuItem(
              checked: current == value,
              value: value,
              height: 36,
              child: Text(label),
            ),
        ],
      );
      if (mounted && selected != null) onSelected(selected);
    } finally {
      _releaseMenuControls();
    }
  }

  Widget _buildDesktopSettings({VoidCallback? onShowEpisodes}) {
    final l10n = context.l10n;
    final detail = videoDetailController;
    final player = plPlayerController;
    PopupMenuEntry<VoidCallback> heading(String label) => PopupMenuItem(
      enabled: false,
      height: 27,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: ColorScheme.of(context).onSurfaceVariant,
        ),
      ),
    );
    PopupMenuEntry<VoidCallback> action(
      String label,
      IconData icon,
      VoidCallback onSelect,
    ) => PopupMenuItem(
      value: onSelect,
      height: 35,
      child: Row(
        spacing: 10,
        children: [
          Icon(icon, size: 16),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );

    return glassPopupButton<VoidCallback>(
      key: _desktopSettingsKey,
      tooltip: l10n.playerMoreSettings,
      popUpAnimationStyle: desktopPopupAnimationStyle(context),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 290),
      requestFocus: true,
      position: PopupMenuPosition.over,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onOpened: _holdMenuControls,
      onCanceled: _releaseMenuControls,
      onSelected: (selected) {
        _releaseMenuControls();
        selected();
      },
      itemBuilder: (_) => [
        if (_videoHeader case final header?) ...[
          header.desktopQuickActions(),
          const PopupMenuDivider(),
        ],
        heading(
          l10n.desktopPlayerPictureAndSound,
        ),
        action(
          l10n.playerAspectRatio,
          Icons.aspect_ratio,
          () => unawaited(
            _chooseDesktopOption(
              player.videoFit.value,
              [
                for (final value in VideoFitType.values)
                  (value, value.localizedLabel(l10n)),
              ],
              player.toggleVideoFit,
            ),
          ),
        ),
        if (player.isAnim)
          action(
            l10n.playerSuperResolution,
            Icons.hd_outlined,
            () => unawaited(
              _chooseDesktopOption(
                player.superResolutionType.value,
                [
                  for (final value in SuperResolutionType.values)
                    (value, value.localizedLabel(l10n)),
                ],
                (value) => unawaited(player.setShader(value)),
              ),
            ),
          ),
        if (!detail.isFileSource && detail.currentAudioQa != null)
          action(
            l10n.playerSelectAudioQuality,
            Icons.graphic_eq,
            () => _videoHeader?.showSetAudioQa(),
          ),
        if (!detail.isFileSource)
          action(
            l10n.playerCodec,
            Icons.memory,
            () => _videoHeader?.showSetDecodeFormats(),
          ),
        if (!detail.isFileSource)
          action(
            l10n.playerCdnSettings,
            Icons.cloud_outlined,
            () => _videoHeader?.showCdnSettings(),
          ),
        const PopupMenuDivider(),
        heading(
          l10n.desktopPlayerContentTimeline,
        ),
        if (!detail.isFileSource && !Pref.showDesktopDanmakuBar)
          action(
            l10n.videoSendDanmaku,
            Icons.comment_outlined,
            () => unawaited(detail.showShootDanmakuSheet()),
          ),
        if (!detail.isFileSource)
          action(
            l10n.playerDanmakuSettings,
            CustomIcons.dm_settings,
            () => _videoHeader?.showSetDanmaku(),
          ),
        action(
          l10n.playerSubtitleSettings,
          Icons.subtitles_outlined,
          () => _videoHeader?.showSetSubtitle(),
        ),
        if (detail.languages.value case final languages?
            when languages.isNotEmpty)
          action(
            l10n.playerTranslation,
            Icons.translate,
            () => unawaited(
              _chooseDesktopOption<String>(
                detail.currLang.value ?? '',
                [
                  ('', l10n.playerTurnOffTranslation),
                  for (final item in languages)
                    if (item.lang case final lang?) (lang, item.title ?? lang),
                ],
                detail.setLanguage,
              ),
            ),
          ),
        if (onShowEpisodes != null)
          action(l10n.playerEpisodes, Icons.list, onShowEpisodes),
        if (widget.showViewPoints case final callback?
            when detail.viewPointList.isNotEmpty)
          action(l10n.playerChapterInfo, Icons.segment, callback),
        if (detail.viewPointList.isNotEmpty)
          action(
            detail.showVP.value
                ? l10n.desktopPlayerHideChapters
                : l10n.desktopPlayerShowChapters,
            Icons.timeline,
            detail.showVP.toggle,
          ),
        if (player.showDmChart &&
            (detail.dmTrend.value?.dataOrNull?.isNotEmpty ?? false))
          action(
            l10n.playerHighlightHeatmap,
            Icons.show_chart,
            detail.showDmTrendChart.toggle,
          ),
        const PopupMenuDivider(),
        action(
          l10n.playerMoreSettings,
          Icons.tune,
          () => _videoHeader?.showSettingSheet(),
        ),
      ],
      child: const SizedBox(
        width: 34,
        height: 32,
        child: Icon(Icons.settings_outlined, size: 20, color: Colors.white),
      ),
    );
  }

  // 动态构建底部控制条
  Widget buildBottomControl(
    VideoDetailController videoDetailController,
    bool isLandscape,
  ) {
    final l10n = context.l10n;
    final videoDetail = introController.videoDetail.value;
    final isSeason = videoDetail.ugcSeason != null;
    final isPart = videoDetail.hasParts;
    final isPgc = !videoDetailController.isUgc;
    final isPlayAll = videoDetailController.isPlayAll;
    final anySeason = isSeason || isPart || isPgc || isPlayAll;
    final isFullScreen = this.isFullScreen;
    final double widgetWidth = isLandscape && isFullScreen ? 42 : 35;
    final desktop = usesDesktopControls;
    final onMenuOpened = desktop ? _holdMenuControls : null;
    final onMenuCancelled = desktop ? _releaseMenuControls : null;

    void showEpisodes() {
      if (videoDetailController.isFileSource) return;
      widget.showEpisodes?.call(
        type: isPlayAll && !isPart
            ? null
            : isSeason
            ? .season
            : isPgc
            ? .pgc
            : .part,
      );
    }

    Widget progressWidget(
      BottomControlType bottomControl,
    ) => switch (bottomControl) {
      /// 播放暂停
      BottomControlType.playOrPause => PlayOrPauseButton(
        plPlayerController: plPlayerController,
      ),

      /// 上一集
      BottomControlType.pre => ComBtn(
        width: widgetWidth,
        height: 30,
        tooltip: l10n.playerPreviousEpisode,
        icon: const Icon(
          Icons.skip_previous,
          size: 22,
          color: Colors.white,
        ),
        onTap: () {
          if (!introController.prevPlay()) {
            SmartDialog.showToast(l10n.playerAlreadyFirstEpisode);
          }
        },
      ),

      /// 下一集
      BottomControlType.next => ComBtn(
        width: widgetWidth,
        height: 30,
        tooltip: l10n.playerNextEpisode,
        icon: const Icon(
          Icons.skip_next,
          size: 22,
          color: Colors.white,
        ),
        onTap: () {
          if (!introController.nextPlay()) {
            SmartDialog.showToast(l10n.playerAlreadyLastEpisode);
          }
        },
      ),

      /// 时间进度
      BottomControlType.time => Obx(
        () => _VideoTime(
          position: DurationUtils.formatDuration(
            plPlayerController.position.value,
          ),
          duration: DurationUtils.formatDuration(
            plPlayerController.duration.value,
          ),
        ),
      ),

      /// 高能进度条
      BottomControlType.dmChart => Obx(
        () {
          final list = videoDetailController.dmTrend.value?.dataOrNull;
          if (list != null && list.isNotEmpty) {
            final show = videoDetailController.showDmTrendChart.value;
            return ComBtn(
              width: widgetWidth,
              height: 30,
              tooltip: l10n.playerHighlightHeatmap,
              icon: DisabledIcon(
                disable: !show,
                child: const Icon(
                  Icons.show_chart,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              onTap: () => videoDetailController.showDmTrendChart.value = !show,
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 超分辨率
      BottomControlType.superResolution => Obx(
        () {
          final type = plPlayerController.superResolutionType.value;
          return glassPopupButton<SuperResolutionType>(
            popUpAnimationStyle: desktop
                ? desktopPopupAnimationStyle(context)
                : null,
            tooltip: l10n.playerSuperResolution,
            requestFocus: false,
            initialValue: type,
            color: Colors.black.withValues(alpha: 0.8),
            itemBuilder: (context) {
              return SuperResolutionType.values
                  .map(
                    (type) => PopupMenuItem<SuperResolutionType>(
                      height: 35,
                      padding: const EdgeInsets.only(left: 30),
                      value: type,
                      onTap: () => plPlayerController.setShader(type),
                      child: Text(
                        type.localizedLabel(l10n),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                  .toList();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                type.localizedLabel(l10n),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      /// 分段信息
      BottomControlType.viewPoints => Obx(
        () {
          if (videoDetailController.viewPointList.isNotEmpty) {
            return ComBtn(
              width: widgetWidth,
              height: 30,
              tooltip: l10n.playerChapterInfo,
              icon: DisabledIcon(
                iconSize: 22,
                color: Colors.white,
                disable: !videoDetailController.showVP.value,
                child: const Icon(
                  CustomIcons.view_headline_rotate_90,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              onTap: widget.showViewPoints,
              onLongPress: () {
                longPressFeedback(context);
                videoDetailController.showVP.toggle();
              },
              onSecondaryTap: PlatformUtils.isMobile
                  ? null
                  : () => videoDetailController.showVP.toggle(),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 选集
      BottomControlType.episode => ComBtn(
        width: widgetWidth,
        height: 30,
        tooltip: l10n.playerEpisodes,
        icon: const Icon(
          Icons.list,
          size: 22,
          color: Colors.white,
        ),
        onTap: showEpisodes,
      ),

      /// 画面比例
      BottomControlType.fit => Obx(
        () {
          final fit = plPlayerController.videoFit.value;
          return glassPopupButton<VideoFitType>(
            popUpAnimationStyle: desktop
                ? desktopPopupAnimationStyle(context)
                : null,
            tooltip: l10n.playerAspectRatio,
            requestFocus: false,
            initialValue: fit,
            color: Colors.black.withValues(alpha: 0.8),
            itemBuilder: (context) {
              return VideoFitType.values
                  .map(
                    (boxFit) => PopupMenuItem<VideoFitType>(
                      height: 35,
                      padding: const EdgeInsets.only(left: 30),
                      value: boxFit,
                      onTap: () => plPlayerController.toggleVideoFit(boxFit),
                      child: Text(
                        boxFit.localizedLabel(l10n),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                  .toList();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                fit.localizedLabel(l10n),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      BottomControlType.aiTranslate => Obx(
        () {
          final list = videoDetailController.languages.value;
          if (list != null && list.isNotEmpty) {
            return glassPopupButton<String>(
              tooltip: l10n.playerTranslation,
              popUpAnimationStyle: desktop
                  ? desktopPopupAnimationStyle(context)
                  : null,
              requestFocus: false,
              initialValue: videoDetailController.currLang.value,
              onSelected: videoDetailController.setLanguage,
              color: Colors.black.withValues(alpha: 0.8),
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  height: 35,
                  value: '',
                  child: Text(
                    l10n.playerTurnOffTranslation,
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                ...list.map(
                  (e) => PopupMenuItem<String>(
                    height: 35,
                    value: e.lang,
                    child: Text(
                      e.title!,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ],
              child: SizedBox(
                width: widgetWidth,
                height: 30,
                child: const Icon(
                  Icons.translate,
                  size: 18,
                  color: Colors.white,
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 字幕
      BottomControlType.subtitle => Obx(
        () {
          if (videoDetailController.subtitles.isNotEmpty) {
            final val = videoDetailController.vttSubtitlesIndex.value;
            return glassPopupButton<int>(
              tooltip: l10n.playerSubtitles,
              popUpAnimationStyle: desktop
                  ? desktopPopupAnimationStyle(context)
                  : null,
              requestFocus: desktop,
              onOpened: onMenuOpened,
              onCanceled: onMenuCancelled,
              onSelected: desktop ? (_) => _releaseMenuControls() : null,
              initialValue: val,
              color: Colors.black.withValues(alpha: 0.8),
              itemBuilder: (context) {
                return [
                  PopupMenuItem<int>(
                    value: 0,
                    height: 35,
                    onTap: () => videoDetailController.setSubtitle(0),
                    child: Text(
                      l10n.playerTurnOffSubtitles,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  ...videoDetailController.subtitles.mapIndexed((i, e) {
                    return PopupMenuItem<int>(
                      value: i + 1,
                      height: 35,
                      onTap: () => videoDetailController.setSubtitle(i + 1),
                      child: Text(
                        e.lanDoc ?? e.lan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const .new(color: Colors.white, fontSize: 13),
                      ),
                    );
                  }),
                ];
              },
              child: SizedBox(
                width: widgetWidth,
                height: 30,
                child: val == 0
                    ? const Icon(
                        Icons.closed_caption_off_outlined,
                        size: 22,
                        color: Colors.white,
                      )
                    : const Icon(
                        Icons.closed_caption_off_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 播放速度
      BottomControlType.speed => Obx(
        () => glassPopupButton<double>(
          tooltip: l10n.playerPlaybackSpeed,
          popUpAnimationStyle: desktop
              ? desktopPopupAnimationStyle(context)
              : null,
          requestFocus: desktop,
          onOpened: onMenuOpened,
          onCanceled: onMenuCancelled,
          onSelected: desktop ? (_) => _releaseMenuControls() : null,
          initialValue: plPlayerController.playbackSpeed,
          color: Colors.black.withValues(alpha: 0.8),
          itemBuilder: (context) {
            return plPlayerController.speedList
                .map(
                  (double speed) => PopupMenuItem<double>(
                    height: 35,
                    padding: const EdgeInsets.only(left: 30),
                    value: speed,
                    onTap: () {
                      unawaited(
                        plPlayerController.setPlaybackSpeedFromUser(speed),
                      );
                    },
                    child: Text(
                      "${speed}X",
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      semanticsLabel: l10n.playerSpeedSemantic(
                        speed.toString(),
                      ),
                    ),
                  ),
                )
                .toList();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              "${plPlayerController.playbackSpeed}X",
              style: const TextStyle(color: Colors.white, fontSize: 13),
              semanticsLabel: l10n.playerSpeedSemantic(
                plPlayerController.playbackSpeed.toString(),
              ),
            ),
          ),
        ),
      ),

      BottomControlType.qa => Obx(
        () {
          final VideoQuality? currentVideoQa =
              videoDetailController.currentVideoQa.value;
          if (currentVideoQa == null) {
            return const SizedBox.shrink();
          }
          final PlayUrlModel videoInfo = videoDetailController.data;
          final formats = videoInfo.supportFormats;
          final videoStreams = videoInfo.dash?.video;
          if (formats == null || videoStreams == null) {
            return const SizedBox.shrink();
          }
          final availableQa = videoStreams.availableVideoQualities;
          return glassPopupButton<int>(
            tooltip: l10n.playerVideoQuality,
            popUpAnimationStyle: desktop
                ? desktopPopupAnimationStyle(context)
                : null,
            requestFocus: desktop,
            onOpened: onMenuOpened,
            onCanceled: onMenuCancelled,
            onSelected: desktop ? (_) => _releaseMenuControls() : null,
            initialValue: currentVideoQa.code,
            color: Colors.black.withValues(alpha: 0.8),
            itemBuilder: (context) {
              return List.generate(
                formats.length,
                (index) {
                  final item = formats[index];
                  final enabled = availableQa.contains(item.quality);
                  return PopupMenuItem<int>(
                    enabled: enabled,
                    height: 35,
                    padding: const EdgeInsets.only(left: 15, right: 10),
                    value: item.quality,
                    onTap: () async {
                      if (currentVideoQa.code == item.quality) {
                        return;
                      }
                      final int quality = item.quality!;
                      final newQa = VideoQuality.fromCode(quality);
                      videoDetailController
                        ..plPlayerController.cacheVideoQa = newQa.code
                        ..currentVideoQa.value = newQa
                        ..updatePlayer();

                      SmartDialog.showToast(
                        l10n.playerVideoQualityChanged(
                          newQa.localizedLabel(l10n),
                        ),
                      );

                      // update
                      if (!plPlayerController.tempPlayerConf) {
                        GStorage.setting.put(
                          (await PlaybackQuality.current()).videoKey,
                          quality,
                        );
                      }
                    },
                    child: Text(
                      VideoQuality.maybeFromCode(
                            item.quality,
                          )?.localizedLabel(l10n) ??
                          item.newDesc ??
                          '',
                      style: enabled
                          ? const TextStyle(color: Colors.white, fontSize: 13)
                          : const TextStyle(
                              color: Color(0x62FFFFFF),
                              fontSize: 13,
                            ),
                    ),
                  );
                },
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                currentVideoQa.shortDesc,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      /// 全屏
      BottomControlType.fullscreen => ComBtn(
        width: widgetWidth,
        height: 30,
        tooltip: isFullScreen
            ? l10n.playerExitFullScreen
            : l10n.playerFullScreen,
        icon: isFullScreen
            ? const Icon(Icons.fullscreen_exit, size: 24, color: Colors.white)
            : const Icon(Icons.fullscreen, size: 24, color: Colors.white),
        onTap: () =>
            plPlayerController.triggerFullScreen(status: !isFullScreen),
        onSecondaryTap: () => plPlayerController.triggerFullScreen(
          status: !isFullScreen,
          inAppFullScreen: true,
        ),
      ),
    };

    final isNotFileSource = !plPlayerController.isFileSource;

    if (desktop) {
      return DesktopStudioPlaybackControls(
        scriptAction: isNotFileSource && !plPlayerController.isLive
            ? plPlayerController.runLuaButton
            : null,
        composer: _showsDesktopFullscreenComposer
            ? Focus(
                canRequestFocus: false,
                onFocusChange: (focused) =>
                    plPlayerController.holdDesktopControls(
                      _danmakuControlHolder,
                      focused,
                    ),
                child: DesktopDanmakuBar(
                  controller: videoDetailController,
                  onOpenSettings: () => _videoHeader?.showSetDanmaku(),
                  overlay: true,
                ),
              )
            : null,
        separateDanmakuBar: Pref.showDesktopDanmakuBar,
        playback: {
          if (!isNotFileSource || anySeason) 'prev': progressWidget(.pre),
          'play': progressWidget(.playOrPause),
          if (!isNotFileSource || anySeason) 'next': progressWidget(.next),
          'volume': DesktopPlaybackVolume(player: plPlayerController),
          'time': progressWidget(.time),
        },
        options: {
          if (isNotFileSource)
            'danmaku': Obx(() {
              final enabled = plPlayerController.enableShowDanmaku.value;
              return DesktopPlaybackButton(
                icon: enabled ? CustomIcons.dm_on : CustomIcons.dm_off,
                tooltip: enabled
                    ? l10n.playerTurnOffDanmaku
                    : l10n.playerTurnOnDanmaku,
                active: enabled,
                onPressed: () {
                  plPlayerController.enableShowDanmaku.value = !enabled;
                  if (!plPlayerController.tempPlayerConf) {
                    GStorage.setting.put(
                      SettingBoxKey.enableShowDanmaku,
                      !enabled,
                    );
                  }
                },
              );
            }),
          'subtitle': progressWidget(.subtitle),
          'speed': progressWidget(.speed),
          if (isNotFileSource) 'quality': progressWidget(.qa),
          'settings': _buildDesktopSettings(
            onShowEpisodes: anySeason && isNotFileSource ? showEpisodes : null,
          ),
        },
        window: {
          if (!isFullScreen &&
              videoDetailController.toggleDesktopWideMode != null)
            'wide': Obx(() {
              final wide = videoDetailController.desktopWideMode.value;
              return DesktopPlaybackButton(
                icon: wide
                    ? Icons.view_sidebar_outlined
                    : Icons.width_full_outlined,
                tooltip: wide
                    ? l10n.desktopPlayerExitWide
                    : l10n.desktopPlayerWide,
                onPressed: videoDetailController.toggleDesktopWideMode,
              );
            }),
          if (!isFullScreen && widget.onMinimize != null)
            'mini': DesktopPlaybackButton(
              icon: Icons.picture_in_picture_alt_outlined,
              tooltip: l10n.desktopPlayerMini,
              onPressed: widget.onMinimize,
            ),
          'pip': DesktopPlaybackButton(
            icon: Icons.picture_in_picture_outlined,
            tooltip: l10n.playerPictureInPicture,
            onPressed: () =>
                unawaited(toggleDesktopPlaybackPip(plPlayerController)),
          ),
          'fullscreen': progressWidget(.fullscreen),
        },
      );
    }

    List<BottomControlType> userSpecifyItemLeft = [
      .playOrPause,
      .time,
      if (!isNotFileSource || anySeason) ...[.pre, .next],
    ];

    final flag =
        isFullScreen || plPlayerController.isDesktopPip || maxWidth >= 500;
    final List<BottomControlType> userSpecifyItemRight = [
      if (isNotFileSource && plPlayerController.showDmChart) .dmChart,
      if (plPlayerController.isAnim) .superResolution,
      if (plPlayerController.showViewPoints) .viewPoints,
      if (isNotFileSource && anySeason) .episode,
      if (flag) .fit,
      if (isNotFileSource) .aiTranslate,
      .subtitle,
      .speed,
      if (isNotFileSource && flag) .qa,
      if (!plPlayerController.isDesktopPip) .fullscreen,
    ];
    Widget original() => PlayerBar(
      left: Row(
        mainAxisSize: .min,
        children: userSpecifyItemLeft.map(progressWidget).toList(),
      ),
      right: Row(
        mainAxisSize: .min,
        children: userSpecifyItemRight.map(progressWidget).toList(),
      ),
    );
    if (!StudioLayout.mobile) return original();
    final file = !isNotFileSource;
    return ValueListenableBuilder(
      valueListenable: StudioLayout.listenable,
      builder: (context, layout, _) {
        final size = layout.size(.player);
        if (layout.items(.player) == null && size == null) return original();
        final order = layout.resolvedItems(.player);
        final scripts = !file && order.any(StudioLayout.isScript)
            ? StudioArea.player.scriptBlocks
            : const <String, String>{};
        const buttons = <String, BottomControlType>{
          'play': .playOrPause,
          'time': .time,
          'prev': .pre,
          'next': .next,
          'dmChart': .dmChart,
          'superResolution': .superResolution,
          'viewPoints': .viewPoints,
          'episode': .episode,
          'fit': .fit,
          'aiTranslate': .aiTranslate,
          'subtitle': .subtitle,
          'speed': .speed,
          'quality': .qa,
          'fullscreen': .fullscreen,
        };
        return Obx(() {
          // Track source metadata as it arrives, before deciding row count.
          final hasSubtitles = videoDetailController.subtitles.isNotEmpty;
          final capabilities = MobilePlayerCapabilities(
            series: anySeason,
            wide: flag,
            file: file,
            animated: plPlayerController.isAnim,
            heatmap:
                !file &&
                plPlayerController.showDmChart &&
                (videoDetailController.dmTrend.value?.dataOrNull?.isNotEmpty ??
                    false),
            chapters:
                plPlayerController.showViewPoints &&
                videoDetailController.viewPointList.isNotEmpty,
            translation:
                !file &&
                (videoDetailController.languages.value?.isNotEmpty ?? false),
            subtitles: hasSubtitles,
            quality:
                !file &&
                flag &&
                videoDetailController.currentVideoQa.value != null &&
                videoDetailController.data.supportFormats != null &&
                videoDetailController.data.dash?.video != null,
          );
          return MobileStudioControlStrip(
            order: order,
            extent: (size ?? StudioArea.player.defaultSize).toDouble(),
            controls: {
              for (final id in order.where(capabilities.supports))
                if (buttons[id] case final type?)
                  id: progressWidget(type)
                else if (scripts[id] case final name?)
                  id: ComBtn(
                    width: widgetWidth,
                    height: 30,
                    tooltip: name,
                    icon: const Icon(
                      Icons.extension_outlined,
                      size: 22,
                      color: Colors.white,
                    ),
                    onTap: () => unawaited(
                      plPlayerController.runLuaButton(
                        StudioLayout.scriptId(id),
                      ),
                    ),
                  ),
            },
          );
        });
      },
    );
  }

  PlPlayerController get plPlayerController => widget.plPlayerController;

  bool get isFullScreen => plPlayerController.isFullScreen.value;

  late final TransformationController _transformationController;

  late ColorScheme colorScheme;
  late double maxWidth;
  late double maxHeight;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceControlMotion =
        PlatformUtils.isDesktop && DesktopMotion.reduced(context);
    colorScheme = ColorScheme.of(context);
  }

  @override
  void didUpdateWidget(covariant PLVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (usesDesktopControls) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateSubtitlePadding();
      });
    }
    if (Platform.isAndroid && AndroidHelper.isPipMode) {
      plPlayerController.controls = false;
    }
  }

  void _onPanStart(ScaleStartDetails details) {
    _gestureType = null;
    _initialFocalPoint = details.localFocalPoint;
  }

  void _onScaleUpdate(double scale) {
    showRestoreScaleBtn.value = scale != 1.0;
  }

  void _onHorizontalDragStart() {
    plPlayerController.onSeekStart(plPlayerController.position.value);
  }

  void _onHorizontalDragUpdate(double dx) {
    final curPos =
        plPlayerController.seekToPos?.inMilliseconds ??
        plPlayerController.seekPosition.value * 1000;
    final posDelta = (plPlayerController.sliderScale * dx / maxWidth).round();
    final newPos = (curPos + posDelta).clamp(
      0,
      plPlayerController.durationInMilliseconds,
    );
    final seconds = newPos ~/ 1000;
    plPlayerController
      ..seekToPos = Duration(milliseconds: newPos)
      ..seekPosition.value = seconds;
    if (!plPlayerController.isFileSource &&
        plPlayerController.showSeekPreview) {
      plPlayerController.updatePreviewIndex(seconds);
    }
  }

  void _onHorizontalDragEnd() {
    if (plPlayerController.seekToPos case final seekToPos?) {
      feedBack();
      plPlayerController
        ..position.value = seekToPos.inSeconds
        ..seekTo(seekToPos)
        ..seekToPos = null;
      unawaited(
        plPlayerController.seekToFromUser(seekToPos, isSeek: false),
      );
    } else {
      plPlayerController.position.value =
          plPlayerController.videoPlayerController?.state.position.inSeconds ??
          0;
    }
    plPlayerController.onSeekEnd();
  }

  void _onPanUpdate(ScaleUpdateDetails details) {
    if (_gestureType == null) {
      final cumulativeDelta = details.localFocalPoint - _initialFocalPoint!;
      if (cumulativeDelta.distanceSquared < 1) return;
      final dx = cumulativeDelta.dx.abs();
      final dy = cumulativeDelta.dy.abs();
      if (dx > 3 * dy) {
        _onHorizontalDragStart();
        _gestureType = .horizontal;
      } else if (dy > 3 * dx) {
        if (!plPlayerController.enableSlideVolumeBrightness &&
            !plPlayerController.enableSlideFS) {
          return;
        }

        final double tapPosition = details.localFocalPoint.dx;
        final double sectionWidth = maxWidth / 3;
        if (tapPosition < sectionWidth) {
          if (!plPlayerController.enableSlideVolumeBrightness) {
            return;
          }
          // 左边区域
          if (PlatformUtils.isDesktop) {
            _gestureType = .right;
          } else {
            _gestureType = .left;
          }
        } else if (tapPosition < sectionWidth * 2) {
          if (!plPlayerController.enableSlideFS) {
            return;
          }
          // 全屏
          _gestureType = .center;
        } else {
          if (!plPlayerController.enableSlideVolumeBrightness) {
            return;
          }
          // 右边区域
          _gestureType = .right;
        }
      }
      return;
    }

    Offset delta = details.focalPointDelta;

    if (_gestureType == .horizontal) {
      // live模式下禁用
      if (plPlayerController.isLive) return;

      final height = maxHeight * 0.125;
      if (details.localFocalPoint.dy <= height &&
          (details.localFocalPoint.dx >= maxWidth * 0.875 ||
              details.localFocalPoint.dx <= maxWidth * 0.125)) {
        if (!plPlayerController.hasToasted) {
          plPlayerController
            ..seekToPos = null
            ..hasToasted = true
            ..hidePreviewIfNeeded();
          SmartDialog.showAttach(
            targetContext: context,
            alignment: .center,
            usePenetrate: true,
            animationType: .fade,
            maskColor: Colors.transparent,
            displayTime: const Duration(milliseconds: 1500),
            animationTime: const Duration(milliseconds: 200),
            builder: (context) => Container(
              padding: const .symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: const .all(.circular(6)),
                color: colorScheme.secondaryContainer,
              ),
              child: Text(
                context.l10n.playerReleaseToCancelSeeking,
                style: TextStyle(color: colorScheme.onSecondaryContainer),
              ),
            ),
          );
        }
        return;
      } else if (plPlayerController.hasToasted) {
        plPlayerController.hasToasted = false;
      }

      _onHorizontalDragUpdate(delta.dx);
    } else if (_gestureType == .left) {
      // 左边区域 👈
      final double level = maxHeight * 3;
      final double brightness = (_brightnessValue.value - delta.dy / level)
          .clamp(0.0, 1.0);
      setBrightness(brightness);
    } else if (_gestureType == .center) {
      // 全屏
      const double threshold = 2.5; // 滑动阈值
      double cumulativeDy = details.localFocalPoint.dy - _initialFocalPoint!.dy;

      void fullScreenTrigger(bool status) {
        plPlayerController.triggerFullScreen(status: status);
      }

      if (cumulativeDy > threshold) {
        _gestureType = .center_down;
        if (isFullScreen ^ plPlayerController.fullScreenGestureReverse) {
          fullScreenTrigger(
            plPlayerController.fullScreenGestureReverse,
          );
        }
      } else if (cumulativeDy < -threshold) {
        _gestureType = .center_up;
        if (!isFullScreen ^ plPlayerController.fullScreenGestureReverse) {
          fullScreenTrigger(
            !plPlayerController.fullScreenGestureReverse,
          );
        }
      }
    } else if (_gestureType == .right) {
      // 右边区域
      EasyThrottle.throttle(
        'setVolume',
        const Duration(milliseconds: 20),
        () => plPlayerController.setVolume(
          clampDouble(
            plPlayerController.volume.value - delta.dy / (maxHeight * 0.5),
            0.0,
            plPlayerController.maxVolume,
          ),
        ),
      );
    }
  }

  void _onPanEnd(ScaleEndDetails details) {
    if (_gestureType == .horizontal) {
      _onHorizontalDragEnd();
    }
    _initialFocalPoint = null;
    _gestureType = null;
  }

  void onDoubleTapDownMobile(TapDownDetails details) {
    if (plPlayerController.isLive || plPlayerController.controlsLock.value) {
      return;
    }
    final double tapPosition = details.localPosition.dx;
    final double sectionWidth = maxWidth / 4;
    DoubleTapType type;
    if (tapPosition < sectionWidth) {
      type = DoubleTapType.left;
    } else if (tapPosition < sectionWidth * 3) {
      type = DoubleTapType.center;
    } else {
      type = DoubleTapType.right;
    }
    plPlayerController.doubleTapFuc(type);
  }

  void _onTapUp(TapUpDetails details) {
    switch (details.kind) {
      case ui.PointerDeviceKind.mouse when PlatformUtils.isDesktop:
        unawaited(plPlayerController.onDoubleTapCenter());
      default:
        if (_suspendedDm == null) {
          plPlayerController.controls = !plPlayerController.showControls.value;
        } else if (_suspendedDm!.suspend) {
          _dmOffset.value = details.localPosition;
        } else {
          _suspendedDm = null;
        }
    }
  }

  void _onTapDown(TapDownDetails details) {
    final ctr = plPlayerController.danmakuController;
    if (ctr != null) {
      final pos = details.localPosition;
      final res = ctr.findSingleDanmaku(pos);
      if (res != null) {
        final (dy, item) = res;
        if (item != _suspendedDm) {
          _suspendedDm?.suspend = false;
          if (item.content.extra == null) {
            _dmOffset.value = null;
            return;
          }
          _suspendedDm = item..suspend = true;
          this.dy = dy;
        }
      } else {
        _suspendedDm?.suspend = false;
        _dmOffset.value = null;
      }
    }
  }

  void _onDoubleTapDown(TapDownDetails details) {
    switch (details.kind) {
      case ui.PointerDeviceKind.mouse when PlatformUtils.isDesktop:
        plPlayerController.triggerFullScreen(status: !isFullScreen);
      default:
        onDoubleTapDownMobile(details);
    }
  }

  LongPressGestureRecognizer? _longPressRecognizer;
  LongPressGestureRecognizer get longPressRecognizer => _longPressRecognizer ??=
      LongPressGestureRecognizer(
          duration: PlatformUtils.isMobile || plPlayerController.enableTapDm
              ? const Duration(milliseconds: 300)
              : null,
        )
        ..onLongPressStart = ((_) =>
            plPlayerController.setLongPressStatus(true))
        ..onLongPressEnd = ((_) => plPlayerController.setLongPressStatus(false))
        ..onLongPressCancel = (() =>
            plPlayerController.setLongPressStatus(false));
  late final ImmediateTapGestureRecognizer _tapGestureRecognizer;
  late final DoubleTapGestureRecognizer _doubleTapGestureRecognizer;
  late final PlayerScaleGestureRecognizer _scaleGestureRecognizer;

  StreamSubscription<bool>? _danmakuListener;

  static const _kOffsetThreshold = 25.0;
  bool _isPositionAllowed(Offset offset) {
    if (offset.dx < _kOffsetThreshold ||
        offset.dy < _kOffsetThreshold ||
        offset.dx > maxWidth - _kOffsetThreshold ||
        offset.dy > maxHeight - _kOffsetThreshold) {
      return false;
    }
    return true;
  }

  /// 鼠标中键/右键全屏切换的挂起项：(进入全屏, 应用内全屏)。
  /// 在鼠标按下时启动原生全屏过渡会与本次点击重叠，窗口可能卡在半过渡状态
  /// 导致鼠标事件失效，因此延后到抬起后执行。
  (bool, bool)? _pendingFullScreenToggle;
  (int, Offset)? _secondaryMouseDown;

  void _onPointerDown(PointerDownEvent event) {
    if (PlatformUtils.isDesktop) {
      final buttons = event.buttons;
      final isSecondaryBtn = buttons == kSecondaryMouseButton;
      if (isSecondaryBtn && widget.videoDetailController != null) {
        if (!plPlayerController.controlsLock.value) {
          _secondaryMouseDown = (event.pointer, event.position);
        }
        return;
      }
      if (isSecondaryBtn || buttons == kMiddleMouseButton) {
        _pendingFullScreenToggle = (!isFullScreen, isSecondaryBtn);
        return;
      }
    }

    final controlsUnlock = !plPlayerController.controlsLock.value;
    if (PlatformUtils.isMobile) {
      _tapGestureRecognizer.addPointer(event);
      if (controlsUnlock) {
        if (!plPlayerController.isLive) {
          _doubleTapGestureRecognizer.addPointer(event);
          longPressRecognizer.addPointer(event);
        }
        _scaleGestureRecognizer
          ..isPosAllowed = _isPositionAllowed(event.localPosition)
          ..addPointer(event);
      }
    } else if (controlsUnlock) {
      if (plPlayerController.isLive) {
        _doubleTapGestureRecognizer.addPointer(event);
      } else {
        _tapGestureRecognizer.addPointer(event);
        _doubleTapGestureRecognizer.addPointer(event);
        longPressRecognizer.addPointer(event);
      }
      _scaleGestureRecognizer.addPointer(event);
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (_secondaryMouseDown case (final pointer, final start)
        when pointer == event.pointer) {
      _secondaryMouseDown = null;
      if (event.buttons == 0 &&
          (event.position - start).distanceSquared <= 64 &&
          !plPlayerController.controlsLock.value) {
        unawaited(
          showDesktopPlaybackContextMenu(
            context,
            globalPosition: event.position,
            player: plPlayerController,
            detail: videoDetailController,
            intro: introController,
            minimize: widget.onMinimize,
          ),
        );
      }
      return;
    }
    final pending = _pendingFullScreenToggle;
    if (pending == null || event.buttons != 0) {
      return;
    }
    _pendingFullScreenToggle = null;
    if (isFullScreen && plPlayerController.controlsLock.value) {
      plPlayerController
        ..controlsLock.value = false
        ..showControls.value = false;
    }
    plPlayerController.triggerFullScreen(
      status: pending.$1,
      inAppFullScreen: pending.$2,
    );
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (_secondaryMouseDown?.$1 == event.pointer) _secondaryMouseDown = null;
    _pendingFullScreenToggle = null;
  }

  void _onPointerPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (plPlayerController.controlsLock.value) return;
    if (_gestureType == null) {
      final pan = event.pan;
      if (pan.distanceSquared < 1) return;
      final dx = pan.dx.abs();
      final dy = pan.dy.abs();
      if (dx > 3 * dy) {
        _onHorizontalDragStart();
        _gestureType = .horizontal;
      } else if (dy > 3 * dx) {
        _gestureType = .right;
      }
      return;
    }

    if (_gestureType == .horizontal) {
      if (plPlayerController.isLive) return;

      _onHorizontalDragUpdate(event.localPanDelta.dx);
    } else if (_gestureType == .right) {
      if (!plPlayerController.enableSlideVolumeBrightness) {
        return;
      }

      EasyThrottle.throttle(
        'setVolume',
        const Duration(milliseconds: 20),
        () => plPlayerController.setVolume(
          clampDouble(
            plPlayerController.volume.value -
                event.localPanDelta.dy / (maxHeight * 0.5),
            0.0,
            plPlayerController.maxVolume,
          ),
        ),
      );
    }
  }

  void _onPointerPanZoomEnd(PointerPanZoomEndEvent event) {
    if (_gestureType == .horizontal) {
      _onHorizontalDragEnd();
    }
    _gestureType = null;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final offset = -event.scrollDelta.dy / 4000;
      final volume = clampDouble(
        plPlayerController.volume.value + offset,
        0.0,
        plPlayerController.maxVolume,
      );
      plPlayerController.setVolume(volume);
    }
  }

  Widget _buildPlayerBottom() {
    if (widget.bottomControl case final control?) return control;
    final control = BottomControl(
      maxWidth: maxWidth,
      isFullScreen: isFullScreen,
      animCtr: _animationController,
      controller: plPlayerController,
      videoDetailController: videoDetailController,
      buildBottomControl: () => buildBottomControl(
        videoDetailController,
        maxWidth > maxHeight,
      ),
    );
    if (!usesDesktopControls) {
      if (!StudioLayout.mobile) return control;
      _scheduleSubtitlePadding();
      return NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _scheduleSubtitlePadding();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          key: _mobileControlsKey,
          child: control,
        ),
      );
    }
    return Obx(() {
      final visible =
          plPlayerController.showControls.value &&
          !plPlayerController.controlsLock.value;
      return FocusScope(
        descendantsAreFocusable: visible,
        descendantsAreTraversable: visible,
        child: KeyedSubtree(key: _desktopControlsKey, child: control),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    maxWidth = widget.maxWidth;
    maxHeight = widget.maxHeight;
    final isFullScreen = this.isFullScreen;
    final primary = isFullScreen && colorScheme.isLight
        ? colorScheme.inversePrimary
        : colorScheme.primary;
    late final thumbGlowColor = primary.withAlpha(80);
    late final bufferedBarColor = primary.withValues(alpha: 0.4);
    const TextStyle textStyle = TextStyle(
      color: Colors.white,
      fontSize: 12,
    );
    final isLive = plPlayerController.isLive;
    final showGifButton =
        plPlayerController.showFsGifBtn &&
        (PlatformUtils.isDarwin || Platform.isAndroid);
    final showScreenshotButton = plPlayerController.showFsScreenshotBtn;
    final showCaptureActions = showGifButton || showScreenshotButton;
    final captureButtonCount =
        (showGifButton ? 1 : 0) + (showScreenshotButton ? 1 : 0);
    const captureButtonSize = 34.0;
    const captureButtonGap = 8.0;
    final captureActionsHeight =
        captureButtonCount * captureButtonSize +
        (captureButtonCount - 1) * captureButtonGap;
    // Keep the capture stack's center aligned with the lock button regardless
    // of whether one or both capture actions are enabled.
    final captureActionsTranslationY = captureButtonCount == 0
        ? 0.0
        : -(captureButtonSize * 0.4) / captureActionsHeight;

    final child = Stack(
      fit: StackFit.passthrough,
      key: _playerKey,
      children: <Widget>[
        _videoWidget,

        if (widget.danmuWidget case final danmaku?)
          Positioned.fill(top: 4, child: danmaku),

        if (!isLive)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !plPlayerController.enableDragSubtitle,
              child: Obx(
                () => SubtitleView(
                  controller: videoController,
                  configuration: plPlayerController.subtitleConfig.value,
                  enableDragSubtitle: plPlayerController.enableDragSubtitle,
                  onUpdatePadding: plPlayerController.onUpdatePadding,
                ),
              ),
            ),
          ),

        if (plPlayerController.enableTapDm)
          Obx(
            () {
              if (!plPlayerController.enableShowDanmakuAdaptive.value) {
                return const SizedBox.shrink();
              }
              final dmOffset = _dmOffset.value;
              if (dmOffset != null && _suspendedDm != null) {
                return _buildDmAction(_suspendedDm!, dmOffset);
              }
              return const SizedBox.shrink();
            },
          ),

        /// 长按倍速 toast
        if (!isLive)
          IgnorePointer(
            ignoring: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: FractionalTranslation(
                translation: isFullScreen
                    ? const Offset(0.0, 1.2)
                    : const Offset(0.0, 0.8),
                child: Obx(
                  () => AnimatedOpacity(
                    curve: Curves.easeInOut,
                    opacity: plPlayerController.longPressStatus.value
                        ? 1.0
                        : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Color(0x88000000),
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                      child: Obx(
                        () => Text(
                          l10n.playerSpeedActive(
                            (plPlayerController.enableAutoLongPressSpeed
                                    ? (plPlayerController.longPressStatus.value
                                              ? plPlayerController
                                                    .lastPlaybackSpeed
                                              : plPlayerController
                                                    .playbackSpeed) *
                                          2
                                    : plPlayerController.longPressSpeed)
                                .toString(),
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

        /// 时间进度 toast
        if (!isLive)
          IgnorePointer(
            ignoring: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: FractionalTranslation(
                translation: isFullScreen
                    ? const Offset(0.0, 1.2)
                    : const Offset(0.0, 0.8),
                child: Obx(
                  () => AnimatedOpacity(
                    curve: Curves.easeInOut,
                    opacity:
                        plPlayerController.isSeeking.value &&
                            plPlayerController.hoverDx == null
                        ? 1.0
                        : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Color(0x88000000),
                        borderRadius: BorderRadius.all(Radius.circular(64)),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        spacing: 2,
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Obx(
                            () => Text(
                              DurationUtils.formatDuration(
                                plPlayerController.seekPosition.value,
                              ),
                              style: textStyle,
                            ),
                          ),
                          const Text('/', style: textStyle),
                          Obx(
                            () => Text(
                              DurationUtils.formatDuration(
                                plPlayerController.duration.value,
                              ),
                              style: textStyle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

        /// 音量🔊 控制条展示
        IgnorePointer(
          ignoring: true,
          child: Align(
            alignment: Alignment.center,
            child: Obx(
              () {
                final volume = plPlayerController.volume.value;
                return AnimatedOpacity(
                  curve: Curves.easeInOut,
                  opacity: plPlayerController.volumeIndicator.value ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0x88000000),
                      borderRadius: BorderRadius.all(Radius.circular(64)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          volume == 0.0
                              ? Icons.volume_off
                              : volume < 0.5
                              ? Icons.volume_down
                              : Icons.volume_up,
                          color: Colors.white,
                          size: 20.0,
                        ),
                        const SizedBox(width: 2.0),
                        Text(
                          '${(volume * 100.0).round()}%',
                          style: const TextStyle(
                            fontSize: 13.0,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),

        /// 亮度🌞 控制条展示
        IgnorePointer(
          ignoring: true,
          child: Align(
            alignment: Alignment.center,
            child: Obx(
              () => AnimatedOpacity(
                curve: Curves.easeInOut,
                opacity: _brightnessIndicator.value ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 150),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: const BoxDecoration(
                    color: Color(0x88000000),
                    borderRadius: BorderRadius.all(Radius.circular(64)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        _brightnessValue.value < 1.0 / 3.0
                            ? Icons.brightness_low
                            : _brightnessValue.value < 2.0 / 3.0
                            ? Icons.brightness_medium
                            : Icons.brightness_high,
                        color: Colors.white,
                        size: 18.0,
                      ),
                      const SizedBox(width: 2.0),
                      Text(
                        '${(_brightnessValue.value * 100.0).round()}%',
                        style: const TextStyle(
                          fontSize: 13.0,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // 头部、底部控制条
        Positioned.fill(
          top: -1,
          bottom: -1,
          child: ClipRect(
            child: RepaintBoundary(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppBarAni(
                    isTop: true,
                    controller: _animationController,
                    isFullScreen: isFullScreen,
                    removeSafeArea: plPlayerController.removeSafeArea,
                    child: plPlayerController.isDesktopPip
                        ? GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onPanStart: (_) => WindowController.instance.window
                                ?.startDragging(),
                            child: widget.headerControl,
                          )
                        : widget.headerControl,
                  ),
                  AppBarAni(
                    isTop: false,
                    controller: _animationController,
                    isFullScreen: isFullScreen,
                    removeSafeArea: plPlayerController.removeSafeArea,
                    child: _buildPlayerBottom(),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Positioned(
        //   right: 25,
        //   top: 125,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       transformationController.value = Matrix4.identity()
        //         ..translate(0.5, 0.5)
        //         ..scale(0.5)
        //         ..translate(-0.5, -0.5);

        //       showRestoreScaleBtn.value = true;
        //     },
        //     child: const Text('scale'),
        //   ),
        // ),
        Obx(
          () =>
              showRestoreScaleBtn.value && plPlayerController.showControls.value
              ? Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 95),
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: colorScheme.secondaryContainer
                            .withValues(alpha: 0.8),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(15),
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(6),
                          ),
                        ),
                      ),
                      onPressed: () async {
                        showRestoreScaleBtn.value = false;
                        final animController = AnimationController(
                          vsync: this,
                          duration: const Duration(milliseconds: 255),
                        );
                        final anim = animController.drive(
                          Matrix4Tween(
                            begin: _transformationController.value,
                            end: Matrix4.identity(),
                          ).chain(CurveTween(curve: Curves.easeOut)),
                        );
                        void listener() {
                          _transformationController.value = anim.value;
                        }

                        animController.addListener(listener);
                        await animController.forward(from: 0);
                        animController
                          ..removeListener(listener)
                          ..dispose();
                      },
                      child: Text(l10n.playerResetView),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),

        /// 进度条 live模式下禁用
        if (!isLive)
          Positioned(
            bottom: -2.2,
            left: 0,
            right: 0,
            child: Obx(
              () {
                final showControls = plPlayerController.showControls.value;
                final bool offstage;
                switch (plPlayerController.progressType) {
                  case .alwaysShow:
                    offstage = showControls;
                  case .alwaysHide:
                    if (!plPlayerController.isSeeking.value) {
                      return const SizedBox.shrink();
                    }
                    offstage = showControls;
                  case .onlyShowFullScreen:
                    offstage =
                        showControls ||
                        (!isFullScreen && !plPlayerController.isSeeking.value);
                  case .onlyHideFullScreen:
                    offstage =
                        showControls ||
                        (isFullScreen && !plPlayerController.isSeeking.value);
                }
                return Offstage(
                  offstage: offstage,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.bottomCenter,
                    children: [
                      Obx(
                        () => ProgressBar(
                          progress: plPlayerController.progress,
                          buffered: plPlayerController.buffered.value,
                          total: plPlayerController.duration.value,
                          progressBarColor: primary,
                          baseBarColor: const Color(0x33FFFFFF),
                          bufferedBarColor: bufferedBarColor,
                          thumbColor: primary,
                          thumbGlowColor: thumbGlowColor,
                          barHeight: 3.5,
                          thumbRadius: 2.5,
                        ),
                      ),
                      if (plPlayerController.enableBlock &&
                          videoDetailController.segmentProgressList.isNotEmpty)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0.75,
                          child: SegmentProgressBar(
                            segments: videoDetailController.segmentProgressList,
                          ),
                        ),
                      if (plPlayerController.showViewPoints &&
                          videoDetailController.viewPointList.isNotEmpty &&
                          videoDetailController.showVP.value)
                        Padding(
                          padding: const .only(bottom: 4.25),
                          child: ViewPointSegmentProgressBar(
                            segments: videoDetailController.viewPointList,
                            onSeek: PlatformUtils.isMobile
                                ? (position) {
                                    if (!plPlayerController
                                        .controlsLock
                                        .value) {
                                      unawaited(
                                        plPlayerController.seekToFromUser(
                                          position,
                                          isSeek: false,
                                        ),
                                      );
                                    }
                                  }
                                : null,
                          ),
                        ),
                      if (plPlayerController.showDmChart &&
                          videoDetailController.showDmTrendChart.value)
                        if (videoDetailController.dmTrend.value?.dataOrNull
                            case final list?)
                          buildDmChart(primary, list, videoDetailController),
                    ],
                  ),
                );
              },
            ),
          ),

        if (!isLive && plPlayerController.showSeekPreview)
          buildSeekPreviewWidget(
            plPlayerController,
            maxWidth,
            maxHeight,
            () => mounted,
            hoverBottom: usesDesktopControls
                ? () {
                    final box =
                        _desktopControlsKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    return box != null && box.hasSize
                        ? box.size.height + 6
                        : 80;
                  }
                : null,
          ),

        if (isFullScreen || plPlayerController.isDesktopPip) ...[
          // 锁
          if (plPlayerController.showFsLockBtn)
            ViewSafeArea(
              right: false,
              left: !plPlayerController.removeSafeArea,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionalTranslation(
                  translation: const Offset(1, -0.4),
                  child: Obx(
                    () => Offstage(
                      offstage: !plPlayerController.showControls.value,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: Color(0x45000000),
                          borderRadius: BorderRadius.all(Radius.circular(8)),
                        ),
                        child: Obx(() {
                          final controlsLock =
                              plPlayerController.controlsLock.value;
                          return ComBtn(
                            tooltip: controlsLock
                                ? l10n.playerUnlock
                                : l10n.playerLock,
                            icon: controlsLock
                                ? const Icon(
                                    FontAwesomeIcons.lock,
                                    size: 15,
                                    color: Colors.white,
                                  )
                                : const Icon(
                                    FontAwesomeIcons.lockOpen,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                            onTap: () =>
                                plPlayerController.onLockControl(!controlsLock),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // GIF 和截图
          if (showCaptureActions)
            ViewSafeArea(
              left: false,
              right: !plPlayerController.removeSafeArea,
              child: Obx(
                () => Align(
                  alignment: Alignment.centerRight,
                  child: FractionalTranslation(
                    translation: Offset(-1, captureActionsTranslationY),
                    child: Offstage(
                      offstage: !plPlayerController.showControls.value,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showGifButton) ...[
                            DecoratedBox(
                              decoration: const BoxDecoration(
                                color: Color(0x45000000),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(8),
                                ),
                              ),
                              child: ComBtn(
                                tooltip: l10n.playerGifRecord,
                                icon: const Icon(
                                  Icons.gif_box_outlined,
                                  size: 20,
                                  color: Colors.white,
                                ),
                                onTap: isLive ? null : showGifRecorder,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (showScreenshotButton)
                            DecoratedBox(
                              decoration: const BoxDecoration(
                                color: Color(0x45000000),
                                borderRadius: BorderRadius.all(
                                  Radius.circular(8),
                                ),
                              ),
                              child: ComBtn(
                                tooltip: l10n.playerScreenshot,
                                icon: const Icon(
                                  Icons.photo_camera,
                                  size: 20,
                                  color: Colors.white,
                                ),
                                onLongPress:
                                    (Platform.isAndroid || kDebugMode) &&
                                        !isLive
                                    ? screenshotWebp
                                    : null,
                                onTap: plPlayerController.takeScreenshot,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],

        Obx(() {
          if (plPlayerController.dataStatus.loading ||
              (plPlayerController.isBuffering.value &&
                  plPlayerController.playerStatus.isPlaying)) {
            return Center(
              child: GestureDetector(
                onTap: plPlayerController.refreshPlayer,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Colors.black26, Colors.transparent],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        label: l10n.commonLoading,
                        child: const GlassMotion.wave(color: Colors.white),
                      ),
                      if (plPlayerController.isBuffering.value)
                        Obx(() {
                          final buffered = plPlayerController.buffered.value;
                          if (buffered == 0) {
                            return Text(
                              l10n.commonLoading,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            );
                          }
                          return Text(
                            DurationUtils.formatDuration(buffered),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            );
          } else {
            return const SizedBox.shrink();
          }
        }),

        /// 点击 快进/快退
        if (!isLive)
          Obx(() {
            final mountSeekBackwardButton =
                plPlayerController.mountSeekBackwardButton.value;
            final mountSeekForwardButton =
                plPlayerController.mountSeekForwardButton.value;
            return mountSeekBackwardButton || mountSeekForwardButton
                ? Positioned.fill(
                    child: Row(
                      children: [
                        if (mountSeekBackwardButton)
                          Expanded(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 0.0, end: 1.0),
                              duration: const Duration(milliseconds: 500),
                              builder: (context, value, child) => Opacity(
                                opacity: value,
                                child: child,
                              ),
                              child: BackwardSeekIndicator(
                                duration:
                                    plPlayerController.fastForBackwardDuration,
                                onSubmitted: (Duration value) {
                                  plPlayerController
                                    ..mountSeekBackwardButton.value = false
                                    ..onBackward(value);
                                },
                              ),
                            ),
                          ),
                        const Spacer(flex: 2),
                        if (mountSeekForwardButton)
                          Expanded(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 0.0, end: 1.0),
                              duration: const Duration(milliseconds: 500),
                              builder: (context, value, child) => Opacity(
                                opacity: value,
                                child: child,
                              ),
                              child: ForwardSeekIndicator(
                                duration:
                                    plPlayerController.fastForBackwardDuration,
                                onSubmitted: (Duration value) {
                                  plPlayerController
                                    ..mountSeekForwardButton.value = false
                                    ..onForward(value);
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink();
          }),
      ],
    );
    if (PlatformUtils.isDesktop) {
      return Obx(
        () => MouseRegion(
          cursor: !plPlayerController.showControls.value && isFullScreen
              ? SystemMouseCursors.none
              : MouseCursor.defer,
          onEnter: (_) => plPlayerController.controls = true,
          onHover: (_) => plPlayerController.controls = true,
          onExit: (_) {
            if (!plPlayerController.desktopControlsHeld) {
              plPlayerController.controls =
                  widget.videoDetailController?.showSteinEdgeInfo.value ??
                  false;
            }
          },
          child: child,
        ),
      );
    }
    return child;
  }

  Widget get _videoWidget {
    return Container(
      clipBehavior: .none,
      width: maxWidth,
      height: maxHeight,
      color: widget.fill,
      child: Obx(
        () => MouseInteractiveViewer(
          scaleEnabled: !plPlayerController.controlsLock.value,
          pointerSignalFallback: plPlayerController.enableScrollVolume
              ? _onPointerSignal
              : null,
          onPointerPanZoomUpdate: _onPointerPanZoomUpdate,
          onPointerPanZoomEnd: _onPointerPanZoomEnd,
          onPointerDown: _onPointerDown,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerCancel,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          onScaleUpdate: _onScaleUpdate,
          scaleGestureRecognizer: _scaleGestureRecognizer,
          panEnabled: false,
          minScale: plPlayerController.enableShrinkVideoSize ? 0.75 : 1,
          maxScale: 2.0,
          boundaryMargin: plPlayerController.enableShrinkVideoSize
              ? const .all(double.infinity)
              : .zero,
          panAxis: .aligned,
          transformationController: _transformationController,
          childKey: _videoKey,
          child: RepaintBoundary(
            key: _videoKey,
            child: Obx(
              () {
                final videoFit = plPlayerController.videoFit.value;
                return Transform.flip(
                  flipX: plPlayerController.flipX.value,
                  flipY: plPlayerController.flipY.value,
                  child: FittedBox(
                    fit: videoFit.boxFit,
                    alignment: widget.alignment,
                    child: Platform.isIOS
                        ? IosVideoTexture(
                            controller: plPlayerController.videoController!,
                            isInitialSource:
                                plPlayerController.isInitialVideoSource,
                            audioOnly: plPlayerController.onlyPlayAudio.value,
                            aspectRatio: videoFit.aspectRatio,
                          )
                        : SimpleVideo(
                            controller: plPlayerController.videoController!,
                            fill: widget.fill,
                            aspectRatio: videoFit.aspectRatio,
                          ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> showGifRecorder() async {
    final l10n = context.l10n;
    final videoInfo = videoDetailController.data;
    final videoCandidates = videoInfo.dash?.video
        ?.where((video) => video.baseUrl?.isNotEmpty == true)
        .toList();
    debugPrint(
      'GifExport: sourceCandidates=${videoCandidates?.length ?? 0} '
      'dashPresent=${videoInfo.dash != null}',
    );
    if (videoCandidates == null || videoCandidates.isEmpty) {
      SmartDialog.showToast(l10n.playerGifSourceUnavailable);
      return;
    }
    var availableVideos = videoCandidates;

    if (PlatformUtils.isDarwin || Platform.isAndroid) {
      availableVideos = availableVideos
          .where((video) => video.codecs?.startsWith('avc1') == true)
          .toList();
      debugPrint(
        'GifExport: avc1Candidates=${availableVideos.length}',
      );
      if (availableVideos.isEmpty) {
        SmartDialog.showToast(l10n.playerGifSourceUnavailable);
        return;
      }
    }
    availableVideos.sort((a, b) => (a.width ?? 0).compareTo(b.width ?? 0));
    String? sourceFor(int width) {
      final video = availableVideos.firstWhere(
        (item) => (item.width ?? 0) >= width,
        orElse: () => availableVideos.last,
      );
      return video.baseUrl;
    }

    final sourceUrls = <GifResolution, String>{};
    final source480 = sourceFor(GifResolution.p480.width);
    final source720 = sourceFor(GifResolution.p720.width);
    if (source480 != null) sourceUrls[GifResolution.p480] = source480;
    if (source720 != null) sourceUrls[GifResolution.p720] = source720;
    if (sourceUrls.isEmpty) {
      SmartDialog.showToast(l10n.playerGifSourceUnavailable);
      return;
    }

    final ctr = plPlayerController;
    final wasPlaying = ctr.playerStatus.isPlaying;
    if (wasPlaying) await ctr.pause();
    if (!mounted) {
      if (wasPlaying) await ctr.play();
      return;
    }

    final options = await showGlassDialog<GifRecordOptions>(
      context: context,
      builder: (context) {
        final state = ctr.videoPlayerController?.state;
        final width = (state?.width ?? 0) > 0
            ? state!.width
            : ((ctr.width ?? 0) > 0 ? ctr.width! : 16);
        final height = (state?.height ?? 0) > 0
            ? state!.height
            : ((ctr.height ?? 0) > 0 ? ctr.height! : 9);
        final aspectRatio = width > 0 && height > 0
            ? width / height
            : (ctr.isVertical ? 9 / 16 : 16 / 9);
        return GifRecordDialog(
          videoController: ctr.videoController!,
          duration: ctr.durationInMilliseconds / 1000,
          initialPosition: ctr.positionInMilliseconds / 1000,
          sourceUrls: sourceUrls,
          videoAspectRatio: aspectRatio,
        );
      },
    );
    if (options == null) {
      if (wasPlaying) ctr.play();
      return;
    }

    final progress = 0.0.obs;
    final time =
        '${options.start.toStringAsFixed(3)}_${options.end.toStringAsFixed(3)}';
    final name =
        '${ctr.cid}-$time-${options.resolution.width}p-${options.fps}fps.gif';
    final file = '$tmpDirPath/$name';
    final converter = createGifConverter(
      options.url,
      file,
      options.start,
      options.end,
      width: options.resolution.width,
      fps: options.fps,
      progress: progress,
    );
    var completedByConversion = false;
    var dismissedByUser = false;
    var handledDismiss = false;
    final conversion = converter.convert();

    Future<void> handleDismiss() async {
      if (handledDismiss) return;
      handledDismiss = true;
      try {
        final success = await conversion;
        if (success && !dismissedByUser) {
          if (!await ImageUtils.checkPermissionDependOnSdkInt()) return;
          await ImageUtils.saveFileImg(
            filePath: file,
            fileName: name,
            needToast: true,
          );
        } else if (!dismissedByUser) {
          final code = converter is GifConversionDiagnostics
              ? (converter as GifConversionDiagnostics).failureCode
              : null;
          SmartDialog.showToast(
            code == null
                ? l10n.playerTranscodeFailedOrCanceled
                : '${l10n.playerTranscodeFailedOrCanceled} [$code]',
          );
        }
      } catch (error, stackTrace) {
        debugPrint('GifExport: failed to finish export: $error\n$stackTrace');
        if (!dismissedByUser) {
          SmartDialog.showToast(l10n.playerTranscodeFailedOrCanceled);
        }
      } finally {
        try {
          final temporaryFile = File(file);
          if (temporaryFile.existsSync()) await temporaryFile.delete();
        } catch (error, stackTrace) {
          debugPrint(
            'GifExport: failed to remove temporary file: $error\n$stackTrace',
          );
        }
        if (wasPlaying) await ctr.play();
      }
    }

    SmartDialog.showLoading(
      backType: SmartBackType.normal,
      builder: (_) => converter is GifConversionDiagnostics
          ? Obx(
              () => LoadingWidget(
                progress: progress,
                msg: (converter as GifConversionDiagnostics).preparingSource
                    ? l10n.playerGifDownloadingSource
                    : l10n.commonSavingMayTakeTime,
              ),
            )
          : LoadingWidget(
              progress: progress,
              msg: l10n.commonSavingMayTakeTime,
            ),
      onDismiss: () {
        if (!completedByConversion) {
          dismissedByUser = true;
          converter.dispose();
        }
        unawaited(handleDismiss());
      },
    );

    unawaited(() async {
      await conversion;
      completedByConversion = true;
      if (!dismissedByUser) {
        await SmartDialog.dismiss(status: SmartStatus.loading);
      }
    }());
  }

  Future<void> screenshotWebp() async {
    final l10n = context.l10n;
    final videoInfo = videoDetailController.data;
    final ids = videoInfo.dash!.video!.availableVideoQualities;
    final video = videoDetailController.findVideoByQa(ids.min);

    String? url = video.baseUrl;
    if (url == null) return;
    VideoQuality qa = video.quality;

    final ctr = plPlayerController;
    final theme = Theme.of(context);
    final currentPos = ctr.positionInMilliseconds / 1000.0;
    final duration = ctr.durationInMilliseconds / 1000.0;
    final segment = Pair(first: currentPos, second: currentPos);
    final isPlay = ctr.playerStatus.isPlaying;
    if (isPlay) ctr.pause();

    WebpPreset preset = WebpPreset.def;

    final success =
        await showGlassDialog<bool>(
          context: Get.context!,
          builder: (context) => AlertDialog(
            title: Text(l10n.playerAnimatedScreenshot),
            content: Column(
              spacing: 12,
              mainAxisSize: MainAxisSize.min,
              children: [
                VideoTimeRangeEditor(
                  range: segment,
                  currentPos: () => currentPos,
                  videoDuration: duration,
                ),
                PopupMenuText(
                  title: l10n.playerSelectVideoQuality,
                  value: () => qa.code,
                  onSelected: (value) {
                    final video = videoDetailController.findVideoByQa(value);
                    url = video.baseUrl;
                    qa = video.quality;
                    return false;
                  },
                  itemBuilder: (context) => videoInfo.supportFormats!
                      .map(
                        (i) => PopupMenuItem(
                          enabled: ids.contains(i.quality),
                          value: i.quality,
                          child: Text(
                            VideoQuality.maybeFromCode(
                                  i.quality,
                                )?.localizedLabel(l10n) ??
                                i.newDesc ??
                                '',
                          ),
                        ),
                      )
                      .toList(),
                  getSelectTitle: (_) => qa.shortDesc,
                ),
                PopupMenuText(
                  title: l10n.playerWebpPreset,
                  value: () => preset,
                  onSelected: (value) {
                    preset = value;
                    return false;
                  },
                  itemBuilder: (context) => WebpPreset.values
                      .map(
                        (i) => PopupMenuItem(
                          value: i,
                          child: Text(i.localizedName(l10n)),
                        ),
                      )
                      .toList(),
                  getSelectTitle: (i) =>
                      '${i.localizedName(l10n)} (${i.localizedDescription(l10n)})',
                ),
                Text(
                  l10n.playerWebpCpuWarning,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text(
                  l10n.commonCancel,
                  style: TextStyle(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  if (segment.first < segment.second) {
                    Get.back(result: true);
                  }
                },
                child: Text(l10n.commonConfirm),
              ),
            ],
          ),
        ) ??
        false;
    if (!success) return;

    final progress = 0.0.obs;
    final name =
        '${ctr.cid}-${segment.first.toStringAsFixed(3)}_${segment.second.toStringAsFixed(3)}.webp';
    final file = '$tmpDirPath/$name';

    final mpv = MpvConvertWebp(
      url!,
      file,
      segment.first,
      segment.second,
      progress: progress,
      preset: preset,
    );
    final future = mpv.convert().whenComplete(
      () => SmartDialog.dismiss(status: SmartStatus.loading),
    );

    SmartDialog.showLoading(
      backType: SmartBackType.normal,
      builder: (_) => LoadingWidget(
        progress: progress,
        msg: l10n.commonSavingMayTakeTime,
      ),
      onDismiss: () async {
        if (progress.value < 1.0) {
          mpv.dispose();
        }
        if (await future) {
          await ImageUtils.saveFileImg(
            filePath: file,
            fileName: name,
            needToast: true,
          );
        } else {
          SmartDialog.showToast(l10n.playerTranscodeFailedOrCanceled);
        }
        if (isPlay) ctr.play();
      },
    );
  }

  static const _overlaySpacing = 5.0;
  static const _actionItemWidth = 40.0;
  static const _actionItemHeight = 35.0 - _triangleHeight;

  DanmakuItem<DanmakuExtra>? _suspendedDm;
  late double dy = 0;
  late final Rxn<Offset> _dmOffset = Rxn<Offset>();

  void _removeDmAction() {
    if (_suspendedDm != null) {
      _suspendedDm?.suspend = false;
      _suspendedDm = null;
      _dmOffset.value = null;
    }
  }

  Widget _dmActionItem(
    Widget child, {
    required Future<void>? Function() onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        await onTap();
        _removeDmAction();
      },
      child: SizedBox(
        width: _actionItemWidth,
        height: _actionItemHeight,
        child: Center(
          child: child,
        ),
      ),
    );
  }

  static final _timeRegExp = RegExp(r'(?:\d+[:：])?\d+[:：][0-5]?\d(?!\d)');

  int? _getValidOffset(String data) {
    if (_timeRegExp.firstMatch(data) case final timeStr?) {
      final offset = DurationUtils.parseDuration(timeStr.group(0));
      if (0 < offset &&
          offset * 1000 < videoDetailController.data.timeLength!) {
        return offset;
      }
    }
    return null;
  }

  Widget _buildDmAction(
    DanmakuItem<DanmakuExtra> item,
    Offset offset,
  ) {
    final dx = offset.dx;
    // fullscreen
    if (dx > maxWidth) {
      _removeDmAction();
      return const SizedBox.shrink();
    }

    final seekOffset = _getValidOffset(item.content.text);

    final overlayWidth = _actionItemWidth * (seekOffset == null ? 3 : 4);

    final top = dy + item.height + _triangleHeight + 2;

    final realLeft = dx + overlayWidth / 2;

    final left = realLeft.clamp(
      _overlaySpacing + overlayWidth,
      maxWidth - _overlaySpacing,
    );

    final right = maxWidth - left;
    final triangleOffset = realLeft - left;

    if (right > (maxWidth - item.xPosition)) {
      _removeDmAction();
      return const SizedBox.shrink();
    }

    final extra = item.content.extra;

    return Positioned(
      right: right,
      top: top,
      child: _DanmakuTip(
        offset: triangleOffset,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: switch (extra) {
            null => throw UnimplementedError(),
            VideoDanmaku() => [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _dmActionItem(
                    extra.isLike
                        ? const Icon(
                            size: 20,
                            CustomIcons.player_dm_tip_like_solid,
                            color: Colors.white,
                          )
                        : const Icon(
                            size: 20,
                            CustomIcons.player_dm_tip_like,
                            color: Colors.white,
                          ),
                    onTap: () => HeaderControl.likeDanmaku(
                      extra,
                      plPlayerController.cid!,
                    ),
                  ),
                  if (extra.like > 0)
                    Positioned(
                      left: _actionItemWidth - 10.5,
                      top: 0,
                      child: Text(
                        extra.like.toString(),
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),

              _dmActionItem(
                const Icon(
                  size: 19,
                  CustomIcons.player_dm_tip_copy,
                  color: Colors.white,
                ),
                onTap: () => Utils.copyText(item.content.text),
              ),
              if (item.content.selfSend)
                _dmActionItem(
                  const Icon(
                    size: 20,
                    CustomIcons.player_dm_tip_recall,
                    color: Colors.white,
                  ),
                  onTap: () => HeaderControl.deleteDanmaku(
                    extra.id,
                    plPlayerController.cid!,
                  ),
                )
              else
                _dmActionItem(
                  const Icon(
                    size: 20,
                    CustomIcons.player_dm_tip_back,
                    color: Colors.white,
                  ),
                  onTap: () => HeaderControl.reportDanmaku(
                    context,
                    extra: extra,
                    ctr: plPlayerController,
                  ),
                ),
              if (seekOffset != null)
                _dmActionItem(
                  const Icon(
                    size: 18,
                    Icons.gps_fixed_outlined,
                    color: Colors.white,
                  ),
                  onTap: () => plPlayerController.seekToFromUser(
                    Duration(seconds: seekOffset),
                    isSeek: false,
                  ),
                ),
            ],
            LiveDanmaku() => [
              _dmActionItem(
                const Icon(
                  size: 20,
                  MdiIcons.accountOutline,
                  color: Colors.white,
                ),
                onTap: () => Get.toNamed('/member?mid=${extra.mid}'),
              ),
              _dmActionItem(
                const Icon(
                  size: 19,
                  CustomIcons.player_dm_tip_copy,
                  color: Colors.white,
                ),
                onTap: () => Utils.copyText(item.content.text),
              ),
              _dmActionItem(
                const Icon(
                  size: 20,
                  CustomIcons.player_dm_tip_back,
                  color: Colors.white,
                ),
                onTap: () => HeaderControl.reportLiveDanmaku(
                  context,
                  roomId: (widget.bottomControl as live_bottom.BottomControl)
                      .liveRoomCtr
                      .roomId,
                  msg: item.content.text,
                  extra: extra,
                ),
              ),
            ],
          },
        ),
      ),
    );
  }
}
