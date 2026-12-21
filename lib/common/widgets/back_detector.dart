import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:flutter/gestures.dart'
    show kBackMouseButton, kForwardMouseButton;
import 'package:material_ui/material_ui.dart';

class BackDetector extends StatelessWidget {
  const BackDetector({
    super.key,
    required this.onBack,
    required this.child,
  });

  final Widget child;

  final VoidCallback onBack;

  /// The visible desktop page may consume a mouse history button locally.
  /// Return false to let the normal application navigation handle the event.
  static bool Function(bool forward)? desktopNavigationHandler;

  static final _desktopRouteHandlers = <bool Function(bool forward)>[];

  static void addDesktopRouteHandler(bool Function(bool forward) handler) =>
      _desktopRouteHandlers.add(handler);

  static void removeDesktopRouteHandler(bool Function(bool forward) handler) =>
      _desktopRouteHandlers.remove(handler);

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _onKeyEvent,
      child: Listener(
        behavior: .translucent,
        onPointerDown: _onPointerDown,
        child: child,
      ),
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!DesktopShortcutBindings.isRecording &&
        DesktopShortcut.escape.matches(event) &&
        !isComposingDesktopText) {
      onBack();
      return .handled;
    }
    return .ignored;
  }

  void _onPointerDown(PointerDownEvent event) {
    final forward = event.buttons == kForwardMouseButton;
    if (!forward && event.buttons != kBackMouseButton) return;
    for (final handler in _desktopRouteHandlers.reversed) {
      if (handler(forward)) return;
    }
    if (desktopNavigationHandler?.call(forward) == true) return;
    if (!forward) onBack();
  }
}
