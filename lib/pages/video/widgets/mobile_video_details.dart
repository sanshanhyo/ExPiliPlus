import 'dart:ui' as ui;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart'
    show MobileProfileIndicator;
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:material_ui/material_ui.dart';

/// The status bar, collapsed player and the strip under it share one tween.
/// The native video and scroll views are not dependents of this palette.
class VideoCoverTint extends StatefulWidget {
  const VideoCoverTint({super.key, required this.cover, required this.child});
  final Widget child;

  static Color edge(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_VideoEdge>()?.color ??
      Theme.of(context).scaffoldBackgroundColor;

  final String cover;

  @override
  State<VideoCoverTint> createState() => _VideoCoverTintState();
}

class _VideoCoverTintState extends State<VideoCoverTint> {
  static final _colors = <String, Future<Color?>>{};
  String? _source;
  Color? _tint;

  static Future<Color?> _extract(String source) async {
    try {
      final palette = await ColorScheme.fromImageProvider(
        provider: ResizeImage(
          CachedNetworkImageProvider(ImageUtils.thumbnailUrl(source)),
          width: 64,
        ),
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      return palette.primary;
    } catch (_) {
      _colors.remove(source);
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VideoCoverTint oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final source = widget.cover.trim();
    final enabled =
        !VisualEffects.of(context).lightweight &&
        !MediaQuery.highContrastOf(context) &&
        (source.startsWith('https://') ||
            source.startsWith('http://') ||
            source.startsWith('//'));
    final next = enabled ? source : null;
    if (_source == next) return;
    _source = next;
    _tint = null;
    if (next == null) return;
    final pending = _colors.putIfAbsent(next, () => _extract(next));
    if (_colors.length > 32) _colors.remove(_colors.keys.first);
    pending.then((color) {
      if (mounted && _source == next && color != null) {
        setState(() => _tint = color);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final surface = Theme.of(context).scaffoldBackgroundColor;
    final effects = VisualEffects.of(context);
    final edge = _source == null
        ? surface
        : Color.alphaBlend(
            (_tint ?? colors.primary).withValues(
              alpha: colors.brightness == Brightness.dark ? .17 : .105,
            ),
            surface,
          );
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: edge),
      duration: _source == null ? Duration.zero : effects.duration(240),
      child: widget.child,
      builder: (_, value, child) => _VideoEdge(
        color: value ?? edge,
        child: child!,
      ),
    );
  }
}

class _VideoEdge extends InheritedWidget {
  const _VideoEdge({required this.color, required super.child});
  final Color color;

  @override
  bool updateShouldNotify(_VideoEdge oldWidget) => color != oldWidget.color;
}

class VideoCoverFade extends StatelessWidget {
  const VideoCoverFade({super.key});

  @override
  Widget build(BuildContext context) {
    final edge = VideoCoverTint.edge(context);
    final surface = Theme.of(context).scaffoldBackgroundColor;
    if (edge == surface) return const SizedBox.shrink();
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .36, 1],
            colors: [edge, Color.lerp(edge, surface, .62)!, surface],
          ),
        ),
      ),
    );
  }
}

/// Seal both joins with the same tint. Only the middle of the compact bar
/// transmits a little of the blurred poster behind the controls.
class VideoCollapsedGlass extends StatelessWidget {
  const VideoCollapsedGlass({
    super.key,
    required this.progress,
    required this.child,
  });
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final edge = VideoCoverTint.edge(context);
    final effects = VisualEffects.of(context);
    final blur = effects.blur && !MediaQuery.highContrastOf(context);
    final end = edge.withValues(alpha: progress);
    final center = edge.withValues(
      alpha: progress * (blur ? effects.opacity(.90) : 1),
    );
    final pane = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [end, center, center, end],
          stops: const [0, .3, .65, 1],
        ),
      ),
      child: Opacity(opacity: progress, child: child),
    );
    if (!blur || progress <= 0) return pane;
    final sigma = 14 * Curves.easeOut.transform(progress);
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: pane,
      ),
    );
  }
}

class MobileVideoTabs extends StatelessWidget {
  const MobileVideoTabs({
    super.key,
    required this.controller,
    required this.labels,
    required this.onTap,
    required this.actions,
  });

  final TabController controller;
  final List<Widget> labels;
  final ValueChanged<int> onTap;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final effects = VisualEffects.of(context);
    final colors = ColorScheme.of(context);
    final flat = !effects.blur || MediaQuery.highContrastOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
      child: Row(
        children: [
          if (labels.isEmpty)
            const Spacer()
          else
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 108.0 * labels.length),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: flat
                          ? colors.surfaceContainer
                          : colors.onSurface.withValues(alpha: .038),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: TabBar(
                      controller: controller,
                      onTap: onTap,
                      dividerHeight: 0,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 7),
                      labelStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      labelColor: colors.onSurface,
                      unselectedLabelColor: colors.onSurfaceVariant,
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      splashFactory: NoSplash.splashFactory,
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicatorAnimation: effects.reduced
                          ? TabIndicatorAnimation.linear
                          : TabIndicatorAnimation.elastic,
                      indicator: MobileProfileIndicator(
                        const AlwaysStoppedAnimation<double>(1),
                        colors.onSurface,
                        flat,
                      ),
                      tabs: [
                        for (final label in labels)
                          Tab(
                            height: 44,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: label,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 4),
          ...actions,
        ],
      ),
    );
  }
}
