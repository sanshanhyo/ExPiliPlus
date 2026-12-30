import 'dart:async' show Timer, unawaited;
import 'dart:convert' show jsonDecode, utf8;
import 'dart:typed_data' show Uint8List;

import 'package:yuri/common/constants.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/dialog/export_import.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/app_language.dart';
import 'package:yuri/pages/login/controller.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/pages/mine/controller.dart';
import 'package:yuri/pages/onboarding/account_step.dart';
import 'package:yuri/pages/onboarding/entry.dart';
import 'package:yuri/pages/onboarding/guide_popup.dart';
import 'package:yuri/pages/onboarding/guide_shell.dart';
import 'package:yuri/pages/onboarding/preferences.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/pages/webdav/webdav.dart';
import 'package:yuri/services/app_locale_controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/config_archive.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/login_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/settings_backup.dart';
import 'package:yuri/utils/settings_import.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show KeyDownEvent, KeyEvent;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

/// Keep the real main screen mounted under both first-run and replay guides.
class OnboardingRoute extends PopupRoute<dynamic> {
  OnboardingRoute({required super.settings, this.firstRun = false});

  final bool firstRun;

  @override
  bool get barrierDismissible => false;

  @override
  Color get barrierColor => Colors.black.withValues(alpha: .26);

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => firstRun ? Duration.zero : _duration;

  Duration get _duration => navigator == null
      ? DesktopMotion.enter
      : DesktopMotion.durationOf(navigator!.context);

  @override
  Duration get reverseTransitionDuration => _duration;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => DesktopMotion.transition(
    context,
    animation,
    const OnboardingPage(overlay: true),
    scale: .96,
  );
}

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    this.onFinished,
    this.overlay = false,
    this.loadQr = true,
    this.pickBackup,
    this.archiveImporter,
  });

  final VoidCallback? onFinished;
  final bool overlay;
  final bool loadQr;
  final Future<Uint8List?> Function()? pickBackup;
  final Future<ImportResult?> Function(BuildContext, Uint8List)?
  archiveImporter;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const _webDavAppNames = [
    Constants.appName,
    'ExPiliPlus',
    Constants.legacyAppName,
    'PiliPlus',
  ];

  int _step = 0;
  bool _busy = false;
  bool _finishing = false;
  bool _finished = false;
  bool _saveFailed = false;
  bool _resumeFinish = false;
  Timer? _finishDelay;
  final _accountStep = GlobalKey<OnboardingAccountStepState>();
  String? _accountStatus;

  String? get _currentAccount => Accounts.main.isLogin
      ? context.l10n.onboardingSignedInMid(Accounts.main.mid)
      : _accountStatus;

  List<String> get _steps {
    final l10n = context.l10n;
    return [
      l10n.onboardingStepWelcome,
      l10n.onboardingStepAppearance,
      l10n.onboardingStepPreferences,
      l10n.onboardingStepAccount,
      l10n.onboardingStepFinish,
    ];
  }

  @override
  void initState() {
    super.initState();
    if (PlatformUtils.isDesktop) {
      FocusManager.instance.addEarlyKeyEventHandler(_onAdvanceKey);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_resumeFinish && ModalRoute.isCurrentOf(context) != false) {
      _resumeFinish = false;
      _onEmblemEnd();
    }
  }

  @override
  void dispose() {
    _finishDelay?.cancel();
    if (PlatformUtils.isDesktop) {
      FocusManager.instance.removeEarlyKeyEventHandler(_onAdvanceKey);
    }
    super.dispose();
  }

  KeyEventResult _onAdvanceKey(KeyEvent event) {
    // Keep Enter inside the current editor, login form or secondary menu.
    // The player's configurable Enter binding must not change setup behavior.
    if (!DesktopShortcut.enter.matches(event, useDefault: true, repeat: true) ||
        !mounted ||
        DesktopShortcutBindings.isRecording ||
        isEditingDesktopText ||
        isComposingDesktopText ||
        !isDesktopShortcutRouteCurrent(context)) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _handlePrimary();
    // Consume repeats so holding Return never activates the next button.
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _finishing || (!_busy && _step == 0 && !widget.overlay),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _busy || _finishing) return;
        if (_step > 0) {
          _previous();
        } else if (widget.overlay) {
          unawaited(_finish());
        }
      },
      child: GuideShell(
        steps: _steps,
        overlay: widget.overlay,
        importActions: _step == 0 ? _importActions(context) : null,
        step: _step,
        content: _buildStep(context),
        primaryLabel: _primaryLabel(context.l10n),
        onContinue: _handlePrimary,
        onBack: _previous,
        onSkip: _finish,
        busy: _busy || _finishing,
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    final l10n = context.l10n;
    return switch (_step) {
      0 => _buildWelcomeStep(context),
      1 => _StepSection(
        title: l10n.onboardingAppearanceTitle,
        children: const [OnboardingAppearance()],
      ),
      2 => _StepSection(
        title: l10n.onboardingPreferencesTitle,
        subtitle: l10n.onboardingPreferencesDescription,
        children: const [OnboardingFeatures()],
      ),
      3 => _StepSection(
        title: l10n.onboardingAccountTitle,
        subtitle: Accounts.main.isLogin ? l10n.onboardingAccountActive : null,
        children: [
          OnboardingAccountStep(
            key: _accountStep,
            busy: _busy || _finishing,
            isActive: () => mounted && _step == 3 && !_finishing,
            accountStatus: _currentAccount,
            onImport: _importAccountFromLocal,
            onSignedIn: _signedIn,
            loadQr: widget.loadQr,
          ),
        ],
      ),
      _ when _saveFailed => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.commonSaveFailed),
          TextButton.icon(
            onPressed: _finishing ? null : _finish,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l10n.commonTapToRetry),
          ),
        ],
      ),
      _ => GuideEmblem(complete: true, onEnd: _onEmblemEnd),
    };
  }

  Widget _buildWelcomeStep(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = Pref.appLanguage;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const GuideEmblem(),
        const SizedBox(height: 10),
        Text(
          l10n.onboardingWelcomeTitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -.6,
          ),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 418),
          child: Text(
            l10n.onboardingWelcomeSubtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 28),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 408),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.language_rounded,
                    color: colors.onSurfaceVariant,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.settingsAppLanguage,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final pair =
                      constraints.maxWidth >= 300 &&
                      MediaQuery.textScalerOf(context).scale(14) <= 18;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final language in AppLanguage.values)
                        SizedBox(
                          width: pair
                              ? (constraints.maxWidth - 8) / 2
                              : constraints.maxWidth,
                          child: _LanguageOption(
                            language: language,
                            selected: language == selected,
                            onTap: () async {
                              if (language == selected) return;
                              await AppLocaleController.setLanguage(language);
                              if (mounted) setState(() {});
                            },
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _importActions(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final disabled = _busy || _finishing;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.end,
      children: [
        IconButton(
          key: const ValueKey('guide-transfer-help'),
          tooltip: l10n.onboardingImportHelp,
          onPressed: disabled ? null : _showImportHelpDialog,
          icon: const Icon(Icons.help_outline_rounded, size: 17),
          color: theme.colorScheme.onSurfaceVariant,
        ),
        Tooltip(
          message: l10n.onboardingImportFileHint,
          child: TextButton(
            key: const ValueKey('guide-transfer'),
            onPressed: disabled ? null : _importBackup,
            style: TextButton.styleFrom(
              textStyle: theme.textTheme.labelLarge,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            child: Text(l10n.onboardingImportBackup),
          ),
        ),
        IconButton(
          key: const ValueKey('guide-webdav'),
          tooltip: l10n.onboardingImportWebDav,
          onPressed: disabled ? null : _importSettingsFromWebDav,
          icon: const Icon(Icons.cloud_download_outlined, size: 18),
          color: theme.colorScheme.primary,
        ),
      ],
    );
  }

  String _primaryLabel(AppLocalizations l10n) => switch (_step) {
    0 => l10n.onboardingGetStarted,
    3 when Accounts.main.isLogin => l10n.onboardingKeepAccount,
    3 => _accountStatus == null ? l10n.onboardingSkipSignIn : l10n.commonNext,
    _ => l10n.commonNext,
  };

  void _handlePrimary() {
    if (_finished ||
        _busy ||
        _finishing ||
        _accountStep.currentState?.busy == true) {
      return;
    }
    if (_step == _steps.length - 1) {
      _finish();
    } else {
      _next();
    }
  }

  // Recommendation requests can already have started anonymously underneath
  // the guide. A login or import must invalidate those pages and their history.
  void _refreshBackground() {
    if (PlatformUtils.isDesktop && Get.isRegistered<RcmdController>()) {
      unawaited(Get.find<RcmdController>().reloadAfterSetup());
    }
  }

  void _signedIn() {
    _refreshBackground();
    _next();
  }

  void _next() {
    if (_step >= _steps.length - 1) return;
    setState(() => _step++);
  }

  void _previous() {
    if (_step <= 0 || _finishing) return;
    _finishDelay?.cancel();
    _finishDelay = null;
    setState(() {
      _resumeFinish = false;
      _saveFailed = false;
      _step--;
    });
  }

  // Hold the final pose briefly, including when motion is disabled.
  void _onEmblemEnd() {
    if (!mounted || _finished || _finishing || _step != _steps.length - 1) {
      return;
    }
    _finishDelay ??= Timer(const Duration(milliseconds: 400), () {
      _finishDelay = null;
      if (!mounted || _finishing || _step != _steps.length - 1) return;
      if (ModalRoute.isCurrentOf(context) == false) {
        _resumeFinish = true;
        return;
      }
      unawaited(_finish());
    });
  }

  Future<Uint8List?> _pickBackup() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['zip', 'json', 'txt'],
    );
    return file?.readAsBytes();
  }

  Future<void> _importBackup() => _runBusy(() async {
    final l10n = context.l10n;
    try {
      final bytes = await (widget.pickBackup ?? _pickBackup)();
      if (!mounted || bytes == null) return;
      // Inspect the signature instead of trusting the extension. The importer
      // verifies archive contents and still requires explicit confirmation.
      if (bytes.length >= 4 &&
          bytes[0] == 0x50 &&
          bytes[1] == 0x4b &&
          ((bytes[2] == 3 && bytes[3] == 4) ||
              (bytes[2] == 5 && bytes[3] == 6) ||
              (bytes[2] == 7 && bytes[3] == 8))) {
        await _importFromArchive(bytes);
      } else {
        await _prepareSettingsImport(
          utf8.decode(bytes),
          source: l10n.onboardingSourceLocalFile,
        );
      }
    } catch (error) {
      if (mounted) SmartDialog.showToast(l10n.importFailed(error.toString()));
    }
  });

  Future<void> _showImportHelpDialog() => showGuidePopup<void>(
    context,
    title: context.l10n.onboardingExportTitle,
    builder: (_) => const _ImportHelpDialog(),
  );

  Future<void> _importSettingsFromWebDav() => _runBusy(() async {
    final l10n = context.l10n;
    if (!await _ensureWebDavConfig() || !mounted) return;
    try {
      final data = await WebDav().readSettingsBackup(appNames: _webDavAppNames);
      if (mounted) {
        await _prepareSettingsImport(
          data,
          source: l10n.onboardingSourceWebDavBackup,
        );
      }
    } catch (e) {
      if (mounted) SmartDialog.showToast(l10n.onboardingWebDavReadFailed('$e'));
    }
  });

  Future<void> _prepareSettingsImport(
    String data, {
    required String source,
  }) async {
    final _SettingsImportDraft draft;
    try {
      draft = _SettingsImportDraft.fromJson(
        _decodeJsonMap(data),
        context.l10n,
      );
    } catch (e) {
      await showGuidePopup<void>(
        context,
        title: context.l10n.onboardingImportBackup,
        builder: (context) => Text(
          context.l10n.onboardingSettingsParseFailed(
            e is FormatException
                ? e.message
                : context.l10n.onboardingErrorNoSettingsData,
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    final confirm = await _showSettingsConfirmDialog(context, draft, source);
    if (confirm != true) return;
    if (!mounted) return;
    await _applySettingsDraft(draft);
    if (!mounted) return;
    SmartDialog.showToast(context.l10n.onboardingSettingsImportSucceeded);
    _refreshBackground();
    _next();
  }

  Future<void> _applySettingsDraft(_SettingsImportDraft draft) async {
    await GStorage.applySettingsImport(draft.plan);
    await refreshImportedSettings();
  }

  Future<void> _importFromArchive(Uint8List bytes) async {
    final result = widget.archiveImporter != null
        ? await widget.archiveImporter!(context, bytes)
        : await importArchiveBytes(
            context,
            bytes,
            onConfirm: (title, message) async {
              if (!mounted) return false;
              return await _confirmImport(title, [Text(message)]) ?? false;
            },
          );
    if (!mounted || result == null || !result.hasAppliedData) return;
    if (result.accountsApplied) {
      _accountStatus = context.l10n.onboardingArchiveAccountsImported;
    }
    _refreshBackground();
    _next();
  }

  Future<void> _importAccountFromLocal() async {
    final l10n = context.l10n;
    final data = await _pickJsonText();
    if (data == null) return;
    final _AccountImportDraft draft;
    try {
      draft = _AccountImportDraft.fromJson(
        _decodeJsonMap(data),
        l10n,
      );
    } catch (e) {
      SmartDialog.showToast(l10n.onboardingAccountParseFailed('$e'));
      return;
    }
    if (!mounted) return;
    final confirm = await _showAccountConfirmDialog(context, draft);
    if (confirm != true) return;
    await _runBusy(() async {
      await _applyAccountDraft(draft);
      if (!mounted) return;
      setState(() {
        _accountStatus = Accounts.main.isLogin
            ? l10n.onboardingSignedInMid(Accounts.main.mid)
            : l10n.onboardingAccountsImported(draft.accounts.length);
      });
      SmartDialog.showToast(l10n.onboardingAccountImportSucceeded);
      _signedIn();
    });
  }

  Future<void> _applyAccountDraft(_AccountImportDraft draft) async {
    await Accounts.account.putAll(draft.accounts);
    await Accounts.refresh();
    MineController.anonymity.value = !Accounts.heartbeat.isLogin;
    if (!Accounts.main.isLogin && mounted) {
      await LoginPageController.switchAccountDialog(context);
    }
    if (Accounts.main.isLogin) {
      await LoginUtils.onLoginMain();
    }
  }

  Future<void> _finish() async {
    if (_finished || _busy || _finishing) return;
    _finishDelay?.cancel();
    _finishDelay = null;
    setState(() => _finishing = true);
    try {
      await OnboardingEntry.complete();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _finishing = false;
        _saveFailed = _step == _steps.length - 1;
      });
      if (!_saveFailed) SmartDialog.showToast(context.l10n.commonSaveFailed);
      return;
    }
    if (!mounted) return;
    if (widget.onFinished case final finish?) {
      setState(() {
        _finished = true;
        _finishing = false;
      });
      finish();
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (ModalRoute.isCurrentOf(context) == false) {
      setState(() {
        _finishing = false;
        _resumeFinish = _step == _steps.length - 1;
      });
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      Get.offAllNamed('/');
    }
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _pickJsonText() async {
    final result = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['json', 'txt'],
    );
    return result?.xFile.readAsString();
  }

  Map<String, dynamic> _decodeJsonMap(String data) {
    final decoded = jsonDecode(data);
    if (decoded is! Map) {
      throw FormatException(context.l10n.onboardingErrorJsonTopLevelObject);
    }
    return decoded.map((key, value) => MapEntry(key.toString(), value));
  }

  Future<bool> _ensureWebDavConfig() async {
    if (Pref.webdavUri.isNotEmpty) return true;
    return await showGuidePopup<bool>(
          context,
          title: context.l10n.settingsWebDavTitle,
          builder: (context) => const _WebDavConfigDialog(),
        ) ??
        false;
  }

  Future<bool?> _confirmImport(String title, List<Widget> details) =>
      showGuidePopup<bool>(
        context,
        title: title,
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ...details,
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 10,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(context.l10n.commonCancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(context.l10n.commonImport),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Future<bool?> _showSettingsConfirmDialog(
    BuildContext context,
    _SettingsImportDraft draft,
    String source,
  ) {
    final l10n = context.l10n;
    return _confirmImport(l10n.onboardingConfirmSettingsImport(source), [
      _SummaryRow(
        label: l10n.onboardingSettingsFields,
        value: l10n.commonItemCount(draft.setting.length),
      ),
      _SummaryRow(
        label: l10n.onboardingPlaybackFields,
        value: l10n.commonItemCount(draft.video.length),
      ),
      _SummaryRow(
        label: l10n.onboardingCategory,
        value: draft.categoryLabel(l10n),
      ),
      _SummaryRow(
        label: l10n.onboardingExtraTopLevelFields,
        value: l10n.commonItemCount(draft.extraTopLevelCount),
      ),
    ]);
  }

  Future<bool?> _showAccountConfirmDialog(
    BuildContext context,
    _AccountImportDraft draft,
  ) {
    final l10n = context.l10n;
    return _confirmImport(l10n.onboardingConfirmAccountImport, [
      _SummaryRow(
        label: l10n.onboardingAccountCount,
        value: l10n.commonItemCount(draft.accounts.length),
      ),
      _SummaryRow(label: 'mid', value: draft.midLabel(l10n)),
      _SummaryRow(
        label: l10n.onboardingContainsCookie,
        value: l10n.commonItemCount(draft.cookieCount),
      ),
      _SummaryRow(
        label: l10n.onboardingContainsAccessKey,
        value: l10n.commonItemCount(draft.accessKeyCount),
      ),
      _SummaryRow(
        label: l10n.onboardingContainsRefresh,
        value: l10n.commonItemCount(draft.refreshCount),
      ),
      _SummaryRow(
        label: l10n.onboardingWillOverwrite,
        value: l10n.commonItemCount(draft.overwriteCount),
      ),
    ]);
  }
}

class _ImportHelpDialog extends StatelessWidget {
  const _ImportHelpDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (PlatformUtils.isDesktop) ...[
          Text(l10n.onboardingDesktopExportPath),
          const SizedBox(height: 14),
        ],
        Text(l10n.onboardingImportHelpIntro),
        const SizedBox(height: 20),
        _ImportHelpItem(
          icon: Icons.folder_zip_outlined,
          title: l10n.importExportAllData,
          path: l10n.onboardingImportHelpArchivePath,
        ),
        const SizedBox(height: 16),
        _ImportHelpItem(
          icon: Icons.settings_outlined,
          title: l10n.aboutSettingsData,
          path: l10n.onboardingImportHelpSettingsPath,
        ),
        const SizedBox(height: 16),
        _ImportHelpItem(
          icon: Icons.key_outlined,
          title: l10n.aboutLoginData,
          path: l10n.onboardingImportHelpLoginPath,
        ),
        const SizedBox(height: 20),
        Text(
          l10n.onboardingImportHelpExportHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _ImportHelpItem extends StatelessWidget {
  const _ImportHelpItem({
    required this.icon,
    required this.title,
    required this.path,
  });

  final IconData icon;
  final String title;
  final String path;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 3),
              Text(
                path,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WebDavConfigDialog extends StatefulWidget {
  const _WebDavConfigDialog();

  @override
  State<_WebDavConfigDialog> createState() => _WebDavConfigDialogState();
}

class _WebDavConfigDialogState extends State<_WebDavConfigDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _uriCtr = TextEditingController(text: Pref.webdavUri);
  late final _usernameCtr = TextEditingController(text: Pref.webdavUsername);
  late final _passwordCtr = TextEditingController(text: Pref.webdavPassword);
  late final _directoryCtr = TextEditingController(text: Pref.webdavDirectory);
  bool _obscureText = true;

  @override
  void dispose() {
    _uriCtr.dispose();
    _usernameCtr.dispose();
    _passwordCtr.dispose();
    _directoryCtr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _uriCtr,
            decoration: InputDecoration(
              labelText: l10n.onboardingWebDavAddress,
              border: const OutlineInputBorder(),
            ),
            validator: (value) => value?.isNotEmpty == true
                ? null
                : l10n.onboardingWebDavAddressRequired,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _usernameCtr,
            decoration: InputDecoration(
              labelText: l10n.onboardingWebDavUser,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passwordCtr,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: l10n.onboardingWebDavPassword,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscureText = !_obscureText),
                icon: Icon(
                  _obscureText
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            obscureText: _obscureText,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _directoryCtr,
            decoration: InputDecoration(
              labelText: l10n.onboardingWebDavPath,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: () async {
                  if (_formKey.currentState?.validate() != true) return;
                  await GStorage.setting.putAll({
                    SettingBoxKey.webdavUri: _uriCtr.text,
                    SettingBoxKey.webdavUsername: _usernameCtr.text,
                    SettingBoxKey.webdavPassword: _passwordCtr.text,
                    SettingBoxKey.webdavDirectory: _directoryCtr.text.isEmpty
                        ? '/'
                        : _directoryCtr.text,
                  });
                  if (context.mounted) Navigator.of(context).pop(true);
                },
                child: Text(l10n.commonContinue),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepSection extends StatelessWidget {
  const _StepSection({
    required this.title,
    this.subtitle,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle case final description?) ...[
          const SizedBox(height: 10),
          Text(
            description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 20),
        ...children.expand((child) => [child, const SizedBox(height: 12)]),
      ],
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locale = language.locale;
    final label = language.localizedName(
      locale == null ? context.l10n : lookupAppLocalizations(locale),
    );
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(
            color: selected
                ? colors.primary
                : colors.outlineVariant.withValues(alpha: .6),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('guide-language-${language.name}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: colors.onPrimaryContainer,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

final class _SettingsImportDraft {
  _SettingsImportDraft({required this.plan, required this.extraTopLevelCount});

  final SettingsImportPlan plan;
  Map<String, dynamic> get setting => plan.settings ?? const {};
  Map<String, dynamic> get video => plan.video ?? const {};
  Map<String, dynamic> get localCache => plan.localCache;
  final int extraTopLevelCount;

  int get totalCount => setting.length + video.length + localCache.length;

  String categoryLabel(AppLocalizations l10n) {
    final categories = <String>[
      if (_containsAny(setting, const {
        SettingBoxKey.themeMode,
        SettingBoxKey.appLanguage,
        SettingBoxKey.defaultTextScale,
        SettingBoxKey.appFontFamily,
        SettingBoxKey.appFontWeight,
        SettingBoxKey.customColor,
        SettingBoxKey.customThemeColor,
      }))
        l10n.onboardingCategoryAppearance,
      if (_containsAny(setting, const {
            SettingBoxKey.defaultVideoQa,
            SettingBoxKey.defaultAudioQa,
            SettingBoxKey.fullScreenMode,
          }) ||
          video.isNotEmpty)
        l10n.onboardingCategoryPlayback,
      if (_containsAny(setting, const {
        SettingBoxKey.webdavUri,
        SettingBoxKey.webdavUsername,
        SettingBoxKey.webdavPassword,
        SettingBoxKey.webdavDirectory,
      }))
        l10n.onboardingCategoryWebDav,
      if (_containsAny(setting, const {
        SettingBoxKey.useSideBar,
        SettingBoxKey.optTabletNav,
        SettingBoxKey.navBarSort,
        SettingBoxKey.tabBarSort,
      }))
        l10n.onboardingCategoryLayout,
    ];
    return categories.isEmpty
        ? l10n.onboardingCategoryGeneral
        : categories.join(l10n.commonListSeparator);
  }

  factory _SettingsImportDraft.fromJson(
    Map<String, dynamic> json,
    AppLocalizations l10n,
  ) {
    final SettingsImportPlan plan;
    try {
      plan = GStorage.prepareSettingsImport(json);
    } on FormatException {
      throw FormatException(l10n.onboardingErrorNoSettingsData);
    }
    return _SettingsImportDraft(
      plan: plan,
      extraTopLevelCount: json.keys
          .where(
            (key) =>
                key != GStorage.setting.name &&
                key != GStorage.video.name &&
                key != SettingsImportPlan.versionKey &&
                key != SettingsBackup.exPiliPlusSection,
          )
          .length,
    );
  }

  static bool _containsAny(Map<String, dynamic> map, Set<String> keys) {
    return keys.any(map.containsKey);
  }
}

final class _AccountImportDraft {
  _AccountImportDraft({required this.accounts, required this.mids});

  final Map<String, LoginAccount> accounts;
  final List<int> mids;

  int get cookieCount => accounts.values
      .where((account) => account.cookieJar.toList().isNotEmpty)
      .length;

  int get accessKeyCount => accounts.values
      .where((account) => account.accessKey?.isNotEmpty == true)
      .length;

  int get refreshCount => accounts.values
      .where((account) => account.refresh?.isNotEmpty == true)
      .length;

  int get overwriteCount =>
      mids.where((mid) => Accounts.account.containsKey(mid.toString())).length;

  String midLabel(AppLocalizations l10n) {
    if (mids.length <= 3) return mids.join(l10n.commonListSeparator);
    return l10n.onboardingMidListSummary(
      mids.take(3).join(l10n.commonListSeparator),
      mids.length,
    );
  }

  factory _AccountImportDraft.fromJson(
    Map<String, dynamic> json,
    AppLocalizations l10n,
  ) {
    final accounts = <String, LoginAccount>{};
    final mids = <int>[];
    for (final entry in json.entries) {
      final value = entry.value;
      if (value is! Map) {
        throw FormatException(
          l10n.onboardingErrorAccountMustBeObject(entry.key),
        );
      }
      final account = LoginAccount.fromJson(value);
      final mid = account.mid;
      accounts[mid.toString()] = account;
      mids.add(mid);
    }
    if (accounts.isEmpty) {
      throw FormatException(l10n.onboardingErrorNoAccountData);
    }
    return _AccountImportDraft(accounts: accounts, mids: mids);
  }
}
