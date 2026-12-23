import 'dart:async';

import 'package:ex_piliplus/common/widgets/appbar/appbar.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/pop_scope.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/pages/common/multi_select/base.dart'
    show BaseMultiSelectMixin;
import 'package:ex_piliplus/pages/download/detail/widgets/item.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:material_ui/material_ui.dart'
    hide SliverGridDelegateWithMaxCrossAxisExtent;
import 'package:ex_piliplus/pages/download/download/controller.dart';
import 'package:ex_piliplus/pages/download/download_action_mixin.dart';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class DownloadDetailPage extends StatefulWidget {
  const DownloadDetailPage({
    super.key,
    required this.pageId,
    required this.title,
    required this.progress,
  });

  final String pageId;
  final String title;
  final ChangeNotifier progress;

  @override
  State<DownloadDetailPage> createState() => _DownloadDetailPageState();
}

class _DownloadDetailPageState extends State<DownloadDetailPage>
    with
        BaseMultiSelectMixin<BiliDownloadEntryInfo>,
        GridMixin,
        LibraryLayoutMixin<DownloadDetailPage>,
        BaseDownloadActionMixin<DownloadDetailPage, BiliDownloadEntryInfo>,
        CommonDownloadActionMixin<DownloadDetailPage> {
  @override
  String get libraryKey => 'downloadParts';

  StreamSubscription? _sub;
  final _downloadItems = RxList<BiliDownloadEntryInfo>();
  final _controller = Get.find<DownloadController>();

  @override
  RxList<BiliDownloadEntryInfo> get list => _downloadItems;
  @override
  RxList<BiliDownloadEntryInfo> get state => _downloadItems;

  @override
  final downloadService = Get.find<DownloadService>();

  @override
  BaseMultiSelectMixin<BiliDownloadEntryInfo> get multiSelectCtr => this;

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

  void _loadList() {
    List<BiliDownloadEntryInfo>? list;
    for (final season in _controller.seasons) {
      for (final page in season.pages) {
        if (page.pageId == widget.pageId) {
          list = page.entries..sort(downloadEntrySort);
        }
      }
    }
    if (list != null) {
      _downloadItems.value = list;
    } else {
      _downloadItems.clear();
    }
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
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: mobile && !enableMultiSelect
              ? LibraryAppBar(
                  title: Text(
                    widget.title,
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
                  actions: [
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        final l10n = context.l10n;
                        final futures = allChecked
                            .map(
                              (e) => downloadService.downloadDanmaku(
                                entry: e,
                                isUpdate: true,
                              ),
                            )
                            .toList();
                        handleSelect();
                        final res = await Future.wait(futures);
                        if (res.every((e) => e)) {
                          SmartDialog.showToast(l10n.commonUpdateSucceeded);
                        } else {
                          SmartDialog.showToast(l10n.commonUpdateFailed);
                        }
                      },
                      child: Text(
                        context.l10n.commonUpdate,
                        style: TextStyle(color: colorScheme.onSurface),
                      ),
                    ),
                  ],
                  child: AppBar(
                    leading: panel?.leading(context),
                    title: Text(widget.title),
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
                  if (_downloadItems.isNotEmpty) {
                    Widget buildItem(BuildContext context, int index) {
                      final entry = _downloadItems[index];
                      return DetailItem(
                        layout: mobileLayout,
                        entry: entry,
                        progress: widget.progress,
                        downloadService: downloadService,
                        showTitle: false,
                        onDelete: () async {
                          if (_downloadItems.length == 1) {
                            await _closeSub();
                            await downloadService.deletePage(
                              pageDirPath: entry.pageDirPath,
                            );
                            if (mounted) {
                              _back(panel);
                            }
                          } else {
                            downloadService.deleteDownload(
                              entry: entry,
                              removeList: true,
                            );
                          }
                          GStorage.watchProgress.delete(entry.cid.toString());
                        },
                        controller: this,
                      );
                    }

                    if (mobileLayout != null) {
                      return LibrarySliver(
                        layout: mobileLayout,
                        itemCount: _downloadItems.length,
                        itemBuilder: buildItem,
                      );
                    }
                    return SliverGrid.builder(
                      gridDelegate: panel == null
                          ? gridDelegate
                          : DesktopSidePanelScope.listGridDelegate,
                      itemBuilder: buildItem,
                      itemCount: _downloadItems.length,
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
    final panel = DesktopSidePanelScope.maybeOf(context);
    showConfirmDialog(
      actionType: ConfirmAction.delete,
      context: context,
      title: Text(context.l10n.downloadDeleteSelectedConfirm),
      onConfirm: () async {
        SmartDialog.showLoading();
        final allChecked = this.allChecked.toList();
        final isDeleteAll = allChecked.length == _downloadItems.length;
        await Future.wait([
          if (isDeleteAll) _closeSub(),
          GStorage.watchProgress.deleteAll(
            allChecked.map((e) => e.cid.toString()),
          ),
          for (final entry in allChecked)
            downloadService.deleteDownload(
              entry: entry,
              removeList: true,
              refresh: false,
            ),
        ]);
        downloadService.flagNotifier.refresh();
        if (isDeleteAll) {
          SmartDialog.dismiss();
          if (mounted) {
            _back(panel);
          }
        } else {
          if (enableMultiSelect.value) {
            rxCount.value = 0;
            enableMultiSelect.value = false;
          }
          SmartDialog.dismiss();
        }
      },
    );
  }

  void _back(DesktopSidePanelScope? panel) {
    if (panel == null) {
      Get.back();
    } else {
      // Deleting the last entry exits the now-empty detail even in selection.
      Navigator.of(context).pop();
    }
  }
}
