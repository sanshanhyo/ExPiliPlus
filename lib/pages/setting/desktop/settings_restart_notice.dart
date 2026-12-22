import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

final _restartNotice = NoticeChannel();

/// The settings window uses the same small, nonmodal notice as predictions.
void showDesktopSettingsRestartNotice(BuildContext context) =>
    showSettingsRestartNotice(context);

void showSettingsRestartNotice(BuildContext context, {String? message}) {
  if (!context.mounted) return;
  final text = message ?? context.l10n.settingsRestartRequired;
  final overlay = Navigator.maybeOf(context, rootNavigator: true)?.overlay;
  if (overlay == null || !overlay.mounted) {
    SmartDialog.showToast(text);
    return;
  }

  _restartNotice.show(
    overlay,
    duration: const Duration(seconds: 4),
    notice: FloatingNotice(icon: Icons.restart_alt, message: text),
  );
}
