import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/account/sign_out.dart';
import 'package:yuri/http/login.dart';
import 'package:yuri/pages/setting/widgets/multi_select_dialog.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showSettingsSignOutDialog(
  BuildContext context, {
  VoidCallback? onSignedOut,
}) async {
  if (Accounts.account.isEmpty) return;
  final l10n = context.l10n;
  final selected = await showGlassDialog<Set<LoginAccount>>(
    context: context,
    builder: (context) => MultiSelectDialog<LoginAccount>(
      title: l10n.settingsChooseAccountsToSignOut,
      initValues: const Iterable.empty(),
      values: {
        for (final account in Accounts.account.values)
          account: account.mid.toString(),
      },
    ),
  );
  if (!context.mounted || selected == null || selected.isEmpty) return;

  final signOutRemotely = await showGlassDialog<bool>(
    context: context,
    builder: (context) {
      final colors = ColorScheme.of(context);
      return AlertDialog(
        title: Text(l10n.commonNotice),
        content: Text(
          l10n.settingsConfirmSignOutAccounts(
            selected.map((account) => account.mid.toString()).join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              l10n.settingsSignOutCancel,
              style: TextStyle(color: colors.outline),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              l10n.settingsSignOutOnly,
              style: TextStyle(color: colors.error),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonConfirm),
          ),
        ],
      );
    },
  );
  if (!context.mounted || signOutRemotely == null) return;
  if (signOutRemotely) SmartDialog.showLoading();
  try {
    final result = await signOutAccounts<LoginAccount>(
      selected: selected,
      isCurrent: Accounts.isStored,
      revoke: signOutRemotely
          ? (account) async {
              final response = await LoginHttp.logout(account);
              return response.isSuccess ? null : response.toString();
            }
          : null,
      failureMessage: l10n.networkConnectionError,
      removeLocal: Accounts.deleteAll,
    );
    if (result.failures.isNotEmpty) {
      SmartDialog.showToast(
        result.failures.entries
            .map((failure) => 'UID ${failure.key.mid}  ${failure.value}')
            .join('\n'),
      );
    }
    if (result.removed.isNotEmpty && context.mounted) onSignedOut?.call();
  } finally {
    if (signOutRemotely) SmartDialog.dismiss(status: SmartStatus.loading);
  }
}
