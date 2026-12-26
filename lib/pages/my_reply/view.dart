import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:typed_data';

import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/pages/my_reply/mobile_record.dart';
import 'package:ex_piliplus/utils/reply_visibility.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/dialog/export_import.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/models/common/setting_type.dart';
import 'package:ex_piliplus/pages/article/view.dart';
import 'package:ex_piliplus/pages/setting/common_setting.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/pages/video/reply_reply/view.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/reply_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/waterfall.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:get/get.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:material_ui/material_ui.dart';

class MyReply extends StatefulWidget {
  const MyReply({super.key});

  @override
  State<MyReply> createState() => _MyReplyState();

  static Map<String, Uint8List> json2ReplyProto(List<dynamic> list) => {
    for (var e in list)
      e['id'].toString(): (ReplyInfo.create()..mergeFromProto3Json(e))
          .writeToBuffer(),
  };
}

class _MyReplyState extends State<MyReply> with DynMixin {
  final List<ReplyInfo> _replies = <ReplyInfo>[];

  @override
  void initState() {
    super.initState();
    if (GStorage.reply != null) _initReply();
  }

  void _initReply() {
    _replies
      ..assignAll(GStorage.reply!.values.map(ReplyInfo.fromBuffer))
      ..sort((a, b) => b.ctime.compareTo(a.ctime)); // rpid not aligned;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final panel = DesktopSidePanelScope.maybeOf(context);
    final title = panel == null
        ? l10n.myCommentsTitle
        : l10n.mineCommentHistory;
    final closeButton = panel?.leading(context);
    if (GStorage.reply == null) {
      return Scaffold(
        appBar: PlatformUtils.isMobile
            ? LibraryAppBar(title: Text(title))
            : AppBar(
                title: DesktopPanelTitle('/myReply', child: Text(title)),
                automaticallyImplyLeading: panel == null,
                actions: [?closeButton],
              ),
        body: SingleChildScrollView(
          child: HttpError(
            isSliver: false,
            errMsg: '${l10n.settingsSaveComments} ${l10n.commonDisabled}',
            btnText: l10n.settingsTitle,
            onReload: () => PlatformUtils.isDesktop
                ? Get.toNamed<void>('/setting?category=comments')
                : Get.to<void>(
                    () => const CommonSetting(
                      settingType: SettingType.replySetting,
                    ),
                  ),
          ),
        ),
      );
    }
    if (PlatformUtils.isMobile) {
      return MobileReplyRecords(
        records: _replies,
        onOpen: (item) => _replyReply(item, null),
        onSource: (item) => _replyReply(item, null, locate: false),
        onCheck: _onCheckReply,
        onDelete: (item) {
          if (!mounted) return;
          if (GStorage.reply?.containsKey(item.id.toString()) == false) {
            ReplyVisibilityStore.forget([item]);
          }
          setState(() => _replies.removeWhere((r) => r.id == item.id));
        },
        onRefresh: () => setState(_initReply),
        onImport: _showImportDialog,
        onExport: _showExportDialog,
        onClear: kDebugMode
            ? () => showConfirmDialog(
                context: context,
                title: Text(l10n.replyHistoryClearConfirm),
                actionType: .clear,
                onConfirm: () {
                  ReplyVisibilityStore.forget(_replies);
                  GStorage.reply!.clear();
                  setState(_replies.clear);
                },
              )
            : null,
      );
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: DesktopPanelTitle('/myReply', child: Text(title)),
        automaticallyImplyLeading: panel == null,
        actions: [
          if (kDebugMode) ...[
            IconButton(
              tooltip: 'Clear',
              onPressed: () => showConfirmDialog(
                context: context,
                title: const Text('Clear Local Storage?'),
                onConfirm: () {
                  GStorage.reply!.clear();
                  _replies.clear();
                  setState(() {});
                },
              ),
              icon: const Icon(Icons.clear_all),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: () => setState(_initReply),
              icon: const Icon(Icons.refresh),
            ),
          ],
          IconButton(
            tooltip: context.l10n.commonExport,
            onPressed: _showExportDialog,
            icon: const Icon(Icons.file_upload_outlined),
          ),
          IconButton(
            tooltip: context.l10n.commonImport,
            onPressed: _showImportDialog,
            icon: const Icon(Icons.file_download_outlined),
          ),
          ?closeButton,
          const SizedBox(width: 6),
        ],
      ),
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          _replies.isNotEmpty
              ? ViewSliverSafeArea(
                  sliver: SliverMasonryGrid(
                    crossAxisSpacing: 4,
                    gridDelegate: panel == null
                        ? dynGridDelegate
                        : const SliverSimpleGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 1,
                          ),
                    delegate: SliverChildBuilderDelegate(
                      childCount: _replies.length,
                      (context, index) => ReplyItemGrpc(
                        replyLevel: 0,
                        needDivider: false,
                        replyItem: _replies[index],
                        replyReply: _replyReply,
                        onDelete: (_, _) => _onDelete(index),
                        onCheckReply: _onCheckReply,
                      ),
                    ),
                  ),
                )
              : const HttpError(),
        ],
      ),
    );
  }

  void _replyReply(ReplyInfo replyInfo, int? rpid, {bool locate = true}) {
    int? rootRpId, secondRpId;
    final id = replyInfo.id.toInt();
    if (!replyInfo.root.isZero) {
      rootRpId = replyInfo.root.toInt();
      secondRpId = id;
    } else {
      rootRpId = id;
    }
    final type = replyInfo.type.toInt();
    switch (type) {
      case 1:
        PiliScheme.videoPush(
          replyInfo.oid.toInt(),
          null,
          rootRpId: locate ? rootRpId : null,
          secondRpId: locate ? secondRpId : null,
        );
      case 12:
        ArticlePage.toArticlePage(
          id: replyInfo.oid.toString(),
          type: .read,
          rootRpId: locate ? rootRpId : null,
          secondRpId: locate ? secondRpId : null,
        );
      case _:
        if (BiliUtils.isDynOrArticle(type)) {
          PageUtils.pushDynFromId(
            rid: replyInfo.oid.toString(),
            type: type,
            rootRpId: locate ? rootRpId : null,
            secondRpId: locate ? secondRpId : null,
          );
        } else {
          // TODO:
          VideoReplyReplyPanel.toReply(
            oid: replyInfo.oid.toInt(),
            rootId: rootRpId,
            rpId: secondRpId,
            type: type,
          );
        }
    }
  }

  void _onDelete(int index) {
    _replies.removeAt(index);
    setState(() {});
  }

  void _onCheckReply(ReplyInfo replyInfo) {
    final oid = replyInfo.oid.toInt();
    ReplyUtils.onCheckReply(
      replyInfo: replyInfo,
      biliSendCommAntifraud: Pref.biliSendCommAntifraud,
      sourceId: switch (replyInfo.type.toInt()) {
        1 => IdUtils.av2bv(oid),
        _ => oid.toString(),
      },
      isManual: true,
    );
  }

  String _onExport() {
    return Utils.jsonEncoder.convert(
      _replies.map((e) => e.toProto3Json()).toList(),
    );
  }

  void _showExportDialog() {
    const style = TextStyle(fontSize: 14);
    showGlassDialog(
      context: context,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 12),
        children: [
          ListTile(
            dense: true,
            title: Text(context.l10n.exportToClipboard, style: style),
            onTap: () {
              Get.back();
              exportToClipBoard(onExport: _onExport);
            },
          ),
          ListTile(
            dense: true,
            title: Text(context.l10n.exportToLocalFile, style: style),
            onTap: () {
              Get.back();
              exportToLocalFile(
                onExport: _onExport,
                localFileName: () => 'reply',
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _onImport(List<dynamic> list) async {
    await GStorage.reply!.putAll(MyReply.json2ReplyProto(list));
    if (mounted) {
      _initReply();
      setState(() {});
    }
  }

  void _showImportDialog() {
    const style = TextStyle(fontSize: 14);
    showGlassDialog(
      context: context,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 12),
        children: [
          ListTile(
            dense: true,
            title: Text(context.l10n.importFromClipboard, style: style),
            onTap: () {
              Get.back();
              importFromClipBoard<List<dynamic>>(
                context,
                title: context.l10n.feedComment,
                onExport: _onExport,
                onImport: _onImport,
                showConfirmDialog: false,
              );
            },
          ),
          ListTile(
            dense: true,
            title: Text(context.l10n.importFromLocalFile, style: style),
            onTap: () {
              Get.back();
              importFromLocalFile<List<dynamic>>(context, onImport: _onImport);
            },
          ),
        ],
      ),
    );
  }
}
