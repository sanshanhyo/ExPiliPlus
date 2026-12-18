import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/floating_notice.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/desktop_controller.dart';
import 'package:ex_piliplus/pages/dynamics/desktop_dynamics_reading.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:ex_piliplus/pages/dynamics_tab/controller.dart';
import 'package:ex_piliplus/utils/desktop_browsing_preferences.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/rendering.dart'
    show
        RenderAbstractViewport,
        RenderBox,
        RenderSliverMultiBoxAdaptor,
        ScrollCacheExtent,
        ScrollDirection;
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

/// Keeps each social post wide enough for text, images, and its action row.
int desktopDynamicsColumnCount(double width, {double textScale = 1}) =>
    ((width + 16) / (360 * textScale.clamp(1.0, 1.4) + 16)).floor().clamp(1, 4);

class DesktopDynamicsFeed extends StatefulWidget {
  const DesktopDynamicsFeed({
    super.key,
    required this.controller,
    this.onRefresh,
    this.active = true,
  });

  final DynamicsTabController controller;
  final Future<void> Function()? onRefresh;
  final bool active;

  @override
  State<DesktopDynamicsFeed> createState() => _DesktopDynamicsFeedState();
}

class _DesktopDynamicsFeedState extends State<DesktopDynamicsFeed> {
  static const _restorePageLimit = 8;
  static const _restoreStepLimit = 16;
  final _masonryKey = GlobalKey();
  late Worker _worker;
  Worker? _readingWorker;
  Timer? _updateTimer;
  Timer? _readingTimer;
  bool _requesting = false;
  bool _refreshing = false;
  bool _checkQueued = false;
  bool _showTop = false;
  int _autoRequests = 0;
  int _emptyResponses = 0;
  double _lastOffset = 0;
  bool _restorePaused = false;
  int _restorePages = 0;
  int _restoreSteps = 0;
  double? _searchLowerBound;
  double? _searchUpperBound;

  DynamicsTabController get controller => widget.controller;
  DesktopDynamicsController? get _desktop =>
      controller is DesktopDynamicsController
      ? controller as DesktopDynamicsController
      : null;

  @override
  void initState() {
    super.initState();
    _observe();
    DesktopBrowsingPreferences.revision.addListener(_watchUpdates);
    _watchUpdates();
  }

  void _observe() {
    _worker = ever(controller.loadingState, (_) {
      if (controller.loadingState.value is Loading) {
        _autoRequests = 0;
        _emptyResponses = 0;
      }
      _queueCheck();
    });
    if (_desktop case final desktop?) {
      _readingWorker = ever(desktop.desktopReadingScope, (_) {
        _resetRestoreSearch();
        _readingTimer?.cancel();
        _queueCheck();
      });
    }
    _queueCheck();
  }

  @override
  void didUpdateWidget(DesktopDynamicsFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != controller) {
      _worker.dispose();
      _readingWorker?.dispose();
      _readingTimer?.cancel();
      _autoRequests = 0;
      _emptyResponses = 0;
      _resetRestoreSearch();
      _observe();
    }
    if (oldWidget.controller != controller ||
        oldWidget.active != widget.active) {
      _watchUpdates();
      if (widget.active) _queueCheck();
    }
  }

  void _watchUpdates() {
    _updateTimer?.cancel();
    final desktop = _desktop;
    if (!widget.active ||
        desktop == null ||
        !DesktopBrowsingPreferences.dynamicsUpdates) {
      return;
    }
    unawaited(desktop.checkForNewUpdates());
    _updateTimer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(desktop.checkForNewUpdates());
      }
    });
  }

  void _resetRestoreSearch() {
    _restorePaused = false;
    _restorePages = 0;
    _restoreSteps = 0;
    _searchLowerBound = null;
    _searchUpperBound = null;
  }

  void _queueCheck() {
    if (_checkQueued || !mounted) return;
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      if (!mounted ||
          !widget.active ||
          !controller.scrollController.hasClients) {
        return;
      }
      final position = controller.scrollController.position;
      if (!position.hasContentDimensions) return;
      if (_desktop?.desktopRestoreAnchor.value case final anchor?) {
        if (!_restorePaused && _restoreReadingAnchor(anchor, position)) return;
      }
      if (position.extentAfter < position.viewportDimension &&
          _autoRequests < 3 &&
          _emptyResponses < 2 &&
          _desktop?.desktopError.value == null) {
        unawaited(_loadMore());
      }
    });
  }

  Future<void> _loadMore({bool retry = false, bool restoring = false}) async {
    if (_requesting || controller.isLoading || controller.isEnd) return;
    if (controller.loadingState.value is! Success) return;
    if (retry) {
      _autoRequests = 0;
      _emptyResponses = 0;
    }
    final before = controller.loadingState.value.dataOrNull?.length ?? 0;
    setState(() => _requesting = true);
    if (restoring) {
      _restorePages++;
    } else {
      _autoRequests++;
    }
    try {
      await controller.onLoadMore();
      final after = controller.loadingState.value.dataOrNull?.length ?? 0;
      _emptyResponses = after <= before ? _emptyResponses + 1 : 0;
    } finally {
      if (mounted) {
        setState(() => _requesting = false);
        _queueCheck();
      }
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    _readingTimer?.cancel();
    _autoRequests = 0;
    _emptyResponses = 0;
    _resetRestoreSearch();
    try {
      await (widget.onRefresh?.call() ?? controller.onRefresh());
    } finally {
      _refreshing = false;
      if (mounted) _queueCheck();
    }
  }

  RenderSliverMultiBoxAdaptor? get _masonry =>
      _masonryKey.currentContext?.findRenderObject()
          as RenderSliverMultiBoxAdaptor?;

  void _recordReadingAnchor(ScrollPosition position) {
    final desktop = _desktop;
    final grid = _masonry;
    final items = controller.loadingState.value.dataOrNull;
    if (desktop == null ||
        desktop.desktopRestoreAnchor.value != null ||
        grid == null ||
        items == null) {
      return;
    }
    final pixels = position.pixels;
    DesktopDynamicsAnchor? best;
    var bestDistance = double.infinity;
    for (
      var child = grid.firstChild;
      child != null;
      child = grid.childAfter(child)
    ) {
      final index = grid.indexOf(child);
      if (index >= items.length || !child.hasSize || child.size.height <= 0) {
        continue;
      }
      final item = items[index];
      final id = item.idStr?.toString();
      if (item.visible == false || id == null || id.isEmpty) continue;
      final top = RenderAbstractViewport.of(child)
          .getOffsetToReveal(child, 0)
          .offset;
      final clipped = pixels - top;
      if (clipped >= child.size.height ||
          clipped < -position.viewportDimension) {
        continue;
      }
      final distance = clipped.abs();
      if (distance < bestDistance) {
        best = DesktopDynamicsAnchor(id, clipped, pixels);
        bestDistance = distance;
      }
    }
    if (best != null) desktop.rememberReadingAnchor(best);
  }

  /// Returns true while locating an anchor should take precedence over prefetch.
  bool _restoreReadingAnchor(
    DesktopDynamicsAnchor anchor,
    ScrollPosition position,
  ) {
    final desktop = _desktop!;
    final items = controller.loadingState.value.dataOrNull;
    if (items == null || desktop.desktopLoading.value || _requesting) {
      return true;
    }
    if (desktop.desktopError.value != null) return true;
    final targetIndex = items.indexWhere(
      (item) => item.visible != false && item.idStr?.toString() == anchor.id,
    );
    if (targetIndex < 0) {
      if (controller.isEnd) {
        desktop.cancelReadingRestore();
        return false;
      }
      if (_restorePages >= _restorePageLimit || _emptyResponses >= 2) {
        setState(() => _restorePaused = true);
        return true;
      }
      unawaited(_loadMore(restoring: true));
      return true;
    }
    final grid = _masonry;
    final first = grid?.firstChild;
    final last = grid?.lastChild;
    if (grid == null || first == null || last == null) return true;
    for (
      RenderBox? child = first;
      child != null;
      child = grid.childAfter(child)
    ) {
      if (grid.indexOf(child) != targetIndex) continue;
      final top = RenderAbstractViewport.of(child)
          .getOffsetToReveal(child, 0)
          .offset;
      final withinCard = anchor.offsetInCard.clamp(
        -position.viewportDimension / 2,
        math.max(0, child.size.height - 1),
      );
      final offset = (top + withinCard).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((offset - position.pixels).abs() > 0.5) position.jumpTo(offset);
      desktop.cancelReadingRestore();
      _queueCheck();
      return true;
    }

    // The masonry sliver measures cards lazily. Use the old scroll offset as
    // the first estimate, then narrow the range until the target is mounted.
    final current = position.pixels;
    final firstIndex = grid.indexOf(first);
    final lastIndex = grid.indexOf(last);
    if (targetIndex < firstIndex) {
      _searchUpperBound = current;
    } else {
      _searchLowerBound = current;
    }
    final remaining = targetIndex < firstIndex
        ? targetIndex - firstIndex
        : targetIndex - lastIndex;
    final stride =
        position.viewportDimension *
        (remaining.abs() / math.max(1, lastIndex - firstIndex)).clamp(1, 6);
    final lower = _searchLowerBound;
    final upper = _searchUpperBound;
    final estimate =
        _restoreSteps == 0 && (anchor.scrollOffset - current).abs() > 1
        ? anchor.scrollOffset
        : lower != null && upper != null
        ? (lower + upper) / 2
        : current + (remaining < 0 ? -stride : stride);
    final next = estimate.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (++_restoreSteps > _restoreStepLimit || (next - current).abs() < 0.5) {
      desktop.cancelReadingRestore();
      return false;
    }
    position.jumpTo(next);
    _queueCheck();
    return true;
  }

  Future<void> _retry() async {
    _autoRequests = 0;
    _emptyResponses = 0;
    await (_desktop?.desktopRetry() ?? _loadMore(retry: true));
    if (mounted) _queueCheck();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is UserScrollNotification &&
        notification.direction != ScrollDirection.idle) {
      if (_desktop?.desktopRestoreAnchor.value != null) {
        _desktop?.cancelReadingRestore();
        _resetRestoreSearch();
      }
    }
    if (notification is ScrollEndNotification &&
        _desktop != null &&
        _desktop!.desktopRestoreAnchor.value == null) {
      _readingTimer?.cancel();
      _readingTimer = Timer(const Duration(milliseconds: 150), () {
        if (mounted && controller.scrollController.hasClients) {
          _recordReadingAnchor(controller.scrollController.position);
        }
      });
    }
    final metrics = notification.metrics;
    if ((metrics.pixels - _lastOffset).abs() > 2) {
      _autoRequests = 0;
      _lastOffset = metrics.pixels;
    }
    final show = metrics.pixels > metrics.viewportDimension;
    if (show != _showTop) setState(() => _showTop = show);
    _queueCheck();
    return false;
  }

  @override
  void dispose() {
    DesktopBrowsingPreferences.revision.removeListener(_watchUpdates);
    _worker.dispose();
    _readingWorker?.dispose();
    _updateTimer?.cancel();
    _readingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = desktopDynamicsColumnCount(
        constraints.maxWidth - 32,
        textScale: MediaQuery.textScalerOf(context).scale(14) / 14,
      );
      return Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: refreshIndicator(
              key: controller.refreshKey,
              onRefresh: _refresh,
              child: CustomScrollView(
                controller: controller.scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                scrollCacheExtent: ScrollCacheExtent.pixels(
                  constraints.maxHeight,
                ),
                slivers: [
                  if (_desktop != null)
                    SliverToBoxAdapter(
                      child: Obx(() {
                        final error = _desktop!.desktopError.value;
                        final hasContent =
                            controller.loadingState.value.dataOrNull != null;
                        if (error == null || !hasContent) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  error,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              TextButton(
                                onPressed: _retry,
                                child: Text(context.l10n.commonTapToRetry),
                              ),
                            ],
                          ),
                        );
                      }),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    sliver: Obx(
                      () => _body(controller.loadingState.value, columns),
                    ),
                  ),
                  SliverToBoxAdapter(child: Obx(_footer)),
                ],
              ),
            ),
          ),
          if (_showTop)
            Positioned(
              bottom: 24,
              right: 24,
              child: FloatingActionButton.small(
                heroTag: 'desktop-dynamics-top',
                tooltip: Localizations.localeOf(context).languageCode == 'zh'
                    ? '返回顶部'
                    : 'Back to top',
                onPressed: () {
                  _desktop?.cancelReadingRestore();
                  controller.animateToTop();
                },
                child: const Icon(Icons.vertical_align_top_rounded),
              ),
            ),
          if (_desktop case final desktop? when widget.active)
            Positioned(
              top: 12,
              right: 16,
              width: math.min(300, math.max(0, constraints.maxWidth - 32)),
              child: Obx(() => _notices(desktop)),
            ),
        ],
      );
    },
  );

  Widget _notices(DesktopDynamicsController desktop) {
    final update = desktop.desktopNewUpdates.value;
    final restoring = desktop.desktopRestoreAnchor.value != null;
    final isChinese = Localizations.localeOf(context).languageCode == 'zh';
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (update != null)
          FloatingNotice(
            key: const ValueKey('desktop-dynamics-new-updates'),
            icon: Icons.arrow_upward_rounded,
            message: switch (update.count) {
              final count? when isChinese => '有 $count 条新动态 · 回到最新',
              final count? =>
                count == 1
                    ? '1 new update · Jump to latest'
                    : '$count new updates · Jump to latest',
              _ when isChinese => '有新动态 · 回到最新',
              _ => 'New updates · Jump to latest',
            },
            onTap: _refresh,
          ),
        if (_restorePaused && restoring)
          FloatingNotice(
            icon: Icons.bookmark_outline_rounded,
            message: isChinese ? '继续查找上次阅读位置' : 'Keep looking for your place',
            onTap: () {
              setState(() {
                _resetRestoreSearch();
                _emptyResponses = 0;
              });
              _queueCheck();
            },
          ),
      ],
    );
  }

  Widget _body(
    LoadingState<List<DynamicItemModel>?> state,
    int columns,
  ) {
    final marker = _desktop?.desktopReadingMarker.value;
    return switch (state) {
      Loading() => SliverMasonryGrid.count(
        crossAxisCount: columns,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childCount: columns * 2,
        itemBuilder: (context, index) => const _DynamicSkeleton(),
      ),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _desktop == null ? controller.onReload : _retry,
      ),
      Success(:final response) when response?.isNotEmpty == true =>
        SliverMasonryGrid.count(
          key: _masonryKey,
          crossAxisCount: columns,
          crossAxisSpacing: 16,
          mainAxisSpacing: 0,
          childCount: response!.length,
          itemBuilder: (context, index) {
            final item = response[index];
            final panel = DynamicPanel(
              key: ValueKey(item.idStr),
              item: item,
              desktopFeed: true,
              onRemove: (id) => controller.onRemove(index, id),
              onBlock: () {
                final current = _currentIndex(item);
                if (current >= 0) controller.onBlock(current);
              },
              onUnfold: () {
                final current = _currentIndex(item);
                if (current >= 0) {
                  controller.onUnfold(
                    controller.loadingState.value.dataOrNull![current],
                    current,
                  );
                }
              },
            );
            // Masonry retains per-column offsets on its direct children.
            // Replacing a keyed tile with a marker wrapper loses the lane's
            // first offset, leaving a gap and pinning scroll at the cache edge.
            // Keep the slot stable; the keyed panel owns the actual post state.
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (marker != null &&
                    marker == item.idStr?.toString() &&
                    item.visible != false)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      spacing: 8,
                      children: [
                        const Expanded(child: Divider()),
                        Text(
                          Localizations.localeOf(context).languageCode == 'zh'
                              ? '上次看到这里'
                              : 'Where you left off',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                  ),
                panel,
              ],
            );
          },
        ),
      // Keep the continuation or retry button in view if the entire first
      // batch was filtered. A full-height empty state would push it offscreen.
      Success()
          when !controller.isEnd || _desktop?.desktopCursorStalled == true =>
        const SliverToBoxAdapter(child: SizedBox.shrink()),
      Success() => SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(
                Icons.dynamic_feed_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.outline,
              ),
              Text(context.l10n.commonNoData),
              TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(context.l10n.commonRefresh),
              ),
            ],
          ),
        ),
      ),
    };
  }

  int _currentIndex(DynamicItemModel target) =>
      controller.loadingState.value.dataOrNull?.indexWhere(
        (item) => target.idStr == null
            ? identical(item, target)
            : item.idStr.toString() == target.idStr.toString(),
      ) ??
      -1;

  Widget _footer() {
    // Read Rx state here so external refreshes and author changes update it.
    final state = controller.loadingState.value;
    final loading = _desktop?.desktopLoading.value ?? _requesting;
    final error = _desktop?.desktopError.value;
    if (state is! Success) {
      return const SizedBox(height: 28);
    }
    final paused = _autoRequests >= 3 || _emptyResponses >= 2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Text(
                    error,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  TextButton.icon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(context.l10n.commonTapToRetry),
                  ),
                ],
              )
            : _desktop?.desktopCursorStalled == true
            ? TextButton(
                onPressed: _retry,
                child: Text(context.l10n.commonTapToRetry),
              )
            : controller.isEnd
            ? Text(
                context.l10n.commonNoMore,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
              )
            : TextButton(
                onPressed: () => _loadMore(retry: true),
                child: Text(paused ? '继续加载' : '加载更多'),
              ),
      ),
    );
  }
}

class _DynamicSkeleton extends StatelessWidget {
  const _DynamicSkeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget block(double height, {double? width}) => Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            spacing: 10,
            children: [
              ClipOval(child: block(32, width: 32)),
              block(13, width: 120),
            ],
          ),
          block(12),
          AspectRatio(aspectRatio: 16 / 9, child: block(double.infinity)),
          block(12, width: 160),
        ],
      ),
    );
  }
}
