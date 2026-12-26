import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/top_details.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

class MobileTopicHero extends StatefulWidget {
  const MobileTopicHero({
    super.key,
    required this.detail,
    required this.name,
    required this.liked,
    required this.saved,
    required this.onLike,
    required this.onFavorite,
    required this.onCreator,
  });
  final TopDetails? detail;
  final String name;
  final bool liked, saved;
  final VoidCallback onLike, onFavorite;
  final ValueChanged<int> onCreator;

  @override
  State<MobileTopicHero> createState() => _MobileTopicHeroState();
}

class _MobileTopicHeroState extends State<MobileTopicHero> {
  String? _cover;
  Color? _seed;
  Brightness? _brightness;
  Color? _fallback;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant MobileTopicHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detail?.cover != widget.detail?.cover) _sync();
  }

  void _sync() {
    final colors = ColorScheme.of(context);
    final src =
        VisualEffects.of(context).lightweight ||
            MediaQuery.highContrastOf(context)
        ? null
        : widget.detail?.cover;
    if (_cover == src &&
        _brightness == colors.brightness &&
        _fallback == colors.primary) {
      return;
    }
    _brightness = colors.brightness;
    _fallback = colors.primary;
    if (src != _cover) {
      _cover = src;
      _seed = null;
      if (src != null) _extract(src);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        MobileMemberBackdrop.setSeed(context, _seed ?? colors.primary);
      }
    });
  }

  Future<void> _extract(String src) async {
    try {
      final palette = await ColorScheme.fromImageProvider(
        provider: ResizeImage(
          CachedNetworkImageProvider(ImageUtils.thumbnailUrl(src)),
          width: 80,
        ),
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      if (!mounted || _cover != src) return;
      _seed = palette.primary;
      MobileMemberBackdrop.setSeed(context, _seed!);
    } catch (_) {
      // Retain the theme tint when artwork cannot be decoded.
    }
  }

  @override
  Widget build(BuildContext context) {
    final tint = MobileMemberBackdrop.colorOf(context);
    final item = widget.detail?.topicItem;
    final creator = widget.detail?.topicCreator;
    final cover = widget.detail?.cover;
    final safe = MediaQuery.paddingOf(context);
    final height = safe.top + (cover == null ? 156.0 : 196.0);
    final labels = context.l10n;
    Widget action(
      IconData icon,
      int count,
      bool selected,
      VoidCallback callback,
      String tooltip,
    ) => Semantics(
      selected: selected,
      child: Tooltip(
        message: tooltip,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: selected ? tint : Colors.white,
            backgroundColor: Colors.white.withValues(
              alpha: selected ? .96 : .13,
            ),
            side: BorderSide(
              color: Colors.white.withValues(alpha: .24),
              width: .7,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            minimumSize: const Size(84, 44),
            shape: const StadiumBorder(),
          ),
          icon: Icon(icon, size: 19),
          label: Text(NumUtils.numFormat(count)),
          onPressed: callback,
        ),
      ),
    );
    return Column(
      children: [
        ColoredBox(
          color: tint,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: -MediaQuery.sizeOf(context).height,
                bottom: 0,
                right: 0,
                left: 0,
                child: IgnorePointer(child: ColoredBox(color: tint)),
              ),
              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (cover != null)
                          NetworkImgLayer(
                            src: cover,
                            width: MediaQuery.sizeOf(context).width,
                            height: height,
                            borderRadius: BorderRadius.zero,
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: cover == null
                                  ? [
                                      Color.lerp(tint, Colors.black, .28)!,
                                      tint,
                                      tint,
                                    ]
                                  : [
                                      Colors.black45,
                                      tint.withValues(alpha: .1),
                                      tint,
                                    ],
                              stops: const [0, .5, 1],
                            ),
                          ),
                        ),
                        if (cover == null)
                          Padding(
                            padding: EdgeInsets.only(top: safe.top + 48),
                            child: Center(
                              child: ShaderMask(
                                shaderCallback: (bounds) =>
                                    const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Colors.white,
                                        Color(0x99ffffff),
                                        Colors.white,
                                      ],
                                    ).createShader(bounds),
                                child: const Icon(
                                  Icons.tag_rounded,
                                  size: 92,
                                  color: Colors.white,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black26,
                                      blurRadius: 16,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      22 + safe.left,
                      0,
                      22 + safe.right,
                      0,
                    ),
                    child: Column(
                      children: [
                        Text(
                          item?.name ?? widget.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 27,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (creator?.uid != null &&
                            creator?.name?.isNotEmpty == true)
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => widget.onCreator(creator.uid!),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (creator?.face?.isNotEmpty == true) ...[
                                  NetworkImgLayer(
                                    src: creator!.face!,
                                    width: 22,
                                    height: 22,
                                    type: ImageType.avatar,
                                  ),
                                  const SizedBox(width: 7),
                                ],
                                Flexible(
                                  child: Text(
                                    creator!.name!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(labels.topicStarted),
                              ],
                            ),
                          ),
                        if (item?.description?.trim().isNotEmpty == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: SelectionText(
                              item!.description!.trim(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                height: 1.48,
                              ),
                            ),
                          ),
                        if (item != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            labels.topicStats(
                              NumUtils.numFormat(item.view),
                              NumUtils.numFormat(item.discuss),
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.white,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 15),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              action(
                                widget.liked
                                    ? Icons.thumb_up_rounded
                                    : Icons.thumb_up_outlined,
                                item.like,
                                widget.liked,
                                widget.onLike,
                                labels.commonLike,
                              ),
                              action(
                                widget.saved
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                item.fav,
                                widget.saved,
                                widget.onFavorite,
                                widget.saved
                                    ? labels.commonRemoveFromFavorites
                                    : labels.commonAddToFavorites,
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const MobileMemberFade.header(),
      ],
    );
  }
}
