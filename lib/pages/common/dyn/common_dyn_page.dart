import 'package:yuri/pages/common/reply/reply_composer_visibility.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_selection.dart';
import 'package:yuri/pages/common/reply/desktop_reply_section.dart';
import 'package:yuri/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:yuri/common/skeleton/video_reply.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/custom_icon.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:yuri/common/widgets/view_safe_area.dart';
import 'package:yuri/common/sliver_single_child_delegate.dart';
import 'package:yuri/common/widgets/scaffold/mini_scaffold.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, MainListReply;
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/enum_with_label.dart';
import 'package:yuri/pages/common/dyn/common_dyn_controller.dart';
import 'package:yuri/pages/common/fab_mixin.dart';
import 'package:yuri/pages/common/reply/reply_footer_mixin.dart';
import 'package:yuri/pages/common/reply/vote/reply_vote_item.dart';
import 'package:yuri/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:yuri/pages/video/reply_reply/view.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/size_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/pages/article/widgets/sliver_list.dart';

import 'package:easy_debounce/easy_throttle.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

enum DynType implements EnumWithLabel {
  repost('转发'),
  reply('评论'),
  like('赞');

  @override
  final String label;
  const DynType(this.label);

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    .reply => l10n.feedComment,
    .repost => l10n.feedRepostFeed,
    .like => l10n.commonLike,
  };
}

mixin DynReplyLocateStateMixin<T extends StatefulWidget>
    on CommonDynPageMixin<T> {
  DynReplyLocateMixin get dynReplyLocateCtr =>
      controller as DynReplyLocateMixin;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    dynReplyLocateCtr.didChangeDependencies(context);
  }

  @override
  Widget buildReply(BuildContext context, int index, ReplyInfo item) {
    final child = super.buildReply(context, index, item);
    final controller = dynReplyLocateCtr;
    if (item.id == controller.targetRootRpId) {
      final targetSecondRpId = controller.targetSecondRpId;
      if (targetSecondRpId == null) {
        return controller.colorAnimWrapper(theme.colorScheme, child);
      } else {
        controller
          ..targetRootRpId = null
          ..targetSecondRpId = null;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => replyReply(context, item, targetSecondRpId),
        );
      }
    }
    return child;
  }
}

abstract class CommonDynPageState<T extends StatefulWidget> extends State<T>
    with
        SingleTickerProviderStateMixin<T>,
        BaseFabMixin,
        FabMixin,
        ReplyFooterMixin<T, MainListReply>,
        ReplyComposerVisibility<T>,
        DesktopReplySection<T>,
        CommonDynPageMixin<T> {}

abstract class CommonDynPageMultiState<T extends StatefulWidget>
    extends State<T>
    with
        TickerProviderStateMixin<T>,
        BaseFabMixin,
        FabMixin,
        ReplyFooterMixin<T, MainListReply>,
        ReplyComposerVisibility<T>,
        DesktopReplySection<T>,
        CommonDynPageMixin<T> {
  late final TabController tabController;

  @override
  void initState() {
    super.initState();
    tabController = AppTabController(
      length: DynType.values.length,
      initialIndex: DynType.reply.index,
      vsync: this,
    );
  }

  @override
  void dispose() {
    tabController.dispose();
    super.dispose();
  }
}

mixin CommonDynPageMixin<T extends StatefulWidget>
    on
        State<T>,
        TickerProvider,
        BaseFabMixin<T>,
        FabMixin<T>,
        ReplyFooterMixin<T, MainListReply>,
        DesktopReplySection<T> {
  @override
  CommonDynController get controller;
  bool get isArticle => false;

  bool get desktopReplies => controller.desktopReplies;

  @override
  void openDesktopReplyDetail(ReplyInfo root, int? id) =>
      throttleReplyReply(context, root, id);

  Widget desktopReplyHeader() => SliverPinnedHeader(
    backgroundColor: theme.colorScheme.surface,
    child: Obx(
      () => controller.desktopSubjectReady
          ? DesktopReplyToolbar(controller: controller)
          : const SizedBox.shrink(),
    ),
  );

  Widget withDesktopComposer(Widget child) => desktopReplies
      ? Column(
          children: [
            Expanded(
              child: observeReplyScroll(DesktopReplySelection(child: child)),
            ),
            desktopReplyComposer(),
          ],
        )
      : observeReplyScroll(child);

  bool get horizontalPreview => !isPortrait && controller.horizontalPreview;

  dynamic get arguments;

  late ThemeData theme;
  @override
  ColorScheme get colorScheme => theme.colorScheme;
  late bool isPortrait;
  late double maxWidth;
  late double maxHeight;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    theme = Theme.of(context);
    maxWidth = size.width;
    maxHeight = size.height;
    isPortrait = size.isPortrait;
  }

  @override
  bool onNotification(UserScrollNotification notification) {
    if (notification.metrics.axisDirection == .down) {
      return super.onNotification(notification);
    }
    return false;
  }

  Widget buildReplyHeader() {
    if (desktopReplies) return desktopReplyHeader();
    final secondary = theme.colorScheme.secondary;
    return SliverPinnedHeader(
      backgroundColor: theme.colorScheme.surface,
      child: Padding(
        padding: const .fromLTRB(12, 2.5, 6, 2.5),
        child: Row(
          mainAxisAlignment: .spaceBetween,
          children: [
            Obx(
              () {
                final count = controller.count.value;
                return Text(
                  context.l10n.replyCount(count == -1 ? 0 : count),
                );
              },
            ),
            TextButton.icon(
              style: Style.buttonStyle,
              onPressed: controller.queryBySort,
              icon: Icon(Icons.sort, size: 16, color: secondary),
              label: Obx(
                () => Text(
                  controller.sortType.value.localizedLabel(context.l10n),
                  style: TextStyle(fontSize: 13, color: secondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget replyList(LoadingState<List<ReplyInfo>?> loadingState) {
    switch (loadingState) {
      case Loading():
        return const SliverPrototypeExtentList(
          prototypeItem: VideoReplySkeleton(),
          delegate: SliverSingleChildDelegate(
            count: 12,
            child: VideoReplySkeleton(),
          ),
        );
      case Success(response: final original):
        final response = controller.inlineReplies
            ? controller.desktopFilters.visible(original, controller.upMid)
            : original;
        final onlyUploader =
            controller.inlineReplies &&
            controller.desktopFilters.onlyUploader.value;
        if (response != null && response.isNotEmpty) {
          var count = response.length + 1;
          final voteCard = controller.voteCard;
          final hasVote = voteCard != null;
          if (hasVote) {
            count++;
          }
          return ArticleSliverList.builder(
            itemCount: count,
            isArticle: isArticle,
            findChildIndexCallback: controller.inlineReplies
                ? DesktopReplyKey.lookup(response, hasVote: hasVote)
                : null,
            itemBuilder: (context, index) {
              if (hasVote) {
                if (index == 0) {
                  return buildVoteCard(context, theme.colorScheme, voteCard);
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
                final row = buildReply(context, index, item);
                return controller.inlineReplies
                    ? KeyedSubtree(
                        key: DesktopReplyKey(item, index),
                        child: row,
                      )
                    : row;
              }
            },
          );
        }

        final child = onlyUploader
            ? SliverToBoxAdapter(child: buildDesktopUploaderFooter(controller))
            : emptyWidget();
        if (controller.voteCard case final voteCard?) {
          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: buildVoteCard(context, theme.colorScheme, voteCard),
              ),
              child,
            ],
          );
        }
        return child;
      case Error(:final errMsg):
        return httpError(
          errMsg: errMsg,
          onReload: controller.onReload,
        );
    }
  }

  Widget buildReply(BuildContext context, int index, ReplyInfo item) {
    if (controller.inlineReplies) {
      return desktopThread(item, mobile: !desktopReplies);
    }
    return ReplyItemGrpc(
      replyItem: item,
      replyLevel: 1,
      replyReply: (item, id) => throttleReplyReply(context, item, id),
      onReply: controller.onReply,
      onDelete: (item, subIndex) => controller.onRemove(index, item, subIndex),
      upMid: controller.upMid,
      onViewImage: hideFab,
      onCheckReply: controller.onCheckReply,
      onToggleTop: (item) => controller.onToggleTop(
        item,
        index,
        controller.oid,
        controller.replyType,
      ),
    );
  }

  Widget httpError({String? errMsg, VoidCallback? onReload}) {
    return HttpError(
      scene: GlassScene.dynamicFeed,
      errMsg: errMsg,
      onReload: controller.onReload,
    );
  }

  void throttleReplyReply(BuildContext context, ReplyInfo replyItem, int? id) {
    EasyThrottle.throttle(
      'replyReply',
      const Duration(milliseconds: 500),
      () => replyReply(context, replyItem, id),
    );
  }

  void replyReply(BuildContext context, ReplyInfo replyItem, int? id) {
    Widget replyReplyPage({bool showBackBtn = true}) {
      final child = ViewSafeArea(
        left: showBackBtn,
        right: showBackBtn,
        child: VideoReplyReplyPanel(
          enableSlide: false,
          id: id,
          oid: replyItem.oid.toInt(),
          rpid: replyItem.id.toInt(),
          isVideoDetail: desktopReplies || !showBackBtn,
          onDesktopBack: desktopReplies ? Get.back : null,
          replyType: controller.replyType,
          firstFloor: replyItem,
          upMid: controller.upMid,
        ),
      );
      if (showBackBtn && !desktopReplies) {
        return Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            title: Text(context.l10n.replyDetails),
            shape: Border(
              bottom: BorderSide(
                color: theme.colorScheme.outline.withValues(alpha: 0.1),
              ),
            ),
          ),
          body: child,
        );
      }
      return desktopReplies && showBackBtn ? Scaffold(body: child) : child;
    }

    if (!isPortrait) {
      final scaffoldState = MiniScaffold.maybeOf(context);
      if (scaffoldState != null) {
        hideFab();
        scaffoldState.showBottomSheet(
          constraints: const BoxConstraints(),
          (context) => replyReplyPage(showBackBtn: false),
        );
        return;
      }
    }

    MobilePageRoute.openBuilder<void>(
      replyReplyPage,
      routeName: 'dynamicDetail-Copy',
      arguments: arguments,
    );
  }

  Widget ratioWidget(double maxWidth) => IconButton(
    tooltip: context.l10n.playerAspectRatio,
    onPressed: () => showGlassDialog(
      context: context,
      builder: (context) => Align(
        alignment: Alignment.topRight,
        child: Container(
          margin: const EdgeInsets.only(top: 56, right: 16),
          width: maxWidth / 4,
          height: 32,
          child: Builder(
            builder: (context) => Slider(
              min: 1,
              max: 100,
              value: controller.ratio.first,
              onChanged: (value) {
                if (value >= 10 && value <= 90) {
                  value = value.toPrecision(2);
                  controller.ratio
                    ..[0] = value
                    ..[1] = 100 - value;

                  (context as Element).markNeedsBuild();
                  setState(() {});
                }
              },
              onChangeEnd: (_) => GStorage.setting.put(
                SettingBoxKey.dynamicDetailRatio,
                controller.ratio,
              ),
            ),
          ),
        ),
      ),
    ),
    icon: const Icon(CustomIcons.splitscreen_rotate_90, size: 19),
  );

  FloatingActionButtonLocation get floatingActionButtonLocation =>
      controller.showDynActionBar
      ? const ActionBarLocation()
      : const NoBottomPaddingFabLocation();

  Widget get fabButton => Padding(
    padding: .only(bottom: padding.bottom + kFloatingActionButtonMargin),
    child: replyButton,
  );

  Widget get replyButton => FloatingActionButton(
    heroTag: null,
    onPressed: () {
      try {
        feedBack();
        controller.onReply(
          null,
          oid: controller.oid,
          replyType: controller.replyType,
          mentionItem: controller.mentionItem,
        );
      } catch (_) {}
    },
    tooltip: context.l10n.feedComment,
    child: const Icon(Icons.reply),
  );
}
