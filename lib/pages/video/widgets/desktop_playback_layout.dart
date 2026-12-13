import 'dart:math' as math;

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// Places the chapter and discussion panel beside a single mounted player.
class DesktopPlaybackLayout extends StatefulWidget {
  const DesktopPlaybackLayout({
    super.key,
    required this.player,
    required this.chrome,
    required this.details,
    required this.sidebar,
    required this.showSidebar,
    required this.fullscreen,
    required this.initialSidebarWidth,
    required this.onSaveSidebarWidth,
    this.danmakuBar,
    this.preferTallVideo = false,
    this.narrowSidebarOpen = false,
    this.onCloseNarrowSidebar,
  });

  static const defaultSidebarWidth = 410.0;
  static const minimumSidebarWidth = 280.0;
  static const minimumPlayerWidth = 294.0;
  static const _dividerWidth = 8.0;
  static const _maximumSidebarWidth = 640.0;

  static bool canShowSidebar(double width) =>
      width >= minimumPlayerWidth + minimumSidebarWidth + _dividerWidth;

  final Widget Function(double width, double height) player;
  final Widget chrome;
  final Widget details;
  final Widget? danmakuBar;
  final Widget sidebar;
  final bool showSidebar;
  final bool fullscreen;
  final bool preferTallVideo;
  final bool narrowSidebarOpen;
  final VoidCallback? onCloseNarrowSidebar;
  final double initialSidebarWidth;
  final ValueChanged<double> onSaveSidebarWidth;

  @override
  State<DesktopPlaybackLayout> createState() => _DesktopPlaybackLayoutState();
}

class _DesktopPlaybackLayoutState extends State<DesktopPlaybackLayout> {
  late double _sidebarWidth = widget.initialSidebarWidth.isFinite
      ? widget.initialSidebarWidth
      : DesktopPlaybackLayout.defaultSidebarWidth;

  static const _chromeHeight = 36.0;

  void _setWidth(double width, double maxWidth, {required bool save}) {
    final next = width.clamp(
      DesktopPlaybackLayout.minimumSidebarWidth,
      maxWidth,
    );
    setState(() => _sidebarWidth = next);
    if (save) widget.onSaveSidebarWidth(next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final fullscreen = widget.fullscreen;
        final canSplit = DesktopPlaybackLayout.canShowSidebar(width);
        final showSplit = !fullscreen && widget.showSidebar && canSplit;
        final showOverlay =
            !fullscreen && !canSplit && widget.narrowSidebarOpen;
        final showSidebar = showSplit || showOverlay;
        final maxSidebar = math.max(
          DesktopPlaybackLayout.minimumSidebarWidth,
          math.min(
            width -
                DesktopPlaybackLayout.minimumPlayerWidth -
                DesktopPlaybackLayout._dividerWidth,
            DesktopPlaybackLayout._maximumSidebarWidth,
          ),
        );
        final sidebarWidth = canSplit
            ? _sidebarWidth.clamp(
                DesktopPlaybackLayout.minimumSidebarWidth,
                maxSidebar,
              )
            : math.min(
                math.max(width - 28, 0.0),
                DesktopPlaybackLayout.defaultSidebarWidth,
              );
        final widerSidebar = math.min(sidebarWidth + 32, maxSidebar);
        final narrowerSidebar = math.max(
          sidebarWidth - 32,
          DesktopPlaybackLayout.minimumSidebarWidth,
        );
        final canWiden = widerSidebar > sidebarWidth;
        final canNarrow = narrowerSidebar < sidebarWidth;
        final contentHeight = math.max(
          0.0,
          height - (fullscreen ? 0 : _chromeHeight),
        );
        final playerWidth =
            width -
            (showSplit
                ? sidebarWidth + DesktopPlaybackLayout._dividerWidth
                : 0);
        final bar = contentHeight >= 140 ? widget.danmakuBar : null;
        final detailsSpace = (contentHeight * 0.24).clamp(0.0, 160.0);
        final maxPlayerHeight = math.max(0.0, contentHeight - detailsSpace);
        final playerHeight = fullscreen
            ? contentHeight
            : widget.preferTallVideo
            ? maxPlayerHeight
            : math.min(playerWidth / Style.aspectRatio16x9, maxPlayerHeight);
        final colors = ColorScheme.of(context);

        return Column(
          children: [
            if (!fullscreen)
              SizedBox(height: _chromeHeight, child: widget.chrome),
            Expanded(
              key: const ValueKey('desktop-playback-content'),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    width: playerWidth,
                    child: Column(
                      crossAxisAlignment: .stretch,
                      children: [
                        SizedBox(
                          height: playerHeight,
                          child: widget.player(playerWidth, playerHeight),
                        ),
                        if (!fullscreen && bar != null) bar,
                        Expanded(
                          key: const ValueKey('desktop-playback-details'),
                          child: Offstage(
                            offstage: fullscreen,
                            child: widget.details,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showSplit)
                    Positioned(
                      left: playerWidth,
                      top: 0,
                      bottom: 0,
                      width: DesktopPlaybackLayout._dividerWidth,
                      child: Semantics(
                        label: context.l10n.videoComments,
                        value: '${sidebarWidth.round()}',
                        increasedValue: canWiden
                            ? '${widerSidebar.round()}'
                            : null,
                        decreasedValue: canNarrow
                            ? '${narrowerSidebar.round()}'
                            : null,
                        onIncrease: canWiden
                            ? () => _setWidth(
                                widerSidebar,
                                maxSidebar,
                                save: true,
                              )
                            : null,
                        onDecrease: canNarrow
                            ? () => _setWidth(
                                narrowerSidebar,
                                maxSidebar,
                                save: true,
                              )
                            : null,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.resizeColumn,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragStart: (_) =>
                                _sidebarWidth = sidebarWidth,
                            onHorizontalDragUpdate: (details) => _setWidth(
                              _sidebarWidth - details.delta.dx,
                              maxSidebar,
                              save: false,
                            ),
                            onHorizontalDragEnd: (_) =>
                                widget.onSaveSidebarWidth(_sidebarWidth),
                            onHorizontalDragCancel: () =>
                                widget.onSaveSidebarWidth(_sidebarWidth),
                            onDoubleTap: () => _setWidth(
                              DesktopPlaybackLayout.defaultSidebarWidth,
                              maxSidebar,
                              save: true,
                            ),
                            child: Center(
                              child: Container(
                                width: 1,
                                color: colors.outlineVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (showOverlay)
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: widget.onCloseNarrowSidebar,
                        behavior: HitTestBehavior.opaque,
                        child: DesktopMotionEntrance(
                          scale: 1,
                          child: ColoredBox(
                            color: colors.scrim.withValues(alpha: 0.24),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    key: const ValueKey('desktop-playback-sidebar'),
                    top: 0,
                    right: 0,
                    bottom: 0,
                    width: sidebarWidth,
                    child: Offstage(
                      offstage: !showSidebar,
                      child: TickerMode(
                        enabled: showSidebar,
                        child: DesktopContentMotion(
                          revision: showOverlay,
                          enabled: showOverlay,
                          child: Material(
                            color: colors.surface,
                            elevation: showOverlay ? 10 : 0,
                            child: widget.sidebar,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
