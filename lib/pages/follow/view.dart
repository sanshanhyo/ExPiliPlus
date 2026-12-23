import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/member/tags.dart';
import 'package:ex_piliplus/pages/follow/child/child_controller.dart';
import 'package:ex_piliplus/pages/follow/child/child_view.dart';
import 'package:ex_piliplus/pages/follow/controller.dart';
import 'package:ex_piliplus/pages/follow_search/view.dart';
import 'package:ex_piliplus/pages/follow_tag_sort/view.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/parse_int.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:ex_piliplus/pages/common/fab_mixin.dart';
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent;
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:get/get.dart';

class FollowPage extends StatefulWidget {
  const FollowPage({super.key, this.mid});

  final int? mid;

  @override
  State<FollowPage> createState() => _FollowPageState();

  static void toFollowPage({
    dynamic mid,
    String? name,
    int? following,
    int? followers,
  }) {
    if (mid == null) return;
    Get.toNamed(
      '/follow',
      arguments: {
        'mid': safeToInt(mid),
        'name': name,
        'following': ?following,
        'followers': ?followers,
      },
    );
  }
}

class _FollowPageState extends State<FollowPage>
    with SingleTickerProviderStateMixin, BaseFabMixin, LazyFabMixin {
  final _tag = Utils.generateRandomString(8);
  final _panelTabScroll = TabBarScrollController();
  late final FollowController _followController;

  @override
  void initState() {
    super.initState();
    _followController = Get.put(
      FollowController(_tag, targetMid: widget.mid),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    _panelTabScroll.dispose();
    super.dispose();
  }

  @override
  bool onNotification(UserScrollNotification notification) {
    if (notification.metrics.axisDirection == .down) {
      return super.onNotification(notification);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    return SimpleScaffold(
      appBar: _buildAppBar(panel),
      body: _followController.isOwner
          ? panel != null
                ? Obx(() => _buildBody(_followController.followState.value))
                : fabAnimWrapper(
                    child: Obx(
                      () => _buildBody(_followController.followState.value),
                    ),
                  )
          : _childPage(),
      fab: _followController.isOwner && panel == null
          ? SlideTransition(
              position: fabAnimation,
              child: Padding(
                padding: .only(
                  right: kFloatingActionButtonMargin + padding.right,
                  bottom: kFloatingActionButtonMargin + padding.bottom,
                ),
                child: FloatingActionButton.extended(
                  onPressed: _followController.toggleOrderType,
                  icon: const Icon(Icons.format_list_bulleted, size: 20),
                  label: Obx(
                    () => Text(_followController.orderType.value.title),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  PreferredSizeWidget _buildAppBar(DesktopSidePanelScope? panel) => AppBar(
    automaticallyImplyLeading: panel == null,
    title: DesktopPanelTitle(
      '/follow',
      arguments: () {
        final index = _followController.tabController?.index ?? 0;
        return {
          'mid': widget.mid,
          if (index > 0) 'initialTagId': _followController.tabs[index].tagid,
        };
      },
      child: _followController.isOwner
          ? Text(context.l10n.followMyFollowing)
          : Obx(() {
              final name = _followController.name.value;
              if (name != null) {
                return Text(context.l10n.followUserFollowing(name));
              }
              return const SizedBox.shrink();
            }),
    ),
    actions: panel != null
        ? _panelActions(panel)
        : _followController.isOwner
        ? [
            IconButton(
              onPressed: () => RequestUtils.createFavTag(
                context,
                _followController.onCreateFavTag,
              ),
              icon: const Icon(Icons.add),
              tooltip: context.l10n.followNewGroup,
            ),
            IconButton(
              onPressed: () {
                if (_followController.followState.value is! Success) {
                  return;
                }
                Get.to(FollowTagSortPage(controller: _followController));
              },
              icon: const Icon(Icons.sort),
              tooltip: context.l10n.followSortGroups,
            ),
            IconButton(
              onPressed: () => Get.toNamed(
                '/followSearch',
                arguments: {
                  'mid': _followController.mid,
                },
              ),
              icon: const Icon(Icons.search_outlined),
              tooltip: context.l10n.commonSearch,
            ),
            glassPopupButton(
              icon: const Icon(Icons.more_vert),
              itemBuilder: (context) => [
                PopupMenuItem(
                  onTap: () => Get.toNamed('/blackListPage'),
                  child: Row(
                    spacing: 10,
                    mainAxisSize: .min,
                    children: [
                      const Icon(Icons.block, size: 19),
                      Text(context.l10n.followBlockedUsers),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
          ]
        : null,
  );

  List<Widget> _panelActions(DesktopSidePanelScope panel) {
    final l10n = context.l10n;
    return [
      if (_followController.isOwner) ...[
        IconButton(
          onPressed: () => panel.push<void>(
            (_) => FollowSearchPage(mid: _followController.mid),
            name: '/followPanel/search',
          ),
          icon: const Icon(Icons.search_outlined),
          tooltip: l10n.commonSearch,
        ),
        glassPopupButton<VoidCallback>(
          onSelected: (action) => action(),
          itemBuilder: (context) => [
            PopupMenuItem(
              value: _refreshPanel,
              child: Text(l10n.commonRefresh),
            ),
            PopupMenuItem(
              value: () => RequestUtils.createFavTag(
                this.context,
                _followController.onCreateFavTag,
              ),
              child: Text(l10n.followNewGroup),
            ),
            PopupMenuItem(
              enabled: _followController.followState.value.isSuccess,
              value: () => panel.push<void>(
                (_) => FollowTagSortPage(controller: _followController),
                name: '/followPanel/sort',
              ),
              child: Text(l10n.followSortGroups),
            ),
            PopupMenuItem(
              value: _followController.toggleOrderType,
              child: Obx(
                () => Text(
                  _followController.orderType.value == .def
                      ? l10n.followMostVisited
                      : l10n.followMostRecent,
                ),
              ),
            ),
            PopupMenuItem(
              value: () => Get.toNamed('/blackListPage'),
              child: Text(l10n.followBlockedUsers),
            ),
          ],
        ),
      ],
      panel.leading(context),
    ];
  }

  void _refreshPanel() {
    final controller = _followController;
    if (controller.followState.value is Error) {
      controller.queryFollowUpTags();
      return;
    }
    final index = controller.tabController?.index;
    final tag = index == null ? null : controller.tabs[index].tagid;
    final childTag = '$_tag$tag';
    if (Get.isRegistered<FollowChildController>(tag: childTag)) {
      Get.find<FollowChildController>(tag: childTag).onRefresh();
    }
  }

  Widget _childPage([MemberTagItemModel? item]) => FollowChildPage(
    key: DesktopSidePanelScope.maybeOf(context) != null
        ? ValueKey(item?.tagid)
        : null,
    tag: _tag,
    controller: _followController,
    mid: _followController.mid,
    tagid: item?.tagid,
    useParentSort: DesktopSidePanelScope.maybeOf(context) != null,
  );

  Widget _groupTabs() {
    final inPanel = DesktopSidePanelScope.maybeOf(context) != null;
    final tabs = TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      scrollController: inPanel ? _panelTabScroll : null,
      controller: _followController.tabController,
      tabs: List.generate(_followController.tabs.length, (index) {
        return Obx(() {
          final item = _followController.tabs[index];
          final count = item.count;
          final name = index == 0 ? context.l10n.followAll : item.name;
          final label = '$name${count == null ? '' : '($count)'}';
          if (BiliUtils.isCustomFollowTag(item.tagid)) {
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onLongPress: () {
                Feedback.forLongPress(context);
                _onHandleTag(index, item);
              },
              onSecondaryTap: PlatformUtils.isMobile
                  ? null
                  : () => _onHandleTag(index, item),
              child: Tab(
                child: Row(
                  children: [
                    Text('$label '),
                    const Icon(Icons.menu, size: 18),
                  ],
                ),
              ),
            );
          }
          return Tab(text: label);
        });
      }),
      onTap: (value) {
        if (!_followController.tabController!.indexIsChanging) {
          final item = _followController.tabs[value];
          try {
            Get.find<FollowChildController>(
              tag: '$_tag${item.tagid}',
            ).animateToTop();
          } catch (_) {}
        }
      },
    );
    return inPanel
        ? Listener(onPointerSignal: _handlePanelTabScroll, child: tabs)
        : tabs;
  }

  void _handlePanelTabScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        event.scrollDelta.dx != 0 ||
        event.scrollDelta.dy == 0 ||
        !_panelTabScroll.hasClients) {
      return;
    }
    final position = _panelTabScroll.position;
    final delta = position.axisDirection == AxisDirection.left
        ? -event.scrollDelta.dy
        : event.scrollDelta.dy;
    if ((delta > 0 && position.pixels >= position.maxScrollExtent) ||
        (delta < 0 && position.pixels <= position.minScrollExtent)) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => position.pointerScroll(delta),
    );
  }

  Widget _buildBody(LoadingState loadingState) {
    return switch (loadingState) {
      Loading() => m3eLoading,
      Success() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ViewSafeArea(child: _groupTabs()),
          Expanded(
            child: tabBarView(
              controller: _followController.tabController,
              children: _followController.tabs.map(_childPage).toList(),
            ),
          ),
        ],
      ),
      Error() => _childPage(),
    };
  }

  void _onHandleTag(int index, MemberTagItemModel item) {
    showGlassDialog(
      context: context,
      builder: (context) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          DialogOption(
            onPressed: () {
              Get.back();
              String tagName = item.name!;
              showConfirmDialog(
                context: context,
                title: Text(context.l10n.followEditGroupName),
                content: TextFormField(
                  autofocus: true,
                  initialValue: tagName,
                  onChanged: (value) => tagName = value,
                  inputFormatters: [LengthLimitingTextInputFormatter(16)],
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
                onConfirm: () {
                  if (tagName.isNotEmpty) {
                    _followController.onUpdateTag(item, tagName);
                  }
                },
              );
            },
            child: Text(
              context.l10n.followRenameGroup,
              style: const TextStyle(fontSize: 14),
            ),
          ),
          DialogOption(
            onPressed: () {
              Get.back();
              showConfirmDialog(
                actionType: ConfirmAction.delete,
                context: context,
                title: Text(context.l10n.followDeleteGroup),
                content: Text(context.l10n.followDeleteGroupDescription),
                onConfirm: () => _followController.onDelTag(index, item.tagid!),
              );
            },
            child: Text(
              context.l10n.followDeleteGroup,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}
