import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/stat/stat.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/common/badge_type.dart';
import 'package:yuri/models/common/stat_type.dart';
import 'package:yuri/models_new/sub/sub_detail/media.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

// 收藏视频卡片 - 水平布局
class SubVideoCardH extends StatelessWidget {
  final SubDetailItemModel videoItem;
  final int? searchType;
  final LibraryLayout? layout;

  const SubVideoCardH({
    super.key,
    required this.videoItem,
    this.searchType,
    this.layout,
  });

  @override
  Widget build(BuildContext context) {
    void onLongPress() => imageSaveDialog(
      title: videoItem.title,
      cover: videoItem.cover,
      bvid: videoItem.bvid,
    );
    Future<void> openVideo() async {
      final res = await SearchHttp.ab2cWithDimension(bvid: videoItem.bvid);
      final cid = res?.cid;
      if (cid != null) {
        PageUtils.toVideoPage(
          bvid: videoItem.bvid,
          cid: cid,
          cover: videoItem.cover,
          title: videoItem.title,
          dimension: res!.dimension,
        );
      }
    }

    if (layout case final mode?) {
      return LibraryItem(
        video: LibraryVideoFields(
          date: DateFormatUtils.dateFormat(videoItem.pubtime),
        ),
        layout: mode,
        title: Text(videoItem.title ?? ''),
        subtitle: Text(DateFormatUtils.dateFormat(videoItem.pubtime)),
        detail: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                StatWidget(type: StatType.play, value: videoItem.cntInfo?.play),
                StatWidget(
                  type: StatType.danmaku,
                  value: videoItem.cntInfo?.danmaku,
                ),
              ],
            ),
          ),
        ),
        cover: LayoutBuilder(
          builder: (_, box) => Stack(
            fit: StackFit.expand,
            children: [
              NetworkImgLayer(
                src: videoItem.cover,
                width: box.maxWidth,
                height: box.maxHeight,
              ),
              PBadge(
                text: DurationUtils.formatDuration(videoItem.duration),
                right: 5,
                bottom: 5,
                type: PBadgeType.gray,
              ),
            ],
          ),
        ),
        onTap: openVideo,
        onLongPress: onLongPress,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: openVideo,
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
          Text(
            DateFormatUtils.dateFormat(videoItem.pubtime),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            spacing: 8,
            children: [
              StatWidget(
                type: StatType.play,
                value: videoItem.cntInfo?.play,
              ),
              StatWidget(
                type: StatType.danmaku,
                value: videoItem.cntInfo?.danmaku,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
