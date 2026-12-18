import 'dart:async';

import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

OverlayEntry? _restartNotice;
Timer? _restartTimer;

/// The settings window uses the same small, nonmodal notice as predictions.
void showDesktopSettingsRestartNotice(BuildContext context) =>
    showSettingsRestartNotice(context);

void showSettingsRestartNotice(BuildContext context, {String? message}) {
  if (!context.mounted) return;
  final text = message ?? context.l10n.settingsRestartRequired;
  final overlay = Navigator.maybeOf(context, rootNavigator: true)?.overlay;
  if (!PlatformUtils.isDesktop || overlay == null || !overlay.mounted) {
    SmartDialog.showToast(text);
    return;
  }

  void dismiss() {
    _restartTimer?.cancel();
    _restartTimer = null;
    _restartNotice?.remove();
    _restartNotice?.dispose();
    _restartNotice = null;
  }

  dismiss();
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      top: MediaQuery.paddingOf(context).top + kToolbarHeight + 12,
      left: 16,
      right: 16,
      child: Align(
        alignment: Alignment.topRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: IgnorePointer(
            child: FloatingNotice(icon: Icons.restart_alt, message: text),
          ),
        ),
      ),
    ),
  );
  _restartNotice = entry;
  overlay.insert(entry);
  _restartTimer = Timer(const Duration(seconds: 4), dismiss);
}
