import 'dart:async';

import 'package:yuri/common/widgets/desktop_motion_surface.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/studio/studio_media_geometry.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/plugin/pl_player/widgets/desktop_playback_actions.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter/gestures.dart' show PointerEnterEvent, PointerExitEvent;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

export 'package:yuri/pages/studio/studio_media_geometry.dart'
    show DesktopPlaybackControls;

/// Keep the standard control groups until the user edits the player.
class DesktopStudioPlaybackControls extends StatelessWidget {
  const DesktopStudioPlaybackControls({
    super.key,
    required this.playback,
    required this.options,
    required this.window,
    required this.separateDanmakuBar,
    this.scriptAction,
    this.composer,
  });

  final Map<String, Widget> playback;
  final Map<String, Widget> options;
  final Map<String, Widget> window;
  final bool separateDanmakuBar;
  final Future<void> Function(String id)? scriptAction;
  final Widget? composer;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: StudioLayout.listenable,
    builder: (context, layout, _) {
      final order = layout.items(StudioArea.player);
      final size = layout.size(StudioArea.player);
      final standard = StudioControlStrip.isStandard(order);
      return StudioControlStrip(
        order: order,
        extent: (size ?? StudioArea.player.defaultSize).toDouble(),
        controls: {
          ...playback,
          for (final entry in options.entries)
            if (entry.key != 'danmaku' || !standard || !separateDanmakuBar)
              entry.key: entry.value,
          ...window,
          if (scriptAction != null &&
              order != null &&
              order.any(StudioLayout.isScript))
            for (final entry in StudioArea.player.scriptBlocks.entries)
              if (order.contains(entry.key))
                entry.key: DesktopPlaybackButton(
                  icon: Icons.extension_outlined,
                  tooltip: entry.value,
                  onPressed: () => unawaited(
                    scriptAction!(StudioLayout.scriptId(entry.key)),
                  ),
                ),
        },
        composer: composer,
      );
    },
  );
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
