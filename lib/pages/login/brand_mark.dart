import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:material_ui/material_ui.dart';

/// The entire login identity is replaceable without changing sign-in flows.
class LoginBrandMark extends StatelessWidget {
  const LoginBrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    final effects = VisualEffects.of(context);
    final colors = Theme.of(context).colorScheme;
    final plain = effects.lightweight || MediaQuery.highContrastOf(context);
    final animate = !plain && !MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: animate ? 0 : 1, end: 1),
        duration: effects.duration(1050),
        curve: Curves.easeInOutCubic,
        builder: (context, shine, _) => CustomPaint(
          painter: _LoginBrandPainter(colors.primary, shine, plain),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _LoginBrandPainter extends CustomPainter {
  const _LoginBrandPainter(this.ink, this.shine, this.plain);
  final Color ink;
  final double shine;
  final bool plain;

  // Extracted P from the app mark, shared proportions with the motion study.
  static final _shape = Path()
    ..moveTo(19, 2)
    ..lineTo(42, 2)
    ..arcToPoint(const Offset(42, 44), radius: const Radius.circular(21))
    ..lineTo(36, 44)
    ..lineTo(28, 69)
    ..lineTo(20, 59)
    ..lineTo(28, 32)
    ..lineTo(42, 32)
    ..arcToPoint(
      const Offset(42, 14),
      radius: const Radius.circular(9),
      clockwise: false,
    )
    ..lineTo(28, 14)
    ..lineTo(19, 45)
    ..lineTo(5, 55)
    ..close()
    ..moveTo(4, 58)
    ..lineTo(18, 48)
    ..lineTo(12, 69)
    ..lineTo(1, 69)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 76;
    canvas
      ..save()
      ..translate(
        size.width / 2 - scale * 32,
        size.height / 2 - scale * 35.5,
      )
      ..scale(scale);
    if (plain) {
      canvas
        ..drawPath(_shape, Paint()..color = ink)
        ..restore();
      return;
    }
    const box = Rect.fromLTWH(0, 0, 64, 70);
    final light = Color.lerp(ink, Colors.white, .64)!;
    final dark = Color.lerp(ink, Colors.black, .25)!;
    canvas
      ..drawShadow(_shape, ink.withValues(alpha: .48), 7, false)
      ..drawPath(_shape.shift(const Offset(0, 1.6)), Paint()..color = dark)
      ..drawPath(
        _shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, ink, light, ink, dark],
            stops: const [0, .28, .44, .63, 1],
          ).createShader(box),
      )
      ..drawPath(
        _shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .75
          ..strokeJoin = StrokeJoin.round
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, light, ink],
          ).createShader(box),
      );
    if (shine > 0 && shine < 1) {
      canvas.drawPath(
        _shape,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment(-1, -.35),
            end: Alignment(1, .35),
            colors: [Colors.transparent, Colors.white70, Colors.transparent],
          ).createShader(Rect.fromLTWH(shine * 144 - 60, 0, 40, 70)),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoginBrandPainter old) =>
      old.ink != ink || old.shine != shine || old.plain != plain;
}
