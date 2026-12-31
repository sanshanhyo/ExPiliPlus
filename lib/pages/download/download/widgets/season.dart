import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/dialog/simple_dialog_option.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/select_mask.dart';
import 'package:yuri/models_new/download/bili_download_entry_info.dart';
import 'package:yuri/models_new/download/download_info.dart';
import 'package:yuri/pages/common/multi_select/base.dart';
import 'package:yuri/pages/download/page/view.dart';
import 'package:yuri/services/download/download_service.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:material_ui/material_ui.dart';

class SeasonInfoItem extends StatelessWidget {
  const SeasonInfoItem({
    super.key,
    this.layout,
    required this.controller,
    required this.downloadService,
    required this.season,
    required this.seasonInfo,
    required this.enableMultiSelect,
    required this.progress,
    required this.updateSeasonDm,
    required this.updateSeasonSeg,
    required this.updateSeasonVolume,
    required this.updateSeasonPlayInfo,
    required this.updateSeasonSeasonInfo,
  });

  final BaseMultiSelectMixin<DownloadSeasonInfo> controller;
  final DownloadService downloadService;
  final DownloadSeasonInfo season;
  final SeasonInfo seasonInfo;
  final bool enableMultiSelect;
  final ChangeNotifier progress;
  final ValueChanged<DownloadSeasonInfo> updateSeasonDm;
  final ValueChanged<DownloadSeasonInfo> updateSeasonSeg;
  final ValueChanged<DownloadSeasonInfo> updateSeasonVolume;
  final ValueChanged<DownloadSeasonInfo> updateSeasonPlayInfo;
  final ValueChanged<DownloadSeasonInfo> updateSeasonSeasonInfo;

  final LibraryLayout? layout;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final panel = DesktopSidePanelScope.maybeOf(context);

    void onLongPress() => enableMultiSelect
        ? null
        : showGlassDialog(
            context: context,
            builder: (context) => SimpleDialog(
              clipBehavior: Clip.hardEdge,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                DialogOption(
                  onPressed: () {
                    Get.back();
                    showConfirmDialog(
                      context: context,
                      title: const Text('确定删除？'),
                      onConfirm: () async {
                        for (final pageInfo in season.pages) {
                          await GStorage.watchProgress.deleteAll(
                            pageInfo.entries.map((e) => e.cid.toString()),
                          );
                          downloadService.deletePage(
                            pageDirPath: pageInfo.dirPath,
                          );
                        }
                      },
                    );
                  },
                  child: const Text('删除'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updateSeasonDm(season);
                  },
                  child: const Text('更新弹幕'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updateSeasonSeg(season);
                  },
                  child: const Text('更新片段'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updateSeasonSeasonInfo(season);
                  },
                  child: const Text('更新合集信息'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updateSeasonVolume(season);
                  },
                  child: const Text('更新音量均衡'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updateSeasonPlayInfo(season);
                  },
                  child: const Text('更新字幕、分段信息'),
                ),
              ],
            ),
          );

    final cover = Stack(
      clipBehavior: .none,
      children: [
        AspectRatio(
          aspectRatio: Style.aspectRatio,
          child: LayoutBuilder(
            builder: (context, constraints) => NetworkImgLayer(
              src: seasonInfo.cover,
              width: constraints.maxWidth,
              height: constraints.maxHeight,
            ),
          ),
        ),
        if (layout != LibraryLayout.compact)
          const PBadge(text: '合集', top: 6.0, right: 6.0),
        PBadge(
          text: '${season.pages.fold(0, (a, b) => a + b.entries.length)}个视频',
          right: 6.0,
          bottom: 6.0,
          isBold: false,
          type: .gray,
        ),
        Positioned.fill(
          child: selectMask(colorScheme, season.checked),
        ),
      ],
    );
    void onTap() {
      if (controller.enableMultiSelect.value) {
        controller.onSelect(season);
        return;
      }
      final page = DownloadPagePage(
        seasonInfo: seasonInfo,
        progress: progress,
      );
      if (panel == null) {
        MobilePageRoute.open<void>(page);
      } else {
        panel.push<void>((_) => page);
      }
    }

    if (layout case final display?) {
      final bytes = season.pages
          .expand((page) => page.entries)
          .fold<int>(0, (sum, e) => sum + e.totalBytes);
      return LibraryItem(
        video: LibraryVideoFields(
          author: seasonInfo.uname,
          extra: Text(bytes.formatSize),
        ),
        layout: display,
        cover: cover,
        title: Text(seasonInfo.title),
        subtitle: Text('${bytes.formatSize} ${seasonInfo.uname}'),
        onTap: onTap,
        onLongPress: onLongPress,
      );
    }
    final template = StudioVideoTemplate.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Style.safeSpace,
            vertical: 5,
          ),
          child: Row(
            spacing: 10,
            children: template.pair(
              cover,
              Expanded(
                child: template.reordered
                    ? template.metadata(
                        context,
                        title: Text(seasonInfo.title),
                        author: seasonInfo.uname,
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              seasonInfo.title,
                              textAlign: TextAlign.start,
                              style: TextStyle(
                                fontSize: template.titleSize,
                                height: 1.42,
                                letterSpacing: 0.3,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            seasonInfo.uname,
                            maxLines: panel == null ? null : 1,
                            overflow: panel == null
                                ? null
                                : TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
