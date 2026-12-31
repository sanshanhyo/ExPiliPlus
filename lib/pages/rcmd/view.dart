import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/common/widgets/glass_motion.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:yuri/common/skeleton/video_card_v.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/route_aware_mixin.dart';
import 'package:yuri/common/widgets/scaffold/simple_scaffold.dart';
import 'package:yuri/common/widgets/video_card/video_card_v.dart';
import 'package:yuri/common/widgets/video_card/video_card_h.dart'
    show pushVideoH;
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/pages/hot/desktop_hot_banner.dart';
import 'package:yuri/pages/home/widgets/desktop_home_modules.dart';
import 'package:yuri/pages/studio/studio_group_view.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/pages/common/browsing_activity.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_video_card.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/sliver_single_child_delegate.dart';
import 'package:get/get.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({
    super.key,
    this.fetchHot,
    this.topInset = 0,
    this.moduleSearch,
  });

  final Widget? moduleSearch;

  final double topInset;
  final Future<LoadingState<List<HotVideoItemModel>>> Function()? fetchHot;

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin, RouteAware {
  final controller = Get.putOrFind(RcmdController.new);
  final _showBackToTop = ValueNotifier(false);

  static const _desktopTopPadding = 12.0;
  GetPageRoute<dynamic>? _desktopRoute;
  StreamSubscription<dynamic>? _bannerSettings;
  List<HotVideoItemModel> _hotItems = const [];
  int _requestId = 0;
  bool _fetchingHot = false;
  double _gridTop = _desktopTopPadding;

  @override
  void initState() {
    super.initState();
    if (!controller.useDesktopFeed) return;
    controller.desktopRefresh.addListener(_loadBanner);
    _bannerSettings = GStorage.setting
        .watch(key: SettingBoxKey.desktopShowHotBanner)
        .listen((_) => _loadBanner());
    _loadBanner();
  }

  Future<void> _loadBanner() async {
    if (!mounted) return;
    if (!Pref.desktopShowHotBanner) {
      ++_requestId;
      _fetchingHot = false;
      if (_hotItems.isNotEmpty) setState(() => _hotItems = const []);
      return;
    }
    if (_fetchingHot) return;
    _fetchingHot = true;
    final requestId = ++_requestId;
    try {
      final response =
          await (widget.fetchHot?.call() ??
              VideoHttp.hotVideoList(pn: 1, ps: 20));
      if (!mounted || requestId != _requestId) return;
      final items = response.dataOrNull;
      if (items != null) {
        final shown = LuaContent.has('popular')
            ? await LuaPublicVideo.apply(
                'popular',
                items,
                stillCurrent: () => mounted && requestId == _requestId,
              )
            : items;
        if (!mounted || requestId != _requestId) return;
        setState(() => _hotItems = shown.take(5).toList(growable: false));
      }
    } catch (_) {
      // The optional banner never blocks the recommendation feed.
    } finally {
      if (requestId == _requestId) _fetchingHot = false;
    }
  }

  DesktopFeedGeometry? _geometry;
  ({
    List<dynamic> items,
    Object? firstItem,
    DesktopFeedGeometry geometry,
    double offset,
    double gridTop,
  })?
  _coveredViewport;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!controller.useDesktopFeed) return;
    final route = ModalRoute.of(context);
    if (route is GetPageRoute<dynamic> && route != _desktopRoute) {
      routeObserver.unsubscribe(this);
      _desktopRoute = route;
      routeObserver.subscribe(this, route);
    }
  }

  @override
  void didPushNext() {
    final scroll = controller.scrollController;
    final geometry = _geometry;
    final items = controller.loadingState.value.dataOrNull;
    if (!scroll.hasClients ||
        geometry == null ||
        items == null ||
        items.isEmpty) {
      return;
    }
    final offset = scroll.offset;
    final firstIndex = geometry.firstItemAt(offset - _gridTop);
    _coveredViewport = (
      items: items,
      firstItem: items[firstIndex.clamp(0, items.length - 1)],
      geometry: geometry,
      offset: offset,
      gridTop: _gridTop,
    );
  }

  @override
  void didPopNext() {
    final saved = _coveredViewport;
    _coveredViewport = null;
    if (saved == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _desktopRoute?.isCurrent != true) return;
      final scroll = controller.scrollController;
      final items = controller.loadingState.value.dataOrNull;
      final geometry = _geometry;
      if (geometry == null ||
          !scroll.hasClients ||
          !scroll.position.hasContentDimensions ||
          !identical(items, saved.items)) {
        return;
      }
      final index = saved.items.indexOf(saved.firstItem);
      final offset = index < 0 || saved.offset <= saved.gridTop
          ? saved.offset
          : _gridTop +
                geometry.offsetForItem(
                  index,
                  previousGeometry: saved.geometry,
                  previousOffset: saved.offset - saved.gridTop,
                );
      final restoreTo = offset.clamp(
        scroll.position.minScrollExtent,
        scroll.position.maxScrollExtent,
      );
      if ((scroll.offset - restoreTo).abs() > 0.5) {
        scroll.jumpTo(restoreTo);
      }
    });
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _bannerSettings?.cancel();
    controller.desktopRefresh.removeListener(_loadBanner);
    _showBackToTop.dispose();
    super.dispose();
  }

  // The phone's collapsing toolbar changes topInset on every drag update.
  // Keep the inner sliver mounted so these layout-only updates don't build
  // all visible cards again. Theme and data still invalidate their own scope.
  late final Widget _feed = ValueListenableBuilder(
    valueListenable: StudioLayout.listenable,
    builder: (context, studio, _) {
      final colors = ColorScheme.of(context);
      final nodes = studio.tree(.home).children;
      final split = nodes.indexOf('feed');
      final gap = studio.gap(.home)?.toDouble() ?? 0;
      final modules = homeModuleWidgets(studio, search: widget.moduleSearch);
      Widget? strip(Iterable<Object> children, {required bool before}) {
        final group = StudioGroup(
          horizontal: false,
          children: children.where((item) => item != 'header'),
        );
        if (group.children.isEmpty) return null;
        return SliverToBoxAdapter(
          key: ValueKey(before ? 'home-before-feed' : 'home-after-feed'),
          child: Padding(
            padding: EdgeInsets.only(
              top: before ? 0 : gap,
              bottom: before ? gap : 0,
            ),
            child: StudioGroupView(
              group: group,
              minColumnWidth: 156,
              gap: gap,
              itemBuilder: (id) =>
                  modules[StudioLayout.kind(id)] ?? const SizedBox.shrink(),
            ),
          ),
        );
      }

      final before = strip(nodes.take(split), before: true);
      final after = strip(nodes.skip(split + 1), before: false);
      return SliverMainAxisGroup(
        slivers: [
          ?before,
          Obx(
            () => _buildBody(
              context,
              colors,
              controller.loadingState.value,
              following: after,
              gap: gap,
            ),
          ),
        ],
      );
    },
  );

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (controller.useDesktopFeed) {
      return BrowsingActivity(
        builder: (context, active) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) controller.setDesktopPrefetchEnabled(active);
          });
          return ValueListenableBuilder(
            valueListenable: StudioLayout.listenable,
            builder: (context, studio, _) => _buildDesktop(context, studio),
          );
        },
      );
    }
    final child = Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: controller.refreshKey,
        edgeOffset: widget.topInset,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(height: widget.topInset + Style.cardSpace),
            ),
            SliverPadding(
              padding: EdgeInsets.only(
                bottom: math.max(
                  100,
                  MediaQuery.paddingOf(context).bottom + Style.cardSpace,
                ),
              ),
              sliver: _feed,
            ),
          ],
        ),
      ),
    );
    if (PlatformUtils.isDesktop && Pref.showRefreshFAB) {
      final colorScheme = ColorScheme.of(context);
      return ScaffoldLayout(
        body: child,
        fab: Padding(
          padding: const .only(
            right: kFloatingActionButtonMargin,
            bottom: 80 + kFloatingActionButtonMargin,
          ),
          child: FloatingActionButton(
            tooltip: context.l10n.commonRefresh,
            onPressed: controller.toTopAndRefresh,
            backgroundColor: colorScheme.secondaryContainer,
            foregroundColor: colorScheme.onSecondaryContainer,
            child: const Icon(Icons.refresh),
          ),
        ),
      );
    }
    return child;
  }

  Widget _buildDesktop(BuildContext context, StudioLayout studio) {
    return ValueListenableBuilder<double>(
      valueListenable: DesktopFeedLayout.instance,
      builder: (context, cardWidth, _) => LayoutBuilder(
        builder: (context, constraints) {
          const horizontalPadding = 20.0;
          final geometry = DesktopFeedGeometry(
            width: math.max(1, constraints.maxWidth - horizontalPadding * 2),
            studio: studio,
            cardWidth: cardWidth,
            textScaler: MediaQuery.textScalerOf(context),
          );
          _geometry = geometry;
          _gridTop = _desktopTopPadding;
          if (_hotItems.isNotEmpty) {
            _gridTop +=
                _desktopTopPadding +
                DesktopHotBanner.heightFor(
                  constraints.maxWidth - horizontalPadding * 2,
                );
          }
          final delegate = SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: geometry.columns,
            mainAxisSpacing: DesktopFeedLayout.spacing,
            crossAxisSpacing: DesktopFeedLayout.spacing,
            mainAxisExtent: geometry.itemExtent,
          );
          final skeletonCount =
              geometry.columns *
              math
                  .max(2, (constraints.maxHeight / geometry.itemExtent).ceil())
                  .toInt();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            controller.configureDesktopViewport(
              columns: geometry.columns,
              viewportHeight: constraints.maxHeight,
              itemExtent: geometry.itemExtent + DesktopFeedLayout.spacing,
            );
          });
          return Stack(
            children: [
              Positioned.fill(
                child: Obx(() {
                  final state = controller.loadingState.value;
                  return DesktopContentMotion(
                    revision: state.dataOrNull ?? state.runtimeType,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onDesktopScroll,
                      child: refreshIndicator(
                        key: controller.refreshKey,
                        onRefresh: controller.onRefresh,
                        child: CustomScrollView(
                          controller: controller.scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          scrollCacheExtent: ScrollCacheExtent.pixels(
                            constraints.maxHeight,
                          ),
                          slivers: [
                            if (_hotItems.isNotEmpty)
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(
                                  horizontalPadding,
                                  _desktopTopPadding,
                                  horizontalPadding,
                                  0,
                                ),
                                sliver: DesktopHotBanner(
                                  items: _hotItems,
                                  onPlay: pushVideoH,
                                ),
                              ),
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(
                                horizontalPadding,
                                _desktopTopPadding,
                                horizontalPadding,
                                0,
                              ),
                              sliver: _buildDesktopBody(
                                delegate,
                                skeletonCount,
                                state,
                              ),
                            ),
                            Obx(() => _buildDesktopFooter(delegate)),
                            const SliverToBoxAdapter(
                              child: SizedBox(height: 32),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
              Positioned(
                right: 24,
                bottom: 24,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _showBackToTop,
                  builder: (context, visible, child) {
                    final duration = DesktopMotion.durationOf(
                      context,
                      visible ? DesktopMotion.enter : DesktopMotion.exit,
                    );
                    return IgnorePointer(
                      ignoring: !visible,
                      child: ExcludeFocus(
                        excluding: !visible,
                        child: AnimatedOpacity(
                          opacity: visible ? 1 : 0,
                          duration: duration,
                          curve: DesktopMotion.curve,
                          child: AnimatedScale(
                            scale: visible ? 1 : .98,
                            duration: duration,
                            curve: DesktopMotion.curve,
                            child: child,
                          ),
                        ),
                      ),
                    );
                  },
                  child: FloatingActionButton.small(
                    heroTag: 'desktop-recommendation-top',
                    tooltip: context.l10n.desktopShortcutBackToTop,
                    onPressed: controller.animateToTop,
                    child: const Icon(Icons.arrow_upward),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  bool _onDesktopScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    _showBackToTop.value = metrics.pixels > metrics.viewportDimension * 0.6;
    if ((notification is ScrollUpdateNotification ||
            notification is ScrollEndNotification) &&
        metrics.extentAfter <= metrics.viewportDimension) {
      controller.ensureDesktopBuffer();
    }
    return false;
  }

  Widget _buildDesktopBody(
    SliverGridDelegate delegate,
    int skeletonCount,
    LoadingState<List<dynamic>?> state,
  ) {
    return switch (state) {
      Loading() => SliverGrid(
        gridDelegate: delegate,
        delegate: SliverSingleChildDelegate(
          count: skeletonCount,
          child: const DesktopStudioCardSkeleton(),
        ),
      ),
      Success(:final response) when response != null && response.isNotEmpty =>
        SliverGrid.builder(
          gridDelegate: delegate,
          itemCount: response.length,
          itemBuilder: (context, index) {
            final item = response[index];
            return DesktopVideoCard(
              videoItem: item,
              onRemove: () {
                controller.loadingState
                  ..value.data!.remove(item)
                  ..refresh();
              },
            );
          },
        ),
      _ => const SliverToBoxAdapter(child: SizedBox.shrink()),
    };
  }

  Widget _buildDesktopFooter(SliverGridDelegate delegate) {
    final state = controller.loadingState.value;
    final hasContent = state.dataOrNull?.isNotEmpty == true;
    final busy = controller.desktopLoading.value;
    final error = controller.desktopErrorText(context.l10n.desktopFeedFailed);
    final paused = controller.desktopPausedOnEmpty.value;
    final pausedOnLimit = controller.desktopPausedOnLimit.value;
    final followerFilterPaused = controller.desktopFollowerFilterPaused;
    if (state is Loading) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    if (busy && hasContent) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          20,
          DesktopFeedLayout.spacing,
          20,
          0,
        ),
        sliver: SliverGrid(
          gridDelegate: delegate,
          delegate: SliverSingleChildDelegate(
            count: delegate is SliverGridDelegateWithFixedCrossAxisCount
                ? delegate.crossAxisCount
                : 1,
            child: const DesktopStudioCardSkeleton(),
          ),
        ),
      );
    }
    if (error.isNotEmpty && !busy) {
      if (!hasContent) {
        return HttpError(errMsg: error, onReload: controller.desktopRetry);
      }
      return SliverToBoxAdapter(
        child: Center(child: GlassListEnd(retry: controller.desktopRetry)),
      );
    }
    if (error.isNotEmpty || !hasContent || paused || pausedOnLimit) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error.isNotEmpty
                    ? error
                    : followerFilterPaused && !hasContent
                    ? context.l10n.recommendFollowerFilterEmpty
                    : paused && hasContent
                    ? context.l10n.commonNoMore
                    : pausedOnLimit
                    ? context.l10n.desktopFeedContinue
                    : state is Error
                    ? state.errMsg ?? context.l10n.commonNoData
                    : context.l10n.commonNoData,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ColorScheme.of(context).onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: busy ? null : controller.desktopRetry,
                icon: busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: GlassMotion.dots(),
                      )
                    : const Icon(Icons.refresh, size: 18),
                label: Text(
                  busy
                      ? context.l10n.commonLoading
                      : followerFilterPaused && error.isEmpty
                      ? context.l10n.recommendFollowerFilterLoadNext
                      : (paused || pausedOnLimit) && error.isEmpty
                      ? context.l10n.commonContinue
                      : context.l10n.commonTapToRetry,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return const SliverToBoxAdapter(child: SizedBox.shrink());
  }

  SliverGridDelegateWithExtentAndRatio get gridDelegate =>
      SliverGridDelegateWithExtentAndRatio(
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        fixedCrossAxisCount: StudioLayout.mobile
            ? StudioLayout.current.homeColumns
            : null,
        maxCrossAxisExtent: StudioLayout.mobile
            ? (StudioLayout.current.size(.home) ?? StudioArea.home.defaultSize)
                  .toDouble()
            : Pref.recommendCardWidth,
        childAspectRatio: Style.aspectRatio,
        mainAxisExtent: MediaQuery.textScalerOf(context).scale(
          90 + 2.6 * math.max(0, (StudioLayout.current.size(.card) ?? 14) - 14),
        ),
      );

  Widget _buildBody(
    BuildContext context,
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState, {
    Widget? following,
    double gap = 0,
  }) {
    final lastRefreshAt = controller.lastRefreshAt;
    final body = switch (loadingState) {
      Loading() => _buildSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? _recommendationGrid(
                following: following,
                gap: gap,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    controller.onLoadMore();
                  }
                  if (lastRefreshAt != null) {
                    if (lastRefreshAt == index) {
                      return GestureDetector(
                        onTap: () => controller
                          ..animateToTop()
                          ..onRefresh(),
                        child: Card(
                          child: Container(
                            alignment: Alignment.center,
                            padding: const .symmetric(horizontal: 10),
                            child: Text(
                              context.l10n.homeLastSeenRefresh,
                              textAlign: .center,
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                    final actualIndex = index > lastRefreshAt
                        ? index - 1
                        : index;
                    return VideoCardV(
                      videoItem: response[actualIndex],
                      onRemove: () {
                        if (controller.lastRefreshAt != null &&
                            actualIndex < controller.lastRefreshAt!) {
                          controller.lastRefreshAt =
                              controller.lastRefreshAt! - 1;
                        }
                        controller.loadingState
                          ..value.data!.removeAt(actualIndex)
                          ..refresh();
                      },
                    );
                  } else {
                    return VideoCardV(
                      videoItem: response[index],
                      onRemove: () => controller.loadingState
                        ..value.data!.removeAt(index)
                        ..refresh(),
                    );
                  }
                },
                itemCount: lastRefreshAt != null
                    ? response.length + 1
                    : response.length,
              )
            : HttpError(
                errMsg: controller.followerFilterPaused
                    ? context.l10n.recommendFollowerFilterEmpty
                    : null,
                btnText: controller.followerFilterPaused
                    ? context.l10n.recommendFollowerFilterLoadNext
                    : null,
                onReload: controller.followerFilterPaused
                    ? controller.loadNextRecommendations
                    : controller.onReload,
              ),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
    if (following != null && (loadingState.dataOrNull?.isEmpty ?? true)) {
      return SliverMainAxisGroup(slivers: [body, following]);
    }
    if (controller.followerFilterPaused &&
        (loadingState.dataOrNull?.isNotEmpty ?? false)) {
      return SliverMainAxisGroup(
        slivers: [
          body,
          SliverToBoxAdapter(
            child: Center(
              child: TextButton(
                onPressed: controller.loadNextRecommendations,
                child: Text(context.l10n.recommendFollowerFilterLoadNext),
              ),
            ),
          ),
        ],
      );
    }
    return body;
  }

  Widget _recommendationGrid({
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    required Widget? following,
    required double gap,
  }) {
    Widget grid(int offset, int count) => SliverGrid.builder(
      gridDelegate: gridDelegate,
      itemCount: count,
      itemBuilder: (context, index) => itemBuilder(context, index + offset),
    );
    if (following == null) return grid(0, itemCount);
    final boundary = controller.firstMobileBatchLength;
    final split = boundary > 0 ? math.min(boundary, itemCount) : itemCount;
    return SliverMainAxisGroup(
      slivers: [
        grid(0, split),
        following,
        if (split < itemCount)
          SliverPadding(
            padding: EdgeInsets.only(top: math.max(Style.cardSpace, gap)),
            sliver: grid(split, itemCount - split),
          ),
      ],
    );
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(),
    ),
  );
}
