import 'package:ex_piliplus/pages/video/widgets/mobile_video_details.dart';
import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/season.dart'
    as ugc;
import 'package:ex_piliplus/common/widgets/extended_visibility_detector.dart';

import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'dart:math';

import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/pop_scope.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/keep_alive_wrapper.dart';
import 'package:ex_piliplus/common/widgets/route_aware_mixin.dart';
import 'package:ex_piliplus/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show tabBarView, platformAlwaysClampingPhysics, platformClampingPhysics;
import 'package:ex_piliplus/common/widgets/sliver/video_header.dart';
import 'package:ex_piliplus/common/widgets/svg/play_icon.dart';
import 'package:ex_piliplus/common/widgets/video_card/cover_flight.dart';
import 'package:ex_piliplus/models/common/episode_panel_type.dart';
import 'package:ex_piliplus/models/common/pgc_episode_type.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/models_new/video/video_tag/data.dart';
import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/danmaku/view.dart';
import 'package:ex_piliplus/pages/episode_panel/view.dart';
import 'package:ex_piliplus/pages/video/ai_conclusion/view.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/download_panel/presenter.dart';
import 'package:ex_piliplus/features/sync_play/sync_play_player_binding.dart'
    show PlPlayerSyncPort;
import 'package:ex_piliplus/features/sync_play/sync_play_protocol.dart';
import 'package:ex_piliplus/features/sync_play/sync_play_service.dart';
import 'package:ex_piliplus/pages/video/introduction/local/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/local/view.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/view.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/intro_detail.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/view.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/page.dart';
import 'package:ex_piliplus/pages/video/member/controller.dart';
import 'package:ex_piliplus/pages/video/member/view.dart';
import 'package:ex_piliplus/pages/video/related/controller.dart';
import 'package:ex_piliplus/pages/video/related/view.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/view.dart';
import 'package:ex_piliplus/pages/video/view_point/view.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_danmaku_bar.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_playback_layout.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_playback_sidebar.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_video_metadata.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_mini_player_session.dart';
import 'package:ex_piliplus/pages/video/widgets/header_control.dart';
import 'package:ex_piliplus/pages/video/widgets/player_focus.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:ex_piliplus/plugin/pl_player/models/play_repeat.dart';
import 'package:ex_piliplus/plugin/pl_player/models/play_status.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/fullscreen.dart';
import 'package:ex_piliplus/plugin/pl_player/view/view.dart';
import 'package:ex_piliplus/services/service_locator.dart';
import 'package:ex_piliplus/services/shutdown_timer_service.dart'
    show shutdownTimerService;
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/season.dart'
    as pgc;
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/android/bindings.g.dart';
import 'package:ex_piliplus/utils/desktop_chrome.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/max_screen_size.dart';
import 'package:ex_piliplus/utils/mobile_observer.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/foundation.dart' show kDebugMode, clampDouble;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:window_manager/window_manager.dart'
    show DragToMoveArea, WindowCaption;

enum VideoDetailTabType { introduction, comments, playlist }

class VideoDetailPageV extends StatefulWidget {
  const VideoDetailPageV({super.key});

  @override
  State<VideoDetailPageV> createState() => _VideoDetailPageVState();
}

class _VideoDetailPageVState extends State<VideoDetailPageV>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final heroTag = Get.arguments['heroTag'];
  final CoverFlight? _coverFlight = Get.arguments['coverFlight'];

  late final VideoDetailController videoDetailController;
  late final VideoReplyController _videoReplyController;
  PlPlayerController? plPlayerController;
  DesktopMiniPlayerSession? _transferredToMiniPlayer;

  // intro ctr
  late final CommonIntroController introController;
  late final UgcIntroController ugcIntroController;
  late final PgcIntroController pgcIntroController;
  late final LocalIntroController localIntroController;

  // dart format off
  CommonIntroController _initIntroCtr() {
    final permanent = PlatformUtils.isDesktop;
    if (videoDetailController.isFileSource) {
      return localIntroController = Get.put(LocalIntroController(), tag: heroTag, permanent: permanent);
    } else if (videoDetailController.isUgc) {
      return ugcIntroController = Get.put(UgcIntroController(), tag: heroTag, permanent: permanent);
    } else {
      return pgcIntroController = Get.put(PgcIntroController(), tag: heroTag, permanent: permanent);
    }
  }
  // dart format on

  bool get autoExitFullscreen =>
      videoDetailController.plPlayerController.autoExitFullscreen;

  bool get autoPlayEnable =>
      videoDetailController.plPlayerController.autoPlayEnable;

  bool get enableVerticalExpand =>
      videoDetailController.plPlayerController.enableVerticalExpand;

  bool get pipNoDanmaku =>
      videoDetailController.plPlayerController.pipNoDanmaku;

  bool isShowing = true;

  bool get isFullScreen =>
      videoDetailController.plPlayerController.isFullScreen.value;

  bool get _shouldShowSeasonPanel {
    if (videoDetailController.isFileSource ||
        isPortrait ||
        !videoDetailController.plPlayerController.horizontalSeasonPanel) {
      return false;
    }
    if (videoDetailController.isUgc) {
      return ugcIntroController.videoDetail.value.hasSeasonOrParts;
    }
    return pgcIntroController.pgcItem.hasEpisodesOrSeasons;
  }

  final videoReplyPanelKey = GlobalKey();
  final videoRelatedKey = GlobalKey();
  final videoIntroKey = GlobalKey();
  final _desktopSidebarKey = GlobalKey<DesktopPlaybackSidebarState>();
  final _desktopDanmakuKey = GlobalKey<DesktopDanmakuBarState>();
  bool _desktopNarrowSidebarOpen = false;
  bool get _canSplitDesktopPlayback =>
      DesktopPlaybackLayout.canShowSidebar(maxWidth);

  @override
  void initState() {
    super.initState();

    final restored = PlatformUtils.isDesktop
        ? DesktopMiniPlayerCoordinator.instance.claim(Get.arguments)
        : null;
    if (restored != null) {
      videoDetailController = restored.video;
      introController = restored.intro;
      switch (introController) {
        case final LocalIntroController local:
          localIntroController = local;
        case final UgcIntroController ugc:
          ugcIntroController = ugc;
        case final PgcIntroController pgc:
          pgcIntroController = pgc;
      }
      if (restored.reply case final reply?) _videoReplyController = reply;
    } else {
      videoDetailController = Get.put(
        VideoDetailController(),
        tag: heroTag,
        permanent: PlatformUtils.isDesktop,
      );
      introController = _initIntroCtr();
    }

    _setPlayCallBack();

    if (videoDetailController.removeSafeArea) {
      hideSystemBar();
    }

    if (restored != null) {
      plPlayerController = restored.player
        ..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
      introController.startTimer();
    } else {
      if (videoDetailController.showReply) {
        _videoReplyController = Get.put(
          VideoReplyController(heroTag: heroTag),
          tag: heroTag,
          permanent: PlatformUtils.isDesktop,
        );
      }
      videoSourceInit();
    }

    addObserverMobile(this);
  }

  Future<void> _minimizeToDesktopPlayer() async {
    final player = plPlayerController;
    if (!PlatformUtils.isDesktop ||
        player == null ||
        player.videoController == null ||
        player.isDesktopPip ||
        !videoDetailController.hasCurrentPlaybackSource) {
      return;
    }
    if (isFullScreen) await player.triggerFullScreen(status: false);
    if (!mounted || _transferredToMiniPlayer != null) return;

    final route = ModalRoute.of(context);
    final navigator = route?.navigator;
    if (route == null ||
        !route.isCurrent ||
        route.willHandlePopInternally ||
        navigator == null ||
        !navigator.canPop()) {
      return;
    }
    final session = DesktopMiniPlayerSession(
      video: videoDetailController,
      intro: introController,
      reply: videoDetailController.showReply ? _videoReplyController : null,
      detachPageListeners: _detachPlaybackListeners,
      release: () {
        _disposeVideoSession(stopPlayback: true);
        _deleteDesktopControllers();
      },
    );
    if (DesktopMiniPlayerCoordinator.instance.begin(session)) {
      _transferredToMiniPlayer = session;
      player
        ..onLockControl(false)
        ..controls = false;
      // Consecutive playback routes share the same mpv instance. Return to the
      // actual browsing page so an older video cannot take it back immediately.
      navigator.popUntil(
        (previous) =>
            previous.isFirst ||
            (previous != route &&
                previous.settings.name != '/videoV' &&
                previous.settings.name != '/liveRoom'),
      );
    }
  }

  void _onPlayerPop(bool didPop, Object? result) {
    final player = videoDetailController.plPlayerController;
    if (didPop &&
        (!videoDetailController.playbackSession.active ||
            DesktopMiniPlayerCoordinator.instance.owns(player))) {
      return;
    }
    // Commit the last position before releasing ownership. At disposal the
    // shared player may already belong to a different route.
    if (didPop && plPlayerController != null) {
      videoDetailController.makeHeartBeat();
    }
    player.onPopInvokedWithResult(didPop, result);
  }

  // 获取视频资源，初始化播放器
  void videoSourceInit() {
    videoDetailController.queryVideoUrl(autoFullScreenFlag: true);
    if (videoDetailController.autoPlay) {
      plPlayerController = videoDetailController.plPlayerController;
      plPlayerController!
        ..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
    }
  }

  void positionListener(Duration position) {
    if (videoDetailController.hasCurrentPlaybackSource) {
      videoDetailController.playedTime = position;
    }
  }

  void _attachToSyncPlayIfShared() {
    final player = plPlayerController;
    if (player == null ||
        !videoDetailController.hasCurrentPlaybackSource ||
        !videoDetailController.isUgc ||
        videoDetailController.isFileSource ||
        videoDetailController.cid.value <= 0 ||
        !Get.isRegistered<SyncPlayService>()) {
      return;
    }
    final bvid = videoDetailController.bvid;
    final video = SyncPlayVideoRef.fromPlayer(
      bvid: bvid,
      cid: videoDetailController.cid.value,
    );
    Get.find<SyncPlayService>().attachIfShared(
      video: video,
      title: ugcIntroController.videoDetail.value.title ?? video.bvid,
      player: PlPlayerSyncPort(player),
      currentVideoId: () {
        final cid = videoDetailController.cid.value;
        final currentBvid = videoDetailController.bvid;
        return cid > 0 ? '$currentBvid:$cid' : '';
      },
      currentPart: () {
        final cid = videoDetailController.cid.value;
        final pages = ugcIntroController.videoDetail.value.pages;
        if (cid <= 0 || pages == null) return null;
        for (final page in pages) {
          if (page.cid == cid) return page.page;
        }
        return null;
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isResume = state == .resumed;
    final ctr = videoDetailController.plPlayerController..visible = isResume;
    if (isResume) {
      if (!ctr.showDanmaku) {
        introController.startTimer();
        ctr.showDanmaku = true;
      }
    } else if (state == .paused) {
      introController.cancelTimer();
      ctr.showDanmaku = false;
    }
  }

  void _setPlayCallBack() {
    PlPlayerController.setPlayCallBack(
      playCallBack,
      playOwner: (tag: heroTag, type: introController.runtimeType),
      session: videoDetailController.playbackSession,
    );
  }

  Future<void>? playCallBack() {
    if (!isShowing) {
      plPlayerController
        ?..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
    }
    return plPlayerController?.play().then((_) => _attachToSyncPlayIfShared());
  }

  // 播放器状态监听
  Future<void> playerListener(PlayerStatus status) async {
    if (!videoDetailController.hasCurrentPlaybackSource) return;
    final isPlaying = status.isPlaying;
    try {
      if (videoDetailController.scrollCtr.hasClients) {
        if (isPlaying) {
          if (!videoDetailController.isExpanding &&
              videoDetailController.scrollCtr.offset != 0 &&
              !videoDetailController.animationController.isAnimating) {
            videoDetailController.isExpanding = true;
            videoDetailController.animationController.forward(
              from:
                  1 -
                  videoDetailController.scrollCtr.offset /
                      videoDetailController.videoHeight,
            );
          } else {
            videoDetailController.refreshPage();
          }
        } else {
          videoDetailController.refreshPage();
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('handle player status: $e');
    }

    if (status.isCompleted) {
      try {
        if (videoDetailController
                .steinEdgeInfo
                ?.edges
                ?.questions
                ?.firstOrNull
                ?.choices
                ?.isNotEmpty ==
            true) {
          videoDetailController.showSteinEdgeInfo.value = true;
          return;
        }
      } catch (_) {}

      bool exitFlag = true;

      /// 顺序播放 列表循环
      if (shutdownTimerService.isWaiting) {
        shutdownTimerService.handleWaiting();
      } else {
        switch (plPlayerController!.playRepeat) {
          case PlayRepeat.singleCycle:
            exitFlag = false;
            plPlayerController!.play(repeat: true);
          case PlayRepeat.listOrder:
          case PlayRepeat.listCycle:
          case PlayRepeat.autoPlayRelated:
            exitFlag = !introController.nextPlay();
          case PlayRepeat.pause:
        }
      }

      if (exitFlag) {
        if (autoExitFullscreen) {
          plPlayerController!.triggerFullScreen(status: false);
          if (plPlayerController!.controlsLock.value) {
            plPlayerController!.onLockControl(false);
          }
        } else {
          if (plPlayerController!.controlsLock.value &&
              (!Platform.isAndroid || !AndroidHelper.isPipMode)) {
            plPlayerController!.onLockControl(false);
          }
        }
      }
    }
  }

  // 继续播放或重新播放
  void continuePlay() {
    plPlayerController!.play();
  }

  /// 未开启自动播放时触发播放
  Future<void>? handlePlay() {
    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isQuerying) {
        if (kDebugMode) debugPrint('handlePlay: querying');
        return null;
      }
      if (videoDetailController.videoUrl == null ||
          videoDetailController.audioUrl == null) {
        if (kDebugMode) {
          debugPrint('handlePlay: videoUrl/audioUrl not initialized');
        }
        videoDetailController.queryVideoUrl();
        return null;
      }
    }
    final plPlayerController = this.plPlayerController =
        videoDetailController.plPlayerController;
    videoDetailController.autoPlay = true;
    plPlayerController
      ..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
    if (plPlayerController.preInitPlayer &&
        videoDetailController.hasCurrentPlaybackSource) {
      if (plPlayerController.autoEnterFullScreen) {
        plPlayerController.triggerFullScreen();
      }
      return plPlayerController.play().then((_) => _attachToSyncPlayIfShared());
    } else {
      return videoDetailController
          .playerInit(
            autoplay: true,
            autoFullScreenFlag: true,
          )
          .then((_) => _attachToSyncPlayIfShared());
    }
  }

  @override
  void dispose() {
    if (PlatformUtils.isDesktop) {
      videoDetailController.toggleDesktopWideMode = null;
    }
    if (_transferredToMiniPlayer case final session?) {
      introController.cancelTimer();
      // Keep playback callbacks, smart-skip tracking and the same mpv texture
      // alive after this route finishes its exit transition.
      DesktopMiniPlayerCoordinator.instance.sourceDisposed(session);
    } else {
      _disposeVideoSession();
      if (PlatformUtils.isDesktop) _deleteDesktopControllers();
    }
    removeObserverMobile(this);
    super.dispose();
  }

  void _detachPlaybackListeners() {
    plPlayerController
      ?..removeStatusLister(playerListener)
      ..removePositionListener(positionListener);
  }

  void _disposeVideoSession({bool stopPlayback = false}) {
    final player = plPlayerController;
    final belongsToMini =
        player != null &&
        !stopPlayback &&
        DesktopMiniPlayerCoordinator.instance.owns(player);
    if (!belongsToMini &&
        player != null &&
        Get.isRegistered<SyncPlayService>()) {
      Get.find<SyncPlayService>().detachPlayer(player);
    }
    _detachPlaybackListeners();

    Get.delete<HorizontalMemberPageController>(
      tag: videoDetailController.heroTag,
    );

    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isUgc) {
        ugcIntroController
          ..cancelTimer()
          ..videoDetail.close();
      } else {
        pgcIntroController.cancelTimer();
      }
    }

    if (!videoDetailController.removeSafeArea) {
      showSystemBar();
    }

    if (!videoDetailController.plPlayerController.isCloseAll) {
      videoPlayerServiceHandler?.onVideoDetailDispose(heroTag);
      if (player != null) {
        if (!belongsToMini) videoDetailController.makeHeartBeat();
        if (stopPlayback && PlPlayerController.playOwner?.tag == heroTag) {
          unawaited(player.pause());
        }
        player.dispose();
      } else {
        PlPlayerController.updatePlayCount();
      }
    }
  }

  void _deleteDesktopControllers() {
    if (Get.isRegistered<RelatedController>(tag: heroTag)) {
      Get.delete<RelatedController>(tag: heroTag, force: true);
    }
    if (videoDetailController.showReply) {
      Get.delete<VideoReplyController>(tag: heroTag, force: true);
    }
    if (videoDetailController.isFileSource) {
      Get.delete<LocalIntroController>(tag: heroTag, force: true);
    } else if (videoDetailController.isUgc) {
      Get.delete<UgcIntroController>(tag: heroTag, force: true);
    } else {
      Get.delete<PgcIntroController>(tag: heroTag, force: true);
    }
    Get.delete<VideoDetailController>(tag: heroTag, force: true);
  }

  @override
  // 离开当前页面时
  void didPushNext() {
    super.didPushNext();
    isShowing = false;

    removeObserverMobile(this);

    if (Platform.isAndroid && !videoDetailController.setSystemBrightness) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }

    introController.cancelTimer();

    videoDetailController
      ..videoState.value = false
      ..cancelBlockListener()
      ..playerStatus = plPlayerController?.playerStatus
      ..brightness = plPlayerController?.brightness.value;
    if (plPlayerController != null) {
      if (Get.isRegistered<SyncPlayService>()) {
        Get.find<SyncPlayService>().detachPlayer(plPlayerController!);
      }
      videoDetailController.makeHeartBeat();
      plPlayerController!
        ..removeStatusLister(playerListener)
        ..removePositionListener(positionListener)
        ..pause();
    }
  }

  @override
  // 返回当前页面时
  void didPopNext() {
    super.didPopNext();

    final player = videoDetailController.plPlayerController;
    if (player.isCloseAll) {
      return;
    }
    final mini = DesktopMiniPlayerCoordinator.instance;
    if (mini.owns(player)) {
      if (mini.visibleSession == null) return;
      // Returning to another video left open in the navigation stack replaces
      // the mini session the same way opening a fresh video does.
      mini.close();
    }

    isShowing = true;

    addObserverMobile(this);

    plPlayerController?.isLive = false;
    if (videoDetailController.plPlayerController.playerStatus.isPlaying &&
        videoDetailController.playerStatus != PlayerStatus.playing) {
      videoDetailController.plPlayerController.pause();
    }

    _setPlayCallBack();

    introController.startTimer();

    if (mounted &&
        Platform.isAndroid &&
        !videoDetailController.setSystemBrightness) {
      if (videoDetailController.brightness != null) {
        plPlayerController?.brightness.value =
            videoDetailController.brightness!;
        if (videoDetailController.brightness != -1.0) {
          ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
            videoDetailController.brightness!,
          );
        } else {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      } else {
        ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      }
    }

    plPlayerController
      ?..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
    if (videoDetailController.resumePendingRequest()) return;
    if (videoDetailController.autoPlay) {
      videoDetailController
          .playerInit(
            autoplay: videoDetailController.playerStatus?.isPlaying ?? false,
          )
          .then((_) => _attachToSyncPlayIfShared());
    } else if (videoDetailController.plPlayerController.preInitPlayer &&
        !videoDetailController.isQuerying &&
        videoDetailController.videoUrl != null) {
      videoDetailController.playerInit().then(
        (_) => _attachToSyncPlayIfShared(),
      );
    } else {
      _attachToSyncPlayIfShared();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (PlatformUtils.isDesktop) {
      videoDetailController.toggleDesktopWideMode = _toggleDesktopWideMode;
    }
    if (videoDetailController.removeSafeArea) {
      padding = .zero;
    } else {
      padding = MediaQuery.viewPaddingOf(context);
    }

    final size = MediaQuery.sizeOf(context);
    maxWidth = size.width;
    maxHeight = size.height;
    isWindowMode = MaxScreenSize.isWindowMode(
      width: maxWidth * videoDetailController.uiScale,
      height: maxHeight * videoDetailController.uiScale,
    );
    videoDetailController.plPlayerController.screenRatio = maxHeight / maxWidth;

    final shortestSide = size.shortestSide;
    final minVideoHeight = shortestSide / Style.aspectRatio16x9;
    final maxVideoHeight = max(size.longestSide * 0.65, shortestSide);
    videoDetailController
      ..isPortrait = isPortrait = maxHeight >= maxWidth
      ..minVideoHeight = minVideoHeight
      ..maxVideoHeight = maxVideoHeight
      ..videoHeight = videoDetailController.isVertical.value
          ? maxVideoHeight
          : minVideoHeight;

    themeData = videoDetailController.plPlayerController.darkVideoPage
        ? ThemeUtils.darkTheme
        : Theme.of(context);
  }

  bool removeAppBar(bool isFullScreen) =>
      videoDetailController.removeSafeArea ||
      (isWindowMode && isFullScreen && !isPortrait);

  Widget get childWhenDisabled {
    return Obx(
      () {
        final isFullScreen = this.isFullScreen;
        final mobileDetails =
            isPortrait &&
            videoDetailController.isUgc &&
            !videoDetailController.isFileSource;
        final page = Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: removeAppBar(isFullScreen)
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(0),
                  child: Builder(
                    builder: (barContext) {
                      final edge = VideoCoverTint.edge(barContext);
                      return Obx(() {
                        final scrollRatio =
                            videoDetailController.scrollRatio.value;
                        return AppBar(
                          toolbarHeight: 0,
                          elevation: 0,
                          scrolledUnderElevation: 0,
                          surfaceTintColor: Colors.transparent,
                          backgroundColor: isPortrait && scrollRatio > 0
                              ? Color.lerp(
                                  Colors.black,
                                  edge,
                                  scrollRatio,
                                )
                              : Colors.black,
                          systemOverlayStyle: Platform.isAndroid
                              ? SystemUiOverlayStyle(
                                  statusBarIconBrightness:
                                      isPortrait && scrollRatio >= 0.5
                                      ? themeData.brightness.reverse
                                      : .light,
                                  systemNavigationBarIconBrightness:
                                      themeData.brightness.reverse,
                                )
                              : null,
                        );
                      });
                    },
                  ),
                ),
          body: ExtendedNestedScrollView(
            onlyOneScrollInBody: true,
            physics: platformClampingPhysics,
            key: videoDetailController.scrollKey,
            controller: videoDetailController.scrollCtr,
            scrollBehavior: const NoOverscrollIndicator(),
            pinnedHeaderSliverHeightBuilder: () {
              double pinnedHeight = this.isFullScreen || !isPortrait
                  ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
                  : videoDetailController.isExpanding ||
                        videoDetailController.isCollapsing
                  ? videoDetailController.animHeight
                  : videoDetailController.isCollapsing ||
                        (plPlayerController?.playerStatus.isPlaying ?? false)
                  ? videoDetailController.minVideoHeight
                  : kToolbarHeight;
              if (videoDetailController.isExpanding &&
                  videoDetailController.animationController.value == 1) {
                videoDetailController.isExpanding = false;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  videoDetailController.scrollRatio.value = 0;
                  videoDetailController.refreshPage();
                });
              } else if (videoDetailController.isCollapsing &&
                  videoDetailController.animationController.value == 1) {
                videoDetailController.isCollapsing = false;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  videoDetailController.refreshPage();
                });
              }
              return pinnedHeight;
            },
            headerSliverBuilder: (context, innerBoxIsScrolled) {
              final height = isFullScreen || !isPortrait
                  ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
                  : videoDetailController.isExpanding ||
                        videoDetailController.isCollapsing
                  ? videoDetailController.animHeight
                  : videoDetailController.videoHeight;
              return [
                VideoHeader(
                  minExtent: kToolbarHeight,
                  maxExtent: height,
                  minVideoHeight: videoDetailController.minVideoHeight,
                  onScrollRatioChanged: videoDetailController.scrollRatio.call,
                  child: Stack(
                    clipBehavior: .none,
                    children: [
                      SizedBox(
                        width: maxWidth,
                        height: height,
                        child: videoPlayer(width: maxWidth, height: height),
                      ),
                      _buildHeaderOverlay(),
                    ],
                  ),
                ),
              ];
            },
            body: Scaffold(
              key: videoDetailController.childKey,
              resizeToAvoidBottomInset: false,
              backgroundColor: Colors.transparent,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  if (mobileDetails && !isFullScreen)
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 156,
                      child: VideoCoverFade(),
                    ),
                  Column(
                    children: [
                      buildTabBar(
                        onTap: videoDetailController.animToTop,
                        mobile: mobileDetails,
                      ),
                      Expanded(
                        child: tabBarView(
                          controller: videoDetailController.tabCtr,
                          children: [
                            videoIntro(
                              isHorizontal: false,
                              needCtr: false,
                              isNested: true,
                            ),
                            if (videoDetailController.showReply)
                              videoReplyPanel(isNested: true),
                            if (_shouldShowSeasonPanel) seasonPanel,
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
        return VideoCoverTint(
          cover: mobileDetails && !isFullScreen
              ? videoDetailController.cover.value
              : '',
          child: page,
        );
      },
    );
  }

  Widget _buildOverlayToolBar(double scrollRatio) {
    final IconData icon;
    final String playLabel;
    final l10n = context.l10n;
    if (videoDetailController.playedTime == null) {
      icon = Icons.play_arrow_rounded;
      playLabel = l10n.videoPlayNow;
    } else if (plPlayerController!.isCompleted) {
      icon = CustomIcons.replay_rounded;
      playLabel = l10n.videoReplay;
    } else {
      icon = Icons.play_arrow_rounded;
      playLabel = l10n.videoResumePlayback;
    }
    final labelColor = Color.lerp(
      themeData.colorScheme.onSurface,
      themeData.colorScheme.primary,
      .28,
    );
    final playBtn = Row(
      spacing: 2,
      mainAxisSize: .min,
      children: [
        Icon(icon, color: labelColor, size: 21),
        Text(
          playLabel,
          style: TextStyle(color: labelColor, fontWeight: FontWeight.w600),
        ),
      ],
    );
    return VideoCollapsedGlass(
      progress: scrollRatio,
      child: Align(
        alignment: .topCenter,
        child: SizedBox(
          height: kToolbarHeight,
          child: Stack(
            clipBehavior: .none,
            children: [
              Align(
                alignment: .centerLeft,
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    SizedBox(
                      width: 42,
                      height: 34,
                      child: IconButton(
                        tooltip: l10n.commonBack,
                        icon: Icon(
                          FontAwesomeIcons.arrowLeft,
                          size: 15,
                          color: themeData.colorScheme.onSurface,
                        ),
                        onPressed: Get.back,
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      height: 34,
                      child: IconButton(
                        tooltip: l10n.videoBackToHome,
                        icon: Icon(
                          FontAwesomeIcons.house,
                          size: 15,
                          color: themeData.colorScheme.onSurface,
                        ),
                        onPressed:
                            videoDetailController.plPlayerController.onCloseAll,
                      ),
                    ),
                  ],
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 86),
                  child: FittedBox(fit: BoxFit.scaleDown, child: playBtn),
                ),
              ),
              Align(
                alignment: .centerRight,
                child: videoDetailController.playedTime == null
                    ? _moreBtn(themeData.colorScheme.onSurface)
                    : SizedBox(
                        width: 42,
                        height: 34,
                        child: IconButton(
                          tooltip: l10n.playerMoreSettings,
                          style: const ButtonStyle(
                            padding: WidgetStatePropertyAll(EdgeInsets.zero),
                          ),
                          onPressed: () =>
                              (videoDetailController.headerCtrKey.currentState
                                      as HeaderControlState?)
                                  ?.showSettingSheet(),
                          icon: Icon(
                            Icons.more_vert_outlined,
                            size: 19,
                            color: themeData.colorScheme.onSurface,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // The poster and the player surface both overscan by one logical pixel.
  // The collapsed glass must cover that strip on high-density displays too.
  static const _posterBleed = 1.0;

  Widget _buildHeaderOverlay() {
    return Obx(
      () {
        final scrollRatio = videoDetailController.scrollRatio.value;
        if (scrollRatio == 0) {
          return const SizedBox.shrink();
        }
        return Positioned.fill(
          bottom: -_posterBleed,
          child: GestureDetector(
            onTap: () {
              if (!videoDetailController.isFileSource) {
                if (videoDetailController.isQuerying) {
                  if (kDebugMode) {
                    debugPrint('handlePlay: querying');
                  }
                  return;
                }
                if (videoDetailController.videoUrl == null ||
                    videoDetailController.audioUrl == null) {
                  if (kDebugMode) {
                    debugPrint('handlePlay: videoUrl/audioUrl not initialized');
                  }
                  videoDetailController.queryVideoUrl();
                  return;
                }
              }
              if (plPlayerController == null ||
                  videoDetailController.playedTime == null) {
                handlePlay();
              } else {
                plPlayerController!.onDoubleTapCenter();
              }
            },
            behavior: .opaque,
            child: _buildOverlayToolBar(scrollRatio),
          ),
        );
      },
    );
  }

  Widget get childWhenDisabledLandscape => Obx(
    () {
      final isFullScreen = this.isFullScreen;
      return Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: removeAppBar(isFullScreen)
            ? null
            : AppBar(backgroundColor: Colors.black, toolbarHeight: 0),
        body: Padding(
          padding: isFullScreen
              ? EdgeInsets.zero
              : padding.copyWith(top: 0, bottom: 0),
          child: childWhenDisabledLandscapeInner(isFullScreen),
        ),
      );
    },
  );

  Widget childSplit(double ratio) {
    final double videoHeight = maxHeight - padding.vertical;
    final double width = videoHeight * ratio;
    final videoWidth = isFullScreen ? maxWidth : width;
    final introWidth = maxWidth - width - padding.horizontal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: videoWidth,
          height: videoHeight,
          child: videoPlayer(
            width: videoWidth,
            height: videoHeight,
          ),
        ),
        Offstage(
          offstage: isFullScreen,
          child: SizedBox(
            width: introWidth,
            height: maxHeight - padding.top,
            child: Scaffold(
              key: videoDetailController.childKey,
              resizeToAvoidBottomInset: false,
              backgroundColor: Colors.transparent,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildTabBar(),
                  Expanded(
                    child: tabBarView(
                      controller: videoDetailController.tabCtr,
                      children: [
                        videoIntro(
                          width: introWidth,
                          height: maxHeight,
                        ),
                        if (videoDetailController.showReply) videoReplyPanel(),
                        if (_shouldShowSeasonPanel) seasonPanel,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget childWhenDisabledLandscapeInner(bool isFullScreen) {
    if (enableVerticalExpand) {
      return Obx(() {
        if (videoDetailController.isVertical.value && !isPortrait) {
          final double videoHeight = maxHeight - padding.vertical;
          final double width = videoHeight / Style.aspectRatio16x9;
          final videoWidth = isFullScreen ? maxWidth : width;
          final introWidth = (maxWidth - padding.horizontal - width) / 2;
          final introHeight = maxHeight - padding.top;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Offstage(
                offstage: isFullScreen,
                child: SizedBox(
                  width: introWidth,
                  height: introHeight,
                  child: videoIntro(
                    width: introWidth,
                    height: introHeight,
                  ),
                ),
              ),
              SizedBox(
                width: videoWidth,
                height: videoHeight,
                child: videoPlayer(
                  width: videoWidth,
                  height: videoHeight,
                ),
              ),
              Offstage(
                offstage: isFullScreen,
                child: SizedBox(
                  width: introWidth,
                  height: introHeight,
                  child: Scaffold(
                    key: videoDetailController.childKey,
                    resizeToAvoidBottomInset: false,
                    backgroundColor: Colors.transparent,
                    body: Column(
                      children: [
                        buildTabBar(showIntro: false),
                        Expanded(
                          child: tabBarView(
                            controller: videoDetailController.tabCtr,
                            children: [
                              if (videoDetailController.showReply)
                                videoReplyPanel(),
                              if (_shouldShowSeasonPanel) seasonPanel,
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return _childWhenDisabledLandscapeInner(isFullScreen);
      });
    }
    return _childWhenDisabledLandscapeInner(isFullScreen);
  }

  Widget _childWhenDisabledLandscapeInner(bool isFullScreen) {
    double width =
        clampDouble(maxHeight / maxWidth * 1.08, 0.5, 0.7) * maxWidth;
    if (maxWidth >= 560) {
      width = maxWidth - clampDouble(maxWidth - width, 280, 425);
    }
    final videoWidth = isFullScreen ? maxWidth : width;
    final double height = width / Style.aspectRatio16x9;
    final videoHeight = isFullScreen
        ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
        : height;
    if (height > maxHeight) {
      return childSplit(Style.aspectRatio16x9);
    }
    final introHeight = maxHeight - height - padding.top;
    final showIntro =
        videoDetailController.isUgc && videoDetailController.showRelatedVideo;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: videoWidth,
              height: videoHeight,
              child: videoPlayer(
                width: videoWidth,
                height: videoHeight,
              ),
            ),
            if (!videoDetailController.isFileSource)
              Offstage(
                offstage: isFullScreen,
                child: SizedBox(
                  width: width,
                  height: introHeight,
                  child: videoIntro(
                    width: width,
                    height: introHeight,
                    needRelated: false,
                    needCtr: false,
                  ),
                ),
              ),
          ],
        ),
        Offstage(
          offstage: isFullScreen,
          child: SizedBox(
            width: maxWidth - width - padding.horizontal,
            height: maxHeight - padding.top,
            child: Scaffold(
              key: videoDetailController.childKey,
              resizeToAvoidBottomInset: false,
              backgroundColor: Colors.transparent,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildTabBar(
                    introText: context.l10n.videoRelatedVideos,
                    showIntro: videoDetailController.isFileSource
                        ? true
                        : showIntro,
                  ),
                  Expanded(
                    child: tabBarView(
                      controller: videoDetailController.tabCtr,
                      children: [
                        if (videoDetailController.isFileSource)
                          localIntroPanel()
                        else if (showIntro)
                          KeepAliveWrapper(
                            child: CustomScrollView(
                              key: const PageStorageKey(CommonIntroController),
                              controller:
                                  videoDetailController.effectiveIntroScrollCtr,
                              slivers: [
                                RelatedVideoPanel(
                                  key: videoRelatedKey,
                                  heroTag: heroTag,
                                ),
                              ],
                            ),
                          ),
                        if (videoDetailController.showReply) videoReplyPanel(),
                        if (_shouldShowSeasonPanel) seasonPanel,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget get childWhenDisabledAlmostSquare => Obx(() {
    final isFullScreen = this.isFullScreen;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: removeAppBar(isFullScreen)
          ? null
          : AppBar(backgroundColor: Colors.black, toolbarHeight: 0),
      body: Padding(
        padding: isFullScreen
            ? EdgeInsets.zero
            : padding.copyWith(top: 0, bottom: 0),
        child: childWhenDisabledAlmostSquareInner(isFullScreen),
      ),
    );
  });

  Widget childWhenDisabledAlmostSquareInner(bool isFullScreen) {
    if (enableVerticalExpand) {
      return Obx(
        () {
          if (videoDetailController.isVertical.value && !isPortrait) {
            return childSplit(9 / 16);
          }

          return _childWhenDisabledAlmostSquareInner(isFullScreen);
        },
      );
    }

    return _childWhenDisabledAlmostSquareInner(isFullScreen);
  }

  Widget _childWhenDisabledAlmostSquareInner(bool isFullScreen) {
    final shouldShowSeasonPanel = _shouldShowSeasonPanel;
    final double height = maxHeight / 2.5;
    final videoHeight = isFullScreen
        ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
        : height;
    final bottomHeight = maxHeight - height - padding.top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: maxWidth,
          height: videoHeight,
          child: videoPlayer(
            width: maxWidth,
            height: videoHeight,
          ),
        ),
        Offstage(
          offstage: isFullScreen,
          child: SizedBox(
            width: maxWidth - padding.horizontal,
            height: bottomHeight,
            child: Scaffold(
              key: videoDetailController.childKey,
              resizeToAvoidBottomInset: false,
              backgroundColor: Colors.transparent,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildTabBar(needIndicator: false),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: videoIntro(
                            width: () {
                              double flex = 1;
                              if (videoDetailController.showReply) flex++;
                              if (shouldShowSeasonPanel) flex++;
                              return maxWidth / flex;
                            }(),
                            height: bottomHeight,
                          ),
                        ),
                        if (videoDetailController.showReply)
                          Expanded(child: videoReplyPanel()),
                        if (shouldShowSeasonPanel) Expanded(child: seasonPanel),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget get manualPlayerWidget => Obx(() {
    if (!videoDetailController.autoPlay) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AppBar(
              primary: false,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: Colors.white,
              backgroundColor: Colors.transparent,
              automaticallyImplyLeading: false,
              title: Row(
                children: [
                  SizedBox(
                    width: 42,
                    height: 34,
                    child: IconButton(
                      tooltip: context.l10n.commonBack,
                      icon: const Icon(
                        FontAwesomeIcons.arrowLeft,
                        size: 15,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            blurRadius: 1.5,
                            color: Colors.black,
                          ),
                        ],
                      ),
                      onPressed: Get.back,
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    height: 34,
                    child: IconButton(
                      tooltip: context.l10n.videoBackToHome,
                      icon: const Icon(
                        FontAwesomeIcons.house,
                        size: 15,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            blurRadius: 1.5,
                            color: Colors.black,
                          ),
                        ],
                      ),
                      onPressed:
                          videoDetailController.plPlayerController.onCloseAll,
                    ),
                  ),
                ],
              ),
              actions: [
                _moreBtn(
                  Colors.white,
                  shadows: const [
                    Shadow(
                      blurRadius: 1.5,
                      color: Colors.black,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            bottom: 10,
            child: IconButton(
              tooltip: context.l10n.playerPlay,
              onPressed: handlePlay,
              icon: const PlayIcon(),
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  });

  Widget _moreBtn(Color color, {List<Shadow>? shadows}) => glassPopupButton(
    icon: Icon(
      size: 22,
      Icons.more_vert,
      color: color,
      shadows: shadows,
    ),
    itemBuilder: (BuildContext context) {
      final l10n = context.l10n;
      return <PopupMenuEntry>[
        PopupMenuItem(
          onTap: introController.viewLater,
          child: Text(l10n.mineWatchLater),
        ),
        if (videoDetailController.epId == null)
          PopupMenuItem(
            onTap: () => videoDetailController.showNoteList(context),
            child: Text(l10n.videoViewNotes),
          ),
        if (!videoDetailController.isFileSource)
          PopupMenuItem(
            onTap: () => videoDetailController.onDownload(this.context),
            child: Text(l10n.videoDownload),
          ),
        if (videoDetailController.cover.value.isNotEmpty)
          PopupMenuItem(
            onTap: () =>
                ImageUtils.downloadImg([videoDetailController.cover.value]),
            child: Text(l10n.videoSaveCover),
          ),
        if (!videoDetailController.isFileSource && videoDetailController.isUgc)
          PopupMenuItem(
            onTap: videoDetailController.toAudioPage,
            child: Text(l10n.videoListenToAudio),
          ),
        PopupMenuItem(
          onTap: () {
            if (!Accounts.main.isLogin) {
              SmartDialog.showToast(l10n.accountPleaseSignIn);
            } else {
              PageUtils.reportVideo(videoDetailController.aid);
            }
          },
          child: Text(l10n.commonReport),
        ),
      ];
    },
  );

  Widget plPlayer({
    required double width,
    required double height,
    bool isPipMode = false,
  }) => popScope(
    key: videoDetailController.videoPlayerKey,
    useLocalRoute: PlatformUtils.isDesktop,
    canPop:
        !PlatformUtils.isDesktop &&
        !isFullScreen &&
        !videoDetailController.plPlayerController.isDesktopPip &&
        (videoDetailController.horizontalScreen || isPortrait),
    onPopInvokedWithResult: _onPlaybackBack,
    child: Obx(
      () =>
          !videoDetailController.videoState.value ||
              !videoDetailController.autoPlay ||
              plPlayerController?.videoController == null
          ? const SizedBox.shrink()
          : PLVideoPlayer(
              maxWidth: width,
              maxHeight: height,
              plPlayerController: plPlayerController!,
              videoDetailController: videoDetailController,
              introController: introController,
              headerControl: HeaderControl(
                key: videoDetailController.headerCtrKey,
                isPortrait: isPortrait,
                controller: videoDetailController.plPlayerController,
                videoDetailCtr: videoDetailController,
                heroTag: heroTag,
                desktopChrome: PlatformUtils.isDesktop,
              ),
              danmuWidget: isPipMode && pipNoDanmaku
                  ? null
                  : Obx(
                      () => PlDanmaku(
                        key: ValueKey(videoDetailController.cid.value),
                        isPipMode: isPipMode,
                        cid: videoDetailController.cid.value,
                        playerController: plPlayerController!,
                        isFullScreen: plPlayerController!.isFullScreen.value,
                        isFileSource: videoDetailController.isFileSource,
                        size: Size(width, height),
                      ),
                    ),
              showEpisodes: showEpisodes,
              showViewPoints: showViewPoints,
              onMinimize: PlatformUtils.isDesktop
                  ? _minimizeToDesktopPlayer
                  : null,
            ),
    ),
  );

  late ThemeData themeData;
  late bool isPortrait;
  late double maxWidth;
  late double maxHeight;
  bool isWindowMode = false;
  late EdgeInsets padding;

  void _onPlaybackBack(bool didPop, Object? result) {
    final player = videoDetailController.plPlayerController;
    if (PlatformUtils.isDesktop && !didPop) {
      if (isPlayerEditingText()) {
        FocusManager.instance.primaryFocus?.unfocus();
        return;
      }
      if (!player.controlsLock.value &&
          !player.isDesktopPip &&
          !player.isFullScreen.value &&
          _handleDesktopEscape()) {
        return;
      }
    }
    _onPlayerPop(didPop, result);
  }

  bool get _desktopSidebarVisible => _canSplitDesktopPlayback
      ? !videoDetailController.desktopWideMode.value
      : _desktopNarrowSidebarOpen;

  void _toggleDesktopWideMode() {
    if (!mounted ||
        isFullScreen ||
        videoDetailController.plPlayerController.isDesktopPip) {
      return;
    }
    if (_canSplitDesktopPlayback) {
      videoDetailController.desktopWideMode.toggle();
    } else {
      setState(() => _desktopNarrowSidebarOpen = !_desktopNarrowSidebarOpen);
    }
  }

  void _closeDesktopSidebar() {
    if (_canSplitDesktopPlayback) {
      videoDetailController.desktopWideMode.value = true;
    } else if (_desktopNarrowSidebarOpen) {
      setState(() => _desktopNarrowSidebarOpen = false);
    }
  }

  bool _handleDesktopEscape() {
    if (_desktopSidebarVisible &&
        (_desktopSidebarKey.currentState?.tryPopThread() ?? false)) {
      return true;
    }
    if (!_canSplitDesktopPlayback && _desktopNarrowSidebarOpen) {
      _closeDesktopSidebar();
      return true;
    }
    if (_canSplitDesktopPlayback &&
        videoDetailController.desktopWideMode.value) {
      videoDetailController.desktopWideMode.value = false;
      return true;
    }
    return false;
  }

  Widget _buildDesktopChrome(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      child: Row(
        children: [
          if (DesktopChrome.sideBarTopInset > 0) const SizedBox(width: 84),
          const SizedBox(width: 4),
          IconButton(
            onPressed: () => _onPlaybackBack(false, null),
            visualDensity: VisualDensity.compact,
            tooltip: context.l10n.commonBack,
            icon: const Icon(Icons.arrow_back_rounded, size: 19),
          ),
          Expanded(
            child: DragToMoveArea(
              child: SizedBox.expand(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Obx(
                    () => Text(
                      introController.videoDetail.value.title ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!_desktopSidebarVisible)
            IconButton(
              onPressed: _toggleDesktopWideMode,
              visualDensity: VisualDensity.compact,
              tooltip: context.l10n.videoComments,
              icon: const Icon(Icons.view_sidebar_outlined, size: 19),
            ),
          if (DesktopChrome.showWindowsCaption)
            SizedBox(
              width: DesktopChrome.windowsCaptionWidth,
              height: 32,
              child: WindowCaption(
                backgroundColor: colors.surface,
                brightness: theme.brightness,
              ),
            )
          else
            const SizedBox(width: 5),
        ],
      ),
    );
  }

  Widget get _desktopPlaybackPage => Obx(() {
    final player = videoDetailController.plPlayerController;
    final fullscreen = player.isFullScreen.value || player.isDesktopPip;
    final preferTall =
        videoDetailController.isVertical.value && enableVerticalExpand;
    final showSidebar = !videoDetailController.desktopWideMode.value;
    return Scaffold(
      key: videoDetailController.childKey,
      resizeToAvoidBottomInset: false,
      backgroundColor: fullscreen ? Colors.black : null,
      body: StreamBuilder(
        stream: GStorage.setting.watch(
          key: SettingBoxKey.showDesktopDanmakuBar,
        ),
        builder: (context, _) => DesktopPlaybackLayout(
          fullscreen: fullscreen,
          preferTallVideo: preferTall,
          showSidebar: showSidebar,
          narrowSidebarOpen: _desktopNarrowSidebarOpen,
          onCloseNarrowSidebar: _closeDesktopSidebar,
          initialSidebarWidth:
              (GStorage.setting.get(
                SettingBoxKey.desktopPlaybackSidebarWidth,
              ) as num?)?.toDouble() ??
              DesktopPlaybackLayout.defaultSidebarWidth,
          onSaveSidebarWidth: (width) => unawaited(
            GStorage.setting.put(
              SettingBoxKey.desktopPlaybackSidebarWidth,
              width,
            ),
          ),
          player: (width, height) => videoPlayer(
            width: width,
            height: height,
            isPipMode: player.isDesktopPip,
          ),
          chrome: _buildDesktopChrome(context),
          danmakuBar:
              !videoDetailController.isFileSource && Pref.showDesktopDanmakuBar
              ? DesktopDanmakuBar(
                  key: _desktopDanmakuKey,
                  controller: videoDetailController,
                  onOpenSettings: () =>
                      (videoDetailController.headerCtrKey.currentState
                              as HeaderControlState?)
                          ?.showSetDanmaku(),
                )
              : null,
          details: videoDetailController.isFileSource
              ? _buildDesktopLocalDetails(context)
              : LayoutBuilder(
                  builder: (context, constraints) => videoIntro(
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                    isHorizontal: true,
                    needRelated: false,
                    needCtr: false,
                    desktop: true,
                  ),
                ),
          sidebar: DesktopPlaybackSidebar(
            key: _desktopSidebarKey,
            controller: videoDetailController,
            introController: introController,
            onClose: _closeDesktopSidebar,
            localPanel: videoDetailController.isFileSource
                ? localIntroPanel()
                : null,
          ),
        ),
      ),
    );
  });

  Widget _buildDesktopLocalDetails(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Obx(() {
        final ids = videoDetailController.activeVideoIds;
        return Column(
          crossAxisAlignment: .start,
          spacing: 6,
          children: [
            Text(
              introController.videoDetail.value.title ?? '',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            DesktopVideoMetadata(
              bvid: ids.bvid,
              aid: ids.aid,
              statistics: Text(
                context.l10n.videoOfflineVideo,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (PlatformUtils.isDesktop) {
      child = _desktopPlaybackPage;
    } else if (videoDetailController.plPlayerController.isPipMode) {
      child = plPlayer(width: maxWidth, height: maxHeight, isPipMode: true);
    } else if (!videoDetailController.horizontalScreen) {
      child = childWhenDisabled;
    } else if (maxWidth / maxHeight >= kScreenRatio) {
      child = childWhenDisabledLandscape;
    } else if (maxWidth / Style.aspectRatio16x9 < 0.4 * maxHeight) {
      child = childWhenDisabled;
    } else {
      child = childWhenDisabledAlmostSquare;
    }
    if (videoDetailController.plPlayerController.keyboardControl) {
      child = PlayerFocus(
        plPlayerController: videoDetailController.plPlayerController,
        introController: introController,
        onSendDanmaku: videoDetailController.showShootDanmakuSheet,
        onRefresh: videoDetailController.isFileSource
            ? null
            : videoDetailController.refreshPlayback,
        canPlay: () {
          if (videoDetailController.autoPlay) {
            return videoDetailController.hasCurrentPlaybackSource;
          }
          handlePlay();
          return false;
        },
        onSkipSegment: videoDetailController.onSkipSegment,
        onToggleWideMode: videoDetailController.toggleDesktopWideMode,
        onFocusDanmaku: () =>
            _desktopDanmakuKey.currentState?.focusInput() ?? false,
        child: child,
      );
    }
    return videoDetailController.plPlayerController.darkVideoPage
        ? Theme(data: themeData, child: child)
        : child;
  }

  Widget buildTabBar({
    bool mobile = false,
    bool needIndicator = true,
    String? introText,
    bool showIntro = true,
    VoidCallback? onTap,
  }) {
    final l10n = context.l10n;
    final tabs = <({VideoDetailTabType type, String label})>[
      if (showIntro)
        (
          type: VideoDetailTabType.introduction,
          label: videoDetailController.isFileSource
              ? l10n.videoOfflineVideo
              : introText ?? l10n.videoDescription,
        ),
      if (videoDetailController.showReply)
        (type: VideoDetailTabType.comments, label: l10n.videoComments),
      if (_shouldShowSeasonPanel)
        (type: VideoDetailTabType.playlist, label: l10n.videoPlaylist),
    ];
    final tabDuration = mobile ? MobilePageRoute.tabDuration(context) : null;
    if (videoDetailController.tabCtr.length != tabs.length ||
        (mobile &&
            videoDetailController.tabCtr.animationDuration != tabDuration)) {
      final oldIndex = videoDetailController.tabCtr.index;
      videoDetailController.tabCtr.dispose();
      videoDetailController.tabCtr = TabController(
        vsync: videoDetailController,
        length: tabs.length,
        animationDuration: tabDuration,
        initialIndex: tabs.isEmpty ? 0 : oldIndex.clamp(0, tabs.length - 1),
      );
    }

    List<Widget> actions() => [
      SizedBox(
        height: mobile ? 44 : 32,
        width: mobile ? 68 : null,
        child: TextButton(
          style: const ButtonStyle(
            padding: WidgetStatePropertyAll(.zero),
          ),
          onPressed: videoDetailController.showShootDanmakuSheet,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              l10n.videoSendDanmaku,
              style: TextStyle(
                fontSize: 12,
                color: themeData.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
      SizedBox.square(
        dimension: mobile ? 44 : 38,
        child: Obx(
          () {
            final ctr = videoDetailController.plPlayerController;
            final enableShowDanmaku = ctr.enableShowDanmaku.value;
            return IconButton(
              onPressed: () {
                final newVal = !enableShowDanmaku;
                ctr.enableShowDanmaku.value = newVal;
                if (!ctr.tempPlayerConf) {
                  GStorage.setting.put(
                    SettingBoxKey.enableShowDanmaku,
                    newVal,
                  );
                }
              },
              icon: Icon(
                size: 22,
                enableShowDanmaku ? CustomIcons.dm_on : CustomIcons.dm_off,
                color: enableShowDanmaku
                    ? themeData.colorScheme.secondary
                    : themeData.colorScheme.outline,
              ),
            );
          },
        ),
      ),
    ];

    if (mobile) {
      return MobileVideoTabs(
        controller: videoDetailController.tabCtr,
        onTap: (_) {
          if (!videoDetailController.tabCtr.indexIsChanging) onTap?.call();
        },
        labels: [
          for (final tab in tabs)
            if (tab.type == VideoDetailTabType.comments)
              Obx(() {
                final count = _videoReplyController.count.value;
                return Text(
                  count == -1
                      ? l10n.videoComments
                      : l10n.videoCommentsCount(NumUtils.numFormat(count)),
                );
              })
            else
              Text(tab.label),
        ],
        actions: actions(),
      );
    }

    Widget tabBar() {
      final flag = !needIndicator || tabs.length == 1;
      return TabBar(
        padding: .zero,
        dividerHeight: 0,
        labelPadding: .zero,
        dividerColor: Colors.transparent,
        controller: videoDetailController.tabCtr,
        indicator: flag ? const BoxDecoration() : null,
        labelColor: flag ? themeData.colorScheme.onSurface : null,
        labelStyle:
            TabBarTheme.of(context).labelStyle?.copyWith(fontSize: 13) ??
            const TextStyle(fontSize: 13),
        onTap: (value) {
          void animToTop() {
            if (onTap != null) {
              onTap();
              return;
            }
            switch (tabs[value].type) {
              case VideoDetailTabType.introduction:
                videoDetailController.introScrollCtr?.animToTop();
              case VideoDetailTabType.comments:
                _videoReplyController.animateToTop();
              case VideoDetailTabType.playlist:
                break;
            }
          }

          if (flag) {
            animToTop();
          } else if (!videoDetailController.tabCtr.indexIsChanging) {
            animToTop();
          }
        },
        tabs: tabs.map((tab) {
          if (tab.type == VideoDetailTabType.comments) {
            return Obx(() {
              final count = _videoReplyController.count.value;
              return Tab(
                child: Text(
                  count == -1
                      ? l10n.videoComments
                      : l10n.videoCommentsCount(NumUtils.numFormat(count)),
                  softWrap: false,
                  overflow: .visible,
                ),
              );
            });
          } else {
            return Tab(
              child: Text(tab.label, softWrap: false, overflow: .visible),
            );
          }
        }).toList(),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: themeData.dividerColor.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: SizedBox(
        height: 45,
        child: Row(
          children: [
            if (tabs.isEmpty)
              const Spacer()
            else
              Expanded(
                child: Align(
                  alignment: .centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 96.0 * tabs.length),
                    child: tabBar(),
                  ),
                ),
              ),
            ...actions(),
            const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }

  Widget videoPlayer({
    required double width,
    required double height,
    bool isPipMode = false,
  }) {
    final isFullScreen = this.isFullScreen;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(child: ColoredBox(color: Colors.black)),

        plPlayer(width: width, height: height, isPipMode: isPipMode),

        Obx(() {
          if (!videoDetailController.autoPlay) {
            return Positioned.fill(
              bottom: -_posterBleed,
              child: GestureDetector(
                onTap: handlePlay,
                behavior: .opaque,
                child: Obx(
                  () => NetworkImgLayer(
                    type: .emote,
                    quality: 60,
                    src: videoDetailController.cover.value,
                    width: width,
                    height: height,
                    cacheWidth: true,
                    getPlaceHolder: () => const Center(
                      child: GlassMotion.dots(),
                    ),
                  ),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        }),
        manualPlayerWidget,
        if (!isFullScreen && !isPipMode && _coverFlight != null)
          _coverFlight.playerAnchor,

        if (videoDetailController.plPlayerController.enableBlock ||
            videoDetailController.continuePlayingPart)
          Positioned(
            left: 16,
            bottom: isFullScreen ? max(75, maxHeight * 0.25) : 75,
            width: MediaQuery.textScalerOf(context).scale(120),
            child: AnimatedList(
              padding: EdgeInsets.zero,
              key: videoDetailController.listKey,
              reverse: true,
              shrinkWrap: true,
              initialItemCount: videoDetailController.listData.length,
              itemBuilder: (context, index, animation) {
                return videoDetailController.buildItem(
                  videoDetailController.listData[index],
                  animation,
                );
              },
            ),
          ),

        // for debug
        // Positioned(
        //   right: 16,
        //   bottom: 75,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       videoDetailController.onAddItem(
        //         SegmentModel(
        //           UUID: '',
        //           segmentType:
        //               SegmentType.values[Utils.random.nextInt(
        //                 SegmentType.values.length,
        //               )],
        //           segment: Pair(first: 0, second: 0),
        //           skipType: SkipType.alwaysSkip,
        //         ),
        //       );
        //     },
        //     child: const Text('skip'),
        //   ),
        // ),
        // Positioned(
        //   right: 16,
        //   bottom: 120,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       videoDetailController.onAddItem(2);
        //     },
        //     child: const Text('index'),
        //   ),
        // ),
        Obx(
          () {
            if (videoDetailController.showSteinEdgeInfo.value) {
              try {
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: 16,
                      right: 16,
                      bottom: plPlayerController?.showControls.value == true
                          ? 75
                          : 16,
                    ),
                    child: Wrap(
                      spacing: 25,
                      runSpacing: 10,
                      children: videoDetailController
                          .steinEdgeInfo!
                          .edges!
                          .questions!
                          .first
                          .choices!
                          .map((item) {
                            return FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                shape: const RoundedRectangleBorder(
                                  borderRadius: .all(.circular(6)),
                                ),
                                backgroundColor: themeData
                                    .colorScheme
                                    .secondaryContainer
                                    .withValues(alpha: 0.8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                  vertical: 10,
                                ),
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                ugcIntroController.onChangeEpisode(
                                  item,
                                  isStein: true,
                                );
                                videoDetailController.getSteinEdgeInfo(item.id);
                              },
                              child: Text(item.option!),
                            );
                          })
                          .toList(),
                    ),
                  ),
                );
              } catch (e) {
                if (kDebugMode) debugPrint('build stein edges: $e');
                return const SizedBox.shrink();
              }
            }
            return const SizedBox.shrink();
          },
        ),
      ],
    );
  }

  Widget localIntroPanel({
    bool needCtr = true,
  }) {
    return CustomScrollView(
      controller: needCtr
          ? videoDetailController.effectiveIntroScrollCtr
          : null,
      physics: !needCtr ? platformAlwaysClampingPhysics : null,
      key: const PageStorageKey(CommonIntroController),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(top: 7, bottom: padding.bottom + 100),
          sliver: LocalIntroPanel(
            key: videoRelatedKey,
            heroTag: heroTag,
          ),
        ),
      ],
    );
  }

  Widget videoIntro({
    double? width,
    double? height,
    bool? isHorizontal,
    bool needRelated = true,
    bool needCtr = true,
    bool isNested = false,
    bool desktop = false,
  }) {
    if (videoDetailController.isFileSource) {
      return localIntroPanel(needCtr: needCtr);
    }
    Widget introPanel() {
      Widget child = CustomScrollView(
        key: const PageStorageKey(CommonIntroController),
        controller: needCtr
            ? videoDetailController.effectiveIntroScrollCtr
            : null,
        physics: !needCtr ? platformAlwaysClampingPhysics : null,
        slivers: [
          if (videoDetailController.isUgc) ...[
            UgcIntroPanel(
              key: videoIntroKey,
              heroTag: heroTag,
              showAiBottomSheet: showAiBottomSheet,
              showEpisodes: showEpisodes,
              onShowMemberPage: onShowMemberPage,
              isPortrait: isPortrait,
              isHorizontal: isHorizontal ?? width! / height! >= kScreenRatio,
              desktop: desktop,
            ),
            if (needRelated && videoDetailController.showRelatedVideo) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(
                    top: Style.safeSpace,
                  ),
                  child: Divider(
                    height: 1,
                    indent: 12,
                    endIndent: 12,
                    color: themeData.colorScheme.outline.withValues(
                      alpha: 0.08,
                    ),
                  ),
                ),
              ),
              RelatedVideoPanel(
                key: videoRelatedKey,
                heroTag: heroTag,
                mobile: !desktop && isPortrait && PlatformUtils.isMobile,
              ),
            ],
          ] else
            PgcIntroPage(
              key: videoIntroKey,
              heroTag: heroTag,
              showEpisodes: showEpisodes,
              showIntroDetail: showIntroDetail,
              maxWidth: width ?? maxWidth,
              isPortrait: isPortrait,
              desktop: desktop,
            ),
          SliverToBoxAdapter(
            child: SizedBox(
              height:
                  (videoDetailController.isPlayAll && !isPortrait
                      ? 80
                      : Style.safeSpace) +
                  padding.bottom,
            ),
          ),
        ],
      );
      if (isNested) {
        child = ExtendedVisibilityDetector(
          uniqueKey: const Key('intro-panel'),
          child: child,
        );
      }
      return KeepAliveWrapper(child: child);
    }

    if (videoDetailController.isPlayAll) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          introPanel(),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12 + padding.bottom,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => videoDetailController.showMediaListPanel(context),
                borderRadius: const BorderRadius.all(Radius.circular(14)),
                child: Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: themeData.colorScheme.secondaryContainer.withValues(
                      alpha: 0.95,
                    ),
                    borderRadius: const BorderRadius.all(Radius.circular(14)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.playlist_play, size: 24),
                      const SizedBox(width: 10),
                      Text(
                        videoDetailController.watchLaterTitle,
                        style: TextStyle(
                          color: themeData.colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.keyboard_arrow_up_rounded, size: 26),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return introPanel();
  }

  Widget get seasonPanel {
    if (videoDetailController.isUgc) return ugcSeasonPanel;
    return pgcSeasonPanel;
  }

  Widget get pgcSeasonPanel {
    Widget child = EpisodePanel(
      type: .pgc,
      isSidePanel: true,
      enableSlide: false,
      introController: introController,
    );
    if (pgcIntroController.pgcItem.hasSeasons) {
      child = Column(
        children: [
          Padding(
            padding: const .only(left: 12, top: 8, right: 12),
            child: Builder(
              builder: (context) {
                return pgc.SeasonPanel(
                  pgcController: pgcIntroController,
                  onSeasonChanged: () {
                    if (context.mounted) (context as Element).markNeedsBuild();
                    final introState = videoIntroKey.currentState;
                    if (introState != null && introState.mounted) {
                      introState.setState(() {});
                    }
                  },
                );
              },
            ),
          ),
          Expanded(child: child),
        ],
      );
    }
    return KeepAliveWrapper(child: child);
  }

  Widget get ugcSeasonPanel {
    final videoDetail = ugcIntroController.videoDetail.rawValue;
    return KeepAliveWrapper(
      child: Column(
        children: [
          if (videoDetail.hasParts)
            if (videoDetail.ugcSeason != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: PagePanel(
                  showList: false,
                  showEpisodes: showEpisodes,
                  ugcIntroController: ugcIntroController,
                ),
              )
            else
              Expanded(
                child: EpisodePanel(
                  type: .part,
                  isSidePanel: true,
                  enableSlide: false,
                  onReverse: () => onReversePlay(isSeason: false),
                  introController: introController,
                ),
              ),
          if (videoDetail.ugcSeason != null) ...[
            if (videoDetail.hasParts) ...[
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: themeData.colorScheme.outline.withValues(alpha: 0.1),
              ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ugc.SeasonPanel(
                canTap: false,
                showEpisodes: showEpisodes,
                ugcIntroController: ugcIntroController,
              ),
            ),
            Expanded(
              child: EpisodePanel(
                type: .season,
                isSidePanel: true,
                enableSlide: false,
                onReverse: () => onReversePlay(isSeason: true),
                introController: introController,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget videoReplyPanel({bool isNested = false}) => VideoReplyPanel(
    key: videoReplyPanelKey,
    isNested: isNested,
    heroTag: heroTag,
  );

  // ai总结
  void showAiBottomSheet() {
    videoDetailController.childKey.currentState?.showBottomSheet(
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(),
      (context) =>
          AiConclusionPanel(item: ugcIntroController.aiConclusionResult!),
    );
  }

  void showIntroDetail(
    PgcInfoModel videoDetail,
    List<VideoTagItem>? videoTags,
  ) {
    videoDetailController.childKey.currentState?.showBottomSheet(
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(),
      (context) => PgcIntroPanel(
        item: videoDetail,
        videoTags: videoTags,
      ),
    );
  }

  void showEpisodes({EpisodeType? type, PgcEpisodeType? episodeType}) {
    if (type == null) {
      videoDetailController.showMediaListPanel(context);
      return;
    }
    final isModal = isFullScreen || videoDetailController.showVideoSheet;
    final child = EpisodePanel(
      type: type,
      episodeType: episodeType,
      isSidePanel: false,
      enableSlide: !isModal,
      onReverse: () => onReversePlay(isSeason: type == .season),
      introController: introController,
    );
    if (isModal) {
      PageUtils.showVideoBottomSheet(
        context,
        child: videoDetailController.plPlayerController.darkVideoPage
            ? Theme(data: themeData, child: child)
            : child,
      );
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(),
        (context) => child,
      );
    }
  }

  void onReversePlay({required bool isSeason}) {
    if (isSeason && videoDetailController.isPlayAll) {
      SmartDialog.showToast(context.l10n.videoSeriesReverseNotSupported);
      return;
    }

    final videoDetail = ugcIntroController.videoDetail.value;

    void updateIndex() {
      ugcIntroController.updateIndex(data: videoDetail, force: true);
    }

    if (isSeason) {
      if (!videoDetail.hasSeason) return;
      // reverse season
      final section =
          videoDetail.ugcSeason!.sections![ugcIntroController.sectionIndex];
      section
        ..isReversed = !section.isReversed
        ..episodes = section.episodes!.reversed.toList();

      if (!videoDetailController.plPlayerController.reverseFromFirst) {
        // keep current episode
        updateIndex();
      } else {
        // switch to first episode
        final episode = section.episodes!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
        } else {
          updateIndex();
        }
      }
    } else {
      if (!videoDetail.hasParts) return;
      // reverse part
      videoDetail
        ..isPageReversed = !videoDetail.isPageReversed
        ..pages = videoDetail.pages!.reversed.toList();
      if (!videoDetailController.plPlayerController.reverseFromFirst) {
        // keep current episode
        updateIndex();
      } else {
        // switch to first episode
        final episode = videoDetail.pages!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
        } else {
          updateIndex();
        }
      }
    }
  }

  void showViewPoints() {
    if (isFullScreen || videoDetailController.showVideoSheet) {
      final child = ViewPointsPage(
        enableSlide: false,
        videoDetailController: videoDetailController,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: videoDetailController.plPlayerController.darkVideoPage
            ? Theme(data: themeData, child: child)
            : child,
      );
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(),
        (context) => ViewPointsPage(
          videoDetailController: videoDetailController,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  void onShowMemberPage(int? mid) {
    if (PlatformUtils.isDesktop && mid != null) {
      unawaited(
        showDesktopSidePanel(
          context,
          routeName: '/video/uploader',
          halfWidth: true,
          builder: (_) => HorizontalMemberPage(
            mid: mid,
            videoDetailController: videoDetailController,
            ugcIntroController: ugcIntroController,
            desktop: true,
          ),
        ),
      );
      return;
    }
    videoDetailController.childKey.currentState?.showBottomSheet(
      shape: const RoundedRectangleBorder(),
      constraints: const BoxConstraints(),
      (context) {
        return HorizontalMemberPage(
          mid: mid,
          videoDetailController: videoDetailController,
          ugcIntroController: ugcIntroController,
        );
      },
    );
  }
}
