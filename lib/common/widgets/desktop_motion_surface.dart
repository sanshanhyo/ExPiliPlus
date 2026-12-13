import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:material_ui/material_ui.dart';

/// Use the desktop timing for menu and dialog APIs that own their animation.
AnimationStyle desktopPopupAnimationStyle(BuildContext context) =>
    DesktopMotion.reduced(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: DesktopMotion.enter,
        reverseDuration: DesktopMotion.exit,
        curve: DesktopMotion.curve,
        reverseCurve: DesktopMotion.curve,
      );

/// Reveals a surface that is inserted directly, without pushing a route.
/// Removing the anchor still removes the surface on the same frame.
class DesktopMotionEntrance extends StatefulWidget {
  const DesktopMotionEntrance({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
    this.scale = .98,
    this.offset = Offset.zero,
  });

  final Widget child;
  final Alignment alignment;
  final double scale;
  final Offset offset;

  @override
  State<DesktopMotionEntrance> createState() => _DesktopMotionEntranceState();
}

class _DesktopMotionEntranceState extends State<DesktopMotionEntrance>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: DesktopMotion.enter,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DesktopMotion.reduced(context)) {
      _progress.value = 1;
    } else if (_progress.isDismissed && !_progress.isAnimating) {
      _progress.forward();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DesktopMotion.transition(
    context,
    _progress,
    widget.child,
    alignment: widget.alignment,
    scale: widget.scale,
    offset: widget.offset,
  );
}
