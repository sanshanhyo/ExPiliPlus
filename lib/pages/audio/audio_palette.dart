import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:material_ui/material_ui.dart';

final _colors = <String, Future<Color?>>{};

/// Deduplicate artwork decoding between the full and mini players.
Future<Color?> audioCoverSeed(String url) {
  if (url.isEmpty) return Future.value();
  if (_colors.length >= 32 && !_colors.containsKey(url)) {
    _colors.remove(_colors.keys.first);
  }
  return _colors.putIfAbsent(url, () async {
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(CachedNetworkImageProvider(url), width: 72),
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      return scheme.primary;
    } catch (_) {
      return null;
    }
  });
}

class AudioBackdrop extends StatefulWidget {
  const AudioBackdrop({
    super.key,
    required this.url,
    required this.flow,
    required this.child,
  });
  final String url;
  final bool flow;
  final Widget child;
  @override
  State<AudioBackdrop> createState() => _AudioBackdropState();
}

class _AudioBackdropState extends State<AudioBackdrop>
    with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );
  Color? _seed;
  String? _source;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AudioBackdrop old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final effects = VisualEffects.of(context);
    final high = MediaQuery.highContrastOf(context);
    final animate =
        widget.flow &&
        !high &&
        !effects.lightweight &&
        !effects.reduced &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (animate && !_drift.isAnimating) {
      _drift.repeat(reverse: true);
    } else if (!animate) {
      _drift.stop();
    }
    if (_source == widget.url) return;
    final url = _source = widget.url;
    if (url.isEmpty) {
      _seed = null;
      return;
    }
    audioCoverSeed(url).then((seed) {
      if (mounted && _source == url && seed != _seed) {
        setState(() => _seed = seed);
      }
    });
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effects = VisualEffects.of(context);
    final high = MediaQuery.highContrastOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(
              end: _seed ?? Theme.of(context).colorScheme.primary,
            ),
            duration: effects.lightweight
                ? Duration.zero
                : effects.duration(480),
            builder: (_, color, _) =>
                CustomPaint(painter: _AmbientPaint(color!, _drift, high)),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _AmbientPaint extends CustomPainter {
  _AmbientPaint(this.seed, this.drift, this.high) : super(repaint: drift);
  final Color seed;
  final Animation<double> drift;
  final bool high;
  @override
  bool shouldRepaint(_AmbientPaint old) =>
      old.seed != seed || old.drift != drift || old.high != high;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    if (high) {
      canvas.drawColor(Colors.black, BlendMode.src);
      return;
    }
    final tone = HSLColor.fromColor(seed);
    Color tint(double lightness, double saturation, [double shift = 0]) => tone
        .withHue((tone.hue + shift) % 360)
        .withLightness(lightness)
        .withSaturation((tone.saturation * saturation).clamp(.18, .75))
        .toColor();
    final t = Curves.easeInOut.transform(drift.value);
    canvas
      ..drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment(-.85 + t * .65, -1),
            end: const Alignment(.6, 1),
            colors: [tint(.30, .9), tint(.20, .85), tint(.09, .6, 22)],
          ).createShader(bounds),
      )
      ..drawRect(
        bounds,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(.74 - 1.55 * t, -.42 + t * .4),
            radius: 1,
            colors: [
              tint(.4, .94, 32).withValues(alpha: .44),
              Colors.transparent,
            ],
          ).createShader(bounds),
      );
  }
}
