import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/dialog/simple_dialog_option.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/select_mask.dart';
import 'package:yuri/models_new/download/download_info.dart';
import 'package:yuri/pages/common/multi_select/base.dart';
import 'package:yuri/pages/download/detail/view.dart';
import 'package:yuri/services/download/download_service.dart';
import 'package:yuri/utils/bili_utils.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:material_ui/material_ui.dart';

class PageInfoItem<T extends MultiSelectData> extends StatelessWidget {
  const PageInfoItem({
    super.key,
    this.layout,
    required this.controller,
    required this.downloadService,
    required this.seasonInfo,
    required this.pageInfo,
    required this.enableMultiSelect,
    required this.progress,
    required this.updatePageDm,
    required this.updatePageSeg,
    required this.updatePageVolume,
    required this.updatePagePlayInfo,
    required this.updatePageSeasonInfo,
  });

  final BaseMultiSelectMixin<T> controller;
  final DownloadService downloadService;
  final T seasonInfo;
  final DownloadPageInfo pageInfo;
  final bool enableMultiSelect;
  final ChangeNotifier progress;
  final ValueChanged<DownloadPageInfo> updatePageDm;
  final ValueChanged<DownloadPageInfo> updatePageSeg;
  final ValueChanged<DownloadPageInfo> updatePageVolume;
  final ValueChanged<DownloadPageInfo> updatePagePlayInfo;
  final ValueChanged<DownloadPageInfo> updatePageSeasonInfo;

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
                        await GStorage.watchProgress.deleteAll(
                          pageInfo.entries.map((e) => e.cid.toString()),
                        );
                        downloadService.deletePage(
                          pageDirPath: pageInfo.dirPath,
                        );
                      },
                    );
                  },
                  child: const Text('删除'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updatePageDm(pageInfo);
                  },
                  child: const Text('更新弹幕'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updatePageSeg(pageInfo);
                  },
                  child: const Text('更新片段'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updatePageSeasonInfo(pageInfo);
                  },
                  child: const Text('更新合集信息'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updatePageVolume(pageInfo);
                  },
                  child: const Text('更新音量均衡'),
                ),
                DialogOption(
                  onPressed: () {
                    Get.back();
                    updatePagePlayInfo(pageInfo);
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
              src: pageInfo.cover,
              width: constraints.maxWidth,
              height: constraints.maxHeight,
            ),
          ),
        ),
        PBadge(
          text: '${pageInfo.entries.length}个视频',
          right: 6.0,
          bottom: 6.0,
          isBold: false,
          type: .gray,
        ),
        if (pageInfo.seasonType case final pgcType?
            when layout != LibraryLayout.compact)
          PBadge(
            text: BiliUtils.pgcType2Label(pgcType),
            right: 6.0,
            top: 6.0,
          ),
        Positioned.fill(
          child: selectMask(colorScheme, seasonInfo.checked),
        ),
      ],
    );
    void onTap() {
      if (controller.enableMultiSelect.value) {
        controller.onSelect(seasonInfo);
        return;
      }
      final page = DownloadDetailPage(
        pageId: pageInfo.pageId,
        title: pageInfo.title,
        progress: progress,
      );
      if (panel == null) {
        MobilePageRoute.open<void>(page);
      } else {
        panel.push<void>((_) => page);
      }
    }

    if (layout case final display?) {
      final bytes = pageInfo.entries.fold<int>(
        0,
        (sum, e) => sum + e.totalBytes,
      );
      final first = pageInfo.entries.first;
      return LibraryItem(
        video: LibraryVideoFields(
          author: first.ownerName,
          extra: Text(bytes.formatSize),
        ),
        layout: display,
        cover: cover,
        title: Text(pageInfo.title),
        subtitle: Text([bytes.formatSize, ?first.ownerName].join(' ')),
        trailing: enableMultiSelect ? null : first.moreBtn(colorScheme),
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
                        title: Text(pageInfo.title),
                        extra: _details(
                          colorScheme,
                          compact: true,
                          showOwner: template.shows('author'),
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              pageInfo.title,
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
                          _details(colorScheme, compact: panel != null),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(
    ColorScheme colors, {
    required bool compact,
    bool showOwner = true,
  }) {
    final entry = pageInfo.entries.first;
    final size = pageInfo.entries.fold(
      0,
      (sum, entry) => sum + entry.totalBytes,
    );
    final detail = Text(
      '${size.formatSize}  ${showOwner ? entry.ownerName ?? "" : ""}',
      maxLines: compact ? 1 : null,
      overflow: compact ? TextOverflow.ellipsis : null,
      style: TextStyle(fontSize: 12, height: 1.6, color: colors.outline),
    );
    return Row(
      crossAxisAlignment: .end,
      mainAxisAlignment: .spaceBetween,
      children: [
        if (compact) Flexible(child: detail) else detail,
        entry.moreBtn(colors),
      ],
    );
  }
}
