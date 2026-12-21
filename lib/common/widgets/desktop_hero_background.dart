import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:material_ui/material_ui.dart';

/// Sliver with a theme fallback, fixed gradient and gently moving cover.
/// Keep the controls in [foreground] so they never move relative to the title.
class DesktopHeroBackground extends StatelessWidget {
  const DesktopHeroBackground({
    super.key,
    this.image,
    this.height,
    this.radius = BorderRadius.zero,
    this.fadeColor,
    required this.foreground,
  });
  final double? height;
  final BorderRadius radius;
  final Color? fadeColor;
  final Widget? image;
  final Widget foreground;

  /// Sliver constraints change on every scroll tick. Only rebuild the full
  /// banner for a new width or new input. Builder tracks inherited theme,
  /// locale and media changes independently of this layout callback.
  static Widget responsive({
    required Widget Function(BuildContext, double) builder,
  }) {
    double? lastWidth;
    Widget? content;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        if (lastWidth != width) {
          lastWidth = width;
          content = Builder(builder: (context) => builder(context, width));
        }
        return content!;
      },
    );
  }

  static double heightFor(double width) => (width * .17).clamp(132.0, 230.0);

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final reduced = DesktopMotion.reduced(context);
    final backdrop = RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primaryContainer,
              scheme.tertiaryContainer,
              scheme.surfaceContainerHighest,
            ],
          ),
        ),
        child: image,
      ),
    );
    final overlay = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .18, .78, 1],
          colors: [
            const Color(0x16000000),
            Colors.transparent,
            (fadeColor ?? scheme.surface).withValues(alpha: 0),
            fadeColor ?? scheme.surface,
          ],
        ),
      ),
    );
    // Keep both expensive subtrees stable while moving only the cover layer.
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final height = this.height ?? heightFor(constraints.crossAxisExtent);
        final content = Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: height,
              child: ClipRect(
                child: Transform.translate(
                  offset: Offset(
                    0,
                    reduced
                        ? 0
                        : constraints.scrollOffset.clamp(0.0, height) * .18,
                  ),
                  child: backdrop,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: height,
              child: IgnorePointer(child: overlay),
            ),
            foreground,
          ],
        );
        return SliverToBoxAdapter(
          child: radius == BorderRadius.zero
              ? content
              : ClipRRect(borderRadius: radius, child: content),
        );
      },
    );
  }
}
