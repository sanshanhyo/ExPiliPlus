import 'package:yuri/models/common/live_preview_mode.dart';
import 'package:yuri/models/common/desktop_sidebar_shortcut.dart';
import 'package:yuri/models/common/comment_plus_one_mode.dart';
import 'package:yuri/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:yuri/models/common/dynamic/dynamics_type.dart';
import 'package:yuri/models/common/follow_order_type.dart';
import 'package:yuri/models/common/member/tab_type.dart';
import 'package:yuri/models/common/mine_tab_type.dart';
import 'package:yuri/models/common/msg/msg_unread_type.dart';
import 'package:yuri/models/common/rcmd_source.dart';
import 'package:yuri/models/common/reply/reply_sort_type.dart';
import 'package:yuri/models/common/sponsor_block/skip_type.dart';
import 'package:yuri/models/common/super_chat_type.dart';
import 'package:yuri/models/common/super_resolution_type.dart';
import 'package:yuri/models/common/video/cdn_type.dart';
import 'package:yuri/models/common/video/subtitle_pref_type.dart';
import 'package:yuri/models/common/video/video_decode_type.dart';
import 'package:yuri/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:yuri/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:yuri/plugin/pl_player/models/play_repeat.dart';
import 'package:yuri/plugin/pl_player/models/video_fit_type.dart';
import 'package:yuri/services/startup_configuration.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/preference_policy.dart';
import 'package:yuri/utils/storage_key.dart';

/// Validation of decoded JSON, before migration inserts defaults. A section
/// containing only unknown names cannot authorize replacing an entire box.
/// Unknown sibling keys in a valid backup are retained for forwards compatibility.
abstract final class SettingsImportSchema {
  static Never _invalid(String key) =>
      throw FormatException('Invalid preference: $key');

  static int _index(String key, Object? value, int length) {
    if (value is! int || value < 0 || value >= length) _invalid(key);
    return value;
  }

  static double _decimal(String key, Object? value, {bool positive = false}) {
    if (value is! num || !value.isFinite || (positive && value <= 0)) {
      _invalid(key);
    }
    return value.toDouble();
  }

  static void validateVideo(Map<String, dynamic> values) {
    var recognized = false;
    for (final key in values.keys) {
      final value = values[key];
      switch (key) {
        case VideoBoxKey.playSpeedDefault:
        case VideoBoxKey.longPressSpeedDefault:
          values[key] = _decimal(key, value, positive: true);
        case VideoBoxKey.speedsList:
          if (value is! List || value.isEmpty) _invalid(key);
          values[key] = [
            for (final speed in value) _decimal(key, speed, positive: true),
          ];
        case VideoBoxKey.playRepeat:
          _index(key, value, PlayRepeat.values.length);
        case VideoBoxKey.cacheVideoFit:
          _index(key, value, VideoFitType.values.length);
        case SettingBoxKey.enableHA: // Legacy playback box.
          if (value is! bool) _invalid(key);
        default:
          continue;
      }
      recognized = true;
    }
    if (!recognized && values.isNotEmpty) {
      throw const FormatException('No recognized playback preferences');
    }
  }

  static final _indexLengths = {
    SettingBoxKey.mobileTransparency: 3,
    SettingBoxKey.mobileMotionSpeed: 5,
    SettingBoxKey.memberTab: MemberTabType.values.length,
    SettingBoxKey.dynamicBadgeMode: DynamicBadgeMode.values.length,
    SettingBoxKey.msgBadgeMode: DynamicBadgeMode.values.length,
    SettingBoxKey.fullScreenMode: FullScreenMode.values.length,
    SettingBoxKey.btmProgressBehavior: BtmProgressBehavior.values.length,
    SettingBoxKey.subtitlePreferenceV2: SubtitlePrefType.values.length,
    SettingBoxKey.rcmdSource: RcmdSource.values.length,
    SettingBoxKey.defaultDynamicType: DynamicsTabType.values.length,
    SettingBoxKey.superResolutionType: SuperResolutionType.values.length,
    SettingBoxKey.replySortType: ReplySortType.values.length,
    SettingBoxKey.reply2SortType: ReplySortType.values.length,
    SettingBoxKey.superChatType: SuperChatType.values.length,
    SettingBoxKey.pgcSkipType: SkipType.values.length,
    SettingBoxKey.audioPlayMode: PlayRepeat.values.length,
    SettingBoxKey.followOrderType: FollowOrderType.values.length,
    SettingBoxKey.subtitleFontWeight: 9,
    SettingBoxKey.danmakuFontWeight: 9,
  };

  static final _typed = {
    for (final field in PreferencePolicy.all) field.key: field,
  };

  static void validateSettings(
    Map<String, dynamic> values, {
    bool extension = false,
  }) {
    var recognized = false;
    for (final key in values.keys) {
      final value = values[key];
      if (_typed[key] case final field?) {
        field.validate(values);
      } else if (StartupConfiguration.keys.contains(key)) {
        // Older versions stored a bool in appFontWeight; the reader already
        // treats it as the system default. Null custom color is an export marker.
        if (key == SettingBoxKey.appFontWeight && value is bool) {
          values[key] = -1;
        } else if (key == SettingBoxKey.customThemeColor && value == null) {
          continue;
        } else if (_startupDecimals.contains(key)) {
          values[key] = _decimal(key, value);
        }
        if (!StartupConfiguration.isValidValue(key, values[key])) _invalid(key);
      } else if (_indexLengths[key] case final length?) {
        _index(key, value, length);
      } else if (_booleans.contains(key)) {
        if (value is! bool) _invalid(key);
      } else if (_integers.contains(key)) {
        if (value is! int) _invalid(key);
      } else if (_decimals.contains(key)) {
        final number = _decimal(key, value);
        if (_fractions.contains(key) && (number < 0 || number > 1)) {
          _invalid(key);
        }
        if (_positive.contains(key) && number <= 0) _invalid(key);
        values[key] = number;
      } else if (_strings.contains(key)) {
        if (value is! String) _invalid(key);
      } else if (!_validateComposite(key, value, values)) {
        continue;
      }
      recognized = true;
    }
    if (!extension && !recognized && values.isNotEmpty) {
      throw const FormatException('No recognized settings');
    }
  }

  static bool _validateComposite(
    String key,
    Object? value,
    Map<String, dynamic> output,
  ) {
    switch (key) {
      case StudioLayout.storageKey:
      case StudioLayout.mobileStorageKey:
        if (value is! Map) _invalid(key);
        output[key] = {
          ...StudioBook.fromMap(
            value,
            mobile: key == StudioLayout.mobileStorageKey,
          ).toMap(),
          if (value[StudioProfiles.independentDefaults] == true)
            StudioProfiles.independentDefaults: true,
        };
      case SettingBoxKey.mobileLibraryLayouts:
        if (value is! Map ||
            value.entries.any(
              (entry) =>
                  entry.key is! String ||
                  !const {'list', 'grid', 'compact'}.contains(entry.value),
            )) {
          _invalid(key);
        }
      case SettingBoxKey.quickFavId:
      case SettingBoxKey.reduceLuxColor:
        if (value != null && value is! int) _invalid(key);
      case SettingBoxKey.downloadPath:
      case SettingBoxKey.imageSavePath:
      case SettingBoxKey.liveCdnUrl:
        if (value != null && value is! String) _invalid(key);
      case SettingBoxKey.maxCacheSize:
      case 'volume': // Original PiliPlus settings.
        if (value is! num || !value.isFinite || value < 0) _invalid(key);
      case SettingBoxKey.desktopLivePreview:
        _index(key, value, LivePreviewMode.values.length);
      case SettingBoxKey.commentPlusOneMode:
        if (value is String &&
            CommentPlusOneMode.values.any((e) => e.name == value)) {
          return true;
        }
        _index(key, value, CommentPlusOneMode.values.length);
      case SettingBoxKey.CDNService:
        if (!CDNService.values.any((e) => e.name == value)) _invalid(key);
      case SettingBoxKey.preferCodecs:
      case SettingBoxKey.preferCodecsCellular:
        if (value is! List ||
            !value.every(
              (v) => VideoDecodeFormatType.values.any((e) => e.name == v),
            )) {
          _invalid(key);
        }
      case SettingBoxKey.windowPosition:
      case SettingBoxKey.windowSize:
      case SettingBoxKey.dynamicDetailRatio:
      case SettingBoxKey.springDescription:
        if (value is! List ||
            value.length != (key == SettingBoxKey.springDescription ? 3 : 2)) {
          _invalid(key);
        }
        output[key] = [for (final n in value) _decimal(key, n)];
      case SettingBoxKey.desktopSidebarShortcuts:
        if (value is! List || value.toSet().length != value.length) {
          _invalid(key);
        }
        for (final index in value) {
          _index(key, index, DesktopSidebarShortcut.values.length);
        }
      case SettingBoxKey.mineTabs:
      case SettingBoxKey.msgUnReadTypeV2:
        if (value is! List) _invalid(key);
        final length = key == SettingBoxKey.mineTabs
            ? MineTabType.values.length
            : MsgUnReadType.values.length;
        for (final index in value) {
          _index(key, index, length);
        }
      case SettingBoxKey.danmakuBlockType:
      case SettingBoxKey.replyFollowedUploaderMids:
      case LocalCacheKey.dynamicBannedMids:
      case LocalCacheKey.commentPlusOneUpMids:
        if (value is! List || value.any((e) => e is! int)) _invalid(key);
      case LocalCacheKey.dynamicBannedUpList:
        if (value is! List || value.any((e) => e is! Map || e['mid'] is! int)) {
          _invalid(key);
        }
      case SettingBoxKey.blockColor:
      case SettingBoxKey.smartSkipColor:
      case SettingBoxKey.blockServers:
      case SettingBoxKey.blockExtraServers:
      case SettingBoxKey.playerQuickActionIds:
      case SettingBoxKey.liveStream:
      case 'syncPlayRoomHistory':
        if (value is! List || value.any((e) => e is! String)) _invalid(key);
      case SettingBoxKey.blockSettings:
      case SettingBoxKey.smartSkipSettings:
        if (value is! List) _invalid(key);
        for (final entry in value) {
          _index(key, entry, SkipType.values.length);
        }
      case 'syncPlayConnectionHistory':
        if (value is! List || value.any((e) => e is! Map)) _invalid(key);
      case 'desktopShortcutBindings':
        if (value is! Map) _invalid(key);
      default:
        return false;
    }
    return true;
  }

  static const _startupDecimals = {
    SettingBoxKey.uiScale,
    SettingBoxKey.defaultTextScale,
    SettingBoxKey.smallCardWidth,
    SettingBoxKey.recommendCardWidth,
  };
  static const _fractions = {
    SettingBoxKey.danmakuOpacity,
    SettingBoxKey.fullScreenSCOpacity,
    SettingBoxKey.subtitleBgOpacity,
    SettingBoxKey.defaultToastOp,
    'aiCommentFilterThreshold',
  };
  static const _positive = {
    SettingBoxKey.danmakuFontScale,
    SettingBoxKey.danmakuFontScaleFS,
    SettingBoxKey.subtitleFontScale,
    SettingBoxKey.subtitleFontScaleFS,
    SettingBoxKey.danmakuDuration,
    SettingBoxKey.danmakuStaticDuration,
    SettingBoxKey.danmakuLineHeight,
    SettingBoxKey.maxVolume,
  };

  static const _booleans = {
    SettingBoxKey.mobileGlass,
    SettingBoxKey.mobileReduceMotion,
    SettingBoxKey.mobileLowCost,
    SettingBoxKey.audioFlowBackground,
    SettingBoxKey.replyFollowedUploaderDebug,
    SettingBoxKey.replyUsernameFilter,
    SettingBoxKey.feedBackEnable,
    SettingBoxKey.authorWheelHaptics,
    SettingBoxKey.followWheelAuthors,
    SettingBoxKey.liveRoomWheel,
    SettingBoxKey.useRelativeSlide,
    SettingBoxKey.appRcmd,
    SettingBoxKey.showDynInteraction,
    SettingBoxKey.blockToast,
    SettingBoxKey.smartSkipToast,
    SettingBoxKey.blockTrack,
    SettingBoxKey.checkDynamic,
    SettingBoxKey.danmakuMassiveMode,
    SettingBoxKey.danmakuFixedV,
    SettingBoxKey.danmakuStatic2Scroll,
    SettingBoxKey.showViewPoints,
    SettingBoxKey.showRelatedVideo,
    SettingBoxKey.showIntroDownload,
    SettingBoxKey.showIntroWatchLater,
    SettingBoxKey.showReplyThreadButton,
    SettingBoxKey.showReplyLoadProgress,
    SettingBoxKey.showVideoReply,
    SettingBoxKey.showBangumiReply,
    SettingBoxKey.alwaysExpandIntroPanel,
    SettingBoxKey.expandIntroPanelH,
    SettingBoxKey.horizontalSeasonPanel,
    SettingBoxKey.horizontalMemberPage,
    SettingBoxKey.showArgueMsg,
    SettingBoxKey.reverseFromFirst,
    SettingBoxKey.badCertificateCallback,
    SettingBoxKey.continuePlayingPart,
    SettingBoxKey.cdnSpeedTest,
    SettingBoxKey.autoUpdate,
    SettingBoxKey.horizontalPreview,
    SettingBoxKey.openInBrowser,
    SettingBoxKey.savedRcmdTip,
    SettingBoxKey.showVipDanmaku,
    SettingBoxKey.mergeDanmaku,
    SettingBoxKey.desktopShowHotBanner,
    SettingBoxKey.showHotRcmd,
    SettingBoxKey.preInitPlayer,
    SettingBoxKey.homeSearchAutoFocus,
    SettingBoxKey.searchSuggestion,
    SettingBoxKey.showDecorate,
    SettingBoxKey.showMedal,
    SettingBoxKey.enableLivePhoto,
    SettingBoxKey.showSeekPreview,
    SettingBoxKey.showDmChart,
    SettingBoxKey.enableCommAntifraud,
    SettingBoxKey.biliSendCommAntifraud,
    SettingBoxKey.enableCreateDynAntifraud,
    SettingBoxKey.coinWithLike,
    SettingBoxKey.antiGoodsDyn,
    SettingBoxKey.largeFeedAvatars,
    SettingBoxKey.expandDynLivePanel,
    SettingBoxKey.slideDismissReplyPage,
    SettingBoxKey.showFSActionItem,
    SettingBoxKey.enableShrinkVideoSize,
    SettingBoxKey.showDynActionBar,
    SettingBoxKey.darkVideoPage,
    SettingBoxKey.enableSlideVolumeBrightness,
    SettingBoxKey.enableScrollVolume,
    SettingBoxKey.enableSlideFS,
    SettingBoxKey.enableDragSubtitle,
    SettingBoxKey.recordSearchHistory,
    SettingBoxKey.showPgcTimeline,
    SettingBoxKey.enableLog,
    SettingBoxKey.disableAudioCDN,
    SettingBoxKey.enableBackgroundPlay,
    SettingBoxKey.mixAudioWithOtherApps,
    SettingBoxKey.disableLikeMsg,
    SettingBoxKey.enableWordRe,
    SettingBoxKey.enableAutoExit,
    SettingBoxKey.autoPlayEnable,
    SettingBoxKey.pipNoDanmaku,
    SettingBoxKey.enableVerticalExpand,
    SettingBoxKey.enableSearchWord,
    SettingBoxKey.dynamicsShowAllFollowedUp,
    SettingBoxKey.enableShowDanmaku,
    SettingBoxKey.enableShowLiveDanmaku,
    SettingBoxKey.enableQuickFav,
    SettingBoxKey.p1080,
    SettingBoxKey.enableSystemProxy,
    SettingBoxKey.enableHttp2,
    SettingBoxKey.enableQuickDouble,
    SettingBoxKey.fullScreenGestureReverse,
    SettingBoxKey.autoPiP,
    SettingBoxKey.enableBiliSmartSkip,
    SettingBoxKey.enableSponsorBlock,
    SettingBoxKey.blockAutoServers,
    SettingBoxKey.enableLongShowControl,
    SettingBoxKey.enableAi,
    SettingBoxKey.enableOnlineTotal,
    SettingBoxKey.enableAutoEnter,
    SettingBoxKey.enableAutoLongPressSpeed,
    SettingBoxKey.defaultShowComment,
    SettingBoxKey.enableHotKey,
    SettingBoxKey.enableSearchRcmd,
    SettingBoxKey.enableSaveLastData,
    SettingBoxKey.continuePlayInBackground,
    SettingBoxKey.directExitOnBack,
    SettingBoxKey.tempPlayerConf,
    SettingBoxKey.showFsScreenshotBtn,
    SettingBoxKey.showFsGifBtn,
    SettingBoxKey.showFsLockBtn,
    SettingBoxKey.silentDownImg,
    SettingBoxKey.showMemberShop,
    SettingBoxKey.showHomeSearchButton,
    SettingBoxKey.showRandomVideoButton,
    SettingBoxKey.autoLikeOpenedVideo,
    SettingBoxKey.enablePermanentDynamicBlock,
    SettingBoxKey.enableFullScreenSC,
    SettingBoxKey.minimizeOnExit,
    SettingBoxKey.isWindowMaximized,
    SettingBoxKey.keyboardControl,
    SettingBoxKey.pauseOnMinimize,
    SettingBoxKey.showWindowTitleBar,
    SettingBoxKey.showDesktopDanmakuBar,
    SettingBoxKey.showDesktopWatchLaterShortcut,
    SettingBoxKey.enablePlayAll,
    SettingBoxKey.enableTapDm,
    SettingBoxKey.showTrayIcon,
    SettingBoxKey.setSystemBrightness,
    SettingBoxKey.showBatteryLevel,
    SettingBoxKey.showNetworkType,
    SettingBoxKey.enableImgMenu,
    SettingBoxKey.showDynDispute,
    SettingBoxKey.saveReply,
    SettingBoxKey.removeSafeArea,
    SettingBoxKey.enableDocProvider,
    SettingBoxKey.enableEmoteTooltip,
    SettingBoxKey.filterIntro,
    SettingBoxKey.showRefreshFAB,
    SettingBoxKey.cachePlayInfo,
    SettingBoxKey.autoWearMedal,
    SettingBoxKey.desktopDynamicsUpdateNotice,
    SettingBoxKey.desktopHoverVideoPreview,
    SettingBoxKey.desktopDynamicsReadingMemory,
    SettingBoxKey.desktopDynamicsRailCollapsed,
    SettingBoxKey.desktopCoverWatchProgress,
    SettingBoxKey.showDesktopDynamicsFollowRail,
    'syncPlayAdvancedMode',
    'aiCommentFilterEnabled',
    'aiCommentFilterScanReplies',
    'desktopSearchListLayout',
  };

  static const _decimals = {
    SettingBoxKey.blockLimit,
    SettingBoxKey.smartSkipLimit,
    SettingBoxKey.refreshDragPercentage,
    SettingBoxKey.refreshDisplacement,
    SettingBoxKey.danmakuFontScaleFS,
    SettingBoxKey.subtitleFontScale,
    SettingBoxKey.subtitleFontScaleFS,
    SettingBoxKey.danmakuLineHeight,
    SettingBoxKey.subtitleBgOpacity,
    SettingBoxKey.subtitleStrokeWidth,
    SettingBoxKey.danmakuShowArea,
    SettingBoxKey.danmakuOpacity,
    SettingBoxKey.danmakuFontScale,
    SettingBoxKey.danmakuDuration,
    SettingBoxKey.danmakuStaticDuration,
    SettingBoxKey.danmakuStrokeWidth,
    SettingBoxKey.bufferSize,
    SettingBoxKey.bufferSec,
    SettingBoxKey.liveBufferSize,
    SettingBoxKey.liveBufferSec,
    SettingBoxKey.defaultToastOp,
    SettingBoxKey.fullScreenSCWidth,
    SettingBoxKey.fullScreenSCOpacity,
    SettingBoxKey.fullScreenSCScale,
    SettingBoxKey.desktopVolume,
    SettingBoxKey.touchSlopH,
    SettingBoxKey.playerVolume,
    SettingBoxKey.maxVolume,
    SettingBoxKey.desktopPlaybackSidebarWidth,
    'desktopRecommendCardWidth',
    'aiCommentFilterThreshold',
  };

  static const _strings = {
    SettingBoxKey.hardwareDecoding,
    SettingBoxKey.videoSync,
    SettingBoxKey.autosync,
    SettingBoxKey.systemProxyHost,
    SettingBoxKey.systemProxyPort,
    SettingBoxKey.blockUserID,
    SettingBoxKey.blockServer,
    SettingBoxKey.audioNormalization,
    SettingBoxKey.fallbackNormalization,
    SettingBoxKey.audioOutput,
    SettingBoxKey.buvid,
    SettingBoxKey.displayMode,
    'syncPlayServerUrl',
    'syncPlayDisplayName',
    'syncPlayAdvancedWebSocketUrl',
    'syncPlayAdvancedOrigin',
    'desktopSearchCardDensity',
  };

  static const _integers = {
    SettingBoxKey.defaultPicQa,
    SettingBoxKey.previewQuality,
    SettingBoxKey.sliderDuration,
    SettingBoxKey.defaultVideoQa,
    SettingBoxKey.defaultVideoQaCellular,
    SettingBoxKey.defaultAudioQa,
    SettingBoxKey.defaultAudioQaCellular,
    SettingBoxKey.dynamicPeriod,
    SettingBoxKey.replyLengthLimit,
    SettingBoxKey.subtitlePaddingH,
    SettingBoxKey.subtitlePaddingB,
    SettingBoxKey.retryCount,
    SettingBoxKey.retryDelay,
    SettingBoxKey.liveQuality,
    SettingBoxKey.liveQualityCellular,
    SettingBoxKey.fastForBackwardDuration,
    SettingBoxKey.minUpFollowerCountForRecommend,
    SettingBoxKey.danmakuWeight,
    SettingBoxKey.angleDegrees,
    SettingBoxKey.foldDepth,
    SettingBoxKey.skipSourceSettingsVersion,
    'aiCommentHiddenCount',
  };
}
