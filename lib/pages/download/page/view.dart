import 'dart:async';

import 'package:ex_piliplus/common/widgets/appbar/appbar.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/pop_scope.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/models_new/download/download_info.dart';
import 'package:ex_piliplus/pages/common/multi_select/base.dart';
import 'package:ex_piliplus/pages/download/detail/widgets/item.dart';
import 'package:ex_piliplus/pages/download/download/controller.dart';
import 'package:ex_piliplus/pages/download/download/widgets/page.dart';
import 'package:ex_piliplus/pages/download/download_action_mixin.dart';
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

class DownloadPagePage extends StatefulWidget {
  const DownloadPagePage({
    super.key,
    required this.seasonInfo,
    required this.progress,
  });

  final SeasonInfo seasonInfo;
  final ChangeNotifier progress;

  @override
  State<DownloadPagePage> createState() => _DownloadPagePageState();
}

class _DownloadPagePageState extends State<DownloadPagePage>
    with
        BaseMultiSelectMixin<DownloadPageInfo>,
        GridMixin,
        LibraryLayoutMixin<DownloadPagePage>,
        BaseDownloadActionMixin<DownloadPagePage, DownloadPageInfo> {
  @override
  String get libraryKey => 'downloadCollection';

  StreamSubscription? _sub;
  final _pages = RxList<DownloadPageInfo>();
  final _controller = Get.find<DownloadController>();

  @override
  RxList<DownloadPageInfo> get list => _pages;
  @override
  RxList<DownloadPageInfo> get state => _pages;

  @override
  final downloadService = Get.find<DownloadService>();

  @override
  BaseMultiSelectMixin<DownloadPageInfo> get multiSelectCtr => this;

  @override
  void initState() {
    super.initState();
    _loadList();
    _sub = _controller.flag.listen((_) {
      _loadList();
    });
  }

  Future<void> _closeSub() async {
    if (_sub != null) {
      await _sub?.cancel();
      _sub = null;
    }
  }

  @override
  void dispose() {
    _closeSub();
    super.dispose();
  }

  static int _sort(DownloadPageInfo a, DownloadPageInfo b) {
    if (a.sortKey == b.sortKey) {
      return b.entries.first.avid.compareTo(a.entries.first.avid);
    }
    return a.sortKey.compareTo(b.sortKey);
  }

  void _loadList() {
    final list =
        _controller.seasons
            .firstWhereOrNull((e) => e.seasonInfo == widget.seasonInfo)
            ?.pages
          ?..sort(_sort);
    if (list != null) {
      _pages.value = list;
    } else {
      _pages.clear();
    }
  }

  @override
  Future<bool> onUpdate(
    Future<bool> Function(BiliDownloadEntryInfo e) toElement,
  ) async {
    if (checkUpdateCount(checkedCount)) return false;

    bool dismiss = false;
    SmartDialog.showLoading(
      onDismiss: () {
        dismiss = true;
        handleSelect();
      },
    );

    bool isSuccess = true;
    for (final chunk in allChecked.mapChunked(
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

  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    final mobile = PlatformUtils.isMobile && panel == null;
    final mobileLayout = mobile ? libraryLayout : null;
    return Obx(() {
      final enableMultiSelect = this.enableMultiSelect.value;
      return popScope(
        canPop: !enableMultiSelect,
        useLocalRoute: panel != null,
        onPopInvokedWithResult: (didPop, result) {
          if (enableMultiSelect) {
            handleSelect();
          }
        },
        child: SimpleScaffold(
          appBar: mobile && !enableMultiSelect
              ? LibraryAppBar(
                  title: Text(
                    widget.seasonInfo.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    libraryLayoutButton(),
                    IconButton(
                      tooltip: context.l10n.commonMultiSelect,
                      onPressed: () => this.enableMultiSelect.value = true,
                      icon: const Icon(Icons.checklist_rounded),
                    ),
                  ],
                )
              : MultiSelectAppBarWidget(
                  ctr: this,
                  actions: [updateBtn()],
                  child: AppBar(
                    leading: panel?.leading(context),
                    title: Text(widget.seasonInfo.title),
                    actions: [
                      IconButton(
                        tooltip: context.l10n.commonMultiSelect,
                        onPressed: () {
                          if (enableMultiSelect) {
                            handleSelect();
                          } else {
                            this.enableMultiSelect.value = true;
                          }
                        },
                        icon: const Icon(Icons.edit_note),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ),
                ),
          body: CustomScrollView(
            slivers: [
              ViewSliverSafeArea(
                sliver: Obx(() {
                  if (_pages.isNotEmpty) {
                    Widget buildItem(BuildContext context, int index) {
                      final page = list[index];
                      if (page.entries.length == 1) {
                        final entry = page.entries.first;
                        return DetailItem(
                          layout: mobileLayout,
                          entry: entry,
                          progress: widget.progress,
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
                          checked: page.checked,
                          onSelect: (_) => onSelect(page),
                          controller: this,
                        );
                      }
                      return PageInfoItem(
                        layout: mobileLayout,
                        controller: this,
                        downloadService: downloadService,
                        seasonInfo: page,
                        pageInfo: page,
                        enableMultiSelect: enableMultiSelect,
                        progress: widget.progress,
                        updatePageDm: updatePageDm,
                        updatePageSeg: updatePageSeg,
                        updatePageVolume: updatePageVolume,
                        updatePagePlayInfo: updatePagePlayInfo,
                        updatePageSeasonInfo: updatePageSeasonInfo,
                      );
                    }

                    if (mobileLayout != null) {
                      return LibrarySliver(
                        layout: mobileLayout,
                        itemCount: _pages.length,
                        itemBuilder: buildItem,
                      );
                    }
                    return SliverGrid.builder(
                      gridDelegate: panel == null
                          ? gridDelegate
                          : DesktopSidePanelScope.listGridDelegate,
                      itemBuilder: buildItem,
                      itemCount: _pages.length,
                    );
                  }
                  return const HttpError(
                    scene: GlassScene.download,
                  );
                }),
              ),
            ],
          ),
        ),
      );
    });
  }

  @override
  void onRemove() {
    showConfirmDialog(
      actionType: ConfirmAction.delete,
      context: context,
      title: Text(context.l10n.downloadDeleteSelectedConfirm),
      onConfirm: () async {
        SmartDialog.showLoading();
        final watchProgress = GStorage.watchProgress;
        for (final page in allChecked) {
          await watchProgress.deleteAll(
            page.entries.map((e) => e.cid.toString()),
          );
          await downloadService.deletePage(
            pageDirPath: page.dirPath,
            refresh: false,
          );
        }
        downloadService.flagNotifier.refresh();
        if (enableMultiSelect.value) {
          rxCount.value = 0;
          enableMultiSelect.value = false;
        }
        SmartDialog.dismiss();
      },
    );
  }
}
