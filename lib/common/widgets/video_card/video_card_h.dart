import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/common/widgets/video_card/cover_flight.dart';
import 'package:ex_piliplus/common/widgets/video_popup_menu.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/models/horizontal_video_model.dart';
import 'package:ex_piliplus/models_new/video/video_detail/dimension.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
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
                  AspectRatio(
                    aspectRatio: Style.aspectRatio,
                    child: cover,
                  ),
                  const SizedBox(width: 10),
                  content(theme),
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

  Widget content(ThemeData theme) {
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
                            fontSize: theme.textTheme.bodyMedium!.fontSize,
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
                  fontSize: theme.textTheme.bodyMedium!.fontSize,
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
