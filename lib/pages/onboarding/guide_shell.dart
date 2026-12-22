import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/utils/desktop_chrome.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart'
    show DragToMoveArea, WindowCaption;

class GuideShell extends StatelessWidget {
  const GuideShell({
    super.key,
    required this.steps,
    required this.step,
    required this.content,
    required this.primaryLabel,
    required this.onContinue,
    required this.onBack,
    required this.onSkip,
    required this.busy,
    required this.overlay,
    this.importActions,
  });

  final List<String> steps;
  final int step;
  final Widget content;
  final String primaryLabel;
  final VoidCallback onContinue;
  final VoidCallback onBack;
  final VoidCallback onSkip;
  final bool busy;
  final bool overlay;
  final Widget? importActions;
  bool get _last => step == steps.length - 1;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final desktop = PlatformUtils.isDesktop;
    final showCaption = desktop && DesktopChrome.showWindowsCaption;
    final top = desktop ? DesktopChrome.sideBarTopInset : 0.0;
    final body = SafeArea(
      child: Column(
        children: [
          if (showCaption)
            SizedBox(
              height: 32,
              child: overlay
                  ? null
                  : WindowCaption(
                      backgroundColor: colors.surfaceContainerLow,
                      brightness: Theme.of(context).brightness,
                    ),
            )
          else if (top > 0)
            DragToMoveArea(
              child: SizedBox(height: top, width: double.infinity),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final wide = bounds.maxWidth >= 780 && bounds.maxHeight >= 440;
                final margin = wide
                    ? 24.0
                    : (bounds.maxWidth < 420 ? 8.0 : 14.0);
                final panel = Material(
                  key: const ValueKey('guide-window'),
                  color: colors.surface,
                  shadowColor: colors.shadow.withValues(alpha: .25),
                  elevation: 16,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(wide ? 26 : 20),
                    side: BorderSide(
                      color: colors.outlineVariant.withValues(alpha: .5),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      if (wide) _StepsRail(steps: steps, current: step),
                      Expanded(
                        child: Column(
                          children: [
                            _header(context, wide),
                            Expanded(
                              child: DesktopMotionEntrance(
                                key: ValueKey(step),
                                offset: const Offset(0, 7),
                                child: _body(context, wide),
                              ),
                            ),
                            if (!_last) _footer(context),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
                return Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      margin,
                      margin,
                      margin,
                      margin + (wide ? top * .5 : 0),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 982,
                        maxHeight: 656,
                      ),
                      child: panel,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DecoratedBox(
        decoration: overlay
            ? const BoxDecoration()
            : BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(
                      colors.primary.withValues(alpha: .12),
                      colors.surface,
                    ),
                    colors.surfaceContainer,
                    Color.alphaBlend(
                      colors.tertiary.withValues(alpha: .09),
                      colors.surface,
                    ),
                  ],
                ),
              ),
        child: body,
      ),
    );
  }

  Widget _body(BuildContext context, bool wide) => LayoutBuilder(
    builder: (context, viewport) {
      final inset = viewport.maxWidth >= 530 ? 30.0 : 16.0;
      return SingleChildScrollView(
        primary: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: viewport.maxHeight),
          child: Center(
            child: Padding(
              padding: EdgeInsets.fromLTRB(inset, 4, inset, _last ? 56 : 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: step == 3 ? 664 : 572),
                child: _last
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          content,
                          const SizedBox(height: 24),
                          _primary(),
                        ],
                      )
                    : content,
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _header(BuildContext context, bool wide) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, wide ? 10 : 4, 10, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: wide
                      ? PlatformUtils.isDesktop
                            ? DragToMoveArea(child: const SizedBox.expand())
                            : const SizedBox.expand()
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${step + 1} / ${steps.length}    ${steps[step]}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
              IconButton(
                key: const ValueKey('guide-skip'),
                tooltip: _last
                    ? context.l10n.commonClose
                    : context.l10n.onboardingSkipGuide,
                onPressed: busy ? null : onSkip,
                icon: const Icon(Icons.close_rounded, size: 21),
              ),
            ],
          ),
          if (!wide)
            Padding(
              padding: const EdgeInsets.only(right: 10, bottom: 10),
              child: Row(
                children: [
                  for (int i = 0; i < steps.length; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: DesktopMotion.durationOf(context),
                        curve: DesktopMotion.curve,
                        margin: EdgeInsets.only(left: i == 0 ? 0 : 4),
                        height: 3,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          color: i <= step
                              ? colors.primary
                              : colors.surfaceContainerHighest,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _primary() => FilledButton(
    key: const ValueKey('guide-continue'),
    onPressed: busy ? null : onContinue,
    style: FilledButton.styleFrom(
      minimumSize: const Size(126, 46),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(primaryLabel)),
        if (busy || !_last) const SizedBox(width: 12),
        if (busy)
          const SizedBox.square(
            dimension: 18,
            child: GlassMotion.ring(),
          )
        else if (!_last)
          const Icon(Icons.arrow_forward_rounded, size: 19),
      ],
    ),
  );

  Widget _footer(BuildContext context) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact =
            bounds.maxWidth < 415 ||
            MediaQuery.textScalerOf(context).scale(14) > 18;
        final previous = compact
            ? IconButton(
                onPressed: busy ? null : onBack,
                tooltip: l10n.commonPrevious,
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : TextButton.icon(
                onPressed: busy ? null : onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(l10n.commonPrevious),
              );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 12 : 24,
            8,
            compact ? 12 : 28,
            compact ? 10 : 22,
          ),
          child: step == 0
              ? Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      ?importActions,
                      _primary(),
                    ],
                  ),
                )
              : Row(
                  children: [
                    previous,
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _primary(),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _StepsRail extends StatelessWidget {
  const _StepsRail({required this.steps, required this.current});
  final List<String> steps;
  final int current;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: 206,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final compact = bounds.maxHeight < 502;
          return SingleChildScrollView(
            primary: false,
            padding: EdgeInsets.fromLTRB(30, compact ? 25 : 37, 4, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const GuideLogo(size: 32),
                    const SizedBox(width: 9),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'ExPiliPlus',
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.6,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 31 : 55),
                for (int i = 0; i < steps.length; i++)
                  Semantics(
                    selected: i == current,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          AnimatedContainer(
                            duration: DesktopMotion.durationOf(context),
                            curve: DesktopMotion.curve,
                            height: compact ? 37 : 49,
                            width: 3,
                            decoration: BoxDecoration(
                              color: i == current
                                  ? colors.primary
                                  : i < current
                                  ? colors.primary.withValues(alpha: .42)
                                  : colors.outlineVariant.withValues(alpha: .5),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: 24,
                            child: i < current
                                ? Icon(
                                    Icons.done_rounded,
                                    size: 17,
                                    color: colors.primary,
                                  )
                                : Text(
                                    (i + 1).toString().padLeft(2, '0'),
                                    style: text.labelMedium?.copyWith(
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: i == current
                                          ? colors.primary
                                          : colors.outline,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              steps[i],
                              style: text.titleSmall?.copyWith(
                                fontWeight: i == current
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: i == current
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class GuideLogo extends StatelessWidget {
  const GuideLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .24),
      gradient: const LinearGradient(
        colors: [Color(0xFF536477), Color(0xFF243142)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Image.asset(
      'assets/images/logo/logo_2.png',
      width: size,
      height: size,
      excludeFromSemantics: true,
    ),
  );
}

/// The welcome and completion illustrations share a single, finite transition.
class GuideEmblem extends StatelessWidget {
  const GuideEmblem({super.key, this.complete = false});

  final bool complete;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final size = MediaQuery.sizeOf(context).height < 580 ? 70.0 : 102.0;
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: DesktopMotion.reduced(context) ? 1 : 0, end: 1),
        duration: DesktopMotion.durationOf(context, DesktopMotion.page),
        curve: DesktopMotion.curve,
        builder: (context, progress, child) => CustomPaint(
          painter: _OrbitPainter(colors.primary, colors.tertiary, progress),
          child: SizedBox(
            width: size * 2.55,
            height: size * 1.48,
            child: Center(
              child: Transform.scale(scale: .84 + .16 * progress, child: child),
            ),
          ),
        ),
        child: complete
            ? Container(
                width: size * .86,
                height: size * .86,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.done_rounded,
                  size: size * .52,
                  color: colors.onPrimary,
                ),
              )
            : GuideLogo(size: size * .8),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.primary, this.accent, this.progress);

  final Color primary;
  final Color accent;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.height * .48;
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(.86 + .14 * progress);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          primary.withValues(alpha: .21),
          primary.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius));
    canvas.drawCircle(Offset.zero, radius, paint);
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < 2; i++) {
      canvas
        ..save()
        ..rotate((i == 0 ? -.29 : .26) * progress);
      paint.color = (i == 0 ? primary : accent).withValues(alpha: .25);
      canvas
        ..drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: radius * (i == 0 ? 2.95 : 2.49),
            height: radius * .99,
          ),
          paint,
        )
        ..restore();
    }
    paint.style = PaintingStyle.fill;
    for (final (x, y, factor, color) in [
      (-1.31, -.31, .09, primary),
      (.99, .51, .065, primary),
      (1.25, -.61, .11, accent),
      (-.68, .76, .055, accent),
    ]) {
      final dx = x * radius;
      final dy = y * radius;
      final r = radius * factor;
      paint.color = color.withValues(alpha: .9);
      canvas.drawPath(
        Path()
          ..moveTo(dx, dy - r)
          ..quadraticBezierTo(dx, dy, dx + r, dy)
          ..quadraticBezierTo(dx, dy, dx, dy + r)
          ..quadraticBezierTo(dx, dy, dx - r, dy)
          ..quadraticBezierTo(dx, dy, dx, dy - r)
          ..close(),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primary != primary ||
      oldDelegate.accent != accent;
}
