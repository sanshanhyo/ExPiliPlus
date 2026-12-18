import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/skeleton/video_reply.dart';
import 'package:ex_piliplus/common/sliver_single_child_delegate.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, MainListReply;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/common/fab_mixin.dart';
import 'package:ex_piliplus/pages/common/reply/reply_footer_mixin.dart';
import 'package:ex_piliplus/pages/common/reply/vote/reply_vote_item.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:ex_piliplus/pages/common/reply/desktop_reply_section.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class VideoReplyPanel extends StatefulWidget {
  const VideoReplyPanel({
    super.key,
    this.replyLevel = 1,
    required this.heroTag,
    required this.isNested,
    this.desktopSidebar = false,
  });

  final int replyLevel;
  final String heroTag;
  final bool isNested;
  final bool desktopSidebar;

  @override
  State<VideoReplyPanel> createState() => _VideoReplyPanelState();
}

class _VideoReplyPanelState extends State<VideoReplyPanel>
    with
        AutomaticKeepAliveClientMixin,
        SingleTickerProviderStateMixin,
        BaseFabMixin,
        FabMixin,
        ReplyFooterMixin<VideoReplyPanel, MainListReply>,
        DesktopReplySection<VideoReplyPanel> {
  @override
  late ColorScheme colorScheme;
  @override
  late VideoReplyController controller;

  String get heroTag => widget.heroTag;
  @override
  String get desktopVideoTag => heroTag;
  @override
  void openDesktopReplyDetail(ReplyInfo root, int? id) =>
      controller.replyReply(root, id);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    controller = Get.find<VideoReplyController>(tag: heroTag);
    if (controller.loadingState.value is Loading) {
      controller.queryData();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    controller.didChangeDependencies(context);
    colorScheme = ColorScheme.of(context);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scroll = CustomScrollView(
      controller: widget.isNested ? null : controller.scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      key: const PageStorageKey(_VideoReplyPanelState),
      slivers: [
        if (!widget.desktopSidebar)
          SliverFloatingHeaderWidget(
            backgroundColor: colorScheme.surface,
            child: Padding(
              padding: const .fromLTRB(12, 2.5, 6, 2.5),
              child: Obx(() {
                final sortType = controller.sortType.value;
                return Row(
                  mainAxisAlignment: .spaceBetween,
                  children: [
                    Text(
                      sortType.desc,
                      style: const TextStyle(fontSize: 13),
                    ),
                    TextButton.icon(
                      style: Style.buttonStyle,
                      onPressed: controller.queryBySort,
                      icon: Icon(
                        Icons.sort,
                        size: 16,
                        color: colorScheme.secondary,
                      ),
                      label: Text(
                        sortType.descShort,
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.secondary,
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        Obx(() => _buildBody(controller.loadingState.value)),
      ],
    );
    if (widget.desktopSidebar) {
      return Column(
        children: [
          DesktopReplyToolbar(controller: controller),
          Expanded(
            child: refreshIndicator(
              onRefresh: controller.onRefresh,
              isClampingScrollPhysics: false,
              child: scroll,
            ),
          ),
          desktopReplyComposer(),
        ],
      );
    }
    return fabAnimWrapper(
      child: refreshIndicator(
        onRefresh: controller.onRefresh,
        isClampingScrollPhysics: widget.isNested,
        child: ScaffoldLayout(
          body: scroll,
          fab: SlideTransition(
            position: fabAnimation,
            child: Padding(
              padding: .only(
                right: kFloatingActionButtonMargin,
                bottom: kFloatingActionButtonMargin + padding.bottom,
              ),
              child: FloatingActionButton(
                heroTag: null,
                onPressed: _openEditor,
                tooltip: context.l10n.replyPostComment,
                child: const Icon(Icons.reply),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openEditor() {
    feedBack();
    controller.onReply(
      null,
      oid: widget.desktopSidebar ? controller.oid : controller.videoCtr.aid,
      replyType: controller.replyType,
      mentionItem: controller.mentionItem,
    );
  }

  Widget _buildBody(LoadingState<List<ReplyInfo>?> loadingState) {
    switch (loadingState) {
      case Loading():
        return const SliverPrototypeExtentList(
          prototypeItem: VideoReplySkeleton(),
          delegate: SliverSingleChildDelegate(
            count: 5,
            child: VideoReplySkeleton(),
          ),
        );
      case Success(response: final original):
        final response = widget.desktopSidebar
            ? controller.desktopFilters.visible(original, controller.upMid)
            : original;
        final onlyUploader =
            widget.desktopSidebar &&
            controller.desktopFilters.onlyUploader.value;
        if (response != null && response.isNotEmpty) {
          var count = response.length + 1;
          final voteCard = controller.voteCard;
          final hasVote = voteCard != null;
          if (hasVote) {
            count++;
          }
          return SliverList.builder(
            findChildIndexCallback: widget.desktopSidebar
                ? (key) {
                    if (key is! ObjectKey) return null;
                    final index = response.indexWhere(
                      (item) => identical(item, key.value),
                    );
                    return index < 0 ? null : index + (hasVote ? 1 : 0);
                  }
                : null,
            itemBuilder: (context, index) {
              if (hasVote) {
                if (index == 0) {
                  return buildVoteCard(context, colorScheme, voteCard);
                } else {
                  index--;
                }
              }
              if (index == response.length) {
                if (onlyUploader && !controller.isEnd) {
                  return buildDesktopUploaderFooter(controller);
                }
                return buildFooter();
              } else {
                final item = response[index];
                if (widget.desktopSidebar) {
                  final thread = desktopThread(item);
                  return KeyedSubtree(
                    key: ObjectKey(item),
                    child: item.id == controller.targetRootRpId
                        ? controller.colorAnimWrapper(colorScheme, thread)
                        : thread,
                  );
                }
                final child = ReplyItemGrpc(
                  replyItem: item,
                  onCommentPlusOne: controller.onCommentPlusOne,
                  desktopLightbox: widget.desktopSidebar,
                  replyLevel: widget.replyLevel,
                  replyReply: controller.replyReply,
                  onReply: controller.onReply,
                  onDelete: (item, subIndex) =>
                      controller.onRemove(index, item, subIndex),
                  upMid: controller.upMid,
                  getTag: () => heroTag,
                  onCheckReply: controller.onCheckReply,
                  onToggleTop: (item) => controller.onToggleTop(
                    item,
                    index,
                    controller.videoCtr.aid,
                    controller.replyType,
                  ),
                );
                if (item.id == controller.targetRootRpId) {
                  return controller.colorAnimWrapper(
                    colorScheme,
                    child,
                  );
                }
                return child;
              }
            },
            itemCount: count,
          );
        }

        if (onlyUploader) {
          return SliverToBoxAdapter(
            child: buildDesktopUploaderFooter(controller),
          );
        }
        final child = emptyWidget();
        if (controller.voteCard case final voteCard?) {
          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: buildVoteCard(context, colorScheme, voteCard),
              ),
              child,
            ],
          );
        }
        return child;
      case Error(:final errMsg):
        return HttpError(
          errMsg: errMsg,
          onReload: controller.onReload,
        );
    }
  }
}
