import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/dialog/export_import.dart';
import 'package:ex_piliplus/pages/about/view.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_account_menu_actions.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_navigator.dart';
import 'package:ex_piliplus/pages/setting/models/account_setting_actions.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/webdav/view.dart';
import 'package:ex_piliplus/services/app_locale_controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/cache_manager.dart';
import 'package:ex_piliplus/utils/desktop_browsing_preferences.dart';
import 'package:ex_piliplus/utils/device_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

Map<String, SettingsModel> desktopSpecialSettingModels(
  BuildContext context, {
  bool mobile = false,
}) {
  final l10n = context.l10n;

  NormalModel placeholder(String title) => NormalModel(title: title);

  SwitchModel browseSwitch(
    String key,
    String title,
    String subtitle,
    IconData icon, {
    bool defaultValue = true,
  }) => SwitchModel(
    setKey: key,
    title: title,
    subtitle: subtitle,
    leading: Icon(icon),
    defaultVal: defaultValue,
    onChanged: DesktopBrowsingPreferences.onChanged,
  );

  return {
    if (!mobile) ...{
      SettingBoxKey.desktopHoverVideoPreview: browseSwitch(
        SettingBoxKey.desktopHoverVideoPreview,
        l10n.desktopSettingsHoverPreview,
        l10n.desktopSettingsHoverPreviewDescription,
        Icons.preview_outlined,
      ),
      SettingBoxKey.desktopCoverWatchProgress: browseSwitch(
        SettingBoxKey.desktopCoverWatchProgress,
        l10n.desktopSettingsCoverProgress,
        l10n.desktopSettingsCoverProgressDescription,
        Icons.timelapse_outlined,
      ),
      SettingBoxKey.desktopDynamicsReadingMemory: browseSwitch(
        SettingBoxKey.desktopDynamicsReadingMemory,
        l10n.desktopSettingsDynamicsReading,
        l10n.desktopSettingsDynamicsReadingDescription,
        Icons.bookmark_outline,
      ),
      SettingBoxKey.desktopDynamicsUpdateNotice: browseSwitch(
        SettingBoxKey.desktopDynamicsUpdateNotice,
        l10n.desktopSettingsDynamicsUpdates,
        l10n.desktopSettingsDynamicsUpdatesDescription,
        Icons.notifications_outlined,
      ),
      SettingBoxKey.showDesktopDynamicsFollowRail: browseSwitch(
        SettingBoxKey.showDesktopDynamicsFollowRail,
        l10n.desktopSettingsFollowRail,
        l10n.desktopSettingsFollowRailDescription,
        Icons.people_outline,
      ),
      SettingBoxKey.desktopDynamicsRailCollapsed: browseSwitch(
        SettingBoxKey.desktopDynamicsRailCollapsed,
        l10n.desktopSettingsCollapseFollowRail,
        l10n.desktopSettingsCollapseFollowRailDescription,
        Icons.view_sidebar_outlined,
        defaultValue: false,
      ),
      'desktopRecommendCardWidth': placeholder(
        l10n.desktopSettingsHomeCardDensity,
      ),
      'desktopSearchCardDensity': placeholder(
        l10n.desktopSettingsSearchCardDensity,
      ),
      SettingBoxKey.danmakuOpacity: placeholder(
        l10n.desktopSettingsDanmakuOpacity,
      ),
      SettingBoxKey.danmakuFontScale: placeholder(
        l10n.desktopSettingsDanmakuSize,
      ),
      SettingBoxKey.danmakuShowArea: placeholder(
        l10n.desktopSettingsDanmakuArea,
      ),
      SettingBoxKey.danmakuDuration: placeholder(
        l10n.desktopSettingsDanmakuDuration,
      ),
    },
    'switchAccount': NormalModel(
      title: l10n.settingsSwitchAccount,
      leading: const Icon(Icons.switch_account_outlined),
      onTap: (context, _) => LoginPageController.switchAccountDialog(context),
    ),
    if (Accounts.account.isNotEmpty)
      'signOut': NormalModel(
        title: l10n.settingsSignOut,
        leading: const Icon(Icons.logout_outlined),
        onTap: (context, setState) =>
            showSettingsSignOutDialog(context, onSignedOut: setState),
      ),
    'incognito': NormalModel(
      title: l10n.desktopSettingsIncognito,
      leading: const Icon(MdiIcons.incognito),
      getTrailing: (_) => const DesktopAccountIncognitoState(),
      onTap: (context, _) => MineController.onChangeAnonymity(context),
    ),
    'watchHistory': NormalModel(
      title: l10n.historyTitle,
      leading: const Icon(Icons.history),
      onTap: (context, _) {
        if (mobile) {
          Get.toNamed<void>('/history');
        } else {
          DesktopAccountMenuActions.invoke(context, .history);
        }
      },
    ),
    'commentHistory': NormalModel(
      title: l10n.desktopSettingsCommentHistory,
      leading: const Icon(Icons.comment_outlined),
      onTap: (context, _) {
        if (mobile) {
          Get.toNamed<void>('/myReply');
        } else {
          DesktopAccountMenuActions.invoke(context, .comments);
        }
      },
    ),
    'offline': NormalModel(
      title: l10n.desktopSettingsOffline,
      leading: const Icon(Icons.download_outlined),
      onTap: (context, _) {
        if (mobile) {
          Get.toNamed<void>('/download');
        } else {
          DesktopAccountMenuActions.invoke(context, .offline);
        }
      },
    ),
    'clearCache': NormalModel(
      title: l10n.aboutClearCache,
      leading: const Icon(Icons.delete_outline),
      onTap: (context, _) => _showCacheAction(context),
    ),
    'transferSettings': NormalModel(
      title: l10n.aboutImportExportSettings,
      leading: const Icon(Icons.import_export),
      onTap: (context, _) => showImportExportDialog<Map<String, dynamic>>(
        context,
        title: l10n.aboutSettingsData,
        localFileName: () => 'setting_${DeviceUtils.platformName}',
        onExport: GStorage.exportAllSettings,
        onImport: (json) async {
          await GStorage.importAllJsonSettings(json);
          AppLocaleController.syncFromStorage();
        },
      ),
    ),
    'transferAccounts': NormalModel(
      title: l10n.aboutImportExportLogin,
      leading: const Icon(Icons.switch_account_outlined),
      onTap: (context, _) => showImportExportDialog<Map<String, dynamic>>(
        context,
        title: l10n.aboutLoginData,
        localFileName: () => 'account',
        onExport: () => Utils.jsonEncoder.convert(Accounts.account.toMap()),
        onImport: Accounts.importJsonAccount,
      ),
    ),
    'transferAllData': NormalModel(
      title: l10n.importExportAllData,
      leading: const Icon(Icons.archive_outlined),
      onTap: (context, _) => showDataImportExportDialog(context),
    ),
    'webdav': NormalModel(
      title: l10n.settingsWebDavTitle,
      leading: const Icon(Icons.cloud_sync_outlined),
      onTap: (context, _) {
        final settings = DesktopSettingsNavigator.maybeOf(context);
        if (settings == null) {
          Get.to<void>(() => const WebDavSettingPage());
        } else {
          settings.push(
            l10n.settingsWebDavTitle,
            (_) => const WebDavSettingPage(showAppBar: false),
          );
        }
      },
    ),
  };
}

Widget buildDesktopSettingsAbout(BuildContext context) =>
    const AboutPage(showAppBar: false, showDesktopSettingsData: false);

Future<void> _showCacheAction(BuildContext context) async {
  final l10n = context.l10n;
  final size = await CacheManager.loadApplicationCache();
  if (!context.mounted) return;
  await showConfirmDialog(
    actionType: ConfirmAction.clear,
    context: context,
    title: Text(l10n.aboutClearCache),
    content: Text(
      '${l10n.aboutImageNetworkCache(size.formatSize)}\n${l10n.aboutClearCacheConfirm}',
    ),
    onConfirm: () async {
      SmartDialog.showLoading(msg: l10n.aboutClearing);
      try {
        await CacheManager.clearLibraryCache();
        SmartDialog.showToast(l10n.aboutClearSucceeded);
      } catch (error) {
        SmartDialog.showToast(error.toString());
      } finally {
        SmartDialog.dismiss(status: SmartStatus.loading);
      }
    },
  );
}
