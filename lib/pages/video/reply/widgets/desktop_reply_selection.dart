import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/rendering.dart' show SelectionRegistrar;
import 'package:material_ui/material_ui.dart';

/// A thread list needs only one set of mouse recognizers, focus handling and
/// clipboard actions. Keep buttons, dates and author labels out of selection.
class DesktopReplySelection extends StatelessWidget {
  const DesktopReplySelection({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!PlatformUtils.isDesktop) return child;
    return SelectionArea(
      child: Builder(
        builder: (context) => _BodyRegistrar(
          registrar: SelectionContainer.maybeOf(context)!,
          child: SelectionContainer.disabled(child: child),
        ),
      ),
    );
  }

  static Widget body(BuildContext context, Widget child) {
    final scope = context.dependOnInheritedWidgetOfExactType<_BodyRegistrar>();
    // A stand-alone reply can also be opened outside the video/dynamic lists.
    if (scope == null) return SelectionArea(child: child);
    return SelectionRegistrarScope(registrar: scope.registrar, child: child);
  }
}

class _BodyRegistrar extends InheritedWidget {
  const _BodyRegistrar({required this.registrar, required super.child});

  final SelectionRegistrar registrar;

  @override
  bool updateShouldNotify(_BodyRegistrar oldWidget) =>
      oldWidget.registrar != registrar;
}
