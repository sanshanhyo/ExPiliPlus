import 'package:ex_piliplus/common/widgets/glass_motion.dart';

import 'dart:async';

import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/pages/login/view.dart';
import 'package:ex_piliplus/pages/onboarding/guide_popup.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

/// The guide owns its controller so a separate login route can still be opened.
class OnboardingAccountStep extends StatefulWidget {
  const OnboardingAccountStep({
    super.key,
    required this.busy,
    required this.isActive,
    required this.accountStatus,
    required this.onImport,
    required this.onSignedIn,
    this.loadQr = true,
  });

  final bool busy;
  final bool Function() isActive;
  final String? accountStatus;
  final Future<void> Function() onImport;
  final VoidCallback onSignedIn;
  final bool loadQr;

  @override
  OnboardingAccountStepState createState() => OnboardingAccountStepState();
}

class OnboardingAccountStepState extends State<OnboardingAccountStep> {
  late final LoginPageController _login;
  bool _obscure = true;
  bool _importing = false;
  bool _completed = false;
  bool _otherLoginOpen = false;

  bool get busy => _login.submitting.value || _importing || _otherLoginOpen;
  ModalRoute<dynamic>? _route;

  bool get _active =>
      mounted &&
      !_completed &&
      !_importing &&
      !_otherLoginOpen &&
      !widget.busy &&
      widget.isActive() &&
      (_route?.isCurrent ?? true);

  @override
  void initState() {
    super.initState();
    _login = LoginPageController(
      isLoginStepActive: () => _active,
      inlineQr: true,
      onSignedIn: () {
        if (!_active) return;
        _completed = true;
        _login.stopQRCode();
        widget.onSignedIn();
      },
    )..onStart();
    // Wait for the first frame to establish the guide's route and focus.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_active && widget.loadQr && !Accounts.main.isLogin) {
        unawaited(_login.refreshQRCode());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _login.didChangeDependencies(context);
  }

  @override
  void dispose() {
    _login.onDelete();
    super.dispose();
  }

  Future<void> _import() async {
    if (!_active || _login.submitting.value) return;
    FocusScope.of(context).unfocus();
    _login.stopQRCode();
    setState(() => _importing = true);
    try {
      await widget.onImport();
    } finally {
      if (mounted) {
        setState(() => _importing = false);
        if (_active && widget.loadQr && !Accounts.main.isLogin) {
          unawaited(_login.refreshQRCode());
        }
      }
    }
  }

  Future<void> _otherLogin() async {
    if (!_active || busy) return;
    FocusScope.of(context).unfocus();
    _login.stopQRCode();
    setState(() => _otherLoginOpen = true);
    bool? signedIn;
    try {
      signedIn = await showGuidePopup<bool>(
        context,
        title: context.l10n.onboardingOtherLogin,
        width: 510,
        builder: (popupContext) => LoginPage.inGuide(
          loadQr: widget.loadQr,
          onSignedIn: () => Navigator.of(popupContext).pop(true),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _otherLoginOpen = false);
        if (_active && signedIn == true) {
          _completed = true;
          widget.onSignedIn();
        } else if (_active && widget.loadQr && !Accounts.main.isLogin) {
          unawaited(_login.refreshQRCode());
        }
      }
    }
  }

  void _submit() {
    if (!_active || _login.submitting.value) return;
    FocusScope.of(context).unfocus();
    unawaited(_login.loginByPassword());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final signedIn = Accounts.main.isLogin;
    return Obx(() {
      final disabled = busy || widget.busy;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.accountStatus case final status?)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(status, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
          if (!signedIn)
            LayoutBuilder(
              builder: (context, constraints) {
                final split =
                    constraints.maxWidth >= 500 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 19;
                final form = _passwordForm(context, disabled);
                final qr = _qrPanel(context, disabled);
                if (!split) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      form,
                      const Divider(height: 36),
                      qr,
                    ],
                  );
                }
                return IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(flex: 6, child: form),
                      VerticalDivider(
                        key: const ValueKey('onboarding-account-divider'),
                        color: colors.outlineVariant,
                        width: 48,
                        thickness: 1,
                      ),
                      Expanded(flex: 5, child: qr),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              TextButton(
                key: const ValueKey('onboarding-account-import'),
                style: TextButton.styleFrom(
                  textStyle: theme.textTheme.labelMedium,
                ),
                onPressed: disabled ? null : _import,
                child: Text(l10n.onboardingImportAccountLink),
              ),
              TextButton(
                key: const ValueKey('onboarding-account-more'),
                style: TextButton.styleFrom(
                  foregroundColor: colors.onSurfaceVariant,
                  textStyle: theme.textTheme.labelMedium,
                ),
                onPressed: disabled ? null : _otherLogin,
                child: Text(l10n.onboardingOtherLogin),
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _passwordForm(BuildContext context, bool disabled) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    InputDecoration decoration(String label, IconData icon, {Widget? suffix}) =>
        InputDecoration(
          labelText: label,
          filled: true,
          fillColor: colors.surfaceContainerLow,
          border: OutlineInputBorder(
            borderSide: BorderSide.none,
            borderRadius: BorderRadius.circular(12),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: colors.primary),
            borderRadius: BorderRadius.circular(12),
          ),
          prefixIcon: Icon(icon, size: 19),
          suffixIcon: suffix,
        );
    return AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.loginWithPassword,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: l10n.loginPasswordSecurityNotice(Constants.appName),
                icon: const Icon(Icons.info_outline_rounded, size: 17),
                visualDensity: VisualDensity.compact,
                onPressed: () => showGuidePopup<void>(
                  context,
                  title: l10n.loginWithPassword,
                  builder: (context) =>
                      Text(l10n.loginPasswordSecurityNotice(Constants.appName)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            enabled: !disabled,
            controller: _login.usernameTextController,
            textInputAction: TextInputAction.next,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username],
            autocorrect: false,
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
            decoration: decoration(
              l10n.loginEmailOrPhone,
              Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            enabled: !disabled,
            controller: _login.passwordTextController,
            keyboardType: TextInputType.visiblePassword,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _submit(),
            decoration: decoration(
              l10n.loginPassword,
              Icons.lock_outline_rounded,
              suffix: IconButton(
                tooltip: l10n.loginShowPassword,
                onPressed: disabled
                    ? null
                    : () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            key: const ValueKey('onboarding-password-submit'),
            onPressed: disabled ? null : _submit,
            child: Text(l10n.loginTitle),
          ),
        ],
      ),
    );
  }

  Widget _qrPanel(BuildContext context, bool disabled) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.loginWithQr,
          style: theme.textTheme.titleSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Obx(() {
          final result = _login.codeInfo.value;
          final available = result.isSuccess && _login.qrCodeLeftTime.value > 0;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                key: const ValueKey('onboarding-account-qr'),
                dimension: 152,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: available
                        ? Colors.white
                        : colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: available
                        ? PrettyQrView.data(data: result.data.url)
                        : Center(
                            child: result is Loading && widget.loadQr
                                ? const GlassMotion.dots()
                                : Icon(
                                    Icons.qr_code_2_rounded,
                                    size: 48,
                                    color: colors.outline,
                                  ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (available || result is Success)
                    Text(
                      !available
                          ? l10n.loginQrExpired
                          : l10n.loginQrExpiresIn(_login.qrCodeLeftTime.value),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  if (result is Error)
                    Text(
                      l10n.commonResourceLoadFailed,
                      style: theme.textTheme.bodySmall,
                    ),
                  IconButton(
                    tooltip: l10n.loginRefreshQr,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: disabled || !widget.loadQr
                        ? null
                        : _login.refreshQRCode,
                  ),
                ],
              ),
            ],
          );
        }),
      ],
    );
  }
}
