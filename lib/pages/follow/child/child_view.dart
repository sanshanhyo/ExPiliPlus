import 'dart:math';

import 'package:ex_piliplus/common/skeleton/msg_feed_top.dart';
import 'package:ex_piliplus/common/widgets/button/more_btn.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/follow_order_type.dart';
import 'package:ex_piliplus/models_new/follow/list.dart';
import 'package:ex_piliplus/pages/common/fab_mixin.dart';
import 'package:ex_piliplus/pages/follow/child/child_controller.dart';
import 'package:ex_piliplus/pages/follow/controller.dart';
import 'package:ex_piliplus/pages/follow/widgets/follow_item.dart';
import 'package:ex_piliplus/pages/follow_type/follow_same/view.dart';
import 'package:ex_piliplus/pages/share/view.dart' show UserModel;
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FollowChildPage extends StatefulWidget {
  const FollowChildPage({
    super.key,
    this.tag,
    this.controller,
    required this.mid,
    this.tagid,
    this.onSelect,
    this.useParentSort = false,
  });

  final String? tag;
  final FollowController? controller;
  final int mid;
  final int? tagid;
  final ValueChanged<UserModel>? onSelect;
  final bool useParentSort;

  @override
  State<FollowChildPage> createState() => _FollowChildPageState();
}

class _FollowChildPageState extends State<FollowChildPage>
    with
        AutomaticKeepAliveClientMixin,
        SingleTickerProviderStateMixin,
        BaseFabMixin,
        LazyFabMixin {
  late String _tag;
  late FollowChildController _followController;

  String get _newTag =>
      '${widget.tag ?? Utils.generateRandomString(8)}${widget.tagid}';

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    _tag = _newTag;
    _followController = Get.put(
      FollowChildController(
        widget.controller,
        widget.mid,
        widget.tagid,
        useParentSort: widget.useParentSort,
      ),
      tag: _tag,
    );
  }

  @override
  void didUpdateWidget(FollowChildPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tagid != widget.tagid) {
      final newTag = _newTag;
      if (Get.isRegistered<FollowChildController>(tag: newTag)) {
        _followController = Get.find<FollowChildController>(tag: newTag);
      } else {
        Get.delete<FollowChildController>(tag: _tag);
        _initController();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final inPanel = DesktopSidePanelScope.maybeOf(context) != null;
    final colorScheme = ColorScheme.of(context);
    final padding = MediaQuery.viewPaddingOf(context);
    Widget child = Padding(
      padding: EdgeInsets.only(left: padding.left, right: padding.right),
      child: refreshIndicator(
        onRefresh: _followController.onRefresh,
        child: CustomScrollView(
          controller: _followController.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (_followController.loadSameFollow)
              Obx(
                () => _buildSameFollowing(
                  colorScheme,
                  _followController.sameState.value,
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.only(
                bottom: padding.bottom + (inPanel ? 12 : 100),
              ),
              sliver: Obx(
                () => _buildBody(_followController.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
    if (inPanel) return child;
    if (widget.onSelect != null ||
        (widget.controller?.isOwner == true && widget.tagid == null)) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          fabAnimWrapper(child: child),
          Positioned(
            right: kFloatingActionButtonMargin + padding.right,
            bottom: 0,
            child: SlideTransition(
              position: fabAnimation,
              child: Padding(
                padding: .only(
                  bottom: kFloatingActionButtonMargin + padding.bottom,
                ),
                child: FloatingActionButton.extended(
                  onPressed: () => _followController
                    ..setOrderType(
                      _followController.orderType.value == FollowOrderType.def
                          ? FollowOrderType.attention
                          : FollowOrderType.def,
                    )
                    ..onReload(),
                  icon: const Icon(Icons.format_list_bulleted, size: 20),
                  label: Obx(
                    () => Text(
                      _followController.orderType.value.localizedTitle(
                        context.l10n,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return child;
  }

  Widget _buildBody(LoadingState<List<FollowItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => SliverList.builder(
        itemCount: 12,
        itemBuilder: (context, index) => const MsgFeedTopSkeleton(),
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverList.builder(
                itemCount: response.length,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    _followController.onLoadMore();
                  }
                  final item = response[index];
                  return FollowItem(
                    item: item,
                    isOwner: widget.controller?.isOwner,
                    onSelect: widget.onSelect,
                    afterMod: (attr) {
                      item.attribute = attr == 0 ? -1 : 0;
                      _followController.loadingState.refresh();
                    },
                  );
                },
              )
            : HttpError(onReload: _followController.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _followController.onReload,
      ),
    };
  }

  Widget _buildSameFollowing(
    ColorScheme colorScheme,
    LoadingState<List<FollowItemModel>?> state,
  ) {
    return switch (state) {
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: 16,
                        right: 16,
                        bottom: 6,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            context.l10n.followShared,
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          moreTextButton(
                            text: context.l10n.commonViewAll,
                            onTap: () => FollowSamePage.toFollowSamePage(
                              mid: _followController.mid,
                              name: widget.controller?.name.value,
                            ),
                            color: colorScheme.outline,
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: min(3, response.length),
                    itemBuilder: (_, index) =>
                        FollowItem(item: response[index]),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: 16,
                        top: 16,
                        bottom: 6,
                      ),
                      child: Text(
                        context.l10n.followAll,
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : const SliverToBoxAdapter(),
      _ => const SliverToBoxAdapter(),
    };
  }

  @override
  bool get wantKeepAlive =>
      widget.onSelect != null || widget.controller?.tabController != null;
}
