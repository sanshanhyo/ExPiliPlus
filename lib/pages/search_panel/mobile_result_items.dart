import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/pendant_avatar.dart';
import 'package:yuri/models/search/result.dart';
import 'package:yuri/utils/bili_utils.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/em.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

typedef _TitleParts = List<({bool isEm, String text})>;

Widget _title(
  BuildContext context,
  _TitleParts parts, {
  int lines = 2,
  double size = 15,
}) {
  final scheme = ColorScheme.of(context);
  return Text.rich(
    TextSpan(
      children: [
        for (final part in parts)
          TextSpan(
            text: part.text,
            style: part.isEm ? TextStyle(color: scheme.primary) : null,
          ),
      ],
    ),
    style: TextStyle(
      fontSize: size,
      height: 1.32,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    ),
    maxLines: lines,
    overflow: TextOverflow.ellipsis,
  );
}

Widget _meta(BuildContext context, String text) => Text(
  text,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
    fontSize: 12.5,
    height: 1.35,
    color: ColorScheme.of(context).onSurfaceVariant,
  ),
);

class MobileResultFilters extends StatelessWidget {
  const MobileResultFilters({
    super.key,
    required this.order,
    required this.category,
    required this.onTap,
  });
  final String order, category;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 3, 14, 5),
      child: GlassSurface(
        level: GlassLevel.light,
        radius: 22,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.sort_rounded,
                      size: 17,
                      color: ColorScheme.of(context).primary,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        order,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 13,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: ColorScheme.of(context).outlineVariant,
                    ),
                    Flexible(
                      child: Text(
                        category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.expand_more_rounded, size: 17),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class MobileUserResult extends StatelessWidget {
  const MobileUserResult({super.key, required this.item, required this.onTap});
  final SearchUserItemModel item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final description = [
      item.officialVerify?.desc,
      item.verifyInfo,
      item.usign,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).firstOrNull;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 14, 0),
          child: Row(
            children: [
              PendantAvatar(
                item.upic,
                size: 52,
                officialType: item.officialVerify?.type,
                liveBottom: -4,
                liveFontSize: 11,
                roomId: item.isLive == 1 ? item.roomId : null,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: .5,
                        color: ColorScheme.of(context).outlineVariant
                            .withValues(alpha: .42),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: _title(
                                    context,
                                    Em.regTitle(item.uname ?? ''),
                                    lines: 1,
                                    size: 16,
                                  ),
                                ),
                                if (LuaContent.badge(item) != null)
                                  Flexible(child: LuaContentBadge(item: item)),
                                if (item.level case final level?) ...[
                                  const SizedBox(width: 6),
                                  BiliUtils.levelPicture(
                                    level,
                                    isSeniorMember: item.isSeniorMember == 1,
                                    height: 12,
                                  ),
                                ],
                              ],
                            ),
                            _meta(
                              context,
                              context.l10n.memberFollowersAndVideos(
                                NumUtils.numFormat(item.fans),
                                NumUtils.numFormat(item.videos),
                              ),
                            ),
                            if (description != null)
                              _meta(context, description),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: ColorScheme.of(context).outline,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MobileArticleResult extends StatelessWidget {
  const MobileArticleResult({
    super.key,
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });
  final SearchArticleItemModel item;
  final VoidCallback onTap, onLongPress;
  @override
  Widget build(BuildContext context) {
    final cover = item.imageUrls?.firstOrNull;
    final title = _title(context, item.title);
    final subtitle = _meta(
      context,
      [
        if (item.categoryName?.isNotEmpty == true) item.categoryName!,
        if (item.pubTime != null)
          DateFormatUtils.dateFormat(item.pubTime, localizations: context.l10n),
      ].join('  '),
    );
    final detail = _meta(
      context,
      [
        context.l10n.articleReadCount(NumUtils.numFormat(item.view)),
        context.l10n.videoCommentsCount(NumUtils.numFormat(item.reply)),
      ].join('  '),
    );
    if (cover == null || cover.isEmpty) {
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [title, subtitle, detail],
            ),
          ),
        ),
      );
    }
    return LibraryItem(
      layout: LibraryLayout.list,
      onTap: onTap,
      onLongPress: onLongPress,
      cover: LayoutBuilder(
        builder: (_, box) => NetworkImgLayer(
          src: cover,
          width: box.maxWidth,
          height: box.maxHeight,
        ),
      ),
      title: title,
      subtitle: subtitle,
      detail: detail,
    );
  }
}

class MobilePgcResult extends StatelessWidget {
  const MobilePgcResult({
    super.key,
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });
  final SearchPgcItemModel item;
  final VoidCallback onTap, onLongPress;
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final score = item.mediaScore?['score'];
    final info = [
      if (item.areas?.isNotEmpty == true) item.areas!,
      if (item.pubtime != null && item.pubtime! > 0)
        DateFormatUtils.dateFormat(item.pubtime, localizations: context.l10n),
    ].join('  ');
    final detail = [
      item.styles,
      item.indexShow,
    ].whereType<String>().where((s) => s.isNotEmpty).join('  ');
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: LayoutBuilder(
            builder: (context, box) {
              // A horizontal shelf in the mixed results has a fixed height.
              final width = (box.maxWidth * .32).clamp(70.0, 105.0);
              final tight =
                  box.hasBoundedHeight &&
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              return Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        NetworkImgLayer(
                          src: item.cover,
                          width: width,
                          height: width * 4 / 3,
                        ),
                        if (item.seasonTypeName?.isNotEmpty == true)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: _Badge(
                              text: item.seasonTypeName!,
                              width: width - 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 5,
                      children: [
                        _title(
                          context,
                          item.title,
                          lines: tight ? 1 : 2,
                          size: 16,
                        ),
                        if (score != null)
                          Row(
                            children: [
                              Icon(
                                Icons.star_rounded,
                                color: colors.primary,
                                size: 17,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  context.l10n.videoRating(score.toString()),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: colors.primary,
                                    fontSize: 13,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        if (tight &&
                            MediaQuery.textScalerOf(context).scale(14) <= 30)
                          _meta(
                            context,
                            [
                              info,
                              detail,
                            ].where((e) => e.isNotEmpty).join('  '),
                          )
                        else if (!tight) ...[
                          if (info.isNotEmpty) _meta(context, info),
                          if (detail.isNotEmpty) _meta(context, detail),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.width});
  final String text;
  final double width;
  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(maxWidth: width),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class MobileLiveResult extends StatelessWidget {
  const MobileLiveResult({
    super.key,
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });
  final SearchLiveItemModel item;
  final VoidCallback onTap, onLongPress;
  @override
  Widget build(BuildContext context) => LibraryItem(
    layout: LibraryLayout.grid,
    onTap: onTap,
    onLongPress: onLongPress,
    cover: LayoutBuilder(
      builder: (context, box) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            NetworkImgLayer(
              src: item.cover,
              width: box.maxWidth,
              height: box.maxHeight,
              type: .emote,
            ),
            if (item.cateName?.isNotEmpty == true)
              Positioned(
                top: 6,
                left: 6,
                child: _Badge(text: item.cateName!, width: box.maxWidth - 12),
              ),
            Positioned(
              bottom: 6,
              right: 6,
              child: _Badge(
                text: context.l10n.playerWatchingNow(
                  NumUtils.numFormat(item.online),
                ),
                width: box.maxWidth - 12,
              ),
            ),
          ],
        ),
      ),
    ),
    title: _title(context, item.title, size: 14),
    subtitle: _meta(context, item.uname ?? ''),
  );
}
