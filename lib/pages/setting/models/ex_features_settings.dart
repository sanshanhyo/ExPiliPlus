import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/pages/setting/models/bili_smart_skip_settings.dart';
import 'package:yuri/models/common/app_font_family.dart';
import 'package:yuri/models/common/app_language.dart';
import 'package:yuri/models/common/comment_plus_one_mode.dart';
import 'package:yuri/models/common/theme/theme_color_type.dart';
import 'package:yuri/pages/dynamic_banned_up_list/view.dart';
import 'package:yuri/pages/dynamics/controller.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:yuri/pages/setting/models/comment_author_filter_settings.dart';
import 'package:yuri/pages/setting/models/model.dart';
import 'package:yuri/pages/setting/models/up_follower_filter_settings.dart';
import 'package:yuri/pages/setting/pages/comment_plus_one_uploader_list.dart';
import 'package:yuri/pages/setting/pages/ai_comment_filter.dart';
import 'package:yuri/pages/setting/slide_color_picker.dart';
import 'package:yuri/pages/sync_play/view.dart';
import 'package:yuri/pages/setting/widgets/app_font_family_dialog.dart';
import 'package:yuri/pages/setting/widgets/select_dialog.dart';
import 'package:yuri/pages/setting/widgets/slider_dialog.dart';
import 'package:yuri/services/app_locale_controller.dart';
import 'package:yuri/services/app_font_manager.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/services/ojinjinnet_nano.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

List<SettingsModel> exFeatureSettings(BuildContext context) {
  final l10n = context.l10n;
  return [
    NormalModel(
      desktopId: 'appLanguage',
      getTitle: () => l10n.settingsAppLanguage,
      getSubtitle: () => l10n.settingsCurrentLanguage(
        Pref.appLanguage.localizedName(l10n),
      ),
      leading: const Icon(Icons.language_outlined),
      onTap: _showAppLanguageDialog,
    ),
    biliSmartSkipSetting(context),
    if (OjinjinNano.isSupported) aiCommentFilterSetting(context),
    NormalModel(
      desktopId: 'syncPlay',
      getTitle: () => l10n.syncPlayTitle,
      getSubtitle: () => l10n.syncPlaySettingsSubtitle,
      leading: const Icon(Icons.groups_2_outlined),
      getTrailing: (_) => const Icon(Icons.chevron_right),
      onTap: (context, _) {
        final settings = DesktopSettingsNavigator.maybeOf(context);
        if (settings == null) {
          Get.toNamed('/syncPlay');
        } else {
          settings.push<void>(
            l10n.syncPlayTitle,
            (_) => const SyncPlayPage(embedded: true, showHeader: false),
          );
        }
      },
    ),
    NormalModel(
      desktopId: 'prediction',
      getTitle: () => l10n.predictionSquareTitle,
      getSubtitle: () => l10n.predictionSquareNativeSubtitle,
      leading: const Icon(Icons.poll_outlined),
      getTrailing: (_) => const Icon(Icons.chevron_right),
      onTap: (context, _) => Get.toNamed('/prediction'),
    ),
    NormalModel(
      desktopId: 'appFont',
      getTitle: () => l10n.settingsAppFont,
      getSubtitle: () => l10n.settingsCurrentValue(
        Pref.appFontFamily.localizedLabel(l10n),
      ),
      leading: const Icon(Icons.font_download_outlined),
      onTap: showSettingsAppFontFamilyDialog,
    ),
    NormalModel(
      desktopId: 'appFontWeight',
      getTitle: () => l10n.settingsAppFontWeight,
      getSubtitle: () => l10n.settingsTapToConfigure,
      leading: const Icon(Icons.text_fields),
      onTap: (context, _) => _showFontWeightDialog(context),
    ),
    SwitchModel(
      getTitle: () => l10n.settingsEnablePermanentDynamicBlock,
      getSubtitle: () => l10n.settingsEnablePermanentDynamicBlockDescription,
      leading: const Icon(Icons.visibility_off_outlined),
      setKey: SettingBoxKey.enablePermanentDynamicBlock,
      defaultVal: false,
      onChanged: (_) {
        if (Get.isRegistered<DynamicsController>()) {
          Get.find<DynamicsController>().reloadDynamicTabs();
        }
      },
    ),
    NormalModel(
      desktopId: 'dynamicBlockedUps',
      getTitle: () => l10n.settingsDynamicBlockedUpList,
      getSubtitle: () => l10n.settingsDynamicBlockedUpCount(
        Pref.dynamicBannedMids.length,
      ),
      leading: const Icon(Icons.manage_accounts_outlined),
      getTrailing: (_) => const Icon(Icons.chevron_right),
      onTap: (context, setState) {
        final settings = DesktopSettingsNavigator.maybeOf(context);
        final page = settings == null
            ? MobilePageRoute.openBuilder<void>(
                () => const DynamicBannedUpListPage(),
              )
            : settings.push<void>(
                l10n.settingsDynamicBlockedUpList,
                (_) => const DynamicBannedUpListPage(),
                hasOwnTitle: true,
              );
        page?.whenComplete(setState);
      },
    ),
    NormalModel(
      desktopId: 'commentPlusOneMode',
      getTitle: () => l10n.settingsCommentPlusOneMode,
      getSubtitle: () => l10n.settingsCurrentValue(
        switch (Pref.commentPlusOneMode) {
          CommentPlusOneMode.disabled => l10n.settingsCommentPlusOneModeOff,
          CommentPlusOneMode.allVideos => l10n.settingsCommentPlusOneModeAll,
          CommentPlusOneMode.selectedUploaders =>
            l10n.settingsCommentPlusOneModeSelectedUploaders,
        },
      ),
      leading: const Icon(Icons.add_reaction_outlined),
      onTap: (context, setState) async {
        final selected = await showGlassDialog<CommentPlusOneMode>(
          context: context,
          builder: (context) => SelectDialog<CommentPlusOneMode>(
            title: l10n.settingsCommentPlusOneMode,
            value: Pref.commentPlusOneMode,
            values: [
              (
                CommentPlusOneMode.allVideos,
                l10n.settingsCommentPlusOneModeAll,
              ),
              (
                CommentPlusOneMode.selectedUploaders,
                l10n.settingsCommentPlusOneModeSelectedUploaders,
              ),
              (
                CommentPlusOneMode.disabled,
                l10n.settingsCommentPlusOneModeOff,
              ),
            ],
          ),
        );
        if (selected == null) return;
        await Pref.setCommentPlusOneMode(selected);
        setState();
      },
    ),
    NormalModel(
      desktopId: 'commentPlusOneUploaders',
      getTitle: () => l10n.settingsCommentPlusOneUploaderList,
      getSubtitle: () => l10n.commentPlusOneUploaderCount(
        Pref.commentPlusOneUpMids.length,
      ),
      leading: const Icon(Icons.manage_accounts_outlined),
      getTrailing: (_) => const Icon(Icons.chevron_right),
      onTap: (context, setState) {
        final settings = DesktopSettingsNavigator.maybeOf(context);
        final page = settings == null
            ? MobilePageRoute.openBuilder<void>(
                () => const CommentPlusOneUploaderListPage(),
              )
            : settings.push<void>(
                l10n.settingsCommentPlusOneUploaderList,
                (_) => const CommentPlusOneUploaderListPage(),
                hasOwnTitle: true,
              );
        page?.whenComplete(setState);
      },
    ),
    upFollowerFilterSetting(context),
    ...commentAuthorFilterSettings(context),
    SwitchModel(
      getTitle: () => l10n.settingsUploaderProfileShuffle,
      leading: const Icon(Icons.shuffle),
      setKey: SettingBoxKey.showRandomVideoButton,
      defaultVal: false,
    ),
    SwitchModel(
      getTitle: () => l10n.settingsAutoLikeOpenedVideos,
      getSubtitle: () => l10n.settingsAutoLikeOpenedVideosDescription,
      leading: const Icon(Icons.thumb_up_alt_outlined),
      setKey: SettingBoxKey.autoLikeOpenedVideo,
      defaultVal: false,
    ),
    SwitchModel(
      getTitle: () => l10n.settingsEnableGifRecord,
      leading: const Icon(Icons.gif_box_outlined),
      setKey: SettingBoxKey.showFsGifBtn,
      defaultVal: true,
    ),
    SwitchModel(
      title: l10n.settingsHomeSearchButton,
      subtitle: l10n.settingsHomeSearchButtonDescription,
      leading: const Icon(Icons.search_outlined),
      setKey: SettingBoxKey.showHomeSearchButton,
      defaultVal: false,
    ),
    NormalModel(
      desktopId: 'historyStats',
      getTitle: () => l10n.statisticsTitle,
      leading: const Icon(Icons.insights_outlined),
      getTrailing: (_) => const Icon(Icons.chevron_right),
      onTap: (context, _) => Get.toNamed('/historyStats'),
    ),
    NormalModel(
      desktopId: 'onboarding',
      getTitle: () => l10n.settingsOpenOnboarding,
      getSubtitle: () => l10n.settingsOpenOnboardingDescription,
      leading: const Icon(Icons.auto_awesome_outlined),
      onTap: (context, _) {
        final window = DesktopSettingsNavigator.maybeOf(context);
        if (window == null) {
          Get.toNamed<void>('/onboarding');
        } else {
          window.replaceWindow('/onboarding');
        }
      },
    ),
    customThemeColorSetting(context),
  ];
}

NormalModel customThemeColorSetting(BuildContext context) {
  final l10n = context.l10n;
  return NormalModel(
    desktopId: 'customThemeColor',
    getTitle: () => l10n.settingsCustomThemeColor,
    getSubtitle: () {
      final color = Pref.customThemeColor;
      if (color == null) {
        return l10n.settingsCustomThemeColorDisabled;
      }
      return Pref.dynamicColor
          ? l10n.settingsCustomThemeColorSavedOverridden(_colorHex(color))
          : l10n.settingsCurrentValue(_colorHex(color));
    },
    getTrailing: (theme) {
      final color = Pref.customThemeColor;
      return color == null
          ? const Icon(Icons.colorize_outlined)
          : Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: theme.colorScheme.outline),
              ),
            );
    },
    leading: const Icon(Icons.palette_outlined),
    onTap: _showCustomThemeColorDialog,
  );
}

String _colorHex(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}';

Future<void> _showAppLanguageDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final l10n = context.l10n;
  final current = Pref.appLanguage;
  final selected = await showGlassDialog<AppLanguage>(
    context: context,
    builder: (context) => SelectDialog<AppLanguage>(
      value: current,
      title: l10n.languagePickerTitle,
      values: AppLanguage.values
          .map((language) => (language, language.localizedName(l10n)))
          .toList(growable: false),
    ),
  );
  if (selected == null || selected == current) return;
  await AppLocaleController.setLanguage(selected);
  if (context.mounted) setState();
}

Future<void> _showCustomThemeColorDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final l10n = context.l10n;
  final current = Pref.customThemeColor;
  await showGlassDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      clipBehavior: Clip.hardEdge,
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      title: Text(l10n.settingsCustomThemeColor),
      content: SlideColorPicker(
        color: current ?? colorThemeTypes[Pref.customColor].color,
        showResetBtn: true,
        onChanged: (color) async {
          if (color == null) {
            await GStorage.setting.delete(SettingBoxKey.customThemeColor);
            if (context.mounted) setState();
            Get.updateMyAppTheme();
            SmartDialog.showToast(l10n.settingsPiliPlusThemeRestored);
            return;
          }
          await Future.wait([
            GStorage.setting.put(
              SettingBoxKey.customThemeColor,
              color.toARGB32(),
            ),
            GStorage.setting.put(SettingBoxKey.dynamicColor, false),
          ]);
          if (context.mounted) setState();
          Get.updateMyAppTheme();
          SmartDialog.showToast(
            l10n.settingsThemeColorSet(_colorHex(color)),
          );
        },
      ),
    ),
  );
}

Future<void> _showFontWeightDialog(BuildContext context) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: Text(context.l10n.settingsAppFontWeight),
      value: Pref.appFontWeight.toDouble() + 1,
      // Zero restores the font default (-1); 1–9 select a weight.
      min: 0,
      max: FontWeight.values.length.toDouble(),
      divisions: FontWeight.values.length,
    ),
  );
  if (res != null) {
    await GStorage.setting.put(SettingBoxKey.appFontWeight, res.toInt() - 1);
    Get.updateMyAppTheme();
  }
}

Future<void> showSettingsAppFontFamilyDialog(
  BuildContext context,
  VoidCallback setState, {
  Future<AppFontFamily?> Function(AppFontFamily current)? pickFont,
}) async {
  final l10n = context.l10n;
  final current = Pref.appFontFamily;
  final res = pickFont != null
      ? await pickFont(current)
      : await showGlassDialog<AppFontFamily>(
          context: context,
          builder: (context) => AppFontFamilyDialog(value: current),
        );
  if (res != null && res != current) {
    if (!res.isSystem) {
      SmartDialog.showLoading(msg: l10n.settingsLoadingFont);
      try {
        await AppFontManager.load(res);
      } catch (error) {
        SmartDialog.showToast(error.toString());
        return;
      } finally {
        SmartDialog.dismiss(status: SmartStatus.loading);
      }
    }
    await GStorage.setting.put(SettingBoxKey.appFontFamily, res.name);
    if (context.mounted) setState();
    Get.updateMyAppTheme();
  }
}
