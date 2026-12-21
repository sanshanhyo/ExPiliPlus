import 'dart:ui' as ui;

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/rendering.dart'
    show RenderShaderMask, ShaderCallback, PipelineOwner;
import 'package:material_ui/material_ui.dart';

class Skeleton extends StatefulWidget {
  final Widget child;

  const Skeleton({super.key, required this.child});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Color color;
  final matrix = Matrix4.identity();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController.unbounded(vsync: this);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (PlatformUtils.isDesktop &&
        (DesktopMotion.reduced(context) ||
            !TickerMode.valuesOf(context).enabled)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(
        min: -0.5,
        max: 1.5,
        period: const Duration(milliseconds: 1000),
      );
    }
    color = ColorScheme.of(context).surface.withAlpha(10);
  }

  @override
  Widget build(BuildContext context) {
    if (!_controller.isAnimating) return widget.child;
    final colors = [Colors.transparent, color, color, Colors.transparent];
    return _Shimmer(
      animation: _controller,
      shaderCallback: (Rect bounds) {
        final width = bounds.width;
        final height = bounds.height;
        matrix[12] = width * _controller.value;
        return ui.Gradient.linear(
          Offset(0, 0.35 * height),
          Offset(width, 0.95 * height),
          colors,
          const [0.1, 0.3, 0.5, 0.7],
          TileMode.clamp,
          matrix.storage,
        );
      },
      child: widget.child,
    );
  }
}

// Animate only the mask paint. Do not rebuild every visible skeleton per tick.
class _Shimmer extends SingleChildRenderObjectWidget {
  const _Shimmer({
    required this.animation,
    required this.shaderCallback,
    required super.child,
  });

  final Animation<double> animation;
  final ShaderCallback shaderCallback;

  @override
  _ShimmerRenderBox createRenderObject(BuildContext context) =>
      _ShimmerRenderBox(animation, shaderCallback);

  @override
  void updateRenderObject(
    BuildContext context,
    _ShimmerRenderBox renderObject,
  ) {
    renderObject
      ..animation = animation
      ..shaderCallback = shaderCallback;
  }
}

class _ShimmerRenderBox extends RenderShaderMask {
  _ShimmerRenderBox(this._animation, ShaderCallback callback)
    : super(shaderCallback: callback, blendMode: BlendMode.srcATop);

  Animation<double> _animation;

  set animation(Animation<double> next) {
    if (identical(next, _animation)) return;
    if (attached) _animation.removeListener(markNeedsPaint);
    _animation = next;
    if (attached) _animation.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }
}
