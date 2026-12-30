import 'package:yuri/pages/common/reply/reply_composer_visibility.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_selection.dart';
import 'package:yuri/common/skeleton/video_reply.dart';
import 'package:yuri/common/sliver_single_child_delegate.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, MainListReply;
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/pages/common/reply/reply_footer_mixin.dart';
import 'package:yuri/pages/common/reply/vote/reply_vote_item.dart';
import 'package:yuri/pages/video/reply/controller.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:yuri/pages/common/reply/desktop_reply_section.dart';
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
        ReplyFooterMixin<VideoReplyPanel, MainListReply>,
        ReplyComposerVisibility<VideoReplyPanel>,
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
    final scroll = observeReplyScroll(
      CustomScrollView(
        controller: widget.isNested ? null : controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        key: const PageStorageKey(_VideoReplyPanelState),
        slivers: [
          Obx(() => _buildBody(controller.loadingState.value)),
        ],
      ),
    );
    if (widget.desktopSidebar) {
      return Column(
        children: [
          DesktopReplyToolbar(controller: controller),
          Expanded(
            child: refreshIndicator(
              onRefresh: controller.onRefresh,
              isClampingScrollPhysics: false,
              child: DesktopReplySelection(child: scroll),
            ),
          ),
          desktopReplyComposer(),
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Keep the editor reachable above a tall keyboard in landscape.
          final showToolbar = constraints.maxHeight >= 210;
          return Column(
            children: [
              if (showToolbar)
                DesktopReplyToolbar(controller: controller, mobile: true),
              Expanded(
                child: refreshIndicator(
                  onRefresh: controller.onRefresh,
                  isClampingScrollPhysics: widget.isNested,
                  child: scroll,
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight - (showToolbar ? 56 : 0),
                ),
                child: SingleChildScrollView(
                  primary: false,
                  reverse: true,
                  child: desktopReplyComposer(mobile: true),
                ),
              ),
            ],
          );
        },
      ),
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
        final response = controller.desktopFilters.visible(
          original,
          controller.upMid,
        );
        final onlyUploader = controller.desktopFilters.onlyUploader.value;
        if (response != null && response.isNotEmpty) {
          var count = response.length + 1;
          final voteCard = controller.voteCard;
          final hasVote = voteCard != null;
          if (hasVote) {
            count++;
          }
          return SliverList.builder(
            findChildIndexCallback: DesktopReplyKey.lookup(
              response,
              hasVote: hasVote,
            ),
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
                final thread = desktopThread(
                  item,
                  mobile: !widget.desktopSidebar,
                );
                return KeyedSubtree(
                  key: DesktopReplyKey(item, index),
                  child: item.id == controller.targetRootRpId
                      ? controller.colorAnimWrapper(colorScheme, thread)
                      : thread,
                );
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
