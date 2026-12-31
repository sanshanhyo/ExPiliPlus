import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:yuri/common/widgets/stat/stat.dart';
import 'package:yuri/common/widgets/video_card/desktop_video_thumbnail.dart';
import 'package:yuri/common/widgets/video_popup_menu.dart';
import 'package:yuri/models/common/badge_type.dart';
import 'package:yuri/models/common/stat_type.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/dimension_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 水平布局
class VideoCardHMemberVideo extends StatelessWidget {
  const VideoCardHMemberVideo({
    super.key,
    required this.videoItem,
    this.onTap,
    this.bvid,
    this.fromViewAid,
    this.desktopPanel = false,
    this.vertical = false,
  });
  final SpaceArchiveItem videoItem;
  final VoidCallback? onTap;
  final dynamic bvid;
  final String? fromViewAid;
  final bool desktopPanel;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final template = StudioVideoTemplate.of(context);
    final theme = Theme.of(context);
    final hasProgress =
        videoItem.history != null &&
        (!PlatformUtils.isDesktop ||
            (videoItem.history!.progress != null &&
                (videoItem.history!.duration ?? 0) > 0));
    void onLongPress() => imageSaveDialog(
      title: videoItem.title,
      cover: videoItem.cover,
      bvid: videoItem.bvid,
    );
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          InkWell(
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            onTap:
                onTap ??
                () {
                  final isPgc = videoItem.isPgc == true;
                  final isPugv = videoItem.isPugv == true;
                  if ((isPgc || isPugv) && videoItem.uri?.isNotEmpty == true) {
                    if (PageUtils.viewPgcFromUri(
                      videoItem.uri!,
                      isPgc: isPgc,
                    )) {
                      return;
                    }
                  }
                  if (videoItem.bvid == null || videoItem.cid == null) {
                    return;
                  }
                  bool isVertical = false;
                  if (videoItem.uri case final uri?) {
                    isVertical = uri.isVerticalFromUri;
                  }
                  PageUtils.toVideoPage(
                    bvid: videoItem.bvid,
                    cid: videoItem.cid!,
                    cover: videoItem.cover,
                    title: videoItem.title,
                    isVertical: isVertical,
                  );
                },
            child: Padding(
              padding: vertical
                  ? const EdgeInsets.symmetric(horizontal: 6, vertical: 5)
                  : const EdgeInsets.symmetric(
                      horizontal: Style.safeSpace,
                      vertical: 5,
                    ),
              child: Flex(
                direction: vertical ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...template.pair(
                    _cover(
                      context,
                      child: LayoutBuilder(
                        builder: (context, boxConstraints) {
                          final double maxWidth = boxConstraints.maxWidth;
                          final double maxHeight = boxConstraints.maxHeight;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              if (PlatformUtils.isDesktop)
                                ClipRRect(
                                  borderRadius: DesktopVideoThumbnail.radius,
                                  child: DesktopVideoThumbnail.archive(
                                    videoItem,
                                    boxConstraints.biggest,
                                    hasProgress: hasProgress,
                                  ),
                                )
                              else
                                NetworkImgLayer(
                                  src: videoItem.cover,
                                  width: maxWidth,
                                  height: maxHeight,
                                ),
                              LuaContentOverlay(item: videoItem),
                              if (fromViewAid != null &&
                                  fromViewAid == videoItem.param)
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      borderRadius: Style.mdRadius,
                                      color: Colors.black54,
                                    ),
                                    child: Center(
                                      child: Text(
                                        context.l10n.memberLastWatched,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          letterSpacing: 5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (videoItem.badges?.isNotEmpty == true)
                                PBadge(
                                  text: videoItem.badges!
                                      .map((item) => item.text)
                                      .join('|'),
                                  right: 6.0,
                                  top: 6.0,
                                  type: videoItem.badges!.first.text == '充电专属'
                                      ? PBadgeType.error
                                      : PBadgeType.primary,
                                ),
                              if (hasProgress) ...[
                                Builder(
                                  builder: (context) {
                                    try {
                                      return Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: VideoProgressIndicator(
                                          color: theme.colorScheme.primary,
                                          backgroundColor: theme
                                              .colorScheme
                                              .secondaryContainer,
                                          progress:
                                              videoItem.history!.progress! /
                                              videoItem.history!.duration!,
                                        ),
                                      );
                                    } catch (_) {
                                      return const SizedBox.shrink();
                                    }
                                  },
                                ),
                                Builder(
                                  builder: (context) {
                                    try {
                                      return PBadge(
                                        text:
                                            videoItem.history!.progress ==
                                                videoItem.history!.duration
                                            ? context.l10n.videoStatusWatched
                                            : '${DurationUtils.formatDuration(videoItem.history!.progress)}/${DurationUtils.formatDuration(videoItem.history!.duration)}',
                                        right: 6.0,
                                        bottom: 6.0,
                                        type: PBadgeType.gray,
                                      );
                                    } catch (_) {
                                      return PBadge(
                                        text: DurationUtils.formatDuration(
                                          videoItem.duration,
                                        ),
                                        right: 6.0,
                                        bottom: 6.0,
                                        type: PBadgeType.gray,
                                      );
                                    }
                                  },
                                ),
                              ] else if (videoItem.duration > 0)
                                PBadge(
                                  text: DurationUtils.formatDuration(
                                    videoItem.duration,
                                  ),
                                  right: 6.0,
                                  bottom: 6.0,
                                  type: PBadgeType.gray,
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    content(context, theme),
                    gap: const SizedBox(width: 10, height: 8),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            right: vertical ? 2 : 12,
            width: 29,
            height: 29,
            child: VideoPopupMenu(
              iconSize: 17,
              videoItem: videoItem,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cover(BuildContext context, {required Widget child}) {
    final cover = AspectRatio(
      aspectRatio: PlatformUtils.isDesktop
          ? DesktopVideoThumbnail.ratio
          : Style.aspectRatio,
      child: child,
    );
    if (!desktopPanel) return cover;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.widthOf(context) * .40),
      child: cover,
    );
  }

  Widget content(BuildContext context, ThemeData theme) {
    final isCurr =
        (fromViewAid != null && fromViewAid == videoItem.param) ||
        (videoItem.bvid != null && videoItem.bvid == bvid);
    final template = StudioVideoTemplate.of(context);
    if (template.reordered) {
      return Expanded(
        child: template.metadata(
          context,
          publicVideo: videoItem,
          title: Text(
            videoItem.title,
            style: isCurr
                ? TextStyle(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  )
                : null,
          ),
          date: videoItem.season != null
              ? DateFormatUtils.dateFormat(videoItem.season!.mtime)
              : videoItem.publishTimeText,
          stats: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              StatWidget(type: .play, value: videoItem.stat.view),
              StatWidget(type: .danmaku, value: videoItem.stat.danmu),
            ],
          ),
          right: 26,
        ),
      );
    }
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              videoItem.title,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontWeight: isCurr ? FontWeight.bold : null,
                fontSize:
                    template.titleSize ?? theme.textTheme.bodyMedium!.fontSize,
                height: 1.42,
                letterSpacing: 0.3,
                color: isCurr ? theme.colorScheme.primary : null,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            videoItem.season != null
                ? DateFormatUtils.dateFormat(videoItem.season!.mtime)
                : videoItem.publishTimeText ?? '',
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              height: 1,
              color: theme.colorScheme.outline,
              overflow: TextOverflow.clip,
            ),
          ),
          const SizedBox(height: 3),
          Padding(
            padding: EdgeInsets.only(right: desktopPanel || vertical ? 32 : 0),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  StatWidget(
                    type: StatType.play,
                    value: videoItem.stat.view,
                  ),
                  StatWidget(
                    type: StatType.danmaku,
                    value: videoItem.stat.danmu,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
