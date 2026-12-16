import 'package:ex_piliplus/pages/setting/models/up_follower_filter_settings.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/widgets/select_dialog.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/recommend_filter.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

List<SettingsModel> recommendSettings(BuildContext context) => [
  upFollowerFilterSetting(context),
  NormalModel(
    desktopId: 'rcmdSource',
    title: context.l10n.settingsHomeRecommendationSource,
    getSubtitle: () => Pref.rcmdSource.localizedLabel(context.l10n),
    leading: const Icon(Icons.swap_horiz_outlined),
    onTap: _showRcmdSourceDialog,
  ),
  SwitchModel(
    title: PlatformUtils.isDesktop
        ? _desktopHistoryLabels(context).$1
        : context.l10n.settingsKeepPreviousRecommendations,
    subtitle: PlatformUtils.isDesktop
        ? _desktopHistoryLabels(context).$2
        : context.l10n.settingsKeepPreviousRecommendationsDescription,
    leading: const Icon(Icons.refresh),
    setKey: SettingBoxKey.enableSaveLastData,
    defaultVal: true,
    onChanged: (value) {
      try {
        Get.find<RcmdController>()
          ..enableSaveLastData = value
          ..lastRefreshAt = null;
      } catch (e) {
        if (kDebugMode) debugPrint('$e');
      }
    },
  ),
  if (!PlatformUtils.isDesktop)
    SwitchModel(
      title: context.l10n.settingsShowLastPosition,
      subtitle: context.l10n.settingsShowLastPositionDescription,
      leading: const Icon(Icons.tips_and_updates_outlined),
      setKey: SettingBoxKey.savedRcmdTip,
      defaultVal: true,
      onChanged: (value) {
        try {
          Get.find<RcmdController>()
            ..savedRcmdTip = value
            ..lastRefreshAt = null;
        } catch (e) {
          if (kDebugMode) debugPrint('$e');
        }
      },
    ),
  getVideoFilterSelectModel(
    context: context,
    title: context.l10n.settingsLikeRatio,
    suffix: '%',
    key: SettingBoxKey.minLikeRatioForRecommend,
    values: [0, 1, 2, 3, 4],
    onChanged: (value) => RecommendFilter.minLikeRatioForRecommend = value,
  ),
  getBanWordModel(
    context: context,
    title: context.l10n.settingsTitleKeywordFilter,
    key: SettingBoxKey.banWordForRecommend,
    onChanged: (value) {
      RecommendFilter.rcmdRegExp = value;
      RecommendFilter.enableFilter = value.pattern.isNotEmpty;
    },
  ),
  getBanWordModel(
    context: context,
    title: context.l10n.settingsCategoryKeywordFilter,
    key: SettingBoxKey.banWordForZone,
    onChanged: (value) {
      VideoHttp.zoneRegExp = value;
      VideoHttp.enableFilter = value.pattern.isNotEmpty;
    },
  ),
  getVideoFilterSelectModel(
    context: context,
    title: context.l10n.settingsVideoDuration,
    suffix: 's',
    key: SettingBoxKey.minDurationForRcmd,
    values: [0, 30, 60, 90, 120],
    onChanged: (value) => RecommendFilter.minDurationForRcmd = value,
  ),
  getVideoFilterSelectModel(
    context: context,
    title: context.l10n.settingsPlayCount,
    key: SettingBoxKey.minPlayForRcmd,
    values: [0, 50, 100, 500, 1000],
    onChanged: (value) => RecommendFilter.minPlayForRcmd = value,
  ),
  SwitchModel(
    title: context.l10n.settingsExemptFollowedUploaders,
    subtitle: context.l10n.settingsExemptFollowedUploadersDescription,
    leading: const Icon(Icons.favorite_border_outlined),
    setKey: SettingBoxKey.exemptFilterForFollowed,
    defaultVal: true,
    onChanged: (value) => RecommendFilter.exemptFilterForFollowed = value,
  ),
  SwitchModel(
    title: context.l10n.settingsApplyFilterToRelatedVideos,
    subtitle: context.l10n.settingsApplyFilterToRelatedVideosDescription,
    leading: const Icon(Icons.explore_outlined),
    setKey: SettingBoxKey.applyFilterToRelatedVideos,
    defaultVal: true,
    onChanged: (value) => RecommendFilter.applyFilterToRelatedVideos = value,
  ),
];

(String, String) _desktopHistoryLabels(BuildContext context) {
  final locale = Localizations.localeOf(context);
  if (locale.languageCode != 'zh') {
    return (
      'Keep recommendation browsing history',
      'Keep the last 5 recommendation batches and scroll positions in this session. Use Back and Forward to revisit them.',
    );
  }
  if (locale.scriptCode == 'Hant' ||
      const {'TW', 'HK', 'MO'}.contains(locale.countryCode)) {
    return (
      '保留推薦瀏覽記錄',
      '在本次使用期間保留最近 5 批推薦及捲動位置，可透過上一批、下一批切換',
    );
  }
  return (
    '保留推荐浏览历史',
    '在本次使用期间保留最近 5 批推荐及滚动位置，可通过上一批、下一批切换',
  );
}

Future<void> _showRcmdSourceDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<RcmdSource>(
    context: context,
    builder: (context) => SelectDialog<RcmdSource>(
      title: context.l10n.settingsHomeRecommendationSource,
      value: Pref.rcmdSource,
      values: RcmdSource.values
          .map((e) => (e, e.localizedLabel(context.l10n)))
          .toList(),
      subtitleBuilder: (context, index, type) {
        if (type == .desktop) {
          return Text(
            context.l10n.settingsDesktopRecommendationSourceDescription,
          );
        }
        return null;
      },
    ),
  );
  if (res != null && context.mounted) {
    await applySettingsRecommendationSource(context, res);
    setState();
  }
}

Future<void> applySettingsRecommendationSource(
  BuildContext context,
  RcmdSource value, {
  bool reset = false,
}) async {
  // 同步旧键（旧版本只有 app / web 二选一），保证降级后语义一致
  if (reset) {
    await GStorage.setting.deleteAll([
      SettingBoxKey.appRcmd,
      SettingBoxKey.rcmdSource,
    ]);
  } else {
    await GStorage.setting.putAll({
      SettingBoxKey.appRcmd: value == RcmdSource.app,
      SettingBoxKey.rcmdSource: value.index,
    });
  }
  try {
    Get.find<RcmdController>()
      ..rcmdSource = value
      ..lastRefreshAt = null
      // 用 onReload 而不是 onRefresh：切换来源后不应把旧来源的列表
      // 拼到新来源的数据前面（"保留上次内容"只在同一来源内生效）
      ..onReload();
  } catch (e) {
    if (kDebugMode) debugPrint('$e');
  }
  if (context.mounted && !reset) {
    SmartDialog.showToast(
      context.l10n.settingsRecommendationSourceChanged(
        value.localizedLabel(context.l10n),
      ),
    );
  }
}
