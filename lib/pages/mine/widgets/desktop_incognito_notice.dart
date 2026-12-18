import 'dart:async';

import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a notice above the account menu without adding a modal route.
class DesktopIncognitoNotice {
  static const _choiceDuration = Duration(seconds: 5);
  static const _confirmationDuration = Duration(seconds: 2);

  Timer? _timer;
  OverlayEntry? _entry;

  void showEntered(
    BuildContext context, {
    required bool Function() onSavePermanent,
  }) {
    final l10n = context.l10n;
    final overlay = _findOverlay(context);
    if (overlay == null) {
      _dismiss();
      return;
    }
    late final OverlayEntry? entry;
    entry = _show(
      overlay,
      duration: _choiceDuration,
      notice: FloatingNotice(
        icon: MdiIcons.incognito,
        title: l10n.mineIncognitoEntered,
        message: l10n.mineIncognitoDescription,
        actions: [
          TextButton(
            onPressed: () {
              if (_entry != entry) return;
              if (onSavePermanent()) {
                _confirm(overlay, l10n.mineIncognitoPermanentSet);
              } else {
                _dismiss();
              }
            },
            child: Text(l10n.mineIncognitoSavePermanently),
          ),
          TextButton(
            onPressed: () {
              if (_entry != entry) return;
              _confirm(overlay, l10n.mineIncognitoTemporarySet);
            },
            child: Text(l10n.mineIncognitoThisSession),
          ),
        ],
      ),
    );
  }

  void showExited(BuildContext context) {
    final overlay = _findOverlay(context);
    if (overlay == null) {
      _dismiss();
      return;
    }
    _show(
      overlay,
      duration: _confirmationDuration,
      notice: FloatingNotice(
        icon: MdiIcons.incognitoOff,
        message: context.l10n.mineIncognitoExited,
      ),
    );
  }

  static OverlayState? _findOverlay(BuildContext context) =>
      Navigator.maybeOf(context, rootNavigator: true)?.overlay ??
      Get.key.currentState?.overlay;

  void _confirm(OverlayState overlay, String message) {
    _show(
      overlay,
      duration: _confirmationDuration,
      notice: FloatingNotice(icon: MdiIcons.incognito, message: message),
    );
  }

  OverlayEntry? _show(
    OverlayState overlay, {
    required Duration duration,
    required FloatingNotice notice,
  }) {
    _dismiss();
    if (!overlay.mounted) return null;
    final entry = OverlayEntry(
      builder: (context) {
        // The same top margin as the prediction result notice, below the
        // window controls and the page toolbar.
        final top = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
        return Positioned(
          left: 16,
          right: 16,
          top: top,
          child: Align(
            alignment: Alignment.topRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: IgnorePointer(
                ignoring: notice.actions.isEmpty,
                child: notice,
              ),
            ),
          ),
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(duration, _dismiss);
    return entry;
  }

  void _dismiss() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }
}
