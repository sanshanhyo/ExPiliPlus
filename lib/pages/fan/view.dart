import 'package:ex_piliplus/common/widgets/glass_motion.dart';

import 'dart:async';

import 'package:ex_piliplus/common/skeleton/msg_feed_top.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/follow/list.dart';
import 'package:ex_piliplus/pages/fan/controller.dart';
import 'package:ex_piliplus/pages/follow_type/view.dart';
import 'package:ex_piliplus/pages/follow_type/widgets/item.dart';
import 'package:ex_piliplus/pages/share/view.dart' show UserModel;
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/parse_int.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FansPage extends StatefulWidget {
  const FansPage({
    super.key,
    this.showName = true,
    this.onSelect,
    this.mid,
  });

  final bool showName;
  final ValueChanged<UserModel>? onSelect;
  final int? mid;

  @override
  State<FansPage> createState() => _FansPageState();

  static void toFansPage({
    dynamic mid,
    String? name,
    int? following,
    int? followers,
  }) {
    if (mid == null) {
      return;
    }
    Get.toNamed(
      '/fan',
      arguments: {
        'mid': safeToInt(mid),
        'name': name,
        'following': ?following,
        'followers': ?followers,
      },
    );
  }
}

class _FansPageState extends FollowTypePageState<FansPage> {
  @override
  late final FansController controller;
  late final flag = widget.onSelect == null && controller.isOwner;
  bool _panelFilterOpen = false;
  String _panelKeyword = '';
  double _unfilteredOffset = 0;
  bool _loadingMore = false;
  bool _retryMore = false;

  @override
  void initState() {
    super.initState();
    controller = Get.put(
      FansController(widget.showName, targetMid: widget.mid),
      tag: widget.mid == null
          ? (Get.arguments?['mid']?.toString() ?? Utils.generateRandomString(8))
          : 'fans-panel-${Utils.generateRandomString(8)}',
    );
  }

  @override
  PreferredSizeWidget? get appBar => widget.showName
      ? AppBar(
          title: controller.isOwner
              ? Text(context.l10n.mineFollowers)
              : Obx(() {
                  final name = controller.name.value;
                  if (name != null) {
                    return Text(context.l10n.followUserFollowers(name));
                  }
                  return const SizedBox.shrink();
                }),
        )
      : null;

  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    if (panel == null) return super.build(context);

    final l10n = context.l10n;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: DesktopPanelTitle(
          '/fan',
          arguments: () => {'mid': widget.mid},
          child: controller.isOwner
              ? Text(l10n.mineFollowers)
              : Obx(
                  () => Text(
                    l10n.followUserFollowers(controller.name.value ?? ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
        ),
        actions: [
          IconButton(
            onPressed: () {
              if (_panelFilterOpen) _updatePanelKeyword('');
              setState(() => _panelFilterOpen = !_panelFilterOpen);
            },
            icon: Icon(_panelFilterOpen ? Icons.filter_list_off : Icons.search),
            tooltip: l10n.searchFilter,
          ),
          IconButton(
            onPressed: _refreshPanel,
            icon: const Icon(Icons.refresh),
            tooltip: l10n.commonRefresh,
          ),
          panel.leading(context),
        ],
      ),
      body: Column(
        children: [
          if (_panelFilterOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                autofocus: true,
                onChanged: _updatePanelKeyword,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search),
                  hintText: switch (l10n.localeName) {
                    'zh_Hant' => '篩選已載入的粉絲',
                    'zh' => '筛选已加载的粉丝',
                    _ => 'Filter loaded followers',
                  },
                ),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: refreshIndicator(
              onRefresh: _refreshPanel,
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: (notification) {
                  if (notification.depth == 0 &&
                      notification.metrics.extentAfter < 200 &&
                      _panelKeyword.isEmpty &&
                      !_retryMore) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _panelKeyword.isEmpty) {
                        unawaited(_loadMore());
                      }
                    });
                  }
                  return false;
                },
                child: CustomScrollView(
                  controller: controller.scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    Obx(() => _panelList(controller.loadingState.value)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshPanel() async {
    if (controller.isLoading || _loadingMore) return;
    if (_retryMore) setState(() => _retryMore = false);
    await controller.onRefresh();
  }

  Future<void> _loadMore() async {
    if (controller.isLoading || _loadingMore || controller.isEnd) return;
    final page = controller.page;
    setState(() => _loadingMore = true);
    try {
      await controller.onLoadMore();
    } catch (_) {
      controller.isLoading = false;
    } finally {
      if (mounted) {
        setState(() {
          _loadingMore = false;
          _retryMore = !controller.isEnd && controller.page == page;
        });
      }
    }
  }

  void _updatePanelKeyword(String value) {
    final keyword = value.trim().toLowerCase();
    if (keyword == _panelKeyword) return;
    final scroll = controller.scrollController;
    if (_panelKeyword.isEmpty && scroll.hasClients) {
      _unfilteredOffset = scroll.offset;
    }
    setState(() => _panelKeyword = keyword);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        final offset = _panelKeyword.isEmpty ? _unfilteredOffset : 0.0;
        scroll.jumpTo(offset.clamp(0.0, scroll.position.maxScrollExtent));
      }
    });
  }

  Widget _panelList(LoadingState<List<FollowItemModel>?> state) {
    final l10n = context.l10n;
    return switch (state) {
      Loading() => SliverList.builder(
        itemCount: 8,
        itemBuilder: (_, _) => const MsgFeedTopSkeleton(),
      ),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
      Success(:final response) => SliverMainAxisGroup(
        slivers: [
          if (_matchingFans(response) case final items when items.isNotEmpty)
            SliverList.builder(
              itemCount: items.length,
              itemBuilder: (_, index) => _panelItem(items[index]),
            )
          else
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text(l10n.commonNoData)),
              ),
            ),
          if (!controller.isEnd)
            SliverToBoxAdapter(
              child: Center(
                child: TextButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: _loadingMore
                      ? const SizedBox.square(
                          dimension: 17,
                          child: GlassMotion.ring(),
                        )
                      : Text(
                          _retryMore
                              ? l10n.commonTapToRetry
                              : l10n.commonSeeMore,
                        ),
                ),
              ),
            ),
        ],
      ),
    };
  }

  List<FollowItemModel> _matchingFans(List<FollowItemModel>? items) {
    if (_panelKeyword.isEmpty) return items ?? const [];
    return [
      for (final item in items ?? const <FollowItemModel>[])
        if (item.mid.toString().contains(_panelKeyword) ||
            item.uname?.toLowerCase().contains(_panelKeyword) == true)
          item,
    ];
  }

  Widget _panelItem(FollowItemModel item) => ListTile(
    leading: NetworkImgLayer(
      src: item.face,
      type: .avatar,
      width: 36,
      height: 36,
    ),
    title: Text(item.uname ?? '${item.mid}', maxLines: 1, overflow: .ellipsis),
    subtitle: item.sign?.isNotEmpty == true
        ? Text(item.sign!, maxLines: 1, overflow: .ellipsis)
        : null,
    onTap: () => _openFan(item),
    trailing: flag
        ? IconButton(
            tooltip: context.l10n.commonRemove,
            icon: const Icon(Icons.person_remove_outlined),
            onPressed: () => _confirmRemove(item),
          )
        : null,
  );

  void _openFan(FollowItemModel item) {
    if (widget.onSelect case final select?) {
      select(
        UserModel(
          mid: item.mid,
          name: item.uname!,
          avatar: item.face!,
          selected: true,
        ),
      );
    } else {
      Get.toNamed('/member?mid=${item.mid}');
    }
  }

  void _confirmRemove(FollowItemModel item) => showConfirmDialog(
    context: context,
    title: Text(
      context.l10n.followRemoveFollowerConfirm(item.uname ?? '${item.mid}'),
    ),
    onConfirm: () => controller.onRemoveFan(item.mid),
  );

  @override
  Widget buildItem(int index, FollowItemModel item) => FollowTypeItem(
    item: item,
    onTap: () => _openFan(item),
    onLongPress: flag ? () => _confirmRemove(item) : null,
    onSecondaryTap: flag && !PlatformUtils.isMobile
        ? () => _confirmRemove(item)
        : null,
  );
}
