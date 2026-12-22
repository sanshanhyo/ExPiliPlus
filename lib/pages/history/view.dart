import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/skeleton/video_card_h.dart';
import 'package:ex_piliplus/common/widgets/appbar/appbar.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/page/tabs.dart';
import 'package:ex_piliplus/common/widgets/flutter/pop_scope.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:ex_piliplus/common/widgets/keep_alive_wrapper.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/pages/history/base_controller.dart';
import 'package:ex_piliplus/pages/history/controller.dart';
import 'package:ex_piliplus/pages/history/widgets/item.dart';
import 'package:ex_piliplus/pages/history_search/view.dart';
import 'package:ex_piliplus/pages/history_stats/view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart' hide TabBarView;
import 'package:get/get.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, this.type});

  final String? type;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final HistoryController _historyController;
  bool _inPanel = false;

  @override
  void initState() {
    super.initState();
    _historyController = Get.put(
      HistoryController(
        widget.type,
        initialTab: switch (Get.arguments) {
          (:final String historyTab) => historyTab,
          _ => null,
        },
      ),
      tag: widget.type ?? 'all',
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inPanel = DesktopSidePanelScope.maybeOf(context) != null;
  }

  HistoryController currCtr([int? index]) {
    try {
      index ??= _historyController.tabController!.index;
      if (index != 0) {
        return Get.find<HistoryController>(
          tag: _historyController.tabs[index - 1].type,
        );
      }
    } catch (_) {}
    return _historyController;
  }

  @override
  void dispose() {
    if (!_inPanel || widget.type == null) {
      Get.delete<HistoryBaseController>();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final padding = MediaQuery.viewPaddingOf(context);
    final panel = DesktopSidePanelScope.maybeOf(context);
    Widget child = refreshIndicator(
      onRefresh: _historyController.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _historyController.scrollController,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              top: 7,
              bottom: padding.bottom + (panel != null ? 12 : 100),
            ),
            sliver: Obx(
              () => _buildBody(_historyController.loadingState.value),
            ),
          ),
        ],
      ),
    );
    if (widget.type != null) {
      return child;
    }
    return Obx(
      () {
        final enableMultiSelect =
            _historyController.baseCtr.enableMultiSelect.value;
        return popScope(
          canPop: !enableMultiSelect,
          useLocalRoute: panel != null,
          onPopInvokedWithResult: (didPop, result) {
            if (enableMultiSelect) {
              currCtr().handleSelect();
            }
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            appBar: MultiSelectAppBarWidget(
              visible: enableMultiSelect,
              ctr: currCtr(),
              child: _buildAppBar(panel),
            ),
            body: Padding(
              padding: EdgeInsets.only(
                left: padding.left,
                right: padding.right,
              ),
              child: Obx(() {
                final tabs = _historyController.tabs;
                if (tabs.isEmpty) {
                  return child;
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TabBar(
                      controller: _historyController.tabController,
                      isScrollable: panel != null,
                      tabAlignment: panel != null ? TabAlignment.start : null,
                      onTap: (index) {
                        if (!_historyController
                            .tabController!
                            .indexIsChanging) {
                          currCtr().scrollController.animToTop();
                        } else {
                          if (enableMultiSelect) {
                            currCtr(
                              _historyController.tabController!.previousIndex,
                            ).handleSelect();
                          }
                        }
                      },
                      tabs: [
                        Tab(text: context.l10n.historyAll),
                        ...tabs.map((item) => Tab(text: item.name)),
                      ],
                    ),
                    Expanded(
                      child: TabBarView<CustomHorizontalDragGestureRecognizer>(
                        physics: enableMultiSelect
                            ? const NeverScrollableScrollPhysics()
                            : clampingScrollPhysics,
                        controller: _historyController.tabController,
                        horizontalDragGestureRecognizer:
                            CustomHorizontalDragGestureRecognizer.new,
                        children: [
                          KeepAliveWrapper(child: child),
                          ...tabs.map((item) => HistoryPage(type: item.type)),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        );
      },
    );
  }

  AppBar _buildAppBar(DesktopSidePanelScope? panel) => AppBar(
    automaticallyImplyLeading: panel == null,
    title: DesktopPanelTitle(
      '/history',
      arguments: () {
        final index = _historyController.tabController?.index ?? 0;
        if (index == 0) return null;
        return (historyTab: _historyController.tabs[index - 1].type);
      },
      child: Text(context.l10n.historyTitle),
    ),
    bottom: _buildPauseTip,
    actions: [
      IconButton(
        tooltip: context.l10n.statisticsTitle,
        onPressed: panel == null
            ? () => Get.toNamed('/historyStats')
            : () => panel.push<void>(
                (_) => const HistoryStatisticsPage(),
                name: '/historyPanel/statistics',
              ),
        icon: const Icon(Icons.insights_outlined),
      ),
      IconButton(
        tooltip: context.l10n.commonSearch,
        onPressed: panel == null
            ? () => Get.toNamed('/historySearch')
            : () => panel.push<void>(
                (_) => const HistorySearchPage(),
                name: '/historyPanel/search',
              ),
        icon: const Icon(Icons.search_outlined),
      ),
      glassPopupButton(
        itemBuilder: (_) => [
          if (panel != null)
            PopupMenuItem(
              onTap: () => currCtr().onReload(),
              child: Text(context.l10n.commonRefresh),
            ),
          PopupMenuItem(
            onTap: () => _historyController.baseCtr.onPauseHistory(context),
            child: Text(
              !_historyController.baseCtr.pauseStatus.value
                  ? context.l10n.historyPause
                  : context.l10n.historyResume,
            ),
          ),
          PopupMenuItem(
            onTap: () => _historyController.baseCtr.onClearHistory(
              context,
              () {
                _historyController.loadingState.value = const Success(null);
                if (_historyController.tabController != null) {
                  for (final item in _historyController.tabs) {
                    try {
                      Get.find<HistoryController>(
                        tag: item.type,
                      ).loadingState.value = const Success(
                        null,
                      );
                    } catch (_) {}
                  }
                }
              },
            ),
            child: Text(context.l10n.historyClear),
          ),
          PopupMenuItem(
            onTap: currCtr().onDelViewedHistory,
            child: Text(context.l10n.historyDeleteWatched),
          ),
        ],
      ),
      if (panel != null) panel.leading(context),
      const SizedBox(width: 6),
    ],
  );

  Widget _buildBody(LoadingState<List<HistoryItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() =>
        _inPanel
            ? SliverFixedExtentList.builder(
                itemExtent: 88,
                itemBuilder: (_, _) => const VideoCardHSkeleton(),
                itemCount: 9,
              )
            : gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? _historyEntries(response)
            : HttpError(
                scene: GlassScene.history,
                onReload: _historyController.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.history,
        errMsg: errMsg,
        onReload: _historyController.onReload,
      ),
    };
  }

  Widget _historyEntries(List<HistoryItemModel> entries) {
    Widget itemBuilder(BuildContext context, int index) {
      if (index == entries.length - 1) {
        _historyController.onLoadMore();
      }
      final item = entries[index];
      return HistoryItem(
        item: item,
        ctr: _historyController,
        compact: _inPanel,
        onDelete: (kid, business) => _historyController.delHistory(item),
      );
    }

    if (_inPanel) {
      return SliverList.builder(
        itemBuilder: itemBuilder,
        itemCount: entries.length,
      );
    }
    return SliverGrid.builder(
      gridDelegate: gridDelegate,
      itemBuilder: itemBuilder,
      itemCount: entries.length,
    );
  }

  PreferredSizeWidget? get _buildPauseTip {
    if (_historyController.baseCtr.pauseStatus.value) {
      final theme = Theme.of(context).colorScheme;
      return PreferredSize(
        preferredSize: const Size.fromHeight(38),
        child: Container(
          height: 38,
          color: theme.secondaryContainer.withValues(alpha: 0.8),
          padding: const EdgeInsets.only(left: 16, right: 6),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  strutStyle: const StrutStyle(height: 1, leading: 0),
                  style: TextStyle(
                    height: 1,
                    color: theme.onSecondaryContainer,
                  ),
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Icon(
                          Icons.info_outline,
                          size: 18,
                          color: theme.onSecondaryContainer,
                        ),
                      ),
                      TextSpan(text: context.l10n.historyDisabled),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _historyController.baseCtr.onPauseHistory(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 10,
                  ),
                  child: Text(
                    context.l10n.historyTapToEnable,
                    strutStyle: const StrutStyle(height: 1, leading: 0),
                    style: TextStyle(height: 1, color: theme.primary),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return null;
  }

  @override
  bool get wantKeepAlive => widget.type != null;
}
