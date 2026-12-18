import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Desktop motion follows the fade and emphasized scale of Prediction Center.
abstract final class DesktopMotion {
  static const curve = Curves.easeInOutCubicEmphasized;
  static const page = Duration(milliseconds: 500);
  static const enter = Duration(milliseconds: 220);
  static const exit = Duration(milliseconds: 160);

  /// Prediction details originally use Material's zoom route on desktop.
  /// Apply that route to the desktop default while keeping explicit choices.
  static Transition pageTransition(
    Transition preference, {
    required bool reduceMotion,
  }) => reduceMotion
      ? Transition.noTransition
      : preference == Transition.native
      ? Transition.zoom
      : preference;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) == true ||
      Get.defaultTransition == Transition.noTransition;

  static Duration durationOf(
    BuildContext context, [
    Duration duration = enter,
  ]) => reduced(context) ? Duration.zero : duration;

  static Widget transition(
    BuildContext context,
    Animation<double> animation,
    Widget child, {
    Alignment alignment = Alignment.center,
    double scale = .98,
    Offset offset = Offset.zero,
    double minOpacity = 0,
  }) {
    final progress = (reduced(context) ? kAlwaysCompleteAnimation : animation)
        .drive(CurveTween(curve: curve));
    final opacity = minOpacity == 0
        ? progress
        : progress.drive(Tween(begin: minOpacity, end: 1.0));
    return FadeTransition(
      opacity: opacity,
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, child) => Transform.translate(
          offset: offset * (1 - progress.value),
          child: Transform.scale(
            alignment: alignment,
            scale: scale + (1 - scale) * progress.value,
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Emphasizes a content change without replacing the stateful content tree.
class DesktopContentMotion extends StatefulWidget {
  const DesktopContentMotion({
    super.key,
    required this.revision,
    required this.child,
    this.enabled = true,
  });

  final Object revision;
  final Widget child;
  final bool enabled;

  @override
  State<DesktopContentMotion> createState() => _DesktopContentMotionState();
}

class _DesktopContentMotionState extends State<DesktopContentMotion>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    value: 1,
    duration: DesktopMotion.enter,
    vsync: this,
  );

  @override
  void didUpdateWidget(DesktopContentMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || DesktopMotion.reduced(context)) {
      _animation.value = 1;
    } else if (oldWidget.revision != widget.revision) {
      _animation.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DesktopMotion.reduced(context)) _animation.value = 1;
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: DesktopMotion.transition(
      context,
      _animation,
      widget.child,
      minOpacity: .72,
      scale: .99,
    ),
  );
}

/// Mount each destination when first needed and retain its layout and state.
class DesktopDestinationView extends StatefulWidget {
  const DesktopDestinationView({
    super.key,
    required this.selectedIndex,
    required this.children,
    this.animated = true,
  });

  final int selectedIndex;
  final List<Widget> children;
  final bool animated;

  @override
  State<DesktopDestinationView> createState() => _DesktopDestinationViewState();
}

class _DesktopDestinationViewState extends State<DesktopDestinationView> {
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    final selected = widget.selectedIndex;
    _visited
      ..removeWhere((index) => index >= widget.children.length)
      ..add(selected);
    return DesktopContentMotion(
      revision: selected,
      enabled: widget.animated,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final index in _visited)
            Offstage(
              key: ValueKey(index),
              offstage: index != selected,
              child: TickerMode(
                enabled: index == selected,
                child: ExcludeFocus(
                  excluding: index != selected,
                  child: HeroMode(
                    enabled: index == selected,
                    child: widget.children[index],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
