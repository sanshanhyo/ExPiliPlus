import 'package:yuri/common/widgets/glass_surface.dart';

import 'dart:math' as math;

import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:material_ui/material_ui.dart';

/// Records the pointer without joining the text-selection gesture arena.
class DesktopReplyAnchor extends StatefulWidget {
  const DesktopReplyAnchor({super.key, required this.child});

  final Widget child;

  static Future<void> show(BuildContext context, WidgetBuilder builder) {
    final navigator = Navigator.of(context, rootNavigator: true);
    final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final row = context.findRenderObject()! as RenderBox;
    final state = context.findAncestorStateOfType<_DesktopReplyAnchorState>();
    final point =
        state?.position ??
        row.localToGlobal(
          Offset(row.size.width - 22, 24),
        );
    return navigator.push<void>(
      _ReplyMenuRoute(
        overlay.globalToLocal(point),
        builder,
        DesktopMotion.reduced(context),
        MaterialLocalizations.of(context).modalBarrierDismissLabel,
      ),
    );
  }

  @override
  State<DesktopReplyAnchor> createState() => _DesktopReplyAnchorState();
}

class _DesktopReplyAnchorState extends State<DesktopReplyAnchor> {
  Offset? position;
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => position = event.position,
    child: widget.child,
  );
}

class _ReplyMenuRoute extends PopupRoute<void> {
  _ReplyMenuRoute(this.point, this.builder, this.reduced, this.barrierLabel);
  final Offset point;
  final WidgetBuilder builder;
  final bool reduced;

  @override
  final String barrierLabel;
  @override
  bool get barrierDismissible => true;
  @override
  Color? get barrierColor => null;
  @override
  Duration get transitionDuration =>
      reduced ? Duration.zero : DesktopMotion.enter;
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : DesktopMotion.exit;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final colors = ColorScheme.of(context);
    final bounds = MediaQuery.sizeOf(context);
    final alignment = Alignment(
      point.dx > bounds.width / 2 ? 1 : -1,
      point.dy > bounds.height / 2 ? 1 : -1,
    );
    return CustomSingleChildLayout(
      delegate: _MenuLayout(point, MediaQuery.paddingOf(context)),
      // A fading saveLayer isolates the filter from its backdrop until the
      // opacity reaches one. Scale the entire pane in a single layer instead.
      child: ScaleTransition(
        alignment: alignment,
        scale: (reduced ? kAlwaysCompleteAnimation : animation)
            .drive(CurveTween(curve: DesktopMotion.curve))
            .drive(Tween(begin: .95, end: 1.0)),
        child: Material(
          key: const ValueKey('desktop-reply-menu'),
          elevation: 8,
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: .4),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: GlassSurface(
            radius: 14,
            child: Material(
              type: MaterialType.transparency,
              child: ListTileTheme.merge(
                dense: true,
                minTileHeight: 36,
                horizontalTitleGap: 10,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Builder(builder: builder),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout(this.point, this.padding);
  final Offset point;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = math.min(
      248.0,
      math.max(0.0, constraints.maxWidth - padding.horizontal - 16),
    );
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: math.max(0, constraints.maxHeight - padding.vertical - 16),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final right = size.width - padding.right - 8 - childSize.width;
    final bottom = size.height - padding.bottom - 8 - childSize.height;
    return Offset(
      (point.dx <= right ? point.dx : point.dx - childSize.width)
          .clamp(padding.left + 8, math.max(padding.left + 8, right))
          .toDouble(),
      (point.dy <= bottom ? point.dy : point.dy - childSize.height)
          .clamp(padding.top + 8, math.max(padding.top + 8, bottom))
          .toDouble(),
    );
  }

  @override
  bool shouldRelayout(_MenuLayout oldDelegate) =>
      oldDelegate.point != point || oldDelegate.padding != padding;
}
