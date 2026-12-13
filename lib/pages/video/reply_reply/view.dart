import 'dart:async' show StreamSubscription;

import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/skeleton/video_reply.dart';
import 'package:ex_piliplus/common/sliver_single_child_delegate.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:ex_piliplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:ex_piliplus/common/widgets/simple_colored_box.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/common/reply/reply_footer_mixin.dart';
import 'package:ex_piliplus/pages/common/slide/common_slide_page.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_composer.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/pages/video/reply_reply/controller.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/extension/widget_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart' show BoxEvent;
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class VideoReplyReplyPanel extends CommonSlidePage {
  const VideoReplyReplyPanel({
    super.key,
    super.enableSlide,
    this.id,
    required this.oid,
    required this.rpid,
    this.dialog,
    this.firstFloor,
    required this.isVideoDetail,
    required this.replyType,
    this.isNested = false,
    this.upMid,
    this.onDesktopBack,
    this.onDesktopConversation,
    this.onDesktopReplyPublished,
    this.videoHeroTag,
  });
  final int? id;
  final int oid;
  final int rpid;
  final int? dialog;
  final ReplyInfo? firstFloor;
  final bool isVideoDetail;
  final int replyType;
  final bool isNested;
  final Int64? upMid;
  final VoidCallback? onDesktopBack;
  final ValueChanged<ReplyInfo>? onDesktopConversation;
  final ValueChanged<ReplyInfo>? onDesktopReplyPublished;
  final String? videoHeroTag;

  static Future<void>? toReply({
    required int oid,
    required int rootId,
    int? rpId,
    required int type,
    Uri? uri,
  }) {
    return Get.to(
      arguments: {
        'oid': oid,
        'rpid': rootId,
        'id': ?rpId,
        'type': type,
        'enterUri': ?uri?.toString(), // save panel
      },
      () => SimpleScaffold(
        appBar: AppBar(
          title: Text(Get.context!.l10n.replyDetails),
          actions: [
            IconButton(
              tooltip: Get.context!.l10n.commonGoTo,
              onPressed: uri == null
                  ? null
                  : () => PiliScheme.routePush(uri, businessId: type),
              icon: const Icon(Icons.open_in_browser),
            ),
          ],
        ),
        body: ViewSafeArea(
          child: VideoReplyReplyPanel(
            enableSlide: false,
            oid: oid,
            rpid: rootId,
            isVideoDetail: false,
            replyType: type,
            firstFloor: null,
            id: rpId,
          ),
        ).constraintWidth(),
      ),
    );
  }

  @override
  State<VideoReplyReplyPanel> createState() => _VideoReplyReplyPanelState();
}

class _VideoReplyReplyPanelState extends State<VideoReplyReplyPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin, ReplyFooterMixin {
  @override
  late final VideoReplyReplyController controller;
  late final _tag = Utils.makeHeroTag('${widget.rpid}${widget.dialog}');
  @override
  ColorScheme get colorScheme => theme.colorScheme;
  late final bool isDialogue = widget.dialog != null;
  StreamSubscription<BoxEvent>? _visibilitySubscription;
  bool get _desktop => widget.onDesktopBack != null;
  late final _desktopComposerFocus = FocusNode();
  ReplyInfo? _desktopReplyTarget;
  ValueGetter<String>? get _videoTag =>
      widget.videoHeroTag == null ? null : () => widget.videoHeroTag!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrollSontroller = PrimaryScrollController.of(context);
    controller
      ..didChangeDependencies(context)
      ..nestedController = scrollSontroller is ExtendedNestedScrollController
          ? scrollSontroller
          : null;
  }

  @override
  void initState() {
    super.initState();
    controller = Get.put(
      VideoReplyReplyController(
        hasRoot: widget.firstFloor != null,
        id: widget.id,
        oid: widget.oid,
        rpid: widget.rpid,
        dialog: widget.dialog,
        replyType: widget.replyType,
      ),
      tag: _tag,
    );
    if (!isDialogue) {
      _visibilitySubscription = GStorage.setting
          .watch()
          .where(
            (event) =>
                event.key == SettingBoxKey.showReplyThreadButton ||
                event.key == SettingBoxKey.showReplyLoadProgress,
          )
          .listen((_) {
            if (!mounted) return;
            setState(() {
              if (!Pref.showReplyThreadButton) {
                controller.showReplyTree = false;
              }
            });
          });
    }
  }

  @override
  void dispose() {
    _visibilitySubscription?.cancel();
    Get.delete<VideoReplyReplyController>(tag: _tag);
    if (_desktop) _desktopComposerFocus.dispose();
    super.dispose();
  }

  @override
  Widget buildPage() {
    Widget child() => enableSlide ? slideList() : buildList();
    return SimpleColoredBox(
      color: theme.canvasColor,
      child: MiniScaffold(
        body: widget.isVideoDetail
            ? Column(
                children: [
                  Container(
                    height: 45,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 1,
                          color: theme.dividerColor.withValues(alpha: 0.1),
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.only(left: 12, right: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          isDialogue
                              ? context.l10n.replyConversation
                              : context.l10n.replyDetails,
                        ),
                        IconButton(
                          tooltip: _desktop
                              ? context.l10n.commonBack
                              : context.l10n.commonClose,
                          icon: Icon(
                            _desktop ? Icons.arrow_back : Icons.close,
                            size: 20,
                          ),
                          onPressed: widget.onDesktopBack ?? Get.back,
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: child()),
                  if (_desktop) _buildDesktopComposer(),
                ],
              )
            : child(),
      ),
    );
  }

  ReplyInfo? get firstFloor => widget.firstFloor ?? controller.firstFloor.value;

  void _desktopReplyTo(ReplyInfo item) {
    setState(() => _desktopReplyTarget = item);
    _desktopComposerFocus.requestFocus();
  }

  Widget _buildDesktopComposer() => Obx(() {
    final state = controller.loadingState.value;
    final root = firstFloor;
    final target = _desktopReplyTarget;
    final control = controller.subjectControl;
    return DesktopReplyComposer(
      focusNode: _desktopComposerFocus,
      enabled: state.isSuccess && control?.inputDisable != true,
      replyTo: target == null
          ? null
          : '${context.l10n.commonReply} @${target.member.name}',
      hint: control?.rootText.isNotEmpty == true ? control!.rootText : null,
      onCancelReply: target == null
          ? null
          : () => setState(() => _desktopReplyTarget = null),
      onOpenEditor: () {
        final item = target ?? root ?? state.dataOrNull?.firstOrNull;
        if (item == null) return;
        final index = state.dataOrNull?.indexOf(item) ?? -1;
        if (index != -1 || item.root == item.id) {
          controller.onReply(item, index: index);
        }
      },
      onSend: (message) => postDesktopReply(
        context,
        controller: controller,
        message: message,
        root: widget.rpid,
        parent: target?.id.toInt() ?? widget.rpid,
        onPublished: (reply) {
          controller.addDesktopReply(reply, target: target);
          if (reply != null) widget.onDesktopReplyPublished?.call(reply);
        },
      ),
    );
  });

  ScrollController get scrollController =>
      controller.nestedController ?? controller.scrollController;

  @override
  Widget buildList() {
    return refreshIndicator(
      onRefresh: controller.onRefresh,
      isClampingScrollPhysics: widget.isNested,
      child: CustomScrollView(
        key: ValueKey(scrollController.hashCode),
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (!isDialogue) ...[
            if ((widget.firstFloor ?? controller.firstFloor.value)
                case final firstFloor?)
              _header(firstFloor)
            else
              Obx(() {
                final firstFloor = controller.firstFloor.value;
                if (firstFloor == null) {
                  return const SliverToBoxAdapter();
                }
                return _header(firstFloor);
              }),
            _sortWidget(theme.colorScheme),
          ],
          Obx(
            () => _buildBody(controller.loadingState.value),
          ),
        ],
      ),
    );
  }

  Widget _header(ReplyInfo firstFloor) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: ReplyItemGrpc(
            replyItem: firstFloor,
            onCommentPlusOne: controller.onCommentPlusOne,
            replyLevel: 2,
            needDivider: false,
            onReply: _desktop
                ? _desktopReplyTo
                : (replyItem) => controller.onReply(replyItem, index: -1),
            upMid: widget.upMid ?? controller.upMid,
            onCheckReply: controller.onCheckReply,
            getTag: _videoTag,
            desktopLightbox: _desktop,
          ),
        ),
        SliverToBoxAdapter(
          child: Divider(
            height: 20,
            color: theme.dividerColor.withValues(alpha: 0.1),
            thickness: 6,
          ),
        ),
      ],
    );
  }

  Widget _sortWidget(ColorScheme colorScheme) {
    return SliverPinnedHeader(
      backgroundColor: colorScheme.surface,
      child: Padding(
        padding: const .fromLTRB(12, 2.5, 6, 2.5),
        child: Row(
          spacing: 6,
          children: [
            Obx(
              () {
                final count = controller.count.value;
                return count != -1
                    ? Text(
                        context.l10n.replyRelatedCount(
                          NumUtils.numFormat(count),
                        ),
                        style: const TextStyle(fontSize: 13),
                      )
                    : const SizedBox.shrink();
              },
            ),
            if (Pref.showReplyThreadButton)
              IconButton(
                visualDensity: .compact,
                onPressed: () {
                  if (controller.replyTree.rawValue != null) {
                    controller
                      ..showReplyTree = !controller.showReplyTree
                      ..replyTree.refresh();
                    return;
                  }

                  if (controller.isEnd && controller.foldCard == null) {
                    controller.buildTree();
                  } else if (controller.inFetchReply) {
                    SmartDialog.showToast(context.l10n.replyFetching);
                  } else {
                    if (controller.foldCard != null) {
                      controller.nextReplyRound();
                      return;
                    }
                    final count = controller.count.rawValue;
                    if (count != -1) {
                      final total = (count / 20).ceil();
                      final remain = total - (controller.page - 1);
                      if (remain < 5) {
                        controller.nextReplyRound();
                        return;
                      }
                    }
                    showConfirmDialog(
                      context: context,
                      title: Text(context.l10n.replyLoadThreadedConfirm),
                      content: Text(context.l10n.replyLoadThreadedWarning),
                      onConfirm: controller.nextReplyRound,
                    );
                  }
                },
                icon: const Icon(
                  Icons.view_comfortable_outlined,
                  size: 22,
                ),
                color: colorScheme.outline,
                tooltip: context.l10n.replyThreadedDisplay,
              ),
            if (Pref.showReplyLoadProgress)
              Expanded(
                child: Obx(
                  () => LinearProgressIndicator(
                    // ignore: deprecated_member_use
                    year2023: true,
                    borderRadius: const .all(.circular(4)),
                    value: controller.progress.value,
                    stopIndicatorColor: Colors.transparent,
                  ),
                ),
              )
            else
              const Spacer(),
            TextButton.icon(
              style: Style.buttonStyle,
              onPressed: controller.queryBySort,
              icon: Icon(Icons.sort, size: 16, color: colorScheme.secondary),
              label: Obx(
                () => Text(
                  controller.sortType.value.label,
                  style: TextStyle(fontSize: 13, color: colorScheme.secondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(LoadingState<List<ReplyInfo>?> loadingState) {
    final jumpIndex = controller.index.value;
    switch (loadingState) {
      case Loading():
        return const SliverPrototypeExtentList(
          prototypeItem: VideoReplySkeleton(),
          delegate: SliverSingleChildDelegate(
            count: 8,
            child: VideoReplySkeleton(),
          ),
        );
      case Success(:final response!):
        if (controller.replyTree.value case final tree?
            when Pref.showReplyThreadButton && controller.showReplyTree) {
          return SuperSliverList.builder(
            listController: controller.listController,
            itemCount: tree.length + 1,
            itemBuilder: (context, index) {
              if (index == tree.length) {
                return buildEndItem();
              }

              final node = tree[index];
              final child = ReplyItemGrpc(
                replyItem: node.reply,
                onCommentPlusOne: controller.onCommentPlusOne,
                replyLevel: 2,
                upMid: controller.upMid,
                onCheckReply: controller.onCheckReply,
                needDivider: false,
                depth: node.depth,
                reason: node.reason,
                onReply: _desktop
                    ? _desktopReplyTo
                    : (reply) => controller.onReplyByTreeNode(index, reply),
                onDelete: (reply, _) =>
                    controller.onRemoveByTreeNode(index, reply),
                collapsed: node.collapsed,
                toggleCollapse: node.isLeaf
                    ? null
                    : () => controller.toggleCollapseTree(index),
                onScrollLeft: node.depth > 0
                    ? () => controller.setIndexByTreeNode(index, node.parent)
                    : null,
                getTag: _videoTag,
                desktopLightbox: _desktop,
              );
              if (jumpIndex == index) {
                return controller.colorAnimWrapper(colorScheme, child);
              }
              return child;
            },
          );
        } else {
          return SuperSliverList.builder(
            listController: controller.listController,
            itemBuilder: (context, index) {
              if (index == response.length) {
                return buildFooter();
              }

              final child = _replyItem(context, response[index], index);
              if (jumpIndex == index) {
                return controller.colorAnimWrapper(theme.colorScheme, child);
              }
              return child;
            },
            itemCount: response.length + 1,
          );
        }
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: controller.onReload,
        );
    }
  }

  Widget _replyItem(BuildContext context, ReplyInfo replyItem, int index) {
    return ReplyItemGrpc(
      replyItem: replyItem,
      onCommentPlusOne: controller.onCommentPlusOne,
      replyLevel: isDialogue ? 3 : 2,
      onReply: _desktop
          ? _desktopReplyTo
          : (replyItem) => controller.onReply(replyItem, index: index),
      onDelete: (item, subIndex) => controller.onRemove(index, item, subIndex),
      upMid: controller.upMid,
      dialogueCallback: isDialogue
          ? _onJumpToParent
          : (replyItem) => _showDialogue(context, replyItem),
      getReplyChain: () => controller.getParentChain(index, firstFloor),
      onCheckReply: controller.onCheckReply,
      getTag: _videoTag,
      desktopLightbox: _desktop,
    );
  }

  void _onJumpToParent(ReplyInfo replyItem) {
    if (!controller.setIndexById(replyItem.parent)) {
      SmartDialog.showToast(context.l10n.replyMayHaveBeenDeleted);
    }
  }

  void _showDialogue(BuildContext context, ReplyInfo replyItem) {
    if (widget.onDesktopConversation case final open?) {
      open(replyItem);
      return;
    }
    MiniScaffold.of(context).showBottomSheet(
      constraints: const BoxConstraints(),
      (context) => VideoReplyReplyPanel(
        oid: replyItem.oid.toInt(),
        rpid: replyItem.root.toInt(),
        dialog: replyItem.dialog.toInt(),
        replyType: widget.replyType,
        isVideoDetail: true,
        isNested: widget.isNested,
      ),
    );
  }
}
