import 'package:yuri/common/widgets/visual_effects.dart';

import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

enum GlassLevel { light, medium, heavy }

/// Clip before filtering. A stronger base preserves contrast over moving video.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = 20,
    this.level = GlassLevel.medium,
    this.padding = EdgeInsets.zero,
    this.color,
    this.protectContrast = false,
  });

  final Widget child;
  final double radius;
  final GlassLevel level;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final bool protectContrast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final (alpha, sigma) = switch (level) {
      GlassLevel.light => (.64, 10.0),
      GlassLevel.medium => (.81, 15.0),
      GlassLevel.heavy => (.91, 19.0),
    };
    final effects = VisualEffects.of(context);
    final highContrast = MediaQuery.highContrastOf(context) || !effects.blur;
    final base =
        color ??
        Color.alphaBlend(
          scheme.primary.withValues(alpha: dark ? .055 : .025),
          scheme.surfaceContainer,
        );
    final corners = BorderRadius.circular(radius);
    final tint = base.withValues(
      alpha: highContrast ? 1 : effects.opacity(alpha),
    );
    // BoxDecoration's gradient replaces its colour. Composite the tint into
    // the stops on notices so bright content never bleeds through dark text.
    Color highlight(Color color) =>
        protectContrast ? Color.alphaBlend(color, tint) : color;
    final pane = DecoratedBox(
      decoration: BoxDecoration(
        color: protectContrast ? null : tint,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            highlight(Colors.white.withValues(alpha: dark ? .065 : .34)),
            highlight(Colors.white.withValues(alpha: 0)),
            highlight(scheme.primary.withValues(alpha: .025)),
          ],
        ),
        borderRadius: corners,
        border: Border.all(
          color: (dark ? Colors.white : scheme.primary).withValues(alpha: .16),
          width: .8,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
    return ClipRRect(
      borderRadius: corners,
      child: highContrast
          ? pane
          : BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: pane,
            ),
    );
  }
}

/// Translucent slider bead; use the slider's own pressed animation and gestures.
class GlassSliderThumb extends RoundSliderThumbShape {
  const GlassSliderThumb();
  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final r = 9.0 + 2.4 * activationAnimation.value;
    final color = Color.lerp(
      sliderTheme.disabledThumbColor,
      sliderTheme.thumbColor,
      enableAnimation.value,
    )!;
    final rect = Rect.fromCircle(center: center, radius: r);
    context.canvas
      ..drawCircle(
        center.translate(0, 1),
        r,
        Paint()
          ..color = Colors.black.withValues(alpha: .17)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2),
      )
      ..drawCircle(
        center,
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(color, Colors.white, .7)!,
              color.withValues(alpha: .92),
              Color.lerp(color, Colors.white, .28)!,
            ],
          ).createShader(rect),
      )
      ..drawCircle(
        center,
        r - .6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white70,
      );
  }
}

InputDecoration glassInput(
  BuildContext context,
  InputDecoration decoration, {
  double radius = 15,
}) {
  final colors = Theme.of(context).colorScheme;
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: color, width: width),
      );
  return decoration.copyWith(
    filled: true,
    floatingLabelBehavior: FloatingLabelBehavior.never,
    fillColor: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? colors.primary.withValues(alpha: .105)
          : colors.onSurface.withValues(
              alpha: states.contains(WidgetState.hovered) ? .078 : .045,
            ),
    ),
    enabledBorder: border(colors.onSurface.withValues(alpha: .13)),
    focusedBorder: border(colors.primary.withValues(alpha: .75), 1.4),
    errorBorder: border(colors.error),
    focusedErrorBorder: border(colors.error, 1.4),
    disabledBorder: border(colors.onSurface.withValues(alpha: .06)),
  );
}

/// Keep a single native editor for paste, selection, autofill and accessibility.
class GlassCodeField extends StatefulWidget {
  const GlassCodeField({
    super.key,
    required this.controller,
    required this.label,
  });
  final TextEditingController controller;
  final String label;
  @override
  State<GlassCodeField> createState() => _GlassCodeFieldState();
}

class _GlassCodeFieldState extends State<GlassCodeField> {
  final _focus = FocusNode();
  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: widget.label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 4),
          Stack(
            alignment: Alignment.center,
            children: [
              TextField(
                controller: widget.controller,
                focusNode: _focus,
                autofillHints: const [AutofillHints.oneTimeCode],
                textDirection: TextDirection.ltr,
                style: const TextStyle(color: Colors.transparent),
                showCursor: false,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              IgnorePointer(
                child: ExcludeSemantics(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([widget.controller, _focus]),
                    builder: (context, _) {
                      final code = widget.controller.text;
                      final cursor = widget.controller.selection.extentOffset
                          .clamp(0, 5);
                      return Row(
                        textDirection: TextDirection.ltr,
                        spacing: 4,
                        children: List.generate(6, (i) {
                          final active = _focus.hasFocus && cursor == i;
                          return Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 130),
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: active
                                    ? colors.primary.withValues(alpha: .14)
                                    : colors.onSurface.withValues(alpha: .055),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: active
                                      ? colors.primary
                                      : colors.onSurface.withValues(alpha: .14),
                                ),
                              ),
                              child: FittedBox(
                                child: Text(
                                  i < code.length ? code[i] : '',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Native switch retains accessibility, keyboard navigation and drag handling.
class GlassSwitchShell extends StatefulWidget {
  const GlassSwitchShell({super.key, required this.child});
  final Switch child;
  @override
  State<GlassSwitchShell> createState() => _GlassSwitchShellState();
}

class _GlassSwitchShellState extends State<GlassSwitchShell> {
  bool held = false;
  void _hold(bool next) {
    if (held != next) setState(() => held = next);
  }

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => _hold(true),
      onPointerCancel: (_) => _hold(false),
      onPointerUp: (_) => _hold(false),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: held && animate ? 1 : 0),
        duration: animate ? const Duration(milliseconds: 140) : Duration.zero,
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => Transform.scale(
          scaleX: 1 + .07 * v,
          scaleY: 1 - .035 * v,
          child: child,
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: .19),
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: .045),
              ],
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
