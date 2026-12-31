import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/assets.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';

class GuideLogo extends StatelessWidget {
  const GuideLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    // The app icon has a transparent inset of 50 px on each 512 px edge.
    final side = size * 512 / 412;
    return SizedBox.square(
      dimension: size,
      child: OverflowBox(
        minWidth: side,
        maxWidth: side,
        minHeight: side,
        maxHeight: side,
        child: Image.asset(
          Assets.logo,
          width: side,
          height: side,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// A finite entrance, followed by a hand-drawn check on the last step.
class GuideEmblem extends StatefulWidget {
  const GuideEmblem({super.key, this.complete = false, this.onEnd});

  final bool complete;
  final VoidCallback? onEnd;

  @override
  State<GuideEmblem> createState() => _GuideEmblemState();
}

class _GuideEmblemState extends State<GuideEmblem>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 960),
  )..addStatusListener(_onStatus);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DesktopMotion.reduced(context)) {
      if (!_motion.isCompleted) _motion.value = 1;
    } else if (_motion.isDismissed) {
      _motion.forward();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || widget.onEnd == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onEnd?.call();
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final small = MediaQuery.sizeOf(context).height < 580;
    final unit = small ? 70.0 : 102.0;
    final side = unit * (widget.complete ? 1.18 : 1);
    return ExcludeSemantics(
      child: RepaintBoundary(
        key: ValueKey(
          widget.complete ? 'guide-complete-art' : 'guide-welcome-art',
        ),
        child: SizedBox(
          width: side * 2.55,
          height: side * 1.48,
          child: AnimatedBuilder(
            animation: _motion,
            builder: (context, child) {
              final t = _motion.value;
              final rise = const Interval(
                0,
                .67,
                curve: Curves.easeOutBack,
              ).transform(t);
              return CustomPaint(
                painter: _Sparkles(colors, t),
                foregroundPainter: widget.complete
                    ? _CompletionSeal(colors, t)
                    : null,
                child: Center(
                  child: Transform.translate(
                    offset: Offset(0, (1 - rise) * side * .2),
                    child: Transform.rotate(
                      angle: (rise - 1) * .19,
                      child: Transform.scale(
                        scale: .69 + .31 * rise,
                        child: child,
                      ),
                    ),
                  ),
                ),
              );
            },
            child: GuideLogo(size: side),
          ),
        ),
      ),
    );
  }
}

class _Sparkles extends CustomPainter {
  const _Sparkles(this.colors, this.t);

  final ColorScheme colors;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final unit = size.height / 1.48;
    final spread = Curves.easeOutCubic.transform(t);
    canvas
      ..translate(center.dx, center.dy)
      ..scale(unit);
    final halo = Rect.fromCircle(center: Offset.zero, radius: .74);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          colors.primary.withValues(alpha: .33 * spread),
          colors.primary.withValues(alpha: .13 * spread),
          colors.primary.withValues(alpha: 0),
        ],
        stops: const [0, .58, 1],
      ).createShader(halo);
    canvas
      ..save()
      ..scale(1.65, 1)
      ..drawOval(halo, paint)
      ..restore();
    paint.shader = null;

    // Each glint opens at a slightly different time, then remains still.
    for (final (x, y, radius, start, color) in [
      (-.82, -.27, .105, .12, colors.primary),
      (-.99, -.11, .041, .27, colors.tertiary),
      (-.69, .41, .061, .34, colors.tertiary),
      (.75, -.44, .11, .21, colors.tertiary),
      (.94, -.26, .052, .35, colors.primary),
      (.85, .21, .069, .45, colors.primary),
    ]) {
      final local = ((t - start) / .54).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final r = radius * Curves.easeOutBack.transform(local);
      final drift = .75 + .25 * Curves.easeOutQuart.transform(local);
      canvas
        ..save()
        ..translate(x * drift, y * drift)
        ..scale(r * .82, r);
      paint.color = color.withValues(alpha: radius > .08 ? .94 : .73);
      canvas
        ..drawPath(
          Path()
            ..moveTo(0, -1)
            ..quadraticBezierTo(.11, -.12, 1, 0)
            ..quadraticBezierTo(.11, .12, 0, 1)
            ..quadraticBezierTo(-.11, .12, -1, 0)
            ..quadraticBezierTo(-.11, -.12, 0, -1)
            ..close(),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Sparkles oldDelegate) =>
      oldDelegate.t != t || oldDelegate.colors != colors;
}

class _CompletionSeal extends CustomPainter {
  const _CompletionSeal(this.colors, this.t);

  final ColorScheme colors;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= .39) return;
    final side = size.height / 1.48;
    final pop = const Interval(
      .39,
      .73,
      curve: Curves.easeOutBack,
    ).transform(t);
    final center = size.center(Offset(side * .43, side * .43));
    canvas
      ..translate(center.dx, center.dy)
      ..scale(side * .195 * pop);
    final paint = Paint()..color = colors.surface;
    canvas.drawCircle(Offset.zero, 1.17, paint);
    paint.color = colors.primary;
    canvas.drawCircle(Offset.zero, 1, paint);
    if (t <= .57) return;
    final draw = const Interval(
      .57,
      .95,
      curve: Curves.easeOutCubic,
    ).transform(t);
    const a = Offset(-.45, .01);
    const b = Offset(-.12, .34);
    const c = Offset(.47, -.29);
    final path = Path()..moveTo(a.dx, a.dy);
    if (draw > .35) path.lineTo(b.dx, b.dy);
    final tip = draw <= .35
        ? Offset.lerp(a, b, draw / .35)!
        : Offset.lerp(b, c, (draw - .35) / .65)!;
    paint
      ..color = colors.onPrimary
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = .215;
    canvas.drawPath(path..lineTo(tip.dx, tip.dy), paint);
  }

  @override
  bool shouldRepaint(_CompletionSeal oldDelegate) =>
      oldDelegate.t != t || oldDelegate.colors != colors;
}
