import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:io';

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/dialog/simple_dialog_option.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:yuri/common/widgets/select_mask.dart';
import 'package:yuri/models/common/badge_type.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models_new/download/bili_download_entry_info.dart';
import 'package:yuri/models_new/sponsor_block/segment_item.dart';
import 'package:yuri/pages/common/multi_select/base.dart';
import 'package:yuri/pages/download/downloading/view.dart';
import 'package:yuri/services/download/download_service.dart';
import 'package:yuri/utils/duration_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/localized_server_text.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/models/common/sponsor_block/segment_type.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;

class DetailItem extends StatelessWidget {
  const DetailItem({
    super.key,
    this.layout,
    required this.entry,
    this.progress,
    required this.downloadService,
    this.onDelete,
    required this.showTitle,
    this.isCurr = false,
    //
    required this.controller,
    this.checked,
    this.onSelect,
  });

  final BiliDownloadEntryInfo entry;
  final ChangeNotifier? progress;
  final DownloadService downloadService;
  final VoidCallback? onDelete;
  final bool showTitle;
  final bool isCurr;
  //
  final MultiSelectBase controller;
  final bool? checked;
  final ValueChanged<BiliDownloadEntryInfo>? onSelect;

  Iterable<SegmentItemModel> get _visibleSegments =>
      (entry.segments ?? const <SegmentItemModel>[]).where(
        (item) => !item.isLocal || Pref.enableBiliSmartSkip,
      );

  void showSegmentsDetail(BuildContext context) => showGlassDialog(
    context: context,
    builder: (context) => SimpleDialog(
      clipBehavior: .hardEdge,
      contentPadding: const .symmetric(vertical: 10),
      children: _visibleSegments
          .map(
            (item) => ListTile(
              dense: true,
              title: Text(SegmentType.values.byName(item.category).title),
              contentPadding: const .only(left: 16, right: 8),
              subtitle: Text(
                '${DurationUtils.formatDuration(item.segment.first / 1000)} 至 ${DurationUtils.formatDuration(item.segment[1] / 1000)}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          )
          .toList(),
    ),
  );

  Future<void> _onUpdate(Future<bool> Function() onUpdate) async {
    Get.back();
    final res = await onUpdate();
    if (res) {
      SmartDialog.showToast(Get.context!.l10n.commonUpdateSucceeded);
    } else {
      SmartDialog.showToast(Get.context!.l10n.commonUpdateFailed);
    }
  }

  final LibraryLayout? layout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    final outline = theme.colorScheme.outline;
    final cid = entry.source?.cid ?? entry.pageData?.cid;
    final canDel = onDelete != null;
    final enableMultiSelect = controller.enableMultiSelect.value;
    void onLongPress() => canDel && !enableMultiSelect
        ? showGlassDialog(
            context: context,
            builder: (context) => SimpleDialog(
              clipBehavior: Clip.hardEdge,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                DialogOption(
                  onPressed: () {
                    Get.back();
                    showConfirmDialog(
                      actionType: ConfirmAction.delete,
                      context: context,
                      title: Text(context.l10n.downloadConfirmDelete),
                      onConfirm: onDelete,
                    );
                  },
                  child: Text(context.l10n.commonDelete),
                ),
                DialogOption(
                  onPressed: () => _onUpdate(
                    () => downloadService.downloadDanmaku(
                      entry: entry,
                      isUpdate: true,
                    ),
                  ),
                  child: Text(context.l10n.downloadUpdateDanmaku),
                ),
                if (_visibleSegments.isNotEmpty)
                  DialogOption(
                    onPressed: () {
                      Get.back();
                      showSegmentsDetail(context);
                    },
                    child: Text(context.l10n.playerSegmentInfo),
                  ),
                if (entry.isCompleted) ...[
                  if (entry.ep != null)
                    DialogOption(
                      onPressed: () => _onUpdate(
                        () => downloadService.updatePgcSegmentsAndVolume(entry),
                      ),
                      child: Text(context.l10n.downloadUpdateSkipAndVolume),
                    )
                  else ...[
                    DialogOption(
                      onPressed: () => _onUpdate(
                        () => downloadService.updateUgcSeasonInfo(
                          entry,
                          refresh: true,
                        ),
                      ),
                      child: const Text('更新合集信息'),
                    ),
                    DialogOption(
                      onPressed: () => _onUpdate(
                        () => downloadService.updateUgcSegments(entry),
                      ),
                      child: Text(context.l10n.downloadUpdateSkipSegments),
                    ),
                    DialogOption(
                      onPressed: () => _onUpdate(
                        () => downloadService.updateUgcVolume(entry),
                      ),
                      child: const Text('更新音量均衡'),
                    ),
                  ],
                  DialogOption(
                    onPressed: () =>
                        _onUpdate(() => downloadService.updatePlayInfo(entry)),
                    child: const Text('更新字幕、分段信息'),
                  ),
                ],
              ],
            ),
          )
        : null;

    final cover = Stack(
      clipBehavior: Clip.none,
      children: [
        AspectRatio(
          aspectRatio: Style.aspectRatio,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cover = File(
                path.join(entry.entryDirPath, PathUtils.coverName),
              );
              final maxWidth = constraints.maxWidth;
              final maxHeight = constraints.maxHeight;
              int? cacheWidth, cacheHeight;
              if (entry.pageData?.cacheWidth ?? false) {
                cacheWidth = maxWidth.cacheSize(context);
              } else {
                cacheHeight = maxHeight.cacheSize(context);
              }
              return cover.existsSync()
                  ? ClipRRect(
                      borderRadius: Style.mdRadius,
                      child: Image.file(
                        cover,
                        width: maxWidth,
                        height: maxHeight,
                        fit: BoxFit.cover,
                        cacheWidth: cacheWidth,
                        cacheHeight: cacheHeight,
                        colorBlendMode: NetworkImgLayer.reduce
                            ? BlendMode.modulate
                            : null,
                        color: NetworkImgLayer.reduce
                            ? NetworkImgLayer.reduceLuxColor
                            : null,
                      ),
                    )
                  : NetworkImgLayer(
                      src: entry.cover,
                      width: maxWidth,
                      height: maxHeight,
                      cacheWidth: entry.pageData?.cacheWidth,
                    );
            },
          ),
        ),
        if (layout != LibraryLayout.compact) entry.qaBadge,
        if (progress != null)
          ListenableBuilder(
            listenable: progress!,
            builder: (_, _) {
              final progress = GStorage.watchProgress.get(
                cid.toString(),
              );
              if (progress != null && entry.totalTimeMilli > 0) {
                return Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      VideoProgressIndicator(
                        color: theme.colorScheme.primary,
                        backgroundColor: theme.colorScheme.secondaryContainer,
                        progress: progress / entry.totalTimeMilli,
                      ),
                      PBadge(
                        text: layout == LibraryLayout.compact
                            ? DurationUtils.formatDuration(progress ~/ 1000)
                            : progress >= entry.totalTimeMilli - 400
                            ? context.l10n.downloadWatched
                            : '${DurationUtils.formatDuration(
                                    progress ~/ 1000,
                                  )}/'
                                  '${DurationUtils.formatDuration(
                                    entry.totalTimeMilli ~/ 1000,
                                  )}',
                        right: 6,
                        bottom: 7,
                        type: PBadgeType.gray,
                      ),
                    ],
                  ),
                );
              }
              return PBadge(
                text: DurationUtils.formatDuration(
                  entry.totalTimeMilli ~/ 1000,
                ),
                right: 6.0,
                bottom: 7.0,
                type: PBadgeType.gray,
              );
            },
          )
        else if (entry.totalTimeMilli != 0)
          PBadge(
            text: DurationUtils.formatDuration(
              entry.totalTimeMilli ~/ 1000,
            ),
            right: 6,
            bottom: 7,
            type: PBadgeType.gray,
          ),
        Positioned.fill(
          child: selectMask(
            theme.colorScheme,
            checked ?? entry.checked,
          ),
        ),
      ],
    );
    Future<void> onTap() async {
      if (!canDel) {
        if (panel == null) {
          MobilePageRoute.open<void>(const DownloadingPage());
        } else {
          panel.push<void>((_) => const DownloadingPage());
        }
        return;
      }
      if (enableMultiSelect) {
        (onSelect ?? controller.onSelect).call(entry);
        return;
      }
      if (entry.isCompleted) {
        await PageUtils.toVideoPage(
          aid: entry.avid,
          cid: cid!,
          cover: entry.cover,
          title: context.l10n.localizedEpisodeTitle(entry.showTitle),
          isVertical: entry.pageData?.isVertical ?? false,
          extraArguments: {
            'sourceType': SourceType.file,
            'entry': entry,
            'dirPath': entry.entryDirPath,
          },
        );
        if (context.mounted) {
          Timer(const Duration(milliseconds: 400), () {
            if (context.mounted) {
              // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
              progress?.notifyListeners();
            }
          });
        }
      } else {
        final curDownload = downloadService.curDownload.value;
        if (curDownload != null &&
            curDownload.cid == cid &&
            curDownload.status.isDownloading) {
          downloadService.cancelDownload(
            isDelete: false,
            downloadNext: false,
          );
        } else {
          downloadService.queueDownload(entry);
        }
      }
    }

    if (layout case final display?) {
      final subtitle = [
        if (showTitle && entry.showTitle != entry.title)
          context.l10n.localizedEpisodeTitle(entry.showTitle),
        entry.totalBytes.formatSize,
        ?entry.ownerName,
      ].join(' ');
      return LibraryItem(
        video: LibraryVideoFields(
          author: entry.ownerName,
          extra: Text(
            [
              if (showTitle && entry.showTitle != entry.title)
                context.l10n.localizedEpisodeTitle(entry.showTitle),
              entry.totalBytes.formatSize,
            ].join(' '),
          ),
        ),
        layout: display,
        cover: cover,
        title: Text(
          showTitle
              ? entry.title
              : context.l10n.localizedEpisodeTitle(entry.showTitle),
        ),
        subtitle: Text(subtitle),
        trailing: enableMultiSelect ? null : entry.moreBtn(theme.colorScheme),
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
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (template.reordered)
                      Positioned.fill(
                        bottom: 24,
                        child: template.metadata(
                          context,
                          title: Text(
                            showTitle
                                ? entry.title
                                : context.l10n.localizedEpisodeTitle(
                                    entry.showTitle,
                                  ),
                          ),
                          extra:
                              showTitle &&
                                  entry.pageData?.part != null &&
                                  entry.pageData!.part != entry.title
                              ? Text(entry.pageData!.part!)
                              : null,
                        ),
                      )
                    else
                      Column(
                        spacing: 5,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            showTitle
                                ? entry.title
                                : context.l10n.localizedEpisodeTitle(
                                    entry.showTitle,
                                  ),
                            textAlign: TextAlign.start,
                            style: TextStyle(
                              fontSize:
                                  template.titleSize ??
                                  theme.textTheme.bodyMedium!.fontSize,
                              height: 1.42,
                              letterSpacing: 0.3,
                            ),
                            maxLines: showTitle
                                ? entry.ep != null
                                      ? 1
                                      : 2
                                : 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (showTitle) ...[
                            if (entry.pageData?.part case final part?)
                              if (part != entry.title)
                                Text(
                                  part,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            if (entry.ep?.showTitle case final showTitle?)
                              Text(
                                context.l10n.localizedEpisodeTitle(showTitle),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ],
                      ),
                    if (entry.isCompleted) ...[
                      Positioned(
                        left: 0,
                        right: panel == null ? null : 32,
                        bottom: 0,
                        child: Text(
                          '${entry.totalBytes.formatSize}${template.shows('author') && entry.ownerName != null ? '  ${entry.ownerName}' : ''}',
                          maxLines: panel == null ? null : 1,
                          overflow: panel == null
                              ? null
                              : TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: outline,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: entry.moreBtn(theme.colorScheme),
                      ),
                    ] else
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: isCurr
                            ? RepaintBoundary(
                                child: Obx(
                                  () {
                                    final curDownload =
                                        downloadService.curDownload.value;
                                    if (curDownload != null) {
                                      final status = curDownload.status;
                                      final color =
                                          status != DownloadStatus.pause
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.outline;
                                      return progressWidget(
                                        statusMsg: status.localizedMessage(
                                          context.l10n,
                                        ),
                                        progressStr:
                                            status ==
                                                    DownloadStatus
                                                        .downloading ||
                                                status == DownloadStatus.pause
                                            ? '${curDownload.downloadedBytes.formatSize}/${curDownload.totalBytes.formatSize}'
                                            : '',
                                        progress: curDownload.totalBytes == 0
                                            ? 0
                                            : curDownload.downloadedBytes /
                                                  curDownload.totalBytes,
                                        color: color,
                                        highlightColor: theme.highlightColor,
                                      );
                                    }
                                    return entryProgress(theme);
                                  },
                                ),
                              )
                            : entryProgress(theme),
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

  Widget entryProgress(ThemeData theme) => progressWidget(
    statusMsg: entry.status.localizedMessage(Get.context!.l10n),
    progressStr: entry.totalBytes == 0
        ? ''
        : '${entry.downloadedBytes.formatSize}/${entry.totalBytes.formatSize}',
    progress: entry.totalBytes == 0
        ? 0
        : entry.downloadedBytes / entry.totalBytes,
    color: theme.colorScheme.outline,
    highlightColor: theme.highlightColor,
  );

  Widget progressWidget({
    required String statusMsg,
    required String progressStr,
    required double progress,
    required Color color,
    required Color highlightColor,
  }) {
    return Column(
      spacing: 6,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 6,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              flex: 3,
              child: Text(
                statusMsg,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1,
                  color: color,
                ),
              ),
            ),
            if (progressStr.isNotEmpty)
              Flexible(
                flex: 2,
                child: Text(
                  progressStr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1,
                    color: color,
                  ),
                ),
              ),
          ],
        ),
        GlassProgress(
          height: 3,
          color: color,
          track: highlightColor,
          value: progress,
        ),
      ],
    );
  }
}
