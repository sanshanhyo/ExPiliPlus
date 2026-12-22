import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/common/widgets/player_bar.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/widgets/desktop_playback_actions.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/gestures.dart' show PointerEnterEvent, PointerExitEvent;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopPlaybackControls extends StatelessWidget {
  const DesktopPlaybackControls({
    super.key,
    required this.playback,
    required this.options,
    required this.window,
    this.composer,
  });

  final List<Widget> playback;
  final List<Widget> options;
  final List<Widget> window;
  final Widget? composer;

  @override
  Widget build(BuildContext context) {
    Widget group(List<Widget> children) =>
        Row(mainAxisSize: MainAxisSize.min, children: children);

    final input = composer;
    final center = input == null
        ? null
        : LayoutBuilder(
            builder: (context, space) {
              if (space.maxWidth < 260) {
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(width: 260, child: input),
                );
              }
              return Align(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: input,
                ),
              );
            },
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 676) {
          return PlayerBar(
            left: group(playback),
            title: center,
            right: group([...options, ...window]),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PlayerBar(left: group(playback), right: group(window)),
            if (center != null && constraints.maxWidth < 500) center,
            PlayerBar(
              left: const SizedBox.shrink(),
              title: constraints.maxWidth >= 500 ? center : null,
              right: group(options),
            ),
          ],
        );
      },
    );
  }
}

class DesktopPlaybackButton extends StatelessWidget {
  const DesktopPlaybackButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      color: active
          ? scheme.brightness == Brightness.dark
                ? scheme.primary
                : scheme.inversePrimary
          : Colors.white,
      iconSize: 20,
      constraints: const BoxConstraints.tightFor(width: 34, height: 32),
      padding: EdgeInsets.zero,
      style: const ButtonStyle(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(icon),
    );
  }
}

class DesktopPlaybackVolume extends StatefulWidget {
  const DesktopPlaybackVolume({
    super.key,
    required this.player,
  });

  final PlPlayerController player;

  @override
  State<DesktopPlaybackVolume> createState() => _DesktopPlaybackVolumeState();
}

class _DesktopPlaybackVolumeState extends State<DesktopPlaybackVolume> {
  final _overlay = OverlayPortalController();
  final _link = LayerLink();
  Timer? _dismissTimer;

  void _show(PointerEnterEvent _) {
    _dismissTimer?.cancel();
    if (_overlay.isShowing) return;
    widget.player.holdDesktopControls(this, true);
    _overlay.show();
  }

  void _dismissSoon(PointerExitEvent _) {
    _dismissTimer?.cancel();
    _dismissTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      _overlay.hide();
      widget.player.holdDesktopControls(this, false);
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    widget.player.holdDesktopControls(this, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _overlay,
        overlayChildBuilder: (context) => Align(
          alignment: Alignment.topLeft,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.topCenter,
            followerAnchor: Alignment.bottomCenter,
            offset: const Offset(0, -4),
            child: MouseRegion(
              onEnter: _show,
              onExit: _dismissSoon,
              child: DesktopMotionEntrance(
                alignment: Alignment.bottomCenter,
                child: Material(
                  color: const Color(0xF2242226),
                  borderRadius: BorderRadius.circular(10),
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                    child: Obx(() {
                      final volume = player.isMuted ? 0.0 : player.volume.value;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${(volume * 100).round()}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          ),
                          RotatedBox(
                            quarterTurns: -1,
                            child: SizedBox(
                              width: 104,
                              height: 32,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 2,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 5,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 10,
                                  ),
                                ),
                                child: Slider(
                                  value: volume.clamp(0.0, player.maxVolume),
                                  max: player.maxVolume,
                                  onChanged: (value) => unawaited(
                                    player.setVolume(
                                      value,
                                      showIndicator: false,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
        child: MouseRegion(
          onEnter: _show,
          onExit: _dismissSoon,
          child: Obx(() {
            final volume = player.volume.value;
            final muted = player.isMuted || volume <= 0;
            return DesktopPlaybackButton(
              tooltip: context.l10n.playerVolume,
              icon: muted
                  ? Icons.volume_off_outlined
                  : volume < 0.5
                  ? Icons.volume_down_outlined
                  : Icons.volume_up_outlined,
              onPressed: () => toggleDesktopPlaybackMute(context, player),
            );
          }),
        ),
      ),
    );
  }
}
