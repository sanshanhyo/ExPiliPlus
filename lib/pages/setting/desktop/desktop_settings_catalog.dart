import 'package:yuri/pages/lua/lua_manager.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/pages/setting/models/follow_wheel_setting.dart';
import 'package:yuri/pages/setting/models/visual_effect_settings.dart';
import 'package:yuri/utils/device_utils.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/setting_type.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_catalog_entries.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_catalog_resets.dart';
import 'package:yuri/pages/setting/desktop/desktop_shortcut_settings.dart';
import 'package:yuri/pages/setting/desktop/settings_restart_notice.dart';
import 'package:yuri/pages/setting/models/model.dart';
import 'package:yuri/pages/setting/models/setting_preference_reset.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

export 'settings_restart_notice.dart' show showDesktopSettingsRestartNotice;

enum DesktopSettingsGroup {
  application,
  content,
  management;

  String title(BuildContext context) => switch (this) {
    .application => context.l10n.desktopSettingsApplicationGroup,
    .content => context.l10n.desktopSettingsContentGroup,
    .management => context.l10n.desktopSettingsManagementGroup,
  };
}

enum DesktopSettingsCategoryId {
  general,
  account,
  appearance,
  shortcuts,
  home,
  dynamics,
  playback,
  danmaku,
  comments,
  enhancements,
  scripts,
  downloads,
  sync,
  about,
}

@immutable
class DesktopSettingsCategory {
  const DesktopSettingsCategory({
    required this.id,
    required this.group,
    required this.title,
    required this.icon,
    this.sections = const [],
    this.bodyBuilder,
    this.restoreAll,
  });

  final DesktopSettingsCategoryId id;
  final DesktopSettingsGroup group;
  final String title;
  final IconData icon;
  final List<DesktopSettingsSection> sections;
  final WidgetBuilder? bodyBuilder;

  /// Optional atomic reset for a collection edited as one stored preference.
  final Future<void> Function()? restoreAll;
}

@immutable
class DesktopSettingsSection {
  const DesktopSettingsSection({
    required this.id,
    required this.title,
    required this.entries,
  });

  final String id;
  final String title;
  final List<DesktopSettingsEntry> entries;
}

@immutable
class DesktopSettingsEntry {
  const DesktopSettingsEntry({
    required this.id,
    required this.title,
    this.subtitle,
    this.aliases = const [],
    this.isAdvanced = false,
    this.model,
    this.builder,
    this.reset,
  });

  final String id;
  final String title;
  final String? subtitle;
  final List<String> aliases;
  final bool isAdvanced;
  final SettingsModel? model;
  final WidgetBuilder? builder;
  final SettingPreferenceReset? reset;

  bool get canRestoreDefault => reset != null;
  bool get isModified => reset?.isModified() ?? false;
  bool get requiresRestart => reset?.requiresRestart ?? false;

  Future<void> restoreDefault(
    BuildContext context, {
    bool notifyRestart = true,
  }) async {
    final preference = reset;
    if (preference == null || !preference.isModified()) return;
    await preference.restore(context);
    if (notifyRestart && preference.requiresRestart && context.mounted) {
      showDesktopSettingsRestartNotice(context);
    }
  }
}

@immutable
class DesktopSettingsMatch {
  const DesktopSettingsMatch({
    required this.category,
    required this.section,
    required this.entry,
  });

  final DesktopSettingsCategory category;
  final DesktopSettingsSection section;
  final DesktopSettingsEntry entry;
}

@immutable
class DesktopSettingsCatalog {
  // Keep settings discoverable when the search language differs from the UI.
  static final searchLocales = AppLocalizations.supportedLocales
      .map(lookupAppLocalizations)
      .toList(growable: false);

  const DesktopSettingsCatalog(
    this.categories, {
    this.unassignedLegacyIds = const [],
  });

  final List<DesktopSettingsCategory> categories;

  /// Later additions to legacy settings remain accessible under General.
  /// A coverage test requires current entries to have an explicit home.
  final List<String> unassignedLegacyIds;

  factory DesktopSettingsCatalog.of(BuildContext context) =>
      DesktopSettingsCatalog._build(context, mobile: false);

  factory DesktopSettingsCatalog.mobile(BuildContext context) =>
      DesktopSettingsCatalog._build(context, mobile: true);

  factory DesktopSettingsCatalog._build(
    BuildContext context, {
    required bool mobile,
  }) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final handheld = mobile && !DeviceUtils.isTablet;
    final effects = <String>[];

    final l10n = context.l10n;
    final remaining = <String, SettingsModel>{};
    for (final type in SettingType.values) {
      if (type == .about || type == .webdavSetting) continue;
      final models = type.settings(context);
      for (var index = 0; index < models.length; index++) {
        final model = models[index];
        final id = switch (model) {
          SwitchModel() => model.setKey,
          SplitModel(:final switchModel) => switchModel.setKey,
          _ => model.desktopId ?? 'legacy.${type.name}.$index',
        };
        if (mobile
            ? !_desktopOnly.contains(id) &&
                  !(handheld && _legacyBottomBar.contains(id))
            : !_desktopHiddenIds.contains(id)) {
          remaining.putIfAbsent(id, () => model);
        }
      }
    }
    remaining.addAll(desktopSpecialSettingModels(context, mobile: mobile));
    if (mobile) {
      remaining[SettingBoxKey.homeSearchAutoFocus] = SwitchModel(
        title: l10n.settingsHomeSearchAutoFocus,
        leading: const Icon(Icons.keyboard_outlined),
        setKey: SettingBoxKey.homeSearchAutoFocus,
        defaultVal: true,
      );
      remaining[SettingBoxKey.followWheelAuthors] = followWheelSetting(l10n);
      remaining[SettingBoxKey.liveRoomWheel] = SwitchModel(
        title: l10n.liveRoomWheelTitle,
        leading: const Icon(Icons.live_tv_rounded),
        setKey: SettingBoxKey.liveRoomWheel,
        defaultVal: true,
      );
      for (final model in visualEffectSettings(context)) {
        final id = model is SwitchModel ? model.setKey : model.desktopId!;
        effects.add(id);
        remaining[id] = model;
      }
    }

    DesktopSettingsSection section(
      String id,
      String title,
      List<String> ids, {
      bool advanced = false,
    }) => DesktopSettingsSection(
      id: id,
      title: title,
      entries: [
        for (final id in ids)
          if (remaining.remove(id) case final model?)
            _createEntry(l10n, id, model, advanced: advanced, mobile: mobile),
      ],
    );

    List<DesktopSettingsSection> sections(
      List<DesktopSettingsSection> items,
    ) => items.where((item) => item.entries.isNotEmpty).toList();

    final general = sections([
      section('startup', l10n.desktopSettingsStartup, [
        'appLanguage',
        'defaultHomePage',
        SettingBoxKey.autoUpdate,
        'onboarding',
      ]),
      section(
        'window',
        mobile ? l10n.desktopSettingsNavigation : l10n.desktopSettingsWindow,
        [
          SettingBoxKey.showWindowTitleBar,
          SettingBoxKey.minimizeOnExit,
          SettingBoxKey.showTrayIcon,
          'useServerSideDecoration',
          SettingBoxKey.directExitOnBack,
          SettingBoxKey.openInBrowser,
        ],
      ),
      if (!mobile)
        section('gestures', l10n.desktopSettingsNavigation, [
          'touchSlopH',
          'refreshDragPercentage',
          'refreshDisplacement',
          SettingBoxKey.slideDismissReplyPage,
        ], advanced: true),
      section('network', l10n.desktopSettingsNetwork, [
        SettingBoxKey.enableSystemProxy,
        SettingBoxKey.badCertificateCallback,
        SettingBoxKey.enableHttp2,
        'retryCount',
        'retryDelay',
      ], advanced: true),
    ]);

    final shortcutSections = <String, List<DesktopSettingsEntry>>{};
    if (!mobile) {
      for (final item in desktopShortcutSettingsEntries(context)) {
        shortcutSections
            .putIfAbsent(item.group, () => [])
            .add(
              DesktopSettingsEntry(
                id: item.id,
                title: item.title,
                aliases: item.aliases,
                builder: item.builder,
                reset: !item.isEditable
                    ? null
                    : SettingPreferenceReset(
                        isModified: item.isModified,
                        restore: item.restoreFrom,
                      ),
              ),
            );
      }
    }

    final categories = [
      DesktopSettingsCategory(
        id: .general,
        group: .application,
        title: mobile && zh
            ? l10n.settingsMobileGeneral
            : l10n.settingsGeneralTitle,
        icon: Icons.tune_rounded,
        sections: general,
      ),
      DesktopSettingsCategory(
        id: .account,
        group: .application,
        title: l10n.desktopSettingsAccountCategory,
        icon: Icons.manage_accounts_outlined,
        sections: sections([
          section('account', l10n.desktopSettingsAccount, [
            'switchAccount',
            'signOut',
            'accountModes',
          ]),
          section('privacy', l10n.settingsPrivacyTitle, [
            'incognito',
            'watchHistory',
            SettingBoxKey.recordSearchHistory,
            'blockedUsers',
            SettingBoxKey.disableLikeMsg,
            'msgBadgeMode',
            'msgUnReadTypeV2',
          ]),
          section(
            'accountIdentifiers',
            l10n.desktopSettingsAccountIdentifiers,
            [
              'accountBuvid',
            ],
            advanced: true,
          ),
        ]),
      ),
      DesktopSettingsCategory(
        id: .appearance,
        group: .application,
        title: mobile && zh
            ? l10n.onboardingAppearanceTitle
            : l10n.settingsAppearanceTitle,
        icon: Icons.palette_outlined,
        sections: sections([
          section('theme', l10n.desktopSettingsTheme, [
            'themeMode',
            'customColor',
            'customThemeColor',
            SettingBoxKey.isPureBlackTheme,
          ]),
          section('typography', l10n.desktopSettingsTypography, [
            'appFont',
            'appFontWeight',
            'textScale',
            'uiScale',
          ]),
          section('sidebar', l10n.desktopSettingsNavigation, [
            'navBarSort',
            SettingBoxKey.desktopLivePreview,
            SettingBoxKey.desktopShowHotBanner,
            if (mobile) 'cardWidthLimits' else SettingBoxKey.smallCardWidth,
            'memberTab',
            SettingBoxKey.showMemberShop,
          ]),
          if (mobile)
            section('layout', l10n.settingsDisplayNavigation, [
              SettingBoxKey.horizontalScreen,
              SettingBoxKey.horizontalMemberPage,
              SettingBoxKey.optTabletNav,
              SettingBoxKey.useSideBar,
              SettingBoxKey.hideSideBarLabel,
              ..._legacyBottomBar,
              'barHideType',
              SettingBoxKey.hideTopBar,
              SettingBoxKey.hideBottomBar,
              'displayMode',
              'mineTabs',
            ]),
          section(
            'motion',
            mobile ? l10n.settingsMotionEffects : l10n.desktopSettingsMotion,
            [
              ...effects,
              'pageTransition',
              SettingBoxKey.mainTabBarView,
            ],
          ),
          section('media', l10n.desktopSettingsImages, [
            'defaultPicQa',
            'previewQuality',
            'reduceLuxColor',
            SettingBoxKey.horizontalPreview,
            SettingBoxKey.showDecorate,
            SettingBoxKey.enableLivePhoto,
            SettingBoxKey.enableImgMenu,
            'defaultToastOp',
          ], advanced: true),
          section('motionDetails', l10n.desktopSettingsMotion, [
            'springDescription',
          ], advanced: true),
        ]),
      ),
      if (mobile)
        DesktopSettingsCategory(
          id: .shortcuts,
          group: .application,
          title: l10n.settingsGesturesControls,
          icon: Icons.touch_app_outlined,
          sections: sections([
            section('gestures', l10n.desktopSettingsNavigation, [
              SettingBoxKey.feedBackEnable,
              SettingBoxKey.authorWheelHaptics,
              SettingBoxKey.followWheelAuthors,
              SettingBoxKey.liveRoomWheel,
              SettingBoxKey.slideDismissReplyPage,
              'touchSlopH',
              'refreshDragPercentage',
              'refreshDisplacement',
            ]),
            section('playerGestures', l10n.settingsPlayerTitle, [
              SettingBoxKey.enableQuickDouble,
              SettingBoxKey.enableSlideVolumeBrightness,
              SettingBoxKey.setSystemBrightness,
              SettingBoxKey.enableSlideFS,
              SettingBoxKey.fullScreenGestureReverse,
              SettingBoxKey.enableShrinkVideoSize,
              SettingBoxKey.useRelativeSlide,
              SettingBoxKey.sliderDuration,
              SettingBoxKey.fastForBackwardDuration,
              'tiltAngleThreshold',
            ]),
          ]),
        )
      else
        DesktopSettingsCategory(
          id: .shortcuts,
          group: .application,
          title: l10n.desktopSettingsShortcutsCategory,
          icon: Icons.keyboard_outlined,
          restoreAll: () async {
            await restoreAllDesktopShortcuts();
            await GStorage.setting.delete(SettingBoxKey.keyboardControl);
          },
          sections: [
            section('keyboard', l10n.desktopSettingsShortcutsCategory, [
              SettingBoxKey.keyboardControl,
            ]),
            for (final (index, group) in shortcutSections.entries.indexed)
              DesktopSettingsSection(
                id: 'shortcuts.$index',
                title: group.key,
                entries: group.value,
              ),
          ],
        ),
      DesktopSettingsCategory(
        id: .home,
        group: .content,
        title: l10n.desktopSettingsHomeCategory,
        icon: Icons.home_outlined,
        sections: sections([
          section('recommendation', l10n.settingsRecommendationFeedTitle, [
            SettingBoxKey.rcmdSource,
            SettingBoxKey.desktopHoverVideoPreview,
            SettingBoxKey.desktopCoverWatchProgress,
            SettingBoxKey.enableSaveLastData,
            SettingBoxKey.savedRcmdTip,
            SettingBoxKey.showRefreshFAB,
            SettingBoxKey.showHotRcmd,
            'tabBarSort',
            SettingBoxKey.showPgcTimeline,
          ]),
          section('search', l10n.settingsSearch, [
            'desktopSearchCardDensity',
            if (mobile) SettingBoxKey.homeSearchAutoFocus,
            SettingBoxKey.searchSuggestion,
            SettingBoxKey.enableHotKey,
            SettingBoxKey.enableSearchRcmd,
            SettingBoxKey.enableSearchWord,
          ]),
          section('recommendationFilter', l10n.desktopSettingsContentFilters, [
            SettingBoxKey.minLikeRatioForRecommend,
            SettingBoxKey.minUpFollowerCountForRecommend,
            SettingBoxKey.banWordForRecommend,
            SettingBoxKey.banWordForZone,
            SettingBoxKey.minDurationForRcmd,
            SettingBoxKey.minPlayForRcmd,
            SettingBoxKey.exemptFilterForFollowed,
            SettingBoxKey.applyFilterToRelatedVideos,
          ]),
        ]),
      ),
      DesktopSettingsCategory(
        id: .dynamics,
        group: .content,
        title: mobile && zh ? l10n.navigationFeed : l10n.settingsDynamicsTitle,
        icon: Icons.motion_photos_on_outlined,
        sections: sections([
          section('reading', l10n.desktopSettingsReading, [
            if (mobile) ...['defaultDynamicType', 'upPanelPosition'],
            SettingBoxKey.desktopDynamicsReadingMemory,
            SettingBoxKey.desktopDynamicsUpdateNotice,
            SettingBoxKey.checkDynamic,
            'dynamicBadgeMode',
            SettingBoxKey.dynamicsWaterfallFlow,
            SettingBoxKey.showDynActionBar,
            SettingBoxKey.showDynInteraction,
          ]),
          section('followRail', l10n.desktopSettingsFollowRailSection, [
            SettingBoxKey.showDesktopDynamicsFollowRail,
            SettingBoxKey.desktopDynamicsRailCollapsed,
            if (mobile) SettingBoxKey.largeFeedAvatars,
            SettingBoxKey.dynamicsShowAllFollowedUp,
            SettingBoxKey.expandDynLivePanel,
          ]),
          section('dynamicFilters', l10n.desktopSettingsContentFilters, [
            SettingBoxKey.showDynDispute,
            SettingBoxKey.enableCreateDynAntifraud,
            SettingBoxKey.antiGoodsDyn,
            SettingBoxKey.banWordForDyn,
            SettingBoxKey.enablePermanentDynamicBlock,
            'dynamicBlockedUps',
          ]),
        ]),
      ),
      DesktopSettingsCategory(
        id: .playback,
        group: .content,
        title: l10n.desktopSettingsPlaybackCategory,
        icon: Icons.play_circle_outline,
        sections: sections([
          section('playbackBehavior', l10n.desktopSettingsPlaybackBehavior, [
            if (mobile) ...[
              'playerVolume',
              'fullScreenMode',
              SettingBoxKey.continuePlayInBackground,
              SettingBoxKey.autoPiP,
              SettingBoxKey.pipNoDanmaku,
              SettingBoxKey.enableBackgroundPlay,
              SettingBoxKey.mixAudioWithOtherApps,
            ],
            'playSpeedDefault',
            SettingBoxKey.autoPlayEnable,
            'audioPlayMode',
            SettingBoxKey.continuePlayingPart,
            SettingBoxKey.pauseOnMinimize,
            SettingBoxKey.enableAutoEnter,
            SettingBoxKey.enableAutoExit,
            SettingBoxKey.enableScrollVolume,
            'maxVolume',
            SettingBoxKey.tempPlayerConf,
          ]),
          section('quality', l10n.desktopSettingsPlaybackQuality, [
            if (mobile) ...[
              'defaultVideoQaCellular',
              'defaultAudioQaCellular',
              'preferCodecsCellular',
              'bilibiliDataPlan',
            ],
            'defaultVideoQa',
            'defaultAudioQa',
            SettingBoxKey.enableHA,
            SettingBoxKey.p1080,
            'preferCodecs',
          ]),
          section('playerLayout', l10n.desktopSettingsPlayerLayout, [
            if (mobile) ...[SettingBoxKey.showNetworkType],
            SettingBoxKey.showDesktopDanmakuBar,
            'automaticSubtitles',
            SettingBoxKey.enableDragSubtitle,
            'btmProgressBehavior',
            SettingBoxKey.showSeekPreview,
            SettingBoxKey.showDmChart,
            SettingBoxKey.showViewPoints,
            SettingBoxKey.showRelatedVideo,
            SettingBoxKey.showArgueMsg,
            SettingBoxKey.darkVideoPage,
            SettingBoxKey.alwaysExpandIntroPanel,
            SettingBoxKey.expandIntroPanelH,
            SettingBoxKey.horizontalSeasonPanel,
            SettingBoxKey.reverseFromFirst,
            SettingBoxKey.enableOnlineTotal,
            SettingBoxKey.enableLongShowControl,
            SettingBoxKey.showFsLockBtn,
            SettingBoxKey.showFsScreenshotBtn,
            SettingBoxKey.showBatteryLevel,
            SettingBoxKey.showFSActionItem,
            SettingBoxKey.showIntroDownload,
            SettingBoxKey.showIntroWatchLater,
            SettingBoxKey.showFsGifBtn,
            SettingBoxKey.removeSafeArea,
            SettingBoxKey.enableVerticalExpand,
          ]),
          section('live', l10n.desktopSettingsLive, [
            if (mobile) ...['liveQualityCellular'],
            'liveQuality',
            'superChat',
            'fullScreenSuperChatSize',
            SettingBoxKey.autoWearMedal,
          ]),
          section('decoder', l10n.desktopSettingsDesktopAdvancedPlayback, [
            'CDNService',
            'liveCdnUrl',
            SettingBoxKey.cdnSpeedTest,
            SettingBoxKey.disableAudioCDN,
            'audioOutput',
            'audioNormalization',
            'superResolutionType',
            SettingBoxKey.preInitPlayer,
            'bufferSize',
            'bufferSec',
            'liveBufferSize',
            'liveBufferSec',
            'autosync',
            'videoSync',
            'hardwareDecoding',
            SettingBoxKey.fastForBackwardDuration,
            SettingBoxKey.enableQuickDouble,
            SettingBoxKey.enableSlideVolumeBrightness,
            SettingBoxKey.enableSlideFS,
            SettingBoxKey.fullScreenGestureReverse,
            SettingBoxKey.enableShrinkVideoSize,
            SettingBoxKey.useRelativeSlide,
            SettingBoxKey.sliderDuration,
          ], advanced: true),
        ]),
      ),
      DesktopSettingsCategory(
        id: .danmaku,
        group: .content,
        title: mobile && zh
            ? l10n.shareTicketDanmaku
            : l10n.settingsDanmakuTitle,
        icon: Icons.subtitles_outlined,
        sections: sections([
          section('danmakuDisplay', l10n.desktopSettingsDanmakuDisplay, [
            if (mobile) ...[SettingBoxKey.enableTapDm],
            SettingBoxKey.enableShowDanmaku,
            SettingBoxKey.danmakuOpacity,
            SettingBoxKey.danmakuFontScale,
            SettingBoxKey.danmakuShowArea,
            SettingBoxKey.danmakuDuration,
            'danmakuLineHeight',
            SettingBoxKey.showVipDanmaku,
            SettingBoxKey.mergeDanmaku,
          ]),
        ]),
      ),
      DesktopSettingsCategory(
        id: .comments,
        group: .content,
        title: mobile && zh ? l10n.videoComments : l10n.settingsReplyTitle,
        icon: Icons.chat_bubble_outline,
        sections: sections([
          section('commentDisplay', l10n.desktopSettingsReading, [
            SettingBoxKey.showVideoReply,
            SettingBoxKey.showBangumiReply,
            SettingBoxKey.defaultShowComment,
            'replySortType',
            'reply2SortType',
            'replyLengthLimit',
            'foldDepth',
            SettingBoxKey.showReplyThreadButton,
            SettingBoxKey.showReplyLoadProgress,
            SettingBoxKey.enableWordRe,
            SettingBoxKey.enableEmoteTooltip,
          ]),
          section('commentRecord', l10n.desktopSettingsRecords, [
            SettingBoxKey.saveReply,
            'commentHistory',
            SettingBoxKey.enableCommAntifraud,
          ]),
          section('commentFilters', l10n.desktopSettingsContentFilters, [
            if (mobile) ...[SettingBoxKey.biliSendCommAntifraud],
            SettingBoxKey.antiGoodsReply,
            'blockReplyAtCount',
            SettingBoxKey.blockAtOnlyReply,
            SettingBoxKey.filterIntro,
            SettingBoxKey.banWordForReply,
            'replyMinLevel',
            'replyUsernameFilterList',
            'replyUidLengthLimit',
            'replyFollowedUploaderFilter',
            'aiCommentFilter',
          ]),
        ]),
      ),
      DesktopSettingsCategory(
        id: .enhancements,
        group: .management,
        title: mobile && zh ? 'Yuri' : l10n.settingsExPiliPlusTitle,
        icon: Icons.auto_awesome_outlined,
        sections: sections([
          section('tools', l10n.desktopSettingsTools, [
            'prediction',
            'syncPlay',
            'historyStats',
            SettingBoxKey.enableQuickFav,
            SettingBoxKey.enableAi,
            SettingBoxKey.showRandomVideoButton,
            SettingBoxKey.autoLikeOpenedVideo,
            SettingBoxKey.showMedal,
          ]),
          section('sponsorBlock', l10n.settingsSponsorBlock, [
            SettingBoxKey.enableSponsorBlock,
          ]),
          section('smartSkip', l10n.settingsBiliSmartSkip, [
            SettingBoxKey.enableBiliSmartSkip,
            'biliSmartSkipDetails',
            'pgcSkipType',
          ]),
          section(
            'commentEnhancement',
            l10n.desktopSettingsCommentEnhancement,
            [
              'commentPlusOneMode',
              'commentPlusOneUploaders',
            ],
          ),
        ]),
      ),
      if (!mobile && LuaService.supported)
        DesktopSettingsCategory(
          id: .scripts,
          group: .management,
          title: LuaManager.title,
          icon: LuaManager.icon,
          bodyBuilder: (_) => const LuaManager(),
          sections: [
            DesktopSettingsSection(
              id: 'scripts',
              title: LuaManager.title,
              entries: [
                DesktopSettingsEntry(
                  id: 'lua.scripts',
                  title: LuaManager.title,
                  aliases: [
                    'lua',
                    'scripts',
                    for (final locale in searchLocales)
                      ...locale.desktopSettingsAliasScripts.split('|'),
                  ],
                ),
              ],
            ),
          ],
        ),
      DesktopSettingsCategory(
        id: .downloads,
        group: .management,
        title: l10n.desktopSettingsDownloadsCategory,
        icon: Icons.folder_outlined,
        sections: sections([
          section('downloads', l10n.desktopSettingsDownloadsCategory, [
            if (mobile) ...[SettingBoxKey.enableDocProvider],
            'offline',
            'downloadPath',
            SettingBoxKey.silentDownImg,
          ]),
          section('cache', l10n.desktopSettingsCache, [
            'maxCacheSize',
            'clearCache',
          ]),
        ]),
      ),
      DesktopSettingsCategory(
        id: .sync,
        group: .management,
        title: l10n.desktopSettingsSyncCategory,
        icon: Icons.cloud_sync_outlined,
        sections: sections([
          section('data', l10n.desktopSettingsImportExport, [
            'transferSettings',
            'transferAccounts',
            'transferAllData',
          ]),
          section('webdav', l10n.settingsWebDavTitle, ['webdav']),
        ]),
      ),
      DesktopSettingsCategory(
        id: .about,
        group: .management,
        title: l10n.settingsAboutTitle,
        icon: Icons.info_outline,
        bodyBuilder: buildDesktopSettingsAbout,
      ),
    ];

    final unassigned = remaining.keys.toList(growable: false);
    if (remaining.isNotEmpty) {
      general.add(
        DesktopSettingsSection(
          id: 'other',
          title: l10n.commonOther,
          entries: [
            for (final MapEntry(:key, :value) in remaining.entries)
              _createEntry(l10n, key, value, advanced: true, mobile: mobile),
          ],
        ),
      );
    }

    return DesktopSettingsCatalog(categories, unassignedLegacyIds: unassigned);
  }

  List<DesktopSettingsMatch> search(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return const [];
    final tokens = normalized.split(RegExp(r'\s+'));
    final matches = <({DesktopSettingsMatch match, int rank, int order})>[];
    var order = 0;

    for (final category in categories) {
      for (final section in category.sections) {
        for (final entry in section.entries) {
          final title = entry.title.toLowerCase();
          final aliases = entry.aliases.map((alias) => alias.toLowerCase());
          final searchText = [
            title,
            entry.subtitle?.toLowerCase() ?? '',
            category.title.toLowerCase(),
            section.title.toLowerCase(),
            ...aliases,
          ].join(' ');
          if (!tokens.every(searchText.contains)) continue;
          matches.add((
            match: DesktopSettingsMatch(
              category: category,
              section: section,
              entry: entry,
            ),
            rank: title == normalized
                ? 0
                : title.startsWith(normalized)
                ? 1
                : title.contains(normalized) || aliases.contains(normalized)
                ? 2
                : 3,
            order: order++,
          ));
        }
      }
    }
    matches.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      return byRank == 0 ? a.order.compareTo(b.order) : byRank;
    });
    return matches.map((item) => item.match).toList(growable: false);
  }
}

DesktopSettingsEntry _createEntry(
  AppLocalizations l10n,
  String id,
  SettingsModel model, {
  required bool advanced,
  required bool mobile,
}) {
  final switchModel = switch (model) {
    SwitchModel() => model,
    SplitModel(:final switchModel) => switchModel,
    _ => null,
  };
  final reset = switchModel == null
      ? model.desktopReset ?? desktopSettingReset(id)
      : SettingPreferenceReset(
          isModified: () =>
              GStorage.setting.get(
                switchModel.setKey,
                defaultValue: switchModel.defaultVal,
              ) !=
              switchModel.defaultVal,
          restore: (_) async {
            await GStorage.setting.delete(switchModel.setKey);
            switchModel.onChanged?.call(switchModel.defaultVal);
          },
          requiresRestart: switchModel.needReboot,
        );
  return DesktopSettingsEntry(
    id: id,
    title: model.effectiveTitle,
    subtitle: model.effectiveSubtitle,
    aliases: switch (id) {
      'defaultVideoQa' ||
      'defaultVideoQaCellular' ||
      'liveQuality' ||
      'liveQualityCellular' => [
        ...l10n.desktopSettingsAliasQuality.split('|'),
        if (l10n.localeName == 'en')
          ...lookupAppLocalizations(const Locale('zh'))
              .desktopSettingsAliasQuality
              .split('|')
              .take(2),
      ],
      'incognito' => l10n.desktopSettingsAliasIncognito.split('|'),
      'themeMode' || 'customColor' => l10n.desktopSettingsAliasTheme.split('|'),
      'navBarSort' when mobile => l10n.desktopSettingsAliasSidebar.split('|'),
      SettingBoxKey.followWheelAuthors => [
        l10n.followWheelGroups,
        l10n.followWheelCreators,
        l10n.followWheelCreators.replaceAll(' ', ''),
        'UP',
      ],
      'pageTransition' => l10n.desktopSettingsAliasMotion.split('|'),
      'watchHistory' => l10n.desktopSettingsAliasHistory.split('|'),
      'downloadPath' ||
      'offline' => l10n.desktopSettingsAliasDownloads.split('|'),
      'webdav' ||
      'transferSettings' => l10n.desktopSettingsAliasSync.split('|'),
      _ => const [],
    },
    isAdvanced: advanced,
    model: model,
    reset: reset,
  );
}

/// Platform controls hidden from the desktop catalog. Existing mobile editors
/// continue to read and write these original preferences.
const _desktopHiddenIds = {
  // Desktop exposes only secondary-list width. Studio owns the home feed.
  'cardWidthLimits',
  SettingBoxKey.horizontalMemberPage,
  SettingBoxKey.horizontalScreen,
  SettingBoxKey.optTabletNav,
  SettingBoxKey.enableMYBar,
  SettingBoxKey.floatingNavBar,
  SettingBoxKey.useSideBar,
  SettingBoxKey.hideSideBarLabel,
  SettingBoxKey.hideTopBar,
  SettingBoxKey.hideBottomBar,
  SettingBoxKey.showHomeSearchButton,
  SettingBoxKey.feedBackEnable,
  SettingBoxKey.authorWheelHaptics,
  SettingBoxKey.showNetworkType,
  SettingBoxKey.setSystemBrightness,
  'barHideType',
  'bilibiliDataPlan',
  'defaultVideoQaCellular',
  'defaultAudioQaCellular',
  'liveQualityCellular',
  'preferCodecsCellular',
  'fullScreenMode',
};

const _legacyBottomBar = {
  SettingBoxKey.enableMYBar,
  SettingBoxKey.showHomeSearchButton,
  SettingBoxKey.floatingNavBar,
};
const _desktopOnly = {
  SettingBoxKey.showWindowTitleBar,
  SettingBoxKey.minimizeOnExit,
  SettingBoxKey.showTrayIcon,
  'useServerSideDecoration',
  SettingBoxKey.desktopLivePreview,
  SettingBoxKey.desktopShowHotBanner,
  SettingBoxKey.pauseOnMinimize,
  SettingBoxKey.showDesktopDanmakuBar,
  'maxVolume',
  SettingBoxKey.keyboardControl,
  SettingBoxKey.enableScrollVolume,
  'downloadPath',
};
