import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart';
import 'package:ex_piliplus/models_new/video/video_detail/page.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Listen only inside the active tile, not on every episode or the full rail.
Widget mobileEpisodeProgress(UgcIntroController controller) {
  final player = controller.videoDetailCtr.plPlayerController;
  return Obx(() {
    final total = player.duration.value;
    return total <= 0
        ? const SizedBox.shrink()
        : GlassProgress(value: player.position.value / total, height: 2);
  });
}

class MobileEpisodeRail extends StatefulWidget {
  const MobileEpisodeRail({
    super.key,
    required this.title,
    required this.episodes,
    required this.current,
    required this.onOpen,
    required this.onSelect,
    this.progress,
  });

  final String title;
  final List<BaseEpisodeItem> episodes;
  final int current;
  final VoidCallback onOpen;
  final ValueChanged<int> onSelect;
  final Widget? progress;

  @override
  State<MobileEpisodeRail> createState() => _MobileEpisodeRailState();
}

class _MobileEpisodeRailState extends State<MobileEpisodeRail> {
  final _scroll = ScrollController(keepScrollOffset: false);
  double? _lastWidth;
  double? _lastExtent;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _locate(bool animate) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _lastExtent == null) return;
      final position = _scroll.position;
      if (!position.hasContentDimensions) return;
      final target =
          ((widget.current + .5) * _lastExtent! +
                  8 -
                  position.viewportDimension / 2)
              .clamp(0.0, position.maxScrollExtent);
      final duration = VisualEffects.of(context).duration(230);
      if (animate &&
          duration > Duration.zero &&
          !MediaQuery.disableAnimationsOf(context)) {
        _scroll.animateTo(
          target,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  @override
  void didUpdateWidget(MobileEpisodeRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.current != oldWidget.current ||
        widget.episodes != oldWidget.episodes) {
      _locate(widget.current != oldWidget.current);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.episodes.length;
    if (count == 0 || widget.current < 0 || widget.current >= count) {
      return const SizedBox.shrink();
    }
    final colors = ColorScheme.of(context);
    final season = widget.episodes.first is EpisodeItem;
    final fontSize = MediaQuery.textScalerOf(context).scale(13);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassSurface(
        radius: 18,
        level: GlassLevel.light,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: widget.onOpen,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    spacing: 7,
                    children: [
                      Icon(
                        season
                            ? Icons.video_library_outlined
                            : Icons.playlist_play_rounded,
                        size: 19,
                        color: colors.primary,
                      ),
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 90),
                        child: Text(
                          '${widget.current + 1}/$count',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          semanticsLabel: context.l10n.videoEpisodePosition(
                            widget.current + 1,
                            count,
                          ),
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final extent = math.min(
                    width - 16,
                    (season ? 192.0 : 138.0) + math.max(0, fontSize - 13) * 3,
                  );
                  if (extent <= 0) return const SizedBox.shrink();
                  if (_lastWidth != width || _lastExtent != extent) {
                    _lastWidth = width;
                    _lastExtent = extent;
                    _locate(false);
                  }
                  return SizedBox(
                    height: math.max(48.0, fontSize * 2.6 + 14),
                    child: ListView.builder(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      itemExtent: extent,
                      itemCount: count,
                      itemBuilder: _tile,
                    ),
                  );
                },
              ),
              const SizedBox(height: 11),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, int index) {
    final item = widget.episodes[index];
    final title = (item is Part ? item.part : item.title) ?? '';
    final active = index == widget.current;
    final colors = ColorScheme.of(context);
    final accent = active ? colors.primary : colors.onSurface;
    final cover = item.cover;
    final number = (index + 1).toString().padLeft(2, '0');
    final caption = title.trim().isEmpty ? number : title;
    final label = active
        ? context.l10n.playerNowPlayingTitle(caption)
        : caption;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        button: true,
        selected: active,
        label: label,
        excludeSemantics: true,
        onTap: active ? widget.onOpen : () => widget.onSelect(index),
        child: Material(
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(12),
          color: active
              ? colors.primary.withValues(alpha: .14)
              : colors.onSurface.withValues(alpha: .052),
          child: InkWell(
            onTap: active ? widget.onOpen : () => widget.onSelect(index),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  child: Row(
                    spacing: 7,
                    children: [
                      if (cover != null && cover.isNotEmpty)
                        NetworkImgLayer(
                          src: cover,
                          width: 52,
                          height: 32,
                          borderRadius: BorderRadius.circular(7),
                        )
                      else if (active)
                        Icon(Icons.equalizer_rounded, color: accent, size: 17)
                      else if (caption != number)
                        Text(
                          number,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.25,
                            color: accent,
                            fontWeight: active
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (active && widget.progress != null)
                  Positioned(
                    left: 6,
                    right: 6,
                    bottom: 0,
                    child: widget.progress!,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
