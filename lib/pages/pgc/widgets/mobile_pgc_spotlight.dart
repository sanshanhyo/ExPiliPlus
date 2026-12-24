import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_index_result/list.dart';
import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_hero.dart'
    show PgcSpotlight;
import 'package:ex_piliplus/pages/video/widgets/mobile_video_details.dart'
    show VideoCoverTint;
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// One page of artwork at a time. Swiping the banner never starts playback.
class MobilePgcSpotlight extends StatefulWidget {
  const MobilePgcSpotlight({
    super.key,
    required this.items,
    required this.anime,
    required this.onFollowChanged,
    this.load = PgcSpotlight.load,
    required this.onBrowse,
    required this.onPlay,
  });
  final List<PgcIndexItem> items;
  final bool anime;
  final VoidCallback onFollowChanged;
  final ValueChanged<int> onBrowse, onPlay;
  final Future<PgcSpotlight> Function(int) load;

  @override
  State<MobilePgcSpotlight> createState() => _MobilePgcSpotlightState();
}

class _MobilePgcSpotlightState extends State<MobilePgcSpotlight> {
  final _details = <int, Future<PgcSpotlight>>{};
  final _follow = <int, bool>{};
  final _pending = <int>{};
  int _index = 0;

  @override
  void didUpdateWidget(MobilePgcSpotlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.items, oldWidget.items)) {
      _details.clear();
      _follow.clear();
      _index = 0;
    }
  }

  Future<void> _toggle(int id, PgcSpotlight info, bool followed) async {
    if (info.followed == null && !info.loggedIn) {
      widget.onBrowse(id);
      return;
    }
    if (!info.loggedIn) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    if (!_pending.add(id)) return;
    setState(() {});
    try {
      final l = context.l10n;
      if (followed &&
          !await showConfirmDialog(
            context: context,
            title: Text(
              l.videoCancelFollowingType(
                widget.anime ? l.videoFollowAnime : l.videoFollowSeries,
              ),
            ),
          )) {
        return;
      }
      if (!mounted) return;
      final result = followed
          ? await VideoHttp.pgcDel(seasonId: id)
          : await VideoHttp.pgcAdd(seasonId: id);
      if (!mounted) return;
      if (result.isSuccess) {
        _follow[id] = !followed;
        widget.onFollowChanged();
      }
      result.toast();
    } catch (error) {
      if (mounted) SmartDialog.showToast(error.toString());
    } finally {
      if (mounted) setState(() => _pending.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items
        .where((i) => (i.seasonId ?? 0) > 0)
        .take(5)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final effects = VisualEffects.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final scaler = MediaQuery.textScalerOf(context);
        final height = math.max(
          (width * 1.02).clamp(338.0, 480.0),
          180 +
              scaler.scale(30) * 2.4 +
              scaler.scale(14) * 1.5 +
              scaler.scale(16),
        );
        return SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                key: ObjectKey(widget.items),
                itemCount: items.length,
                onPageChanged: (value) => setState(() => _index = value),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final id = item.seasonId!;
                  return FutureBuilder<PgcSpotlight>(
                    future: _details.putIfAbsent(id, () => widget.load(id)),
                    builder: (context, snapshot) {
                      final info = snapshot.data ?? const PgcSpotlight();
                      final picture = info.image ?? item.cover ?? '';
                      return VideoCoverTint(
                        cover: picture,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            NetworkImgLayer(
                              key: ValueKey(picture),
                              src: picture,
                              width: width,
                              height: height,
                              borderRadius: BorderRadius.zero,
                              quality: 100,
                              alignment: const Alignment(0, -.35),
                              getPlaceHolder: () => const SizedBox.expand(),
                            ),
                            const _ArtworkFade(),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => widget.onBrowse(id),
                              onLongPress: () => showPgcCover(
                                title: item.title,
                                cover: item.cover,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  18,
                                  49,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(
                                      item.title ?? '',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 30,
                                        height: 1.15,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        shadows: [
                                          Shadow(
                                            blurRadius: 12,
                                            color: Colors.black54,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    Text(
                                      [...info.tags, item.indexShow, item.badge]
                                          .whereType<String>()
                                          .where((s) => s.isNotEmpty)
                                          .join('   '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        height: 1.35,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    _actions(context, item, info),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
              if (items.length > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 25,
                  child: IgnorePointer(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 5,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          AnimatedContainer(
                            width: i == _index ? 17 : 5,
                            height: 5,
                            curve: Curves.easeOutCubic,
                            duration: effects.duration(200),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(5),
                              color: i == _index
                                  ? Colors.white
                                  : Colors.white54,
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
    );
  }

  Widget _actions(BuildContext context, PgcIndexItem item, PgcSpotlight info) {
    final l = context.l10n;
    final id = item.seasonId!;
    final type = widget.anime ? l.videoFollowAnime : l.videoFollowSeries;
    final followed = _follow[id] ?? info.followed == true;
    Widget action(Widget child) => GlassSurface(
      radius: 24,
      level: GlassLevel.light,
      color: const Color(0xff24222d),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 12,
      children: [
        action(
          IconButton(
            tooltip: followed ? l.videoAlreadyFollowing(type) : type,
            onPressed:
                _pending.contains(id) || info.followed == null && info.loggedIn
                ? null
                : () => _toggle(id, info, followed),
            icon: _pending.contains(id)
                ? const GlassMotion.ring(color: Colors.white)
                : Icon(
                    followed ? Icons.check_rounded : Icons.add_rounded,
                    color: Colors.white,
                  ),
          ),
        ),
        Flexible(
          child: FilledButton.icon(
            onPressed: () => widget.onPlay(id),
            style: FilledButton.styleFrom(
              foregroundColor: Colors.black,
              backgroundColor: Colors.white,
              minimumSize: const Size(132, 48),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 25),
            label: Text(
              l.videoPlayNow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ),
        ),
        action(
          glassPopupButton<int>(
            tooltip: l.feedMoreActions,
            icon: const Icon(Icons.more_horiz_rounded, color: Colors.white),
            itemBuilder: (_) => [
              PopupMenuItem(value: 0, child: Text(l.commonViewDetails)),
              PopupMenuItem(value: 1, child: Text(l.videoSaveCover)),
            ],
            onSelected: (value) {
              if (value == 0) {
                widget.onBrowse(id);
              } else {
                showPgcCover(title: item.title, cover: item.cover);
              }
            },
          ),
        ),
      ],
    );
  }
}

class _ArtworkFade extends StatelessWidget {
  const _ArtworkFade();
  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).scaffoldBackgroundColor;
    final tint = HSLColor.fromColor(VideoCoverTint.edge(context))
        .withLightness(.16)
        .withSaturation(.45)
        .toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            tint.withValues(alpha: .05),
            tint.withValues(alpha: .82),
            tint,
            tint,
            surface,
          ],
          stops: const [0, .28, .62, .82, .89, 1],
        ),
      ),
    );
  }
}
