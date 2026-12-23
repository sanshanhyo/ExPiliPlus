import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/pages/setting/desktop/settings_restart_notice.dart';
import 'package:ex_piliplus/pages/setting/models/bili_smart_skip_settings.dart';
import 'package:ex_piliplus/utils/desktop/window_controller.dart';

import 'dart:io' show Platform, Directory;

import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:ex_piliplus/common/widgets/emote_tooltip.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart'
    show deviceTouchSlop, touchSlopH;
import 'package:ex_piliplus/common/widgets/image_grid/image_grid_view.dart'
    show ImageGridView, ImageModel;
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/http/fav.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/audio_normalization.dart';
import 'package:ex_piliplus/models/common/member/tab_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models/common/super_resolution_type.dart';
import 'package:ex_piliplus/pages/common/slide/common_slide_page.dart';
import 'package:ex_piliplus/pages/home/controller.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/widgets/select_dialog.dart';
import 'package:ex_piliplus/pages/setting/widgets/slider_dialog.dart';
import 'package:ex_piliplus/pages/sponsor_block/view.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/filtering_text.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/update.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/android/bindings.g.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

List<SettingsModel> extraSettings(BuildContext context) {
  final l10n = context.l10n;
  return [
    if (PlatformUtils.isDesktop) ...[
      SwitchModel(
        title: l10n.settingsMinimizeOnExit,
        leading: const Icon(Icons.exit_to_app),
        setKey: SettingBoxKey.minimizeOnExit,
        defaultVal: true,
        onChanged: (value) {
          try {
            WindowController.instance.minimizeOnExit = value;
          } catch (_) {}
        },
      ),
      NormalModel(
        desktopId: 'downloadPath',
        title: l10n.settingsCachePath,
        getSubtitle: () => downloadPath,
        leading: const Icon(Icons.storage),
        onTap: _showDownPathDialog,
      ),
    ] else if (Platform.isAndroid)
      SwitchModel(
        title: l10n.settingsEnableDocProvider,
        subtitle: l10n.settingsEnableDocProviderDescription,
        leading: const Icon(Icons.storage),
        setKey: SettingBoxKey.enableDocProvider,
        defaultVal: Pref.enableDocProvider,
        onChanged: AndroidHelper.updateDocProvider,
      ),
    SplitModel(
      normalModel: NormalModel.split(
        title: l10n.settingsSponsorBlock,
        subtitle: l10n.settingsTapToConfigure,
        leading: const Icon(CustomIcons.shield_play_arrow),
      ),
      switchModel: SwitchModel.split(
        defaultVal: false,
        setKey: SettingBoxKey.enableSponsorBlock,
        onTap: (context) => openNamedSettingsDetail<void>(
          context,
          route: '/sponsorBlock',
          title: l10n.settingsSponsorBlock,
          builder: (_) => const SponsorBlockPage(),
        ),
      ),
    ),
    biliSmartSkipSetting(context),
    biliSmartSkipDetailSetting(context),
    PopupModel<SkipType>(
      desktopId: 'pgcSkipType',
      title: l10n.settingsAnimeIntroOutroSkip,
      leading: const Icon(MdiIcons.debugStepOver),
      value: () => Pref.pgcSkipType,
      items: SkipType.values,
      labelBuilder: (value) => value.localizedLabel(l10n),
      onSelected: (value, setState) => GStorage.setting
          .put(SettingBoxKey.pgcSkipType, value.index)
          .whenComplete(setState),
    ),
    SwitchModel(
      title: l10n.settingsVideoChapters,
      leading: const Icon(CustomIcons.view_headline_rotate_90),
      setKey: SettingBoxKey.showViewPoints,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsRelatedVideos,
      leading: const Icon(MdiIcons.motionPlayOutline),
      setKey: SettingBoxKey.showRelatedVideo,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsExpandVideoDescription,
      leading: const Icon(Icons.expand_more),
      setKey: SettingBoxKey.alwaysExpandIntroPanel,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsExpandVideoDescriptionLandscape,
      leading: const Icon(Icons.expand_more),
      setKey: SettingBoxKey.expandIntroPanelH,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsLandscapeEpisodeTabs,
      leading: const Icon(Icons.format_list_numbered_rtl_sharp),
      setKey: SettingBoxKey.horizontalSeasonPanel,
      defaultVal: Pref.horizontalScreen,
    ),
    SwitchModel(
      title: l10n.settingsLandscapeUploaderSidebar,
      leading: const Icon(Icons.account_circle_outlined),
      setKey: SettingBoxKey.horizontalMemberPage,
      defaultVal: Pref.horizontalScreen,
    ),
    SwitchModel(
      title: l10n.settingsLandscapeImagePreview,
      leading: const Icon(Icons.photo_outlined),
      setKey: SettingBoxKey.horizontalPreview,
      defaultVal: false,
      onChanged: (value) => ImageGridView.horizontalPreview = value,
    ),
    SwitchModel(
      title: l10n.settingsVideoWarnings,
      leading: const Icon(Icons.warning_amber_rounded),
      setKey: SettingBoxKey.showArgueMsg,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsReverseEpisodesFromFirst,
      subtitle: l10n.settingsReverseEpisodesFromFirstDescription,
      leading: const Icon(MdiIcons.sort),
      setKey: SettingBoxKey.reverseFromFirst,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsDisableSslVerification,
      subtitle: l10n.settingsDisableSslVerificationDescription,
      leading: const Icon(Icons.security),
      needReboot: true,
      setKey: SettingBoxKey.badCertificateCallback,
    ),
    SwitchModel(
      title: l10n.settingsContinuePartPrompt,
      leading: const Icon(Icons.local_parking),
      setKey: SettingBoxKey.continuePlayingPart,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsExternalBrowser,
      leading: const Icon(Icons.open_in_browser),
      setKey: SettingBoxKey.openInBrowser,
      defaultVal: false,
    ),
    NormalModel(
      desktopId: 'touchSlopH',
      title: l10n.settingsHorizontalSwipeThreshold,
      getSubtitle: () => l10n.settingsCurrentAndSystemDefault(
        Pref.touchSlopH.toString(),
        deviceTouchSlop.toString(),
      ),
      onTap: _showTouchSlopDialog,
      leading: const Icon(Icons.pan_tool_alt_outlined),
    ),
    NormalModel(
      desktopId: 'refreshDragPercentage',
      title: l10n.settingsRefreshDragDistance,
      leading: const Icon(Icons.refresh),
      getSubtitle: () =>
          l10n.settingsCurrentMultiplier(Pref.refreshDragPercentage.toString()),
      onTap: _showRefreshDragDialog,
    ),
    NormalModel(
      desktopId: 'refreshDisplacement',
      title: l10n.settingsRefreshIndicatorHeight,
      leading: const Icon(Icons.height),
      getSubtitle: () =>
          l10n.settingsCurrentValue(Pref.refreshDisplacement.toString()),
      onTap: _showRefreshDialog,
    ),
    SwitchModel(
      title: l10n.settingsTrendingRecommendations,
      subtitle: l10n.settingsTrendingRecommendationsDescription,
      leading: const Icon(Icons.local_fire_department_outlined),
      setKey: SettingBoxKey.showHotRcmd,
      defaultVal: false,
      needReboot: true,
    ),
    if (kDebugMode || Platform.isAndroid)
      NormalModel(
        desktopId: 'audioNormalization',
        title: l10n.settingsAudioNormalization,
        leading: const Icon(Icons.multitrack_audio),
        getSubtitle: () {
          final audioNormalization =
              AudioNormalization.localizedTitleFromConfig(
                Pref.audioNormalization,
                l10n,
              );
          String fallback = Pref.fallbackNormalization;
          if (fallback == '0') {
            fallback = '';
          } else {
            fallback = l10n.settingsFallbackValue(
              AudioNormalization.localizedTitleFromConfig(fallback, l10n),
            );
          }
          return '${l10n.settingsCurrentValue(audioNormalization)}$fallback';
        },
        onTap: audioNormalization,
      ),
    NormalModel(
      desktopId: 'superResolutionType',
      title: l10n.settingsSuperResolution,
      leading: const Icon(Icons.stay_current_landscape_outlined),
      getSubtitle: () => l10n.settingsSuperResolutionDescription(
        Pref.superResolutionType.localizedLabel(l10n),
      ),
      onTap: _showSuperResolutionDialog,
    ),
    SwitchModel(
      title: l10n.settingsPreinitializePlayer,
      subtitle: l10n.settingsPreinitializePlayerDescription,
      leading: const Icon(Icons.play_circle_outlined),
      setKey: SettingBoxKey.preInitPlayer,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsHomePageAnimation,
      leading: const Icon(Icons.home_outlined),
      setKey: SettingBoxKey.mainTabBarView,
      defaultVal: PlatformUtils.isDesktop || Pref.usesPhoneDrawer,
      needReboot: true,
    ),
    SwitchModel(
      title: l10n.settingsSearchSuggestions,
      leading: const Icon(Icons.search),
      setKey: SettingBoxKey.searchSuggestion,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsSearchHistory,
      leading: const Icon(Icons.history),
      setKey: SettingBoxKey.recordSearchHistory,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsShowDecorations,
      leading: const Icon(MdiIcons.stickerCircleOutline),
      setKey: SettingBoxKey.showDecorate,
      defaultVal: true,
      onChanged: (value) => PendantAvatar.showDecorate = value,
    ),
    SwitchModel(
      title: l10n.settingsEnableEmoteTooltip,
      subtitle: l10n.settingsEnableEmoteTooltipDescription,
      leading: const Icon(Icons.emoji_emotions_outlined),
      setKey: SettingBoxKey.enableEmoteTooltip,
      defaultVal: false,
      onChanged: (value) => enableEmoteTooltip = value,
    ),
    SwitchModel(
      title: l10n.settingsFanMedals,
      leading: const Icon(MdiIcons.medalOutline),
      setKey: SettingBoxKey.showMedal,
      defaultVal: true,
      onChanged: (value) => GlobalData().showMedal = value,
    ),
    SwitchModel(
      title: l10n.settingsLivePhotoPreview,
      subtitle: l10n.settingsLivePhotoPreviewDescription,
      leading: const Icon(Icons.image_outlined),
      setKey: SettingBoxKey.enableLivePhoto,
      defaultVal: true,
      onChanged: (value) => ImageModel.enableLivePhoto = value,
    ),
    SwitchModel(
      title: l10n.settingsSeekPreviewThumbnails,
      leading: const Icon(Icons.preview_outlined),
      setKey: SettingBoxKey.showSeekPreview,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsDanmakuHeatmap,
      subtitle: l10n.settingsDanmakuHeatmapDescription,
      leading: const Icon(Icons.show_chart),
      setKey: SettingBoxKey.showDmChart,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsSwipeToCloseSecondaryPages,
      leading: const Icon(CustomIcons.touch_app_rotate_270),
      setKey: SettingBoxKey.slideDismissReplyPage,
      defaultVal: Platform.isIOS,
      onChanged: (value) => CommonSlideMixin.slideDismissReplyPage = value,
    ),
    SwitchModel(
      title: l10n.settingsPinchToShrinkVideo,
      leading: const Icon(Icons.pinch),
      setKey: SettingBoxKey.enableShrinkVideoSize,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsDragSubtitles,
      leading: const Icon(MdiIcons.dragVariant),
      setKey: SettingBoxKey.enableDragSubtitle,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsAnimeSchedule,
      leading: const Icon(MdiIcons.chartTimelineVariantShimmer),
      setKey: SettingBoxKey.showPgcTimeline,
      defaultVal: true,
      needReboot: true,
    ),
    SwitchModel(
      title: l10n.settingsSilentImageDownload,
      subtitle: l10n.settingsSilentImageDownloadDescription,
      leading: const Icon(Icons.download_for_offline_outlined),
      setKey: SettingBoxKey.silentDownImg,
      defaultVal: false,
      onChanged: (value) => ImageUtils.silentDownImg = value,
    ),
    SwitchModel(
      title: l10n.settingsImageContextMenu,
      leading: const Icon(Icons.menu),
      setKey: SettingBoxKey.enableImgMenu,
      defaultVal: false,
      onChanged: (value) => ImageGridView.enableImgMenu = value,
    ),
    SwitchModel(
      setKey: SettingBoxKey.feedBackEnable,
      onChanged: (value) {
        enableFeedback = value;
        feedBack();
      },
      leading: const Icon(Icons.vibration_outlined),
      title: l10n.settingsHapticFeedback,
      subtitle: l10n.settingsHapticFeedbackDescription,
    ),
    if (!PlatformUtils.isDesktop)
      SwitchModel(
        setKey: SettingBoxKey.authorWheelHaptics,
        defaultVal: Pref.authorWheelHapticsDefault,
        leading: const Icon(Icons.vibration_outlined),
        title: Localizations.localeOf(context).languageCode == 'zh'
            ? '动态轮盘触觉反馈'
            : 'Feed wheel haptics',
      ),
    SwitchModel(
      title: l10n.settingsTrendingSearches,
      subtitle: l10n.settingsTrendingSearchesDescription,
      leading: const Icon(Icons.data_thresholding_outlined),
      setKey: SettingBoxKey.enableHotKey,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsSearchDiscovery,
      subtitle: l10n.settingsSearchDiscoveryDescription,
      leading: const Icon(Icons.search_outlined),
      setKey: SettingBoxKey.enableSearchRcmd,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsDefaultSearchTerm,
      subtitle: l10n.settingsDefaultSearchTermDescription,
      leading: const Icon(Icons.whatshot_outlined),
      setKey: SettingBoxKey.enableSearchWord,
      defaultVal: false,
      onChanged: (val) {
        try {
          final controller = Get.find<HomeController>()..enableSearchWord = val;
          if (val) {
            controller.querySearchDefault();
          } else {
            controller.defaultSearch.value = '';
          }
        } catch (_) {}
      },
    ),
    SwitchModel(
      title: l10n.settingsQuickFavorite,
      subtitle: l10n.settingsQuickFavoriteDescription,
      leading: const Icon(Icons.bookmark_add_outlined),
      setKey: SettingBoxKey.enableQuickFav,
      onTap: _showFavDialog,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsAiSummary,
      subtitle: l10n.settingsAiSummaryDescription,
      leading: const Icon(Icons.engineering_outlined),
      setKey: SettingBoxKey.enableAi,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsDisableReceivedLikes,
      subtitle: l10n.settingsDisableReceivedLikesDescription,
      leading: const Icon(Icons.beach_access_outlined),
      setKey: SettingBoxKey.disableLikeMsg,
      defaultVal: false,
    ),
    SwitchModel(
      title: l10n.settingsHttp2,
      leading: const Icon(Icons.swap_horizontal_circle_outlined),
      setKey: SettingBoxKey.enableHttp2,
      defaultVal: false,
      needReboot: true,
    ),
    NormalModel(
      desktopId: 'retryCount',
      title: l10n.settingsRetryCount,
      subtitle: l10n.settingsZeroDisables,
      leading: const Icon(Icons.repeat),
      onTap: _showReplyCountDialog,
    ),
    NormalModel(
      desktopId: 'retryDelay',
      title: l10n.settingsRetryDelay,
      subtitle: l10n.settingsRetryDelayDescription,
      leading: const Icon(Icons.more_time_outlined),
      onTap: _showReplyDelayDialog,
    ),
    NormalModel(
      desktopId: 'memberTab',
      title: l10n.settingsMemberDefaultTab,
      leading: const Icon(Icons.tab),
      getSubtitle: () => l10n.settingsCurrentlyPrioritize(
        Pref.memberTab.localizedTitle(l10n),
      ),
      onTap: _showMemberTabDialog,
    ),
    SwitchModel(
      title: l10n.settingsUploaderShopTab,
      leading: const Icon(Icons.shop_outlined),
      setKey: SettingBoxKey.showMemberShop,
      defaultVal: false,
      onChanged: (value) => MemberTabType.showMemberShop = value,
    ),
    SplitModel(
      normalModel: NormalModel.split(
        title: l10n.settingsProxy,
        subtitle: l10n.settingsProxyDescription,
        leading: const Icon(Icons.airplane_ticket_outlined),
      ),
      switchModel: SwitchModel.split(
        defaultVal: false,
        setKey: SettingBoxKey.enableSystemProxy,
        onTap: _showProxyDialog,
      ),
    ),
    NormalModel(
      desktopId: 'maxCacheSize',
      title: l10n.settingsMaximumCacheSize,
      getSubtitle: () => l10n.settingsCurrentMaximumCacheSize(
        Pref.maxCacheSize.formatSize,
      ),
      leading: const Icon(Icons.delete_outlined),
      onTap: _showCacheDialog,
    ),
    SwitchModel(
      title: l10n.settingsCheckForUpdates,
      subtitle: l10n.settingsCheckForUpdatesDescription,
      leading: const Icon(Icons.system_update_alt),
      setKey: SettingBoxKey.autoUpdate,
      defaultVal: true,
      onChanged: (val) {
        if (val) {
          Update.checkUpdate(false);
        }
      },
    ),
  ];
}

Future<void> audioNormalization(
  BuildContext context,
  VoidCallback setState, {
  bool fallback = false,
}) async {
  final key = fallback
      ? SettingBoxKey.fallbackNormalization
      : SettingBoxKey.audioNormalization;
  final res = await showGlassDialog<String>(
    context: context,
    builder: (context) {
      String audioNormalization = fallback
          ? Pref.fallbackNormalization
          : Pref.audioNormalization;
      Set<String> values = {
        '0',
        '1',
        if (!fallback) '2',
        audioNormalization,
        '3',
      };
      return SelectDialog<String>(
        title: fallback
            ? context.l10n.settingsFallbackNormalization
            : context.l10n.settingsAudioNormalization,
        toggleable: true,
        value: audioNormalization,
        values: values
            .map(
              (e) => (
                e,
                switch (e) {
                  '0' => AudioNormalization.disable.localizedTitle(
                    context.l10n,
                  ),
                  '1' => AudioNormalization.dynaudnorm.localizedTitle(
                    context.l10n,
                  ),
                  '2' => AudioNormalization.loudnorm.localizedTitle(
                    context.l10n,
                  ),
                  '3' => AudioNormalization.custom.localizedTitle(
                    context.l10n,
                  ),
                  _ => e,
                },
              ),
            )
            .toList(),
      );
    },
  );
  if (res != null && context.mounted) {
    if (res == '3') {
      String param = '';
      await showGlassDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.settingsCustomParameters),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              Text(context.l10n.settingsAudioNormalizationParameterHelp),
              TextField(
                autofocus: true,
                onChanged: (value) => param = value,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                context.l10n.commonCancel,
                style: TextStyle(color: ColorScheme.of(context).outline),
              ),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                GStorage.setting.put(key, param);
                if (!fallback &&
                    AudioNormalization.loudnormRegExp.hasMatch(param)) {
                  audioNormalization(context, setState, fallback: true);
                }
                setState();
              },
              child: Text(context.l10n.commonConfirm),
            ),
          ],
        ),
      );
    } else {
      GStorage.setting.put(key, res);
      if (res == '2') {
        audioNormalization(context, setState, fallback: true);
      }
      setState();
    }
  }
}

void _showDownPathDialog(BuildContext context, VoidCallback setState) {
  showGlassDialog(
    context: context,
    builder: (context) => SimpleDialog(
      clipBehavior: Clip.hardEdge,
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        DialogOption(
          onPressed: () {
            Get.back();
            PathUtils.openDir(downloadPath);
          },
          child: Text(context.l10n.downloadOpenLocalFolder),
        ),
        DialogOption(
          onPressed: () {
            Get.back();
            Utils.copyText(downloadPath);
          },
          child: Text(
            context.l10n.commonCopyLink,
            style: const TextStyle(fontSize: 14),
          ),
        ),
        DialogOption(
          onPressed: () {
            Get.back();
            final defPath = defDownloadPath;
            if (downloadPath == defPath) return;
            downloadPath = defPath;
            setState();
            Get.find<DownloadService>().initDownloadList();
            GStorage.setting.delete(SettingBoxKey.downloadPath);
          },
          child: Text(
            context.l10n.settingsReset,
            style: const TextStyle(fontSize: 14),
          ),
        ),
        DialogOption(
          onPressed: () async {
            Get.back();
            final path = await FilePicker.getDirectoryPath(
              initialDirectory: Directory(downloadPath).existsSync()
                  ? downloadPath
                  : null,
            );
            if (path == null || path == downloadPath) return;
            downloadPath = path;
            setState();
            Get.find<DownloadService>().initDownloadList();
            GStorage.setting.put(SettingBoxKey.downloadPath, path);
          },
          child: Text(
            context.l10n.settingsSetNewPath,
            style: const TextStyle(fontSize: 14),
          ),
        ),
      ],
    ),
  );
}

void _showTouchSlopDialog(BuildContext context, VoidCallback setState) {
  String initialValue = Pref.touchSlopH.toString();
  showGlassDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsHorizontalSwipeThreshold),
      content: TextFormField(
        autofocus: true,
        initialValue: initialValue,
        keyboardType: const .numberWithOptions(decimal: true),
        onChanged: (value) => initialValue = value,
        inputFormatters: FilteringText.decimal,
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            context.l10n.commonCancel,
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () async {
            try {
              final val = double.parse(initialValue);
              Get.back();
              touchSlopH = val;
              await GStorage.setting.put(SettingBoxKey.touchSlopH, val);
              setState();
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
}

Future<void> _showRefreshDragDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: Text(context.l10n.settingsRefreshDragDistance),
      min: 0.1,
      max: 0.5,
      divisions: 8,
      precise: 2,
      value: Pref.refreshDragPercentage,
      suffix: 'x',
    ),
  );
  if (res != null) {
    kDragContainerExtentPercentage = res;
    await GStorage.setting.put(SettingBoxKey.refreshDragPercentage, res);
    setState();
  }
}

Future<void> _showRefreshDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: Text(context.l10n.settingsRefreshIndicatorHeight),
      min: 10.0,
      max: 100.0,
      divisions: 9,
      value: Pref.refreshDisplacement,
    ),
  );
  if (res != null) {
    displacement = res;
    await GStorage.setting.put(SettingBoxKey.refreshDisplacement, res);
    if (WidgetsBinding.instance.rootElement case final context?) {
      context.visitChildElements(_visitor);
    }
    setState();
  }
}

void _visitor(Element context) {
  if (!context.mounted) return;
  if (context.widget is RefreshIndicator) {
    context.markNeedsBuild();
  } else {
    context.visitChildren(_visitor);
  }
}

Future<void> _showSuperResolutionDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<SuperResolutionType>(
    context: context,
    builder: (context) => SelectDialog<SuperResolutionType>(
      title: context.l10n.settingsSuperResolution,
      value: Pref.superResolutionType,
      values: SuperResolutionType.values
          .map((e) => (e, e.localizedLabel(context.l10n)))
          .toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.superResolutionType,
      res.index,
    );
    setState();
  }
}

Future<void> _showFavDialog(BuildContext context) async {
  if (Accounts.main.isLogin) {
    final res = await FavHttp.allFavFolders(Accounts.main.mid);
    if (res case Success(:final response)) {
      final list = response.list;
      if (list == null || list.isEmpty) {
        return;
      }
      final quickFavId = Pref.quickFavId;
      if (!context.mounted) return;
      showGlassDialog(
        context: context,
        builder: (context) => AlertDialog(
          clipBehavior: Clip.hardEdge,
          title: Text(context.l10n.settingsChooseDefaultFavorite),
          contentPadding: const EdgeInsets.only(top: 5, bottom: 18),
          content: SingleChildScrollView(
            child: RadioGroup(
              onChanged: (value) {
                Get.back();
                GStorage.setting.put(SettingBoxKey.quickFavId, value);
                SmartDialog.showToast(context.l10n.settingsSucceeded);
              },
              groupValue: quickFavId,
              child: Column(
                children: list
                    .map(
                      (item) => RadioListTile(
                        toggleable: true,
                        dense: true,
                        title: Text(item.title),
                        value: item.id,
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ),
      );
    } else {
      res.toast();
    }
  }
}

Future<void> _showReplyCountDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: Text(context.l10n.settingsRetryCount),
      min: 0,
      max: 8,
      divisions: 8,
      precise: 0,
      value: Pref.retryCount.toDouble(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.retryCount, res.toInt());
    if (!context.mounted) return;
    setState();
    showSettingsRestartNotice(context);
  }
}

Future<void> _showReplyDelayDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: Text(context.l10n.settingsRetryDelay),
      min: 0,
      max: 1000,
      divisions: 10,
      precise: 0,
      value: Pref.retryDelay.toDouble(),
      suffix: 'ms',
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.retryDelay, res.toInt());
    if (!context.mounted) return;
    setState();
    showSettingsRestartNotice(context);
  }
}

Future<void> _showMemberTabDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<MemberTabType>(
    context: context,
    builder: (context) => SelectDialog<MemberTabType>(
      title: context.l10n.settingsMemberDefaultTab,
      value: Pref.memberTab,
      values: MemberTabType.values
          .map((e) => (e, e.localizedTitle(context.l10n)))
          .toList(),
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.memberTab, res.index);
    setState();
  }
}

void _showProxyDialog(BuildContext context) {
  String systemProxyHost = Pref.systemProxyHost;
  String systemProxyPort = Pref.systemProxyPort;

  showGlassDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsProxy),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          TextFormField(
            initialValue: systemProxyHost,
            decoration: glassInput(
              context,
              InputDecoration(
                isDense: true,
                labelText: context.l10n.settingsProxyHostHint,
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
            ),
            onChanged: (e) => systemProxyHost = e,
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: systemProxyPort,
            keyboardType: TextInputType.number,
            decoration: glassInput(
              context,
              InputDecoration(
                isDense: true,
                labelText: context.l10n.settingsProxyPortHint,
                border: const OutlineInputBorder(
                  borderRadius: .all(.circular(6)),
                ),
              ),
            ),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (e) => systemProxyPort = e,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            context.l10n.commonCancel,
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () {
            Get.back();
            GStorage.setting.put(
              SettingBoxKey.systemProxyHost,
              systemProxyHost,
            );
            GStorage.setting.put(
              SettingBoxKey.systemProxyPort,
              systemProxyPort,
            );
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
}

void _showCacheDialog(BuildContext context, VoidCallback setState) {
  final settingsContext = context;
  String valueStr = '';
  showGlassDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.settingsMaximumCacheSize),
      content: TextField(
        maxLength: 6,
        autofocus: true,
        onChanged: (value) => valueStr = value,
        keyboardType: TextInputType.number,
        inputFormatters: FilteringText.decimal,
        decoration: glassInput(
          context,
          const InputDecoration(suffixText: 'MB'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            context.l10n.commonCancel,
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () async {
            try {
              final val = num.parse(valueStr);
              final bytes = val * 1024 * 1024;
              Get.back();
              if (bytes == Pref.maxCacheSize) return;
              await GStorage.setting.put(SettingBoxKey.maxCacheSize, bytes);
              if (!settingsContext.mounted) return;
              setState();
              showSettingsRestartNotice(settingsContext);
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: Text(context.l10n.commonConfirm),
        ),
      ],
    ),
  );
}
