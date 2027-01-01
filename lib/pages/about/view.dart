import 'dart:io';

import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/build_config.dart';
import 'package:yuri/common/assets.dart';
import 'package:yuri/common/constants.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/dialog/export_import.dart';
import 'package:yuri/common/widgets/dialog/simple_dialog_option.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/pages/about/about_version.dart';
import 'package:yuri/pages/about/update_page.dart';
import 'package:yuri/pages/setting/desktop/desktop_setting_surfaces.dart';
import 'package:yuri/services/app_locale_controller.dart';
import 'package:yuri/services/logger.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/android/bindings.g.dart';
import 'package:yuri/utils/app_scheme.dart';
import 'package:yuri/utils/cache_manager.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/device_utils.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/release_service.dart';
import 'package:yuri/utils/update_policy.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({
    super.key,
    this.showAppBar = true,
    this.showDesktopSettingsData = true,
  });

  final bool showAppBar;
  final bool showDesktopSettingsData;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  final _version = AboutVersion.load();
  final cacheSize = ''.obs;
  int _pressCount = 0;
  bool _checking = true;
  bool _offline = false;

  Future<void> _check({bool manual = false}) async {
    if (manual) {
      if (_checking) return;
      setState(() => _checking = true);
    }
    try {
      final newer = await ReleaseService.check(force: manual);
      _offline = false;
      if (manual && mounted) {
        final details =
            newer ?? await ReleaseService.details(ReleaseService.current);
        if (mounted) await openUpdatePage(details);
      }
    } on Exception {
      _offline = true;
      if (manual && mounted) {
        SmartDialog.showToast(context.l10n.updateUnavailable);
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _current() async {
    await ReleaseService.identify();
    final details = await ReleaseService.details(ReleaseService.current);
    if (mounted) await openUpdatePage(details);
  }

  @override
  void initState() {
    super.initState();
    if (widget.showDesktopSettingsData) getCacheSize();
    _check();
  }

  @override
  void didUpdateWidget(AboutPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showDesktopSettingsData && !oldWidget.showDesktopSettingsData) {
      getCacheSize();
    }
  }

  @override
  void dispose() {
    cacheSize.close();
    super.dispose();
  }

  void getCacheSize() {
    CacheManager.loadApplicationCache().then((res) {
      if (mounted) {
        cacheSize.value = res.formatSize;
      }
    });
  }

  void _showDialog() => showGlassDialog(
    context: context,
    builder: (context) => AlertDialog(
      constraints: Style.dialogFixedConstraints,
      content: TextField(
        autofocus: true,
        onSubmitted: (value) {
          Get.back();
          if (value.isNotEmpty) {
            PiliScheme.routePushFromUrl(value);
          }
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              leading: DesktopBackButton.leading(context),
              title: Text(context.l10n.settingsAboutTitle),
            )
          : null,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        top: false,
        left: widget.showAppBar,
        right: widget.showAppBar,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >= 620 &&
                MediaQuery.textScalerOf(context).scale(14) <= 20;
            final brand = _brand(context, wide);
            final actions = _actions(context);
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 32 : 16,
                vertical: wide ? 32 : 20,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: wide && constraints.maxHeight > 64
                      ? constraints.maxHeight - 64
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 840 : 480),
                    child: wide
                        ? Row(
                            spacing: 32,
                            children: [
                              Expanded(flex: 2, child: brand),
                              Expanded(flex: 3, child: actions),
                            ],
                          )
                        : Column(
                            spacing: 24,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [brand, actions],
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _brand(BuildContext context, bool wide) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final size = wide ? 168.0 : 126.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            if (++_pressCount == 5) {
              _pressCount = 0;
              _showDialog();
            }
          },
          onSecondaryTap: PlatformUtils.isDesktop ? _showDialog : null,
          child: Image.asset(
            Assets.logo,
            key: const ValueKey('about-logo'),
            width: size,
            height: size,
            cacheWidth: size.cacheSize(context),
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          Constants.appName,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.aboutAppDescription,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<String?>(
          future: _version,
          initialData: AboutVersion.configured,
          builder: (context, snapshot) {
            final version = snapshot.data;
            final current = ReleaseService.current;
            final code =
                version != null && version.split('+').first == current.version
                ? current.codename
                : '';
            final buildType = current.isPreview
                ? l10n.aboutDevelopmentBuild
                : !BuildConfig.releaseBuild
                ? l10n.aboutSelfCompiledBuild
                : UpdatePolicy.isDevelopment(BuildConfig.versionName)
                ? l10n.aboutDevelopmentBuild
                : l10n.aboutStableBuild;
            return Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                if (version != null)
                  Tooltip(
                    message: l10n.updateNotes,
                    triggerMode: TooltipTriggerMode.manual,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _current,
                      onLongPress: () => Utils.copyText(version),
                      onSecondaryTap: PlatformUtils.isDesktop
                          ? () => Utils.copyText(version)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 6,
                        ),
                        child: Text(
                          code.isEmpty ? version : '${current.version} $code',
                          key: const ValueKey('about-version'),
                          semanticsLabel:
                              '${l10n.aboutCurrentVersion} $version',
                          style: theme.textTheme.labelLarge,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    child: Text(
                      buildType,
                      semanticsLabel: '${l10n.aboutBuildType} $buildType',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        ValueListenableBuilder(
          valueListenable: ReleaseService.latest,
          builder: (context, release, _) {
            final current = ReleaseService.current;
            final label = _checking
                ? l10n.updateChecking
                : current.isPreview
                ? l10n.updatePreview
                : _offline
                ? l10n.commonTapToRetry
                : release != null
                ? '${l10n.updateNewVersion} ${release.version}'
                : current.channel == 'stable'
                ? l10n.updateAlreadyLatest
                : l10n.updateNotes;
            return Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  key: const ValueKey('about-open-update'),
                  onPressed: _checking
                      ? null
                      : () => release == null
                            ? (_offline ? _check(manual: true) : _current())
                            : openUpdatePage(release),
                  child: Text(label, textAlign: TextAlign.center),
                ),
                if (current.channel == 'stable')
                  IconButton(
                    tooltip: l10n.settingsCheckForUpdates,
                    onPressed: _checking ? null : () => _check(manual: true),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                if (current.isPreview)
                  IconButton(
                    key: const ValueKey('about-preview-notice'),
                    tooltip: l10n.updatePreview,
                    onPressed: () => showUpdateNotice(current),
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      size: 20,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _actions(BuildContext context) {
    final l10n = context.l10n;
    final hash = AboutVersion.commitHash;
    const time = AboutVersion.buildTime;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (hash != null || time != null)
          DesktopSettingCard(
            children: [
              if (time != null)
                _ActionRow(
                  icon: Icons.schedule_outlined,
                  title: l10n.aboutBuildTime,
                  value: DateFormatUtils.format(
                    time,
                    format: DateFormatUtils.longFormatDs,
                  ),
                ),
              if (hash != null)
                _ActionRow(
                  icon: Icons.commit_outlined,
                  title: l10n.aboutCommitHash,
                  value: hash.length > 8 ? hash.substring(0, 8) : hash,
                  external: true,
                  onTap: () => PageUtils.launchURL(
                    '${Constants.sourceCodeUrl}/commit/$hash',
                  ),
                  onLongPress: () => Utils.copyText(hash),
                ),
            ],
          ),
        DesktopSettingCard(
          children: [
            _ActionRow(
              key: const ValueKey('about-source'),
              icon: Icons.code_rounded,
              title: l10n.aboutSourceCode,
              value: 'GitHub',
              external: true,
              onTap: () => PageUtils.launchURL(Constants.sourceCodeUrl),
            ),
            _ActionRow(
              icon: Icons.favorite_border_rounded,
              title: l10n.aboutOpenSourceCredits,
              value: 'PiliPlus',
              external: true,
              onTap: () => PageUtils.launchURL(
                'https://github.com/bggRGjQaUbCoE/PiliPlus',
              ),
            ),
            _ActionRow(
              icon: Icons.feedback_outlined,
              title: l10n.aboutIssueFeedback,
              external: true,
              onTap: () =>
                  PageUtils.launchURL('${Constants.sourceCodeUrl}/issues'),
            ),
          ],
        ),
        DesktopSettingCard(
          children: [
            if (Platform.isAndroid)
              _ActionRow(
                icon: MdiIcons.linkBoxOutline,
                title: l10n.aboutOpenSupportedLinks,
                onTap: AndroidHelper.openLinkVerifySettings,
              ),
            _ActionRow(
              key: const ValueKey('about-logs'),
              icon: Icons.bug_report_outlined,
              title: l10n.aboutErrorLogs,
              value: l10n.aboutClearLogsHint,
              onTap: () => Get.toNamed('/logs'),
              onLongPress: LoggerUtils.clearLogs,
            ),
            if (widget.showDesktopSettingsData)
              Obx(
                () => _ActionRow(
                  icon: Icons.delete_outline,
                  title: l10n.aboutClearCache,
                  value: cacheSize.value.isEmpty
                      ? null
                      : l10n.aboutImageNetworkCache(cacheSize.value),
                  onTap: _confirmClearCache,
                ),
              ),
            _ActionRow(
              key: const ValueKey('about-reset'),
              icon: Icons.settings_backup_restore_outlined,
              title: l10n.aboutResetAllSettings,
              onTap: _confirmReset,
            ),
          ],
        ),
        if (widget.showDesktopSettingsData)
          DesktopSettingCard(
            children: [
              _ActionRow(
                title: l10n.aboutImportExportLogin,
                icon: Icons.switch_account_outlined,
                onTap: () => showImportExportDialog<Map<String, dynamic>>(
                  context,
                  title: l10n.aboutLoginData,
                  localFileName: () => 'account',
                  onExport: () =>
                      Utils.jsonEncoder.convert(Accounts.account.toMap()),
                  onImport: Accounts.importJsonAccount,
                ),
              ),
              _ActionRow(
                title: l10n.aboutImportExportSettings,
                icon: Icons.tune_rounded,
                onTap: () => showImportExportDialog<Map<String, dynamic>>(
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
              _ActionRow(
                title: l10n.importExportAllData,
                icon: Icons.archive_outlined,
                onTap: () => showDataImportExportDialog(context),
              ),
            ],
          ),
      ],
    );
  }

  void _confirmClearCache() {
    if (cacheSize.value.isEmpty) return;
    final l10n = context.l10n;
    showConfirmDialog(
      actionType: ConfirmAction.clear,
      context: context,
      title: Text(l10n.commonNotice),
      content: Text(l10n.aboutClearCacheConfirm),
      onConfirm: () async {
        SmartDialog.showLoading(msg: l10n.aboutClearing);
        try {
          await CacheManager.clearLibraryCache();
          SmartDialog.showToast(l10n.aboutClearSucceeded);
        } catch (err) {
          SmartDialog.showToast(err.toString());
        } finally {
          SmartDialog.dismiss();
        }
        if (mounted) getCacheSize();
      },
    );
  }

  void _confirmReset() {
    final l10n = context.l10n;
    const style = TextStyle(fontSize: 15);
    showGlassDialog(
      context: context,
      builder: (context) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        title: Text(l10n.aboutResetAllSettingsQuestion),
        children: [
          DialogOption(
            onPressed: () async {
              Get.back();
              await Future.wait([
                GStorage.setting.clear(),
                GStorage.video.clear(),
              ]);
              SmartDialog.showToast(l10n.aboutResetSucceeded);
            },
            child: Text(l10n.aboutResetExportableSettings, style: style),
          ),
          DialogOption(
            onPressed: () async {
              Get.back();
              await GStorage.clear();
              SmartDialog.showToast(l10n.aboutResetSucceeded);
            },
            child: Text(l10n.aboutResetAllData, style: style),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.icon,
    required this.title,
    this.value,
    this.onTap,
    this.onLongPress,
    this.external = false,
  });

  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool external;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: PlatformUtils.isDesktop ? onLongPress : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            spacing: 12,
            children: [
              Icon(icon, size: 21, color: colors.onSurfaceVariant),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 3,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (value case final text?)
                      Text(
                        text,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(
                  external
                      ? Icons.open_in_new_rounded
                      : Icons.chevron_right_rounded,
                  color: colors.outline,
                  size: external ? 16 : 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
