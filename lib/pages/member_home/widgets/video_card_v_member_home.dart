import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/image/image_save.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/video_card/desktop_video_thumbnail.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/common/badge_type.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';
import 'package:yuri/models_new/video/video_detail/dimension.dart';
import 'package:yuri/utils/app_scheme.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/id_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 垂直布局
class VideoCardVMemberHome extends StatelessWidget {
  final SpaceArchiveItem videoItem;

  const VideoCardVMemberHome(this.videoItem, {super.key});

  Future<void> onPushDetail() async {
    String? goto = videoItem.goto;
    switch (goto) {
      case 'bangumi':
        PageUtils.browsePgc(epId: .parse(videoItem.param!));
        break;

      case 'av':
        if (videoItem.isPgc == true) {
          if (videoItem.uri?.isNotEmpty == true) {
            PageUtils.viewPgcFromUri(videoItem.uri!);
          }
          return;
        }

        String? aid = videoItem.param;
        String? bvid = videoItem.bvid;
        if (aid == null && bvid == null) {
          return;
        }

        bvid ??= IdUtils.av2bv(int.parse(aid!));
        int? cid = videoItem.cid;
        Dimension? dimension;
        if (cid == null) {
          if (await SearchHttp.ab2cWithDimension(aid: aid, bvid: bvid)
              case final res?) {
            cid = res.cid;
            dimension = res.dimension;
          }
        }
        if (cid != null) {
          PageUtils.toVideoPage(
            bvid: bvid,
            cid: cid,
            cover: videoItem.cover,
            title: videoItem.title,
            dimension: dimension,
          );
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
    void onLongPress() => imageSaveDialog(
      title: videoItem.title,
      cover: videoItem.cover,
      aid: videoItem.param,
      bvid: videoItem.bvid,
    );
    final template = StudioVideoTemplate.of(context);
    return Card(
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: onPushDetail,
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...template.pair(
              AspectRatio(
                aspectRatio: PlatformUtils.isDesktop
                    ? DesktopVideoThumbnail.ratio
                    : Style.aspectRatio,
                child: LayoutBuilder(
                  builder: (context, boxConstraints) {
                    double maxWidth = boxConstraints.maxWidth;
                    double maxHeight = boxConstraints.maxHeight;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (PlatformUtils.isDesktop)
                          ClipRRect(
                            borderRadius: DesktopVideoThumbnail.radius,
                            child: DesktopVideoThumbnail.archive(
                              videoItem,
                              boxConstraints.biggest,
                            ),
                          )
                        else
                          NetworkImgLayer(
                            src: videoItem.cover,
                            width: maxWidth,
                            height: maxHeight,
                            type: .emote,
                          ),
                        LuaContentOverlay(item: videoItem),
                        if (videoItem.duration > 0)
                          PBadge(
                            bottom: 6,
                            right: 7,
                            size: PBadgeSize.small,
                            type: PBadgeType.gray,
                            text: DurationUtils.formatDuration(
                              videoItem.duration,
                            ),
                          ),
                        if (videoItem.badges?.isNotEmpty == true)
                          PBadge(
                            text: videoItem.badges!
                                .map(
                                  (e) => e.text == '充电专属'
                                      ? context.l10n.videoSupporterOnly
                                      : e.text ?? '',
                                )
                                .join('|'),
                            top: 6,
                            right: 6,
                            type: videoItem.badges!.first.text == '充电专属'
                                ? PBadgeType.error
                                : PBadgeType.primary,
                          )
                        else if (videoItem.isCooperation == true)
                          PBadge(
                            text: context.l10n.videoCooperation,
                            top: 6,
                            right: 6,
                          )
                        else if (videoItem.isSteins == true)
                          PBadge(
                            text: context.l10n.videoInteractive,
                            top: 6,
                            right: 6,
                          ),
                      ],
                    );
                  },
                ),
              ),
              content(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget content(BuildContext context) {
    final template = StudioVideoTemplate.of(context);
    if (!template.shows('title')) return const Spacer();
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
        child: Text(
          '${videoItem.title}\n',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: template.titleSize,
            height: 1.38,
          ),
        ),
      ),
    );
  }
}
