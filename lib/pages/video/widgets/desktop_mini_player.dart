import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/pages/danmaku/view.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_mini_player_session.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/utils/desktop_chrome.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';

const _edge = 12.0;
const _navigationRailWidth = 64.0;
const _minimumWidth = 192.0;
const _maximumWidth = 560.0;
const _controlsHeight = 40.0;

/// Keep the desired width and relative position separate from their clamped
/// values so opening a side panel never discards the user's placement.
class DesktopMiniPlayerPlacement {
  const DesktopMiniPlayerPlacement({
    this.width = 328,
    this.anchor = const Offset(1, 1),
  });

  final double width;
  final Offset anchor;

  Rect bounds(Size window, {required double rightInset, double topInset = 0}) {
    final windowWidth = window.width;
    final left = windowWidth >= 480 ? _navigationRailWidth + _edge : _edge;
    final available = Size(
      math.max(0.0, windowWidth - left - rightInset - _edge),
      math.max(0.0, window.height - topInset - 2 * _edge),
    );
    final maxWidth = math.min(
      _maximumWidth,
      math.min(
        available.width,
        math.max(0.0, available.height - _controlsHeight) * 16 / 9,
      ),
    );
    // A three-button control bar only fits above this width. Leave room for
    // the side-panel contents and show the player again when space is freed.
    if (maxWidth < 108) return Rect.zero;
    final actualWidth = clampDouble(
      width,
      math.min(_minimumWidth, maxWidth),
      maxWidth,
    );
    final height = actualWidth * 9 / 16 + _controlsHeight;
    return Rect.fromLTWH(
      left + (available.width - actualWidth) * anchor.dx,
      topInset + _edge + (available.height - height) * anchor.dy,
      actualWidth,
      height,
    );
  }

  DesktopMiniPlayerPlacement move(
    Offset delta,
    Size window, {
    required double rightInset,
    double topInset = 0,
  }) {
    final rect = bounds(window, rightInset: rightInset, topInset: topInset);
    final left = window.width >= 480 ? _navigationRailWidth + _edge : _edge;
    final horizontal = window.width - left - rightInset - _edge - rect.width;
    final vertical = window.height - topInset - 2 * _edge - rect.height;
    return DesktopMiniPlayerPlacement(
      width: width,
      anchor: Offset(
        horizontal > 0
            ? (anchor.dx + delta.dx / horizontal).clamp(0, 1)
            : anchor.dx,
        vertical > 0
            ? (anchor.dy + delta.dy / vertical).clamp(0, 1)
            : anchor.dy,
      ),
    );
  }

  DesktopMiniPlayerPlacement resize(double horizontalDelta) =>
      DesktopMiniPlayerPlacement(
        width: (width + horizontalDelta).clamp(_minimumWidth, _maximumWidth),
        anchor: anchor,
      );
}

class DesktopMiniPlayerHost extends StatefulWidget {
  const DesktopMiniPlayerHost({required this.child, super.key});

  final Widget child;

  /// The application's early handler should leave Escape to this focus tree
  /// only while the player has focus and no modal takes precedence.
  static bool canReceiveEscape({required bool hasModalOverlay}) {
    if (hasModalOverlay) return false;
    final focusContext = FocusManager.instance.primaryFocus?.context;
    return focusContext?.findAncestorWidgetOfExactType<_DesktopMiniPlayer>() !=
        null;
  }

  @override
  State<DesktopMiniPlayerHost> createState() => _DesktopMiniPlayerHostState();
}

class _DesktopMiniPlayerHostState extends State<DesktopMiniPlayerHost> {
  final _coordinator = DesktopMiniPlayerCoordinator.instance;
  DesktopMiniPlayerPlacement _placement = const DesktopMiniPlayerPlacement();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_coordinator, openDesktopSidePanels]),
    child: widget.child,
    builder: (context, child) {
      final session = _coordinator.visibleSession;
      return LayoutBuilder(
        builder: (context, constraints) {
          final window = constraints.biggest;
          final rightInset = openDesktopSidePanels.value == 0
              ? 0.0
              : desktopSidePanelWidth;
          final topInset = DesktopChrome.showWindowsCaption ? 32.0 : 0.0;
          final bounds = _placement.bounds(
            window,
            rightInset: rightInset,
            topInset: topInset,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              child!,
              if (session != null && !bounds.isEmpty)
                // The floating controls sit beside the app navigator, outside
                // its overlay. Give their tooltips and slider a full-size local
                // overlay without changing the overlay used by regular pages.
                Overlay.wrap(
                  child: Stack(
                    children: [
                      Positioned.fromRect(
                        rect: bounds,
                        child: DesktopMotionEntrance(
                          key: ObjectKey(session),
                          alignment: Alignment.bottomRight,
                          offset: const Offset(0, 6),
                          // The decoder texture is already live when this
                          // view takes over. Limit the animation to its frame.
                          scale: 1,
                          child: _DesktopMiniPlayer(
                            session: session,
                            resizeFromLeft: _placement.anchor.dx >= .5,
                            onRestore: _coordinator.restore,
                            onClose: _coordinator.close,
                            onMove: (delta) => setState(() {
                              _placement = _placement.move(
                                delta,
                                window,
                                rightInset: rightInset,
                                topInset: topInset,
                              );
                            }),
                            onResize: (dx) => setState(() {
                              _placement = _placement.resize(dx);
                            }),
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
    },
  );
}

class _DesktopMiniPlayer extends StatefulWidget {
  const _DesktopMiniPlayer({
    required this.session,
    required this.resizeFromLeft,
    required this.onRestore,
    required this.onClose,
    required this.onMove,
    required this.onResize,
  });

  final DesktopMiniPlayerSession session;
  final bool resizeFromLeft;
  final VoidCallback onRestore;
  final VoidCallback onClose;
  final ValueChanged<Offset> onMove;
  final ValueChanged<double> onResize;

  @override
  State<_DesktopMiniPlayer> createState() => _DesktopMiniPlayerState();
}

class _DesktopMiniPlayerState extends State<_DesktopMiniPlayer> {
  final _keyboardFocus = FocusNode(debugLabel: 'Mini player');
  double? _seekValue;

  PlPlayerController get _player => widget.session.player;

  @override
  void dispose() {
    _keyboardFocus.dispose();
    super.dispose();
  }

  Future<void> _toggleMute() async {
    await _player.toggleDesktopMute();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _keyboardFocus,
      onKeyEvent: (_, event) {
        if (DesktopShortcut.escape.matches(event)) {
          widget.onRestore();
          return KeyEventResult.handled;
        }
        if (!_keyboardFocus.hasPrimaryFocus ||
            _player.videoPlayerController == null) {
          return KeyEventResult.ignored;
        }
        if (DesktopShortcut.playPause.matches(event)) {
          unawaited(_player.onDoubleTapCenter());
        } else if (DesktopShortcut.mute.matches(event)) {
          unawaited(_toggleMute());
        } else if (DesktopShortcut.left.matches(event)) {
          _player.onBackward(_player.fastForBackwardDuration);
        } else if (DesktopShortcut.right.matches(event)) {
          _player.onForward(_player.fastForBackwardDuration);
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Material(
        elevation: 12,
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.move,
                child: GestureDetector(
                  onTap: _keyboardFocus.requestFocus,
                  onDoubleTap: widget.onRestore,
                  onPanUpdate: (event) => widget.onMove(event.delta),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: Colors.black,
                        child: LayoutBuilder(builder: _videoSurface),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _titleBar(context),
                      ),
                      Positioned(
                        left: widget.resizeFromLeft ? 0 : null,
                        right: widget.resizeFromLeft ? null : 0,
                        bottom: 0,
                        child: MouseRegion(
                          cursor: widget.resizeFromLeft
                              ? SystemMouseCursors.resizeDownLeft
                              : SystemMouseCursors.resizeDownRight,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (event) => widget.onResize(
                              widget.resizeFromLeft
                                  ? -event.delta.dx
                                  : event.delta.dx,
                            ),
                            child: const SizedBox.square(
                              dimension: 26,
                              child: Icon(
                                Icons.drag_handle,
                                size: 14,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: _controlsHeight, child: _controls(context)),
          ],
        ),
      ),
    );
  }

  Widget _videoSurface(BuildContext context, BoxConstraints constraints) {
    final video = widget.session.video;
    return Obx(() {
      final ready = video.videoState.value;
      final videoController = _player.videoController;
      final audioOnly = _player.onlyPlayAudio.value;
      if (!ready || videoController == null) {
        return const Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      final cid = video.cid.value;
      final subtitleConfig = _player.subtitleConfig.value;
      final scale = clampDouble(constraints.maxWidth / 360, .60, 1);
      TextStyle scaleSubtitle(TextStyle style) => style.copyWith(
        fontSize: (style.fontSize ?? 16) * scale,
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          if (audioOnly)
            const Center(
              child: Icon(Icons.music_note, size: 28, color: Colors.white70),
            )
          else
            Center(
              child: Transform.flip(
                flipX: _player.flipX.value,
                flipY: _player.flipY.value,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: SimpleVideo(
                    key: ObjectKey(videoController),
                    controller: videoController,
                  ),
                ),
              ),
            ),
          if (!audioOnly)
            PlDanmaku(
              key: ValueKey(cid),
              cid: cid,
              playerController: _player,
              isPipMode: true,
              isFullScreen: false,
              isFileSource: video.isFileSource,
              size: constraints.biggest,
            ),
          SubtitleView(
            controller: videoController,
            configuration: subtitleConfig.copyWith(
              style: scaleSubtitle(subtitleConfig.style),
              strokeStyle: switch (subtitleConfig.strokeStyle) {
                final style? => scaleSubtitle(style),
                null => null,
              },
              padding: EdgeInsets.symmetric(
                horizontal: math.min(8, subtitleConfig.padding.left),
              ).copyWith(bottom: math.min(14, subtitleConfig.padding.bottom)),
            ),
          ),
        ],
      );
    });
  }

  Widget _titleBar(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final restoreText = switch ((locale.languageCode, locale.scriptCode)) {
      ('zh', 'Hant') => '回到播放頁面',
      ('zh', _) => '回到播放页',
      _ => 'Return to video page',
    };
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            child: Obx(
              () => Text(
                widget.session.intro.videoDetail.value.title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ),
          _iconButton(
            icon: Icons.open_in_full,
            tooltip: restoreText,
            onPressed: widget.onRestore,
            color: Colors.white,
          ),
          _iconButton(
            icon: Icons.close,
            tooltip: l10n.commonClose,
            onPressed: widget.onClose,
            color: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final l10n = context.l10n;
    final media = _player.videoPlayerController;
    return Row(
      children: [
        StreamBuilder<bool>(
          stream: media?.stream.playing,
          initialData: media?.state.playing,
          builder: (context, snapshot) {
            final playing = snapshot.data ?? false;
            return _iconButton(
              icon: playing ? Icons.pause : Icons.play_arrow,
              tooltip: playing ? l10n.commonPause : l10n.playerPlay,
              onPressed: media == null ? null : _player.onDoubleTapCenter,
            );
          },
        ),
        Expanded(
          child: Obx(() {
            final duration = math.max(0, _player.duration.value).toDouble();
            final position = _player.position.value.toDouble();
            return SliderTheme(
              data: SliderTheme.of(context).copyWith(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                trackHeight: 2.0,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
              ),
              child: Slider(
                value: (_seekValue ?? position).clamp(0, duration),
                max: duration > 0 ? duration : 1.0,
                onChanged: duration <= 0 || media == null
                    ? null
                    : (value) => setState(() => _seekValue = value),
                onChangeEnd: duration <= 0 || media == null
                    ? null
                    : (value) {
                        unawaited(
                          _player.seekToFromUser(
                            Duration(milliseconds: (value * 1000).round()),
                          ),
                        );
                        setState(() => _seekValue = null);
                      },
              ),
            );
          }),
        ),
        _iconButton(
          icon: _player.isMuted ? Icons.volume_off : Icons.volume_up,
          tooltip: _player.isMuted ? l10n.playerUnmuted : l10n.playerMuted,
          onPressed: media == null ? null : _toggleMute,
        ),
      ],
    );
  }

  Widget _iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    Color? color,
  }) => IconButton(
    tooltip: tooltip,
    iconSize: 18,
    color: color,
    onPressed: onPressed,
    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
    padding: EdgeInsets.zero,
    visualDensity: VisualDensity.compact,
    icon: Icon(icon),
  );
}
