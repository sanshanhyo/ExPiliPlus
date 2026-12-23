import 'dart:async';

import 'package:ex_piliplus/common/widgets/appbar/appbar.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/pages/download/download/widgets/mobile_download_summary.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/pop_scope.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/download/download_info.dart';
import 'package:ex_piliplus/pages/common/multi_select/base.dart';
import 'package:ex_piliplus/pages/download/detail/widgets/item.dart';
import 'package:ex_piliplus/pages/download/download/controller.dart';
import 'package:ex_piliplus/pages/download/download/widgets/page.dart';
import 'package:ex_piliplus/pages/download/download/widgets/season.dart';
import 'package:ex_piliplus/pages/download/download_action_mixin.dart';
import 'package:ex_piliplus/pages/download/search/view.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/extension/iterable_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:collection/collection.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart'
    hide SliverGridDelegateWithMaxCrossAxisExtent;

class DownloadPage extends StatefulWidget {
  const DownloadPage({super.key});

  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _DownloadPageState extends State<DownloadPage>
    with
        GridMixin,
        LibraryLayoutMixin<DownloadPage>,
        BaseDownloadActionMixin<DownloadPage, DownloadSeasonInfo> {
  @override
  String get libraryKey => 'download';
  final _progress = ChangeNotifier();
  final _controller = Get.put(DownloadController());

  @override
  final downloadService = Get.find<DownloadService>();

  @override
  BaseMultiSelectMixin<DownloadSeasonInfo> get multiSelectCtr => _controller;

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Future<bool> onUpdate(
    Future<bool> Function(BiliDownloadEntryInfo e) toElement,
  ) async {
    if (checkUpdateCount(_controller.checkedCount)) return false;

    bool dismiss = false;
    SmartDialog.showLoading(
      onDismiss: () {
        dismiss = true;
        _controller.handleSelect();
      },
    );

    bool isSuccess = true;
    for (final chunk in _controller.allChecked.mapChunked(
      kUpdateConcurrency,
      (season) async {
        bool isSuccess = true;
        for (final chunk in season.pages.mapChunked(
          kUpdateConcurrency,
          (page) async {
            bool isSuccess = true;
            for (final chunk in page.entries.mapChunked(
              kUpdateConcurrency,
              toElement,
            )) {
              final res = await Future.wait(chunk);
              if (res.any((e) => !e)) isSuccess = false;
              if (dismiss) break;
            }
            return isSuccess;
          },
        )) {
          final res = await Future.wait(chunk);
          if (res.any((e) => !e)) isSuccess = false;
          if (dismiss) break;
        }
        return isSuccess;
      },
    )) {
      final res = await Future.wait(chunk);
      if (res.any((e) => !e)) isSuccess = false;
      if (dismiss) break;
    }

    toastUpdateResult(dismiss, isSuccess);

    return isSuccess;
  }

  Future<void> _updateSeasonDm(DownloadSeasonInfo seasonInfo) => _updateSeason(
    seasonInfo,
    (e) => downloadService.downloadDanmaku(entry: e, isUpdate: true),
  );

  Future<void> _updateSeasonSeg(DownloadSeasonInfo seasonInfo) =>
      _updateSeason(seasonInfo, downloadService.updateSegments);

  Future<void> _updateSeasonVolume(DownloadSeasonInfo seasonInfo) =>
      _updateSeason(seasonInfo, downloadService.updateVolume);

  Future<void> _updateSeasonPlayInfo(DownloadSeasonInfo seasonInfo) =>
      _updateSeason(seasonInfo, downloadService.updatePlayInfo);

  Future<void> _updateSeasonSeasonInfo(DownloadSeasonInfo seasonInfo) =>
      _updateSeason(
        seasonInfo,
        downloadService.updateSeasonInfo,
      ).then(downloadService.refreshIfUpdated);

  Future<bool> _updateSeason(
    DownloadSeasonInfo seasonInfo,
    Future<bool> Function(BiliDownloadEntryInfo e) toElement,
  ) async {
    if (checkUpdateCount(
      seasonInfo.pages.fold(0, (a, b) => a + b.entries.length),
    )) {
      return false;
    }

    bool dismiss = false;
    SmartDialog.showLoading(onDismiss: () => dismiss = true);

    bool isSuccess = true;

    for (final chunk in seasonInfo.pages.mapChunked(
      kUpdateConcurrency,
      (page) async {
        bool isSuccess = true;
        for (final chunk in page.entries.mapChunked(
          kUpdateConcurrency,
          toElement,
        )) {
          final res = await Future.wait(chunk);
          if (res.any((e) => !e)) isSuccess = false;
          if (dismiss) break;
        }
        return isSuccess;
      },
    )) {
      final res = await Future.wait(chunk);
      if (res.any((e) => !e)) isSuccess = false;
      if (dismiss) break;
    }

    toastUpdateResult(dismiss, isSuccess);

    return isSuccess;
  }

  Widget _completed(
    int index,
    bool enableMultiSelect, [
    LibraryLayout? layout,
  ]) {
    final season = _controller.seasons[index];
    final seasonInfo = season.seasonInfo;
    final pages = season.pages;

    if (seasonInfo != null && pages.length > 1) {
      return SeasonInfoItem(
        layout: layout,
        controller: _controller,
        downloadService: downloadService,
        seasonInfo: seasonInfo,
        season: season,
        enableMultiSelect: enableMultiSelect,
        progress: _progress,
        updateSeasonDm: _updateSeasonDm,
        updateSeasonSeg: _updateSeasonSeg,
        updateSeasonVolume: _updateSeasonVolume,
        updateSeasonPlayInfo: _updateSeasonPlayInfo,
        updateSeasonSeasonInfo: _updateSeasonSeasonInfo,
      );
    }

    final page = pages.first;
    if (pages.length == 1 && page.entries.length == 1) {
      final entry = page.entries.first;
      return DetailItem(
        layout: layout,
        entry: entry,
        progress: _progress,
        downloadService: downloadService,
        showTitle: true,
        onDelete: () {
          downloadService.deleteDownload(
            entry: entry,
            removeList: true,
          );
          GStorage.watchProgress.delete(
            entry.cid.toString(),
          );
        },
        checked: season.checked,
        onSelect: (_) => _controller.onSelect(season),
        controller: _controller,
      );
    }

    return PageInfoItem(
      layout: layout,
      controller: _controller,
      downloadService: downloadService,
      seasonInfo: season,
      pageInfo: page,
      enableMultiSelect: enableMultiSelect,
      progress: _progress,
      updatePageDm: updatePageDm,
      updatePageSeg: updatePageSeg,
      updatePageVolume: updatePageVolume,
      updatePagePlayInfo: updatePagePlayInfo,
      updatePageSeasonInfo: updatePageSeasonInfo,
    );
  }

  Widget _mobileBody(BuildContext context, bool selecting) {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    return Scaffold(
      appBar: LibraryAppBar(
        title: Text(
          selecting
              ? l10n.commonSelectedCount(_controller.checkedCount)
              : l10n.downloadOfflineTitle,
        ),
        leading: selecting
            ? IconButton(
                tooltip: l10n.commonCancel,
                onPressed: _controller.handleSelect,
                icon: const Icon(Icons.close_rounded),
              )
            : null,
        actions: [
          if (selecting)
            TextButton(
              onPressed: () => _controller.handleSelect(checked: true),
              child: Text(l10n.commonSelectAll),
            )
          else ...[
            IconButton(
              tooltip: l10n.commonSearch,
              onPressed: () async {
                await downloadService.waitForInitialization;
                if (mounted) {
                  showLibrarySearch(DownloadSearchPage(progress: _progress));
                }
              },
              icon: const Icon(Icons.search_rounded),
            ),
            libraryLayoutButton(),
            IconButton(
              tooltip: l10n.commonMultiSelect,
              onPressed: _controller.seasons.isEmpty
                  ? null
                  : () => _controller.enableMultiSelect.value = true,
              icon: const Icon(Icons.checklist_rounded),
            ),
          ],
        ],
      ),
      bottomNavigationBar: selecting
          ? LibraryBottomBar(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  updateBtn(),
                  TextButton.icon(
                    onPressed: _controller.checkedCount == 0
                        ? null
                        : _controller.onRemove,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(l10n.commonRemove),
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                  ),
                ],
              ),
            )
          : null,
      body: SafeArea(
        top: false,
        bottom: false,
        child: CustomScrollView(
          slivers: [
            if (!selecting) ...[
              SliverToBoxAdapter(
                child: Obx(() {
                  final count = _controller.flag.value;
                  final bytes = downloadService.downloadList.fold<int>(
                    0,
                    (sum, e) => sum + e.totalBytes,
                  );
                  return DownloadStorageCard(revision: count, bytes: bytes);
                }),
              ),
              Obx(() {
                final queue = downloadService.waitDownloadQueue;
                final active = downloadService.curCid;
                if (queue.isEmpty) return const SliverToBoxAdapter();
                final current =
                    queue.firstWhereOrNull((item) => item.cid == active) ??
                    queue.first;
                return SliverToBoxAdapter(
                  child: DownloadQueuePreview(
                    service: downloadService,
                    current: current,
                    count: queue.length,
                  ),
                );
              }),
            ],
            Obx(() {
              final seasons = _controller.seasons;
              if (seasons.isEmpty) {
                if (downloadService.waitDownloadQueue.isNotEmpty) {
                  return const SliverToBoxAdapter();
                }
                return const HttpError(scene: GlassScene.download);
              }
              return SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                      child: Text(
                        l10n.downloadDownloadedVideos,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  LibrarySliver(
                    layout: libraryLayout,
                    itemCount: seasons.length,
                    itemBuilder: (context, index) =>
                        _completed(index, selecting, libraryLayout),
                  ),
                ],
              );
            }),
            SliverToBoxAdapter(
              child: SizedBox(
                height:
                    (selecting ? 0 : MediaQuery.viewPaddingOf(context).bottom) +
                    18,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    return Obx(() {
      final enableMultiSelect = _controller.enableMultiSelect.value;
      return popScope(
        canPop: !enableMultiSelect,
        useLocalRoute: panel != null,
        onPopInvokedWithResult: (didPop, result) {
          if (enableMultiSelect) {
            _controller.handleSelect();
          }
        },
        child: PlatformUtils.isMobile && panel == null
            ? wrapLibrarySearch(_mobileBody(context, enableMultiSelect))
            : SimpleScaffold(
                appBar: MultiSelectAppBarWidget(
                  ctr: _controller,
                  actions: [updateBtn()],
                  child: AppBar(
                    title: DesktopPanelTitle(
                      '/download',
                      child: Text(context.l10n.downloadOfflineTitle),
                    ),
                    automaticallyImplyLeading: panel == null,
                    actions: [
                      IconButton(
                        tooltip: context.l10n.commonSearch,
                        onPressed: () async {
                          await downloadService.waitForInitialization;
                          if (!mounted) return;
                          final page = DownloadSearchPage(progress: _progress);
                          if (panel == null) {
                            Get.to(page);
                          } else {
                            panel.push<void>((_) => page);
                          }
                        },
                        icon: const Icon(Icons.search),
                      ),
                      IconButton(
                        tooltip: context.l10n.commonMultiSelect,
                        onPressed: () {
                          if (enableMultiSelect) {
                            _controller.handleSelect();
                          } else {
                            _controller.enableMultiSelect.value = true;
                          }
                        },
                        icon: const Icon(Icons.edit_note),
                      ),
                      if (panel == null)
                        const SizedBox(width: 6)
                      else
                        panel.leading(context),
                    ],
                  ),
                ),
                body: Padding(
                  padding: EdgeInsets.only(
                    left: padding.left,
                    right: padding.right,
                  ),
                  child: CustomScrollView(
                    slivers: [
                      Obx(() {
                        final entry =
                            downloadService.waitDownloadQueue.firstWhereOrNull(
                              (e) => e.cid == downloadService.curCid,
                            ) ??
                            downloadService.waitDownloadQueue.firstOrNull;
                        if (entry != null) {
                          return SliverMainAxisGroup(
                            slivers: [
                              SliverPadding(
                                padding: const EdgeInsets.only(
                                  left: 12,
                                  bottom: 7,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: Text(
                                    context.l10n.downloadDownloadingCount(
                                      downloadService.waitDownloadQueue.length,
                                    ),
                                  ),
                                ),
                              ),
                              SliverToBoxAdapter(
                                child: SizedBox(
                                  height: panel == null ? 110 : 105,
                                  child: DetailItem(
                                    entry: entry,
                                    progress: _progress,
                                    downloadService: downloadService,
                                    showTitle: true,
                                    isCurr: true,
                                    controller: _controller,
                                  ),
                                ),
                              ),
                            ],
                          );
                        }
                        return const SliverToBoxAdapter();
                      }),
                      Obx(() {
                        if (_controller.seasons.isNotEmpty) {
                          return SliverMainAxisGroup(
                            slivers: [
                              SliverPadding(
                                padding: EdgeInsets.only(
                                  left: 12,
                                  bottom: 7,
                                  top: downloadService.waitDownloadQueue.isEmpty
                                      ? 0
                                      : 7,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: Text(
                                    context.l10n.downloadDownloadedVideos,
                                  ),
                                ),
                              ),
                              SliverGrid.builder(
                                gridDelegate: panel == null
                                    ? gridDelegate
                                    : DesktopSidePanelScope.listGridDelegate,
                                itemBuilder: (context, index) =>
                                    _completed(index, enableMultiSelect),
                                itemCount: _controller.seasons.length,
                              ),
                            ],
                          );
                        }
                        if (downloadService.waitDownloadQueue.isNotEmpty) {
                          return const SliverToBoxAdapter();
                        }
                        return const HttpError(
                          scene: GlassScene.download,
                        );
                      }),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: padding.bottom + (panel == null ? 100 : 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      );
    });
  }
}
