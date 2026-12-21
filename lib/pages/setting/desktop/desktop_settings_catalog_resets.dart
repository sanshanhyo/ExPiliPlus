import 'package:ex_piliplus/common/widgets/custom_toast.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models/common/comment_plus_one_mode.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/models/common/theme/theme_type.dart';
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_preferences.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_setting_previews.dart';
import 'package:ex_piliplus/pages/setting/models/recommend_settings.dart';
import 'package:ex_piliplus/pages/setting/models/setting_preference_reset.dart';
import 'package:ex_piliplus/pages/setting/models/style_settings.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/services/app_locale_controller.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/video_utils.dart';
import 'package:get/get.dart';

/// Defaults for legacy preference editors that do not use SwitchModel.
SettingPreferenceReset? desktopSettingReset(String id) => switch (id) {
  SettingBoxKey.desktopLivePreview => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.desktopLivePreview],
    isModified: () => Pref.desktopLivePreview != .hover,
  ),
  'rcmdSource' => SettingPreferenceReset(
    isModified: () => Pref.rcmdSource != .app,
    restore: (context) => applySettingsRecommendationSource(
      context,
      RcmdSource.app,
      reset: true,
    ),
  ),
  'themeMode' => SettingPreferenceReset(
    isModified: () => Pref.themeType != .system,
    restore: (_) => applySettingsThemeMode(ThemeType.system, reset: true),
  ),
  'customColor' => SettingPreferenceReset.preferences(
    keys: const [
      SettingBoxKey.customColor,
      SettingBoxKey.dynamicColor,
      SettingBoxKey.schemeVariant,
    ],
    onRestored: (_) async => Get.updateMyAppTheme(),
  ),
  'customThemeColor' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.customThemeColor],
    isModified: () => Pref.customThemeColor != null,
    onRestored: (_) async => Get.updateMyAppTheme(),
  ),
  'appFont' || 'appFontWeight' => SettingPreferenceReset.preferences(
    keys: [
      id == 'appFont'
          ? SettingBoxKey.appFontFamily
          : SettingBoxKey.appFontWeight,
    ],
    onRestored: (_) async => Get.updateMyAppTheme(),
  ),
  'textScale' => SettingPreferenceReset(
    isModified: () => Pref.defaultTextScale != 1,
    restore: (_) => applyDesktopTextScale(1, reset: true),
  ),
  'uiScale' => SettingPreferenceReset(
    isModified: () => Pref.uiScale != 1,
    restore: (_) => applyDesktopUiScale(1, reset: true),
  ),
  'pageTransition' => SettingPreferenceReset(
    isModified: () => Pref.pageTransition != .native,
    restore: (context) => applySettingsPageTransition(
      context,
      Transition.native,
      reset: true,
    ),
  ),
  'appLanguage' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.appLanguage],
    onRestored: (_) async => AppLocaleController.syncFromStorage(),
  ),
  SettingBoxKey.desktopSidebarShortcuts => SettingPreferenceReset.preferences(
    keys: const [
      SettingBoxKey.desktopSidebarShortcuts,
      SettingBoxKey.showDesktopWatchLaterShortcut,
    ],
  ),
  'navBarSort' ||
  'tabBarSort' ||
  'springDescription' ||
  'retryCount' ||
  'retryDelay' => SettingPreferenceReset.preferences(
    keys: [id],
    requiresRestart: true,
  ),
  'defaultHomePage' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.defaultHomePage],
    isModified: () => Pref.defaultHomePageIndex != NavigationBarType.home.index,
    requiresRestart: true,
  ),
  'cardWidthLimits' => SettingPreferenceReset.preferences(
    keys: const [
      SettingBoxKey.recommendCardWidth,
      SettingBoxKey.smallCardWidth,
    ],
    requiresRestart: true,
  ),
  'desktopRecommendCardWidth' => SettingPreferenceReset(
    isModified: () =>
        GStorage.setting.containsKey(DesktopFeedLayout.preferenceKey),
    restore: (_) => DesktopFeedLayout.instance.restoreDefault(),
  ),
  'desktopSearchCardDensity' => SettingPreferenceReset(
    isModified: () =>
        GStorage.setting.containsKey(DesktopSearchPreferences.densityKey) ||
        GStorage.setting.containsKey(DesktopSearchPreferences.layoutKey),
    restore: (_) => DesktopSearchPreferences.instance.restoreDefault(),
  ),
  SettingBoxKey.danmakuOpacity => _danmakuReset(
    id,
    () => Pref.danmakuOpacity,
    1,
  ),
  SettingBoxKey.danmakuFontScale => _danmakuReset(
    id,
    () => Pref.danmakuFontScale,
    1.4,
  ),
  SettingBoxKey.danmakuShowArea => _danmakuReset(
    id,
    () => Pref.danmakuShowArea,
    .5,
  ),
  SettingBoxKey.danmakuDuration => _danmakuReset(
    id,
    () => Pref.danmakuDuration,
    7,
  ),
  'danmakuLineHeight' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.danmakuLineHeight],
    isModified: () => Pref.danmakuLineHeight != 1.6,
  ),
  'playSpeedDefault' => SettingPreferenceReset(
    isModified: () => Pref.playSpeedDefault != 1,
    restore: (_) => GStorage.video.delete(VideoBoxKey.playSpeedDefault),
  ),
  'maxVolume' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.maxVolume],
    onRestored: (_) async {
      if (Pref.desktopVolume > Pref.maxVolume) {
        await GStorage.setting.put(SettingBoxKey.desktopVolume, Pref.maxVolume);
      }
    },
  ),
  'dynamicBadgeMode' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.dynamicBadgeMode],
    onRestored: (_) async {
      if (!Get.isRegistered<MainController>()) return;
      Get.find<MainController>()
        ..dynamicBadgeMode = Pref.dynamicBadgeType
        ..getUnreadDynamic();
    },
  ),
  'msgBadgeMode' || 'msgUnReadTypeV2' => SettingPreferenceReset.preferences(
    keys: [id],
    onRestored: (_) async {
      if (!Get.isRegistered<MainController>()) return;
      final main = Get.find<MainController>()
        ..msgBadgeMode = Pref.msgBadgeMode
        ..msgUnReadTypes = Pref.msgUnReadTypeV2;
      if (main.msgBadgeMode != .hidden) {
        main.queryUnreadMsg(true);
      } else {
        main.clearUnreadMsg();
      }
    },
  ),
  'defaultPicQa' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.defaultPicQa],
    isModified: () => Pref.picQuality != 10,
    onRestored: (_) async => GlobalData().imgQuality = Pref.picQuality,
  ),
  'reduceLuxColor' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.reduceLuxColor],
    isModified: () => Pref.reduceLuxColor != null,
    onRestored: (_) async =>
        NetworkImgLayer.reduceLuxColor = Pref.reduceLuxColor,
  ),
  'defaultToastOp' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.defaultToastOp],
    isModified: () => Pref.defaultToastOp != 1,
    onRestored: (_) async => CustomToast.toastOpacity = Pref.defaultToastOp,
  ),
  'replyLengthLimit' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.replyLengthLimit],
    onRestored: (_) async =>
        ReplyItemGrpc.replyLengthLimit = Pref.replyLengthLimit,
  ),
  'commentPlusOneMode' => SettingPreferenceReset(
    isModified: () => Pref.commentPlusOneMode != .disabled,
    restore: (_) => Pref.setCommentPlusOneMode(CommentPlusOneMode.disabled),
  ),
  'CDNService' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.CDNService],
    onRestored: (_) async => VideoUtils.cdnService = Pref.defaultCDNService,
  ),
  'liveCdnUrl' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.liveCdnUrl],
    onRestored: (_) async => VideoUtils.liveCdnUrl = Pref.liveCdnUrl,
  ),
  'maxCacheSize' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.maxCacheSize],
    isModified: () => Pref.maxCacheSize != (1 << 30),
    requiresRestart: true,
  ),
  'audioPlayMode' => SettingPreferenceReset(
    isModified: () => GStorage.video.containsKey(VideoBoxKey.playRepeat),
    restore: (_) => GStorage.video.delete(VideoBoxKey.playRepeat),
  ),
  'automaticSubtitles' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.subtitlePreferenceV2],
  ),
  'audioNormalization' => SettingPreferenceReset.preferences(
    keys: const [
      SettingBoxKey.audioNormalization,
      SettingBoxKey.fallbackNormalization,
    ],
  ),
  'superChat' => SettingPreferenceReset.preferences(
    keys: const [SettingBoxKey.superChatType],
  ),
  'fullScreenSuperChatSize' => SettingPreferenceReset.preferences(
    keys: const [
      SettingBoxKey.enableFullScreenSC,
      SettingBoxKey.fullScreenSCOpacity,
      SettingBoxKey.fullScreenSCScale,
      SettingBoxKey.fullScreenSCWidth,
    ],
  ),
  _ when _storageOnlyPreferences.contains(id) =>
    SettingPreferenceReset.preferences(keys: [id]),
  _ => null,
};

SettingPreferenceReset _danmakuReset(
  String key,
  double Function() value,
  double defaultValue,
) => SettingPreferenceReset(
  isModified: () => value() != defaultValue,
  restore: (_) => applyDesktopDanmakuPreference(key, defaultValue, reset: true),
);

const _storageOnlyPreferences = {
  SettingBoxKey.previewQuality,
  SettingBoxKey.memberTab,
  SettingBoxKey.replySortType,
  SettingBoxKey.reply2SortType,
  SettingBoxKey.foldDepth,
  SettingBoxKey.defaultVideoQa,
  SettingBoxKey.defaultAudioQa,
  SettingBoxKey.preferCodecs,
  SettingBoxKey.liveQuality,
  SettingBoxKey.btmProgressBehavior,
  SettingBoxKey.audioOutput,
  SettingBoxKey.bufferSize,
  SettingBoxKey.bufferSec,
  SettingBoxKey.liveBufferSize,
  SettingBoxKey.liveBufferSec,
  SettingBoxKey.autosync,
  SettingBoxKey.videoSync,
  SettingBoxKey.hardwareDecoding,
  SettingBoxKey.superResolutionType,
  SettingBoxKey.pgcSkipType,
};
