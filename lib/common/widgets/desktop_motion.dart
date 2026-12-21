import 'package:flutter/rendering.dart' show PipelineOwner, RenderTransform;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Shared timing for desktop routes, overlays and in-place navigation.
abstract final class DesktopMotion {
  static const curve = Curves.easeInOutCubicEmphasized;
  static const page = Duration(milliseconds: 500);
  static const enter = Duration(milliseconds: 220);
  static const exit = Duration(milliseconds: 160);

  /// Keep explicit user choices, including the original Material zoom.
  static Transition pageTransition(
    Transition preference, {
    required bool reduceMotion,
  }) => reduceMotion
      ? Transition.noTransition
      : preference == Transition.native
      ? Transition.fadeIn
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
      child: scale == 1 && offset == Offset.zero
          ? child
          : _MotionTransform(
              progress: progress,
              alignment: alignment,
              scale: scale,
              offset: offset,
              child: child,
            ),
    );
  }
}

/// Position, scale and hit testing share a single paint transform. Moving a
/// panel never needs to rebuild its widget tree on an animation tick.
class _MotionTransform extends SingleChildRenderObjectWidget {
  const _MotionTransform({
    required this.progress,
    required this.alignment,
    required this.scale,
    required this.offset,
    required super.child,
  });

  final Animation<double> progress;
  final Alignment alignment;
  final double scale;
  final Offset offset;

  @override
  _RenderMotionTransform createRenderObject(BuildContext context) =>
      _RenderMotionTransform(this);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMotionTransform renderObject,
  ) {
    renderObject.update(this);
  }
}

class _RenderMotionTransform extends RenderTransform {
  _RenderMotionTransform(_MotionTransform config)
    : _progress = config.progress,
      _scale = config.scale,
      _offset = config.offset,
      super(transform: Matrix4.identity(), alignment: config.alignment);

  Animation<double> _progress;
  double _scale;
  Offset _offset;

  void update(_MotionTransform config) {
    if (_progress != config.progress) {
      if (attached) _progress.removeListener(_tick);
      _progress = config.progress;
      if (attached) _progress.addListener(_tick);
    }
    alignment = config.alignment;
    _scale = config.scale;
    _offset = config.offset;
    _tick();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _progress.addListener(_tick);
    _tick();
  }

  @override
  void detach() {
    _progress.removeListener(_tick);
    super.detach();
  }

  void _tick() {
    final remaining = 1 - _progress.value;
    final scale = 1 - (1 - _scale) * remaining;
    transform = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(_offset.dx * remaining, _offset.dy * remaining, 0);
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
      scale: 1,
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
