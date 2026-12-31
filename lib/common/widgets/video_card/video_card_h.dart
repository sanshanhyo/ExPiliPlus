import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:yuri/common/widgets/stat/stat.dart';
import 'package:yuri/common/widgets/video_card/cover_flight.dart';
import 'package:yuri/common/widgets/video_popup_menu.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/horizontal_video_model.dart';
import 'package:yuri/models_new/video/video_detail/dimension.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 水平布局
class VideoCardH extends StatelessWidget {
  const VideoCardH({
    super.key,
    required this.videoItem,
    this.onTap,
    this.onViewLater,
    this.onRemove,
    this.libraryLayout,
    this.libraryTitle,
  });
  final HorizontalVideoModel videoItem;
  final LibraryLayout? libraryLayout;
  final Widget? libraryTitle;
  final VoidCallback? onTap;
  final ValueChanged<int>? onViewLater;
  final VoidCallback? onRemove;

  void onLongPress(BuildContext context) => imageSaveDialog(
    origin: context,
    bvid: videoItem.bvid,
    title: videoItem.title,
    cover: videoItem.cover,
  );

  @override
  Widget build(BuildContext context) {
    final template = StudioVideoTemplate.of(context);
    final flight = CoverFlight.forCard(context, videoItem.cover);
    final theme = Theme.of(context);
    final cover = LayoutBuilder(
      builder: (context, boxConstraints) {
        final double maxWidth = boxConstraints.maxWidth;
        final double maxHeight = boxConstraints.maxHeight;

        final progress = videoItem.progress;

        final image = NetworkImgLayer(
          src: videoItem.cover,
          width: maxWidth,
          height: maxHeight,
        );
        return Stack(
          clipBehavior: .none,
          children: [
            flight?.thumbnail(image) ?? image,
            if (PlatformUtils.isMobile &&
                template.order == null &&
                videoItem.isLive != true &&
                videoItem.badge == null)
              Positioned(
                top: 5,
                left: 5,
                right: 5,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight * .55),
                  child: LuaCoverBadges(video: videoItem),
                ),
              ),
            if (!PlatformUtils.isMobile ||
                template.order != null ||
                videoItem.isLive == true ||
                videoItem.badge != null)
              LuaContentOverlay(
                item: videoItem,
                trailing: videoItem.badge == null ? 6 : maxWidth * .5,
              ),
            if (videoItem.badge case final badge?)
              PBadge(
                text: badge,
                top: 6.0,
                right: 6.0,
                type: switch (badge) {
                  '充电专属' => .error,
                  _ => .primary,
                },
              ),
            if (progress != null &&
                (progress == -1 ||
                    (progress > 0 && videoItem.duration > 0))) ...[
              PBadge(
                text: progress == -1
                    ? context.l10n.videoStatusWatched
                    : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(videoItem.duration)}',
                right: 6,
                bottom: 8,
                type: .gray,
              ),
              Positioned(
                left: 0,
                bottom: 0,
                right: 0,
                child: VideoProgressIndicator(
                  color: theme.colorScheme.primary,
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  progress: progress == -1
                      ? 1
                      : (progress / videoItem.duration).clamp(0.0, 1.0),
                ),
              ),
            ] else if (videoItem.duration > 0)
              PBadge(
                text: DurationUtils.formatDuration(
                  videoItem.duration,
                ),
                right: 6.0,
                bottom: 6.0,
                type: .gray,
              ),
          ],
        );
      },
    );
    if (libraryLayout case final layout?) {
      final date = videoItem.pubdate == null
          ? ''
          : DateFormatUtils.dateFormat(videoItem.pubdate!);
      return LibraryItem(
        video: LibraryVideoFields(
          publicVideo: videoItem.isLive == true ? null : videoItem,
          author: videoItem.owner.name,
          date: date,
        ),
        layout: layout,
        cover: cover,
        title: libraryTitle ?? Text(videoItem.title),
        subtitle: Text(
          [
            if (videoItem.owner.name?.isNotEmpty == true) videoItem.owner.name,
            if (date.isNotEmpty) date,
          ].join(' '),
        ),
        detail: layout == LibraryLayout.compact || videoItem.isLive == true
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    StatWidget(type: .play, value: videoItem.stat.view),
                    StatWidget(type: .danmaku, value: videoItem.stat.danmu),
                  ],
                ),
              ),
        trailing: SizedBox(
          width: 32,
          height: 44,
          child: VideoPopupMenu(
            iconSize: 18,
            videoItem: videoItem,
            onRemove: onRemove,
          ),
        ),
        onTap: onTap ?? () => pushVideoH(videoItem, flight: flight),
        onLongPress: () => onLongPress(context),
      );
    }
    return Material(
      type: .transparency,
      child: Stack(
        clipBehavior: .none,
        children: [
          InkWell(
            onLongPress: () => onLongPress(context),
            onSecondaryTap: PlatformUtils.isMobile
                ? null
                : () => onLongPress(context),
            onTap: onTap ?? () => pushVideoH(videoItem, flight: flight),
            child: Padding(
              padding: const .symmetric(
                horizontal: Style.safeSpace,
                vertical: 5,
              ),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  ...template.pair(
                    AspectRatio(
                      aspectRatio: Style.aspectRatio,
                      child: cover,
                    ),
                    content(context, theme),
                    gap: const SizedBox(width: 10),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            right: 12,
            width: 29,
            height: 29,
            child: VideoPopupMenu(
              iconSize: 17,
              videoItem: videoItem,
              onRemove: onRemove,
            ),
          ),
        ],
      ),
    );
  }

  Widget content(BuildContext context, ThemeData theme) {
    final template = StudioVideoTemplate.of(context);
    if (template.reordered) {
      return Expanded(
        child: template.metadata(
          context,
          publicVideo: videoItem,
          title: Text(videoItem.title),
          author: videoItem.owner.name,
          date: videoItem.pubdate == null
              ? null
              : DateFormatUtils.dateFormat(videoItem.pubdate),
          stats: videoItem.isLive == true
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    StatWidget(type: .play, value: videoItem.stat.view),
                    StatWidget(type: .danmaku, value: videoItem.stat.danmu),
                  ],
                ),
          right: 24,
        ),
      );
    }
    String pubdate = DateFormatUtils.dateFormat(videoItem.pubdate!);
    if (pubdate != '') pubdate += '  ';
    return Expanded(
      child: Column(
        crossAxisAlignment: .start,
        children: [
          if (videoItem.titleList?.isNotEmpty == true)
            Expanded(
              child: Text.rich(
                overflow: .ellipsis,
                maxLines: 2,
                TextSpan(
                  children: videoItem.titleList!
                      .map(
                        (e) => TextSpan(
                          text: e.text,
                          style: TextStyle(
                            fontSize:
                                template.titleSize ??
                                theme.textTheme.bodyMedium!.fontSize,
                            height: 1.42,
                            letterSpacing: 0.3,
                            color: e.isEm
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            )
          else
            Expanded(
              child: Text(
                videoItem.title,
                textAlign: .start,
                style: TextStyle(
                  fontSize:
                      template.titleSize ??
                      theme.textTheme.bodyMedium!.fontSize,
                  height: 1.42,
                  letterSpacing: 0.3,
                ),
                maxLines: 2,
                overflow: .ellipsis,
              ),
            ),
          Text(
            "$pubdate${videoItem.owner.name}",
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              height: 1,
              color: theme.colorScheme.outline,
              overflow: .ellipsis,
            ),
          ),
          if (videoItem.isLive != true) ...[
            const SizedBox(height: 3),
            Row(
              spacing: 8,
              children: [
                StatWidget(
                  type: .play,
                  value: videoItem.stat.view,
                ),
                StatWidget(
                  type: .danmaku,
                  value: videoItem.stat.danmu,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> pushVideoH(
  HorizontalVideoModel videoItem, {
  CoverFlight? flight,
}) async {
  if (videoItem.isPugv ?? false) {
    PageUtils.viewPugv(seasonId: videoItem.seasonId);
    return;
  }

  if (videoItem.isLive ?? false) {
    if (videoItem.roomId case final roomId?) {
      PageUtils.toLiveRoom(roomId);
    }
    return;
  }

  if (videoItem.redirectUrl?.isNotEmpty == true &&
      PageUtils.viewPgcFromUri(videoItem.redirectUrl!)) {
    return;
  }

  int? cid = videoItem.cid;
  Dimension? dimension = videoItem.dimension;
  if (cid == null) {
    if (await SearchHttp.ab2cWithDimension(
          aid: videoItem.aid,
          bvid: videoItem.bvid,
        )
        case final res?) {
      cid = res.cid;
      dimension = res.dimension;
    }
  }
  if (cid != null) {
    PageUtils.toVideoPage(
      extraArguments: {'coverFlight': ?flight},
      bvid: videoItem.bvid,
      cid: cid,
      cover: videoItem.cover,
      title: videoItem.title,
      dimension: dimension,
    );
  }
}
