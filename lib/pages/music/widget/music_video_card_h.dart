import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/marquee.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/models/common/badge_type.dart';
import 'package:ex_piliplus/models/common/stat_type.dart';
import 'package:ex_piliplus/models_new/music/bgm_recommend_list.dart';
import 'package:ex_piliplus/models_new/video/video_detail/dimension.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class MusicVideoCardH extends StatelessWidget {
  final BgmRecommend videoItem;
  final LibraryLayout? layout;

  const MusicVideoCardH({
    super.key,
    required this.videoItem,
    this.layout,
  });

  @override
  Widget build(BuildContext context) {
    void onLongPress() => imageSaveDialog(
      title: videoItem.title,
      cover: videoItem.cover,
      bvid: videoItem.bvid,
    );
    Future<void> open() async {
      int? cid = videoItem.cid;
      Dimension? dimension;
      if (cid == null) {
        if (await SearchHttp.ab2cWithDimension(bvid: videoItem.bvid)
            case final res?) {
          cid = res.cid;
          dimension = res.dimension;
        }
      }
      if (cid != null && context.mounted) {
        PageUtils.toVideoPage(
          bvid: videoItem.bvid,
          cid: cid,
          cover: videoItem.cover,
          title: videoItem.title,
          dimension: dimension,
        );
      }
    }

    if (layout case final mode?) {
      return LibraryItem(
        layout: mode,
        title: Text(videoItem.title ?? ''),
        cover: LayoutBuilder(
          builder: (_, box) => Stack(
            fit: StackFit.expand,
            children: [
              NetworkImgLayer(
                src: videoItem.cover,
                width: box.maxWidth,
                height: box.maxHeight,
              ),
              if (videoItem.duration != null)
                PBadge(
                  text: DurationUtils.formatDuration(videoItem.duration),
                  right: 6,
                  bottom: 6,
                  type: PBadgeType.gray,
                ),
            ],
          ),
        ),
        subtitle: Text(videoItem.upNickName ?? ''),
        detail: mode == LibraryLayout.compact
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.play_circle_outline, size: 14),
                    const SizedBox(width: 3),
                    Text(NumUtils.numFormat(videoItem.play)),
                    const SizedBox(width: 12),
                    const Icon(Icons.subtitles_outlined, size: 14),
                    const SizedBox(width: 3),
                    Text(NumUtils.numFormat(videoItem.danmu)),
                    if (videoItem.labelList?.firstOrNull?.name
                        case final String label) ...[
                      const SizedBox(width: 8),
                      Text(label),
                    ],
                  ],
                ),
              ),
        onTap: videoItem.bvid?.isNotEmpty == true ? open : null,
        onLongPress: onLongPress,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: open,
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Style.safeSpace,
            vertical: 5,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: Style.aspectRatio,
                child: LayoutBuilder(
                  builder: (context, boxConstraints) {
                    double maxWidth = boxConstraints.maxWidth;
                    double maxHeight = boxConstraints.maxHeight;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        NetworkImgLayer(
                          src: videoItem.cover,
                          width: maxWidth,
                          height: maxHeight,
                        ),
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
              const SizedBox(width: 10),
              content(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget content(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              videoItem.title!,
              textAlign: TextAlign.start,
              style: const TextStyle(
                letterSpacing: 0.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Row(
            spacing: 8,
            children: [
              StatWidget(
                type: StatType.play,
                value: videoItem.play,
              ),
              StatWidget(
                type: StatType.danmaku,
                value: videoItem.danmu,
              ),
            ],
          ),
          const SizedBox(height: 3),
          NormalMarquee(
            velocity: 25,
            spacing: 30,
            child: Row(
              spacing: 8,
              children: [
                if (videoItem.labelList case final labelList?)
                  for (final label in labelList)
                    PBadge(
                      text: label.name,
                      isStack: false,
                      size: PBadgeSize.small,
                      type: PBadgeType.secondary,
                    ),
                Text(
                  videoItem.upNickName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
