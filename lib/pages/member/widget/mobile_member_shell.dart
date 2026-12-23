import 'dart:ui' as ui;

import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart'
    show MobileMemberBackdrop, MobileMemberFade;
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A shared collapsing header above independently scrollable profile tabs.
class MobileMemberShell extends StatefulWidget {
  const MobileMemberShell({
    super.key,
    required this.name,
    required this.heroBuilder,
    required this.content,
    required this.onShare,
    required this.menu,
    required this.tabs,
    required this.tabController,
    this.onTap,
    this.scrollKey,
  });

  final String name;
  final Widget Function(ValueListenable<double> overscroll) heroBuilder;
  final GlobalKey<ExtendedNestedScrollViewState>? scrollKey;
  final TabController? tabController;
  final List<Tab> tabs;
  final ValueChanged<int>? onTap;
  final Widget content;
  final VoidCallback onShare;
  final Widget menu;

  @override
  State<MobileMemberShell> createState() => _MobileMemberShellState();
}

class _MobileMemberShellState extends State<MobileMemberShell> {
  final _pin = ValueNotifier(0.0);
  final _stretch = ValueNotifier(0.0);
  final _progress = ValueNotifier(0.0);
  late final _scroll = ScrollController()..addListener(_sync);
  double _inset = 0;
  bool _reduced = false;

  void _sync() {
    if (!_scroll.hasClients) return;
    final offset = _scroll.offset;
    _stretch.value = offset < 0 && !_reduced ? -offset : 0;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final remaining = position.maxScrollExtent - offset;
    final value = ((210 - remaining) / 78).clamp(0.0, 1.0);
    _progress.value = _reduced ? (value > .5 ? 1 : 0) : value;
    final pin = (1 - remaining / 72).clamp(0.0, 1.0);
    _pin.value = _reduced
        ? (pin >= 1 ? 1 : 0)
        : Curves.easeInOut.transform(pin);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _stretch.dispose();
    _pin.dispose();
    _progress.dispose();
    super.dispose();
  }

  Widget _categories(ColorScheme colors, EdgeInsets safe, bool flat) {
    // The viewport is always full bleed. Only the tab labels are centred,
    // so a short list cannot cut the gradient off at the first and last tab.
    return SizedBox(
      width: double.infinity,
      child: MobileMemberFade(
        child: TabBar(
          controller: widget.tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          indicatorAnimation: _reduced
              ? TabIndicatorAnimation.linear
              : TabIndicatorAnimation.elastic,
          labelPadding: EdgeInsets.symmetric(
            horizontal: widget.tabs.length <= 4 ? 21 : 16,
          ),
          padding: EdgeInsets.only(left: safe.left + 6, right: safe.right + 6),
          labelColor: colors.onSurface,
          unselectedLabelColor: colors.onSurface.withValues(alpha: .68),
          labelStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
          dividerHeight: 0,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          splashFactory: NoSplash.splashFactory,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: MobileProfileIndicator(_pin, colors.onSurface, flat),
          onTap: widget.onTap,
          tabs: widget.tabs,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effects = VisualEffects.of(context);
    _reduced = effects.reduced || MediaQuery.disableAnimationsOf(context);
    _inset = MediaQuery.paddingOf(context).top;
    final safe = MediaQuery.viewPaddingOf(context);
    final colors = ColorScheme.of(context);
    final contrast = MediaQuery.highContrastOf(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.tabs.isNotEmpty)
          _categories(colors, safe, contrast || !effects.blur),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: safe.left, right: safe.right),
            child: widget.content,
          ),
        ),
      ],
    );
    return Stack(
      children: [
        MobileMemberBackdrop(
          collapse: _pin,
          hasTabs: widget.tabs.isNotEmpty,
          child: ExtendedNestedScrollView(
            key: widget.scrollKey,
            controller: _scroll,
            onlyOneScrollInBody: true,
            pinnedHeaderSliverHeightBuilder: () => _inset + kToolbarHeight + 6,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            headerSliverBuilder: (_, _) => [
              SliverToBoxAdapter(
                child: RepaintBoundary(
                  child: widget.heroBuilder(_stretch),
                ),
              ),
            ],
            // An expanded biography can leave less space than even the tab
            // strip. Keep a bounded content viewport until it scrolls into view.
            body: LayoutBuilder(
              builder: (context, constraints) {
                final extent = constraints.maxHeight.clamp(
                  180.0,
                  double.infinity,
                );
                return ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: extent,
                    maxHeight: extent,
                    child: content,
                  ),
                );
              },
            ),
          ),
        ),
        ValueListenableBuilder<double>(
          valueListenable: _progress,
          builder: (context, t, _) {
            final foreground = Color.lerp(Colors.white, colors.onSurface, t)!;
            final statusDark = t > .5 && colors.brightness == Brightness.light;
            final pane = Color.lerp(
              Colors.black.withValues(alpha: .24),
              colors.surfaceContainerHighest.withValues(alpha: .7),
              t,
            )!;
            Widget glass(Widget child) {
              final r = BorderRadius.circular(32);
              final surface = DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: r,
                  color: effects.blur && !contrast
                      ? pane.withValues(alpha: effects.opacity(pane.a))
                      : Color.lerp(
                          const Color(0xff222228),
                          colors.surfaceContainerHighest,
                          t,
                        ),
                  border: Border.all(
                    color: foreground.withValues(alpha: .16),
                    width: .75,
                  ),
                ),
                child: child,
              );
              return ClipRRect(
                borderRadius: r,
                child: effects.blur && !contrast && t == 0
                    ? BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: surface,
                      )
                    : surface,
              );
            }

            final background = ColoredBox(
              color: colors.surface.withValues(alpha: effects.opacity(.86)),
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: statusDark
                  ? SystemUiOverlayStyle.dark
                  : SystemUiOverlayStyle.light,
              child: SizedBox(
                height: _inset + kToolbarHeight + 6,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (t > 0)
                      ClipRect(
                        child: effects.blur && !contrast
                            ? BackdropFilter(
                                filter: ui.ImageFilter.blur(
                                  sigmaX: 12 * t,
                                  sigmaY: 12 * t,
                                ),
                                child: ColoredBox(
                                  color: background.color.withValues(
                                    alpha: background.color.a * t,
                                  ),
                                ),
                              )
                            : ColoredBox(
                                color: background.color.withValues(alpha: t),
                              ),
                      ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: IconButtonTheme(
                          data: IconButtonThemeData(
                            style: IconButton.styleFrom(
                              foregroundColor: foreground,
                              fixedSize: const Size.square(44),
                              minimumSize: const Size.square(44),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: EdgeInsets.zero,
                            ),
                          ),
                          child: NavigationToolbar(
                            middleSpacing: 8,
                            leading: Center(
                              widthFactor: 1,
                              child: glass(
                                IconButton(
                                  tooltip: MaterialLocalizations.of(context)
                                      .backButtonTooltip,
                                  onPressed: () => Navigator.maybePop(context),
                                  icon: const Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    size: 21,
                                  ),
                                ),
                              ),
                            ),
                            middle: t == 0
                                ? null
                                : Opacity(
                                    opacity: t,
                                    child: Text(
                                      widget.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 17,
                                        color: foreground,
                                      ),
                                    ),
                                  ),
                            trailing: glass(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: widget.onShare,
                                    tooltip: context.l10n.commonShare,
                                    icon: const Icon(
                                      Icons.ios_share_rounded,
                                      size: 21,
                                    ),
                                  ),
                                  widget.menu,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Horizontal motion comes from TabBar's own elastic indicator bounds.
/// Vertical collapse repaints the same shape, without rebuilding TabBar.
class MobileProfileIndicator extends Decoration {
  const MobileProfileIndicator(this.pin, this.ink, this.flat);
  final ValueListenable<double> pin;
  final Color ink;
  final bool flat;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _ProfilePainter(this, onChanged);
}

class _ProfilePainter extends BoxPainter {
  _ProfilePainter(this.indicator, super.onChanged) {
    indicator.pin.addListener(_invalidate);
  }
  final MobileProfileIndicator indicator;

  void _invalidate() => onChanged?.call();

  @override
  void dispose() {
    indicator.pin.removeListener(_invalidate);
    super.dispose();
  }

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final t = indicator.pin.value;
    final bounds = offset & configuration.size!;
    final from = Rect.fromCenter(
      center: Offset(bounds.center.dx, bounds.bottom - 5),
      width: (bounds.width - 48).clamp(18.0, 52.0),
      height: 3,
    );
    final to = Rect.fromLTRB(
      bounds.left + 3,
      bounds.top + 5,
      bounds.right - 3,
      bounds.bottom - 5,
    );
    final rect = Rect.lerp(from, to, t)!;
    final capsule = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    final ink = indicator.ink;
    final end = indicator.flat ? .20 : .12;
    // Fade the underline before its surface passes behind the label.
    final opacity = ui.lerpDouble(.94, end, (t * 2.5).clamp(0.0, 1.0))!;
    final paint = Paint()..color = ink.withValues(alpha: opacity);
    if (!indicator.flat && t > .01) {
      paint.shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
        ink.withValues(alpha: opacity + .035 * t),
        ink.withValues(alpha: opacity - .025 * t),
      ]);
    }
    canvas.drawRRect(capsule, paint);
    if (!indicator.flat && t > .01) {
      canvas.drawRRect(
        capsule.deflate(.4),
        Paint()
          ..color = ink.withValues(alpha: .15 * t)
          ..strokeWidth = .8
          ..style = PaintingStyle.stroke,
      );
    }
  }
}
