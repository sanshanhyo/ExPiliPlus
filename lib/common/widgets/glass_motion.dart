import 'dart:math' as math;

import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

enum _Shape { dots, wave, ring }

/// One paint-only ticker per visible loader. No blurred offscreen layers.
class GlassMotion extends StatefulWidget {
  const GlassMotion.dots({super.key, this.size = 48, this.color})
    : _shape = _Shape.dots;
  const GlassMotion.wave({super.key, this.size = 48, this.color})
    : _shape = _Shape.wave;
  const GlassMotion.ring({super.key, this.size = 20, this.color})
    : _shape = _Shape.ring;
  final _Shape _shape;
  final double size;
  final Color? color;
  @override
  State<GlassMotion> createState() => _GlassMotionState();
}

class _GlassMotionState extends State<GlassMotion>
    with SingleTickerProviderStateMixin {
  late final _ticker = AnimationController(vsync: this);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(GlassMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget._shape != widget._shape) _update();
  }

  void _update() {
    final reduce = MediaQuery.disableAnimationsOf(context);
    _ticker.stop();
    if (!reduce) {
      _ticker.repeat(
        period: Duration(
          milliseconds: switch (widget._shape) {
            _Shape.dots => 1900,
            _Shape.ring => 1650,
            _Shape.wave => 2100,
          },
        ),
      );
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    )?.commonLoading,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(
          widget.size,
          widget.size *
              switch (widget._shape) {
                _Shape.ring => 1.0,
                _Shape.wave => .78,
                _Shape.dots => .42,
              },
        ),
        painter: _MotionPainter(
          _ticker,
          widget._shape,
          widget.color ?? ColorScheme.of(context).primary,
        ),
      ),
    ),
  );
}

class _MotionPainter extends CustomPainter {
  _MotionPainter(this.clock, this.shape, this.color) : super(repaint: clock);
  final Animation<double> clock;
  final _Shape shape;
  final Color color;
  @override
  bool shouldRepaint(_MotionPainter old) =>
      old.color != color || old.shape != shape || old.clock != clock;
  @override
  void paint(Canvas canvas, Size size) {
    final q = clock.value * math.pi * 2;
    final p = Paint()..color = color;
    final scale = math.min(
      size.width / 100,
      size.height /
          switch (shape) {
            _Shape.ring => 100,
            _Shape.wave => 78,
            _Shape.dots => 42,
          },
    );
    if (scale <= 0) return;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale);
    switch (shape) {
      case _Shape.dots:
        final a = math.sin(q);
        final centers = [
          Offset(-32 + 13 * math.max(0.0, -a), 4 * math.cos(q)),
          Offset(15 * a, 4 * math.cos(q + 2.1)),
          Offset(32 - 13 * math.max(0.0, a), 4 * math.cos(q + 4.2)),
        ];
        // Smooth liquid neck between approaching drops, without bitmap filters.
        for (var i = 1; i < 3; i++) {
          final v = centers[i] - centers[i - 1];
          final d = v.distance;
          if (d >= 32 || d < 12) continue;
          final neck = ((32 - d) / 10).clamp(0.0, 1.0) * 10;
          canvas
            ..save()
            ..translate(centers[i - 1].dx, centers[i - 1].dy)
            ..rotate(v.direction);
          final path = Path()
            ..moveTo(6, -neck)
            ..quadraticBezierTo(d / 2, -neck * .32, d - 6, -neck)
            ..lineTo(d - 6, neck)
            ..quadraticBezierTo(d / 2, neck * .32, 6, neck)
            ..close();
          canvas
            ..drawPath(path, p)
            ..restore();
        }
        for (final c in centers) {
          canvas.drawCircle(c, 12, p);
        }
        p.color = Colors.white.withValues(alpha: .65);
        for (final c in centers) {
          canvas.drawOval(
            Rect.fromCenter(
              center: c - const Offset(3, 5),
              width: 8.4,
              height: 5.4,
            ),
            p,
          );
        }
      case _Shape.wave:
        for (var n = 0; n < 5; n++) {
          final h =
              15 +
              (54 - 9 * (n - 2).abs()) *
                  (.5 + .5 * math.sin(q * 2 - n * 1.16 + .5 * math.cos(q)));
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(19.0 * (n - 2), 0),
                width: 10,
                height: h,
              ),
              const Radius.circular(5),
            ),
            p,
          );
        }
      case _Shape.ring:
        p
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 10
          ..color = color.withValues(alpha: .12);
        canvas
          ..drawCircle(Offset.zero, 41, p)
          ..rotate(q - math.pi / 2);
        final bounds = Rect.fromCircle(center: Offset.zero, radius: 41);
        final sweep = 3.0 - 1.93 * math.cos(q);
        p
          ..color = color
          ..shader = SweepGradient(
            endAngle: sweep,
            colors: [color.withValues(alpha: .28), color],
          ).createShader(bounds);
        canvas.drawArc(bounds, 0, sweep, false, p);
    }
    canvas.restore();
  }
}

/// Paint a fixed-size track. Animating its fill must not relayout a list or
/// invalidate the glass backdrop underneath a countdown.
class GlassProgressPaint extends CustomPainter {
  GlassProgressPaint(this.progress, this.tint, {this.track, this.rtl = false})
    : super(repaint: progress);
  final Animation<double> progress;
  final Color tint;
  final Color? track;
  final bool rtl;
  @override
  bool shouldRepaint(GlassProgressPaint old) =>
      progress != old.progress ||
      tint != old.tint ||
      track != old.track ||
      rtl != old.rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height);
    final brush = Paint();
    if (track case final color?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, radius),
        brush..color = color,
      );
    }
    final width = size.width * progress.value.clamp(0.0, 1.0);
    if (width <= 0) return;
    final rect = Rect.fromLTWH(
      rtl ? size.width - width : 0,
      0,
      width,
      size.height,
    );
    brush.color = tint;
    if (track != null) {
      brush.shader = LinearGradient(
        colors: [tint, Color.lerp(tint, Colors.white, .28)!, tint],
        stops: const [0, .78, 1],
      ).createShader(rect);
    }
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), brush);
  }
}

class GlassProgress extends StatefulWidget {
  const GlassProgress({
    super.key,
    required this.value,
    this.color,
    this.height = 5,
    this.track,
  });
  final double value;
  final double height;
  final Color? color, track;
  double get _target => value.isFinite ? value.clamp(0.0, 1.0) : 0.0;

  @override
  State<GlassProgress> createState() => _GlassProgressState();
}

class _GlassProgressState extends State<GlassProgress>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(vsync: this, value: widget._target);
  bool reduced = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) _fill.value = widget._target;
  }

  @override
  void didUpdateWidget(GlassProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._target == oldWidget._target) return;
    if (reduced) {
      _fill.value = widget._target;
    } else {
      _fill.animateTo(
        widget._target,
        duration: const Duration(milliseconds: 180),
      );
    }
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tint = widget.color ?? ColorScheme.of(context).primary;
    return Semantics(
      value: '${(100 * widget._target).round()}%',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(double.infinity, widget.height),
          painter: GlassProgressPaint(
            _fill,
            tint,
            track: widget.track ?? tint.withValues(alpha: .16),
            rtl: Directionality.of(context) == TextDirection.rtl,
          ),
        ),
      ),
    );
  }
}
