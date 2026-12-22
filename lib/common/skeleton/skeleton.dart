import 'dart:ui' as ui;

import 'package:ex_piliplus/common/widgets/visual_effects.dart';

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/rendering.dart'
    show RenderShaderMask, ShaderCallback, PipelineOwner;
import 'package:material_ui/material_ui.dart';

/// Only attached, motion-enabled masks subscribe. A single
/// frame callback drives the visible placeholders regardless of grid size.
class _ShimmerClock extends ChangeNotifier {
  static final shared = _ShimmerClock();
  late final Ticker _ticker = Ticker(_tick);
  double value = -.5;
  void _tick(Duration elapsed) {
    value = (elapsed.inMicroseconds % 1550000) / 775000 - .5;
    notifyListeners();
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (!_ticker.isActive) _ticker.start();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _ticker.stop();
  }
}

class Skeleton extends StatelessWidget {
  final Widget child;
  const Skeleton({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (VisualEffects.of(context).lightweight ||
        DesktopMotion.reduced(context) ||
        !TickerMode.valuesOf(context).enabled) {
      return child;
    }
    final color = ColorScheme.of(context).primary.withAlpha(22);
    final matrix = Matrix4.identity();
    final clock = _ShimmerClock.shared;
    final colors = [Colors.transparent, color, color, Colors.transparent];
    return _Shimmer(
      animation: clock,
      shaderCallback: (Rect bounds) {
        final width = bounds.width;
        final height = bounds.height;
        matrix[12] = width * clock.value;
        return ui.Gradient.linear(
          Offset(0, 0.35 * height),
          Offset(width, 0.95 * height),
          colors,
          const [0.1, 0.3, 0.5, 0.7],
          TileMode.clamp,
          matrix.storage,
        );
      },
      child: child,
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

  final Listenable animation;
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

  Listenable _animation;

  set animation(Listenable next) {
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
