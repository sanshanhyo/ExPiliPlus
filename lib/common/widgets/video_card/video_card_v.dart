import 'dart:math' show min;

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/video_card/cover_flight.dart';
import 'package:yuri/common/widgets/video_popup_menu.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/common/stat_type.dart';
import 'package:yuri/models/home/rcmd/result.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/models_new/video/video_detail/dimension.dart';
import 'package:yuri/utils/app_scheme.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/dimension_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/id_utils.dart';
import 'package:yuri/utils/num_utils.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:intl/intl.dart';

// 视频卡片 - 垂直布局
class VideoCardV extends StatelessWidget {
  final BaseRcmdVideoItemModel videoItem;
  final VoidCallback? onRemove;

  const VideoCardV({
    super.key,
    required this.videoItem,
    this.onRemove,
  });

  Future<void> onPushDetail([CoverFlight? flight]) async {
    switch (videoItem.goto) {
      case 'bangumi':
        PageUtils.browsePgc(epId: videoItem.param!);
        break;
      case 'av':
        var bvid = videoItem.bvid ?? IdUtils.av2bv(videoItem.aid!);
        var cid = videoItem.cid;
        bool isVertical = false;
        Dimension? dimension;
        if (videoItem is RcmdVideoItemAppModel) {
          if (videoItem.uri case final uri?) {
            isVertical = uri.isVerticalFromUri;
          }
        }
        if (cid == null) {
          if (await SearchHttp.ab2cWithDimension(aid: videoItem.aid, bvid: bvid)
              case final res?) {
            cid = res.cid;
            dimension = res.dimension;
          }
        }
        if (cid != null) {
          PageUtils.toVideoPage(
            extraArguments: {'coverFlight': ?flight},
            aid: videoItem.aid,
            bvid: bvid,
            cid: cid,
            cover: videoItem.cover,
            title: videoItem.title,
            isVertical: isVertical,
            dimension: dimension,
          );
        }
        break;
      // 动态
      case 'picture':
        try {
          PiliScheme.routePushFromUrl(videoItem.uri!);
        } catch (err) {
          SmartDialog.showToast(err.toString());
        }
        break;
      default:
        if (videoItem.uri?.isNotEmpty == true) {
          PiliScheme.routePushFromUrl(videoItem.uri!);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final flight = CoverFlight.forCard(context, videoItem.cover);
    void onLongPress() => imageSaveDialog(
      origin: context,
      title: videoItem.title,
      cover: videoItem.cover,
      bvid: videoItem.bvid,
    );
    final template = StudioVideoTemplate.of(context);
    final theme = Theme.of(context);
    final cover = AspectRatio(
      aspectRatio: Style.aspectRatio,
      child: LayoutBuilder(
        builder: (context, boxConstraints) {
          double maxWidth = boxConstraints.maxWidth;
          double maxHeight = boxConstraints.maxHeight;
          final image = NetworkImgLayer(
            src: videoItem.cover,
            width: maxWidth,
            height: maxHeight,
            type: .emote,
          );
          return Stack(
            clipBehavior: Clip.none,
            children: [
              flight?.thumbnail(image) ?? image,
              if (PlatformUtils.isMobile &&
                  template.order == null &&
                  videoItem.goto == 'av')
                Positioned(
                  top: 5,
                  left: 5,
                  right: 5,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: maxHeight * .55,
                    ),
                    child: LuaCoverBadges(video: videoItem),
                  ),
                ),
              if (!PlatformUtils.isMobile ||
                  template.order != null ||
                  videoItem.goto != 'av')
                LuaContentOverlay(item: videoItem),
              if (videoItem.duration > 0)
                PBadge(
                  bottom: 6,
                  right: 7,
                  size: .small,
                  type: .gray,
                  text: DurationUtils.formatDuration(
                    videoItem.duration,
                  ),
                ),
            ],
          );
        },
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Card(
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: () => onPushDetail(flight),
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            child: template.reordered
                ? template.vertical(
                    cover: cover,
                    publicVideo: videoItem.goto == 'av' ? videoItem : null,
                    fields: {
                      'title': Text(
                        videoItem.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: template.titleSize,
                          height: 1.38,
                        ),
                      ),
                      'stats': videoStat(context, theme, includeDate: false),
                      'author': ownerInfo(context, theme),
                      if (videoItem.pubdate != null && videoItem.pubdate! > 0)
                        'date': Text(
                          DateFormatUtils.dateFormat(
                            videoItem.pubdate,
                            short: shortFormat,
                            long: longFormat,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                    },
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [cover, content(context)],
                  ),
          ),
        ),
        if (videoItem.goto == 'av')
          Positioned(
            right: -5,
            bottom: -2,
            width: 29,
            height: 29,
            child: VideoPopupMenu(
              iconSize: 17,
              videoItem: videoItem,
              onRemove: onRemove,
            ),
          ),
      ],
    );
  }

  Widget content(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                "${videoItem.title}\n",
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: StudioVideoTemplate.of(context).titleSize,
                  height: 1.38,
                ),
              ),
            ),
            videoStat(context, theme),
            ownerInfo(context, theme),
          ],
        ),
      ),
    );
  }

  Widget ownerInfo(BuildContext context, ThemeData theme) {
    final badges = [
      if (videoItem.goto == 'bangumi')
        (
          priority: 0,
          badge: PBadge(
            text: videoItem.pgcBadge,
            isStack: false,
            size: .small,
            type: .line_primary,
            fontSize: 9,
          ),
        ),
      if (videoItem.rcmdReason?.isNotEmpty == true)
        (
          priority: 2,
          badge: PBadge(
            text: videoItem.rcmdReason,
            isStack: false,
            size: .small,
            type: .secondary,
          ),
        ),
      if (videoItem.goto == 'picture')
        (
          priority: 0,
          badge: PBadge(
            text: context.l10n.navigationFeed,
            isStack: false,
            size: .small,
            type: .line_primary,
            fontSize: 9,
          ),
        ),
      if (videoItem.isFollowed)
        (
          priority: 1,
          badge: PBadge(
            text: context.l10n.memberFollowing,
            isStack: false,
            size: .small,
            type: .secondary,
          ),
        ),
    ].where((item) => item.badge.text?.isNotEmpty == true).toList();
    final textScaler = MediaQuery.textScalerOf(context);
    final ownerFontSize = theme.textTheme.labelMedium!.fontSize!;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep room for the uploader before adding complete, single-line badges.
        // Content type and following status take priority over recommendation text.
        final menuSpace = videoItem.goto == 'av' ? 12.0 : 0.0;
        var remaining =
            constraints.maxWidth -
            menuSpace -
            min(constraints.maxWidth, textScaler.scale(ownerFontSize) * 3);
        final selected = <int>{};
        if (badges.isNotEmpty && remaining > 0) {
          final ordered = badges.indexed.toList()
            ..sort((a, b) => a.$2.priority.compareTo(b.$2.priority));
          final painter = TextPainter(
            textDirection: Directionality.of(context),
            textScaler: textScaler,
            locale: Localizations.maybeLocaleOf(context),
            maxLines: 1,
          );
          try {
            for (final (index, item) in ordered) {
              painter
                ..text = TextSpan(
                  text: item.badge.text,
                  style: DefaultTextStyle.of(context).style.merge(
                    TextStyle(
                      height: 1,
                      fontSize: item.badge.fontSize,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
                ..layout();
              // PBadge has 6px horizontal padding, a 2px border and a 2px gap.
              final width = painter.width + 10;
              if (width <= remaining) {
                selected.add(index);
                remaining -= width;
              }
            }
          } finally {
            painter.dispose();
          }
        }
        return Row(
          spacing: 2,
          children: [
            for (final (index, item) in badges.indexed)
              if (selected.contains(index))
                DefaultTextStyle.merge(
                  maxLines: 1,
                  softWrap: false,
                  overflow: .ellipsis,
                  child: item.badge,
                ),
            Expanded(
              child: Text(
                videoItem.owner.name.toString(),
                maxLines: 1,
                overflow: .ellipsis,
                semanticsLabel: 'UP：${videoItem.owner.name}',
                style: TextStyle(
                  height: 1.5,
                  fontSize: ownerFontSize,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
            if (videoItem.goto == 'av') const SizedBox(width: 10),
          ],
        );
      },
    );
  }

  static final shortFormat = DateFormat('M-d');
  static final longFormat = DateFormat('yy-M-d');

  Widget videoStat(
    BuildContext context,
    ThemeData theme, {
    bool includeDate = true,
  }) {
    final color = theme.colorScheme.outline.withValues(alpha: 0.8);
    Widget stat(StatType type, dynamic value) => Row(
      mainAxisSize: .min,
      spacing: 2,
      children: [
        Icon(
          type.iconData,
          semanticLabel: type.localizedLabel(context.l10n),
          size: 13,
          color: color,
        ),
        Flexible(
          child: Text(
            NumUtils.numFormat(value),
            maxLines: 1,
            overflow: .ellipsis,
            style: TextStyle(fontSize: 12, color: color),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledFontSize = MediaQuery.textScalerOf(context).scale(12);
        final showDanmaku =
            videoItem.goto != 'picture' &&
            constraints.maxWidth >= scaledFontSize * 8;
        final showDate =
            includeDate &&
            videoItem is RcmdVideoItemModel &&
            StudioVideoTemplate.showInlineDate(
              constraints.maxWidth,
              MediaQuery.textScalerOf(context),
            );
        return Row(
          children: [
            Expanded(
              child: Row(
                mainAxisSize: .min,
                children: [
                  Flexible(child: stat(StatType.play, videoItem.stat.view)),
                  if (showDanmaku) ...[
                    const SizedBox(width: 4),
                    Flexible(
                      child: stat(StatType.danmaku, videoItem.stat.danmu),
                    ),
                  ],
                ],
              ),
            ),
            if (showDate) ...[
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth / 3,
                ),
                child: Text(
                  DateFormatUtils.dateFormat(
                    videoItem.pubdate,
                    short: shortFormat,
                    long: longFormat,
                  ),
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: TextStyle(
                    fontSize: theme.textTheme.labelSmall!.fontSize,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 2),
            ],
          ],
        );
      },
    );
  }
}
