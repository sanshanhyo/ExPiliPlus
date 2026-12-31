import 'package:yuri/pages/home/widgets/mobile_home_fallback.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/glass_motion.dart';

import 'dart:math';

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/pages/pgc/widgets/mobile_pgc_shelves.dart';
import 'package:yuri/pages/pgc/widgets/mobile_pgc_spotlight.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/scroll_physics.dart';
import 'package:yuri/common/widgets/view_safe_area.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/fav_type.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/models_new/pgc/pgc_index_result/list.dart';
import 'package:yuri/pages/pgc/controller.dart';
import 'package:yuri/pages/pgc/widgets/desktop_pgc_hero.dart';
import 'package:yuri/pages/pgc/widgets/desktop_pgc_rows.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/pages/pgc_index/controller.dart';
import 'package:yuri/pages/pgc_index/view.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/scroll_physics.dart' show tabBarView;

import 'package:get/get.dart';

class PgcPage extends StatefulWidget {
  const PgcPage({
    super.key,
    required this.tabType,
  });

  final HomeTabType tabType;

  @override
  State<PgcPage> createState() => _PgcPageState();
}

class _PgcPageState extends State<PgcPage> with AutomaticKeepAliveClientMixin {
  late final PgcController controller;

  @override
  void initState() {
    controller = Get.put(
      PgcController(tabType: widget.tabType),
      tag: widget.tabType.name,
    );
    super.initState();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (PlatformUtils.isDesktop) return _desktop(context);
    return refreshIndicator(
      key: controller.refreshKey,
      onRefresh: controller.onRefresh,
      child: CustomScrollView(
        controller: controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          ?MobileHomeFallback.sliverOf(context),
          SliverToBoxAdapter(
            child: Obx(() {
              final items = controller.loadingState.value.dataOrNull;
              if (items == null || items.isEmpty) {
                return const SizedBox.shrink();
              }
              return MobilePgcSpotlight(
                key: ValueKey(controller.accountEpoch.value),
                items: items,
                anime: widget.tabType == HomeTabType.bangumi,
                onFollowChanged: controller.refreshPgcFollow,
                onBrowse: (id) => PageUtils.browsePgc(seasonId: id),
                onPlay: (id) => PageUtils.viewPgc(seasonId: id),
              );
            }),
          ),
          SliverToBoxAdapter(
            child: Obx(
              () => MobilePgcContinue(items: controller.history.value),
            ),
          ),
          SliverToBoxAdapter(child: Obx(_follow)),
          if (controller.showPgcTimeline)
            SliverToBoxAdapter(
              child: Obx(() {
                final state = controller.timelineState.value;
                if (state is Error) {
                  return TextButton.icon(
                    onPressed: controller.queryPgcTimeline,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.l10n.homePgcSchedule),
                  );
                }
                final days = state.dataOrNull;
                if (days == null || days.isEmpty) {
                  return const SizedBox.shrink();
                }
                return MobilePgcCalendar(
                  key: ValueKey((
                    controller.accountEpoch.value,
                    days.first.dateTs,
                  )),
                  days: days,
                  onFollowChanged: controller.refreshPgcFollow,
                );
              }),
            ),
          ..._buildRcmd(),
        ],
      ),
    );
  }

  void _openIndex([int selected = 0]) {
    if (widget.tabType == HomeTabType.bangumi) {
      MobilePageRoute.open<void>(const PgcIndexPage());
    } else {
      final titles = [
        context.l10n.homeAllMedia,
        context.l10n.homeMovies,
        context.l10n.homeTvShows,
        context.l10n.homeDocumentaries,
        context.l10n.homeVarietyShows,
      ];
      List<int> types = const [102, 2, 5, 3, 7];
      MobilePageRoute.open<void>(
        Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: PlatformUtils.isDesktop
              ? AppBar(title: Text(context.l10n.homeMediaIndex))
              : LibraryAppBar(title: Text(context.l10n.homeMediaIndex)),
          body: DefaultTabController(
            animationDuration: PlatformUtils.isMobile ? MobilePageRoute.tabDuration(context) : null,
            length: types.length,
            initialIndex: selected,
            child: Builder(
              builder: (context) {
                return Column(
                  children: [
                    ViewSafeArea(
                      child: TabBar(
                        isScrollable: true,
                        tabs: titles.map((title) => Tab(text: title)).toList(),
                        onTap: (index) {
                          try {
                            if (!DefaultTabController.of(
                              context,
                            ).indexIsChanging) {
                              Get.find<PgcIndexController>(
                                tag: types[index].toString(),
                              ).animateToTop();
                            }
                          } catch (_) {}
                        },
                      ),
                    ),
                    Expanded(
                      child: tabBarView(
                        children: types
                            .map(
                              (type) => PgcIndexPage(indexType: type),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    }
  }

  Widget _desktop(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final inset = (width * .036).clamp(16.0, 72.0);
      final gap = width < 700 ? 12.0 : 18.0;
      final available = width - inset * 2;
      final count = max(
        1,
        ((available + gap) / (width < 700 ? 148 : 188)).floor(),
      );
      final posterWidth = (available - (count - 1) * gap) / count;
      final textHeight = MediaQuery.textScalerOf(context).scale(48);
      final isAnime = widget.tabType == HomeTabType.bangumi;
      return refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            Obx(() {
              final items = controller.loadingState.value.dataOrNull;
              if (items == null || items.isEmpty) {
                return const SliverToBoxAdapter();
              }
              return DesktopPgcHero(
                key: ValueKey(controller.accountEpoch.value),
                items: items,
                isBangumi: isAnime,
                scrollController: controller.scrollController,
                onFollowChanged: controller.refreshPgcFollow,
              );
            }),
            SliverToBoxAdapter(
              child: Obx(() {
                final items = controller.history.value;
                return items.isEmpty
                    ? const SizedBox.shrink()
                    : DesktopPgcContinueRow(items: items, inset: inset);
              }),
            ),
            SliverToBoxAdapter(
              child: DesktopPgcRows(controller: controller, inset: inset),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(inset, 24, inset, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.homeRecommendations,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          onPressed: _openIndex,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(context.l10n.commonViewAll),
                              const Icon(Icons.chevron_right_rounded, size: 18),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!isAnime) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          for (final (index, title) in [
                            context.l10n.homeMovies,
                            context.l10n.homeTvShows,
                            context.l10n.homeDocumentaries,
                            context.l10n.homeVarietyShows,
                          ].indexed)
                            ActionChip(
                              label: Text(title),
                              onPressed: () => _openIndex(index + 1),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, 0, inset, 80),
              sliver: Obx(() {
                final state = controller.loadingState.value;
                if (state is Loading) {
                  return const SliverToBoxAdapter(
                    child: SizedBox(
                      height: 200,
                      child: Center(child: GlassMotion.dots()),
                    ),
                  );
                }
                final items = state.dataOrNull;
                if (items == null || items.isEmpty) {
                  return HttpError(
                    errMsg: state is Error ? state.errMsg : null,
                    onReload: controller.onReload,
                  );
                }
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: count,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: gap,
                    mainAxisExtent: posterWidth / .75 + textHeight,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    if (index == items.length - 1) controller.onLoadMore();
                    return DesktopPgcPoster(item: items[index]);
                  },
                );
              }),
            ),
          ],
        ),
      );
    },
  );

  Widget _follow() {
    if (!controller.accountService.isLogin.value) {
      return const SizedBox.shrink();
    }
    final l = context.l10n;
    final anime = widget.tabType == HomeTabType.bangumi;
    final count = controller.followCount.value;
    final suffix = count > 0 ? '  $count' : '';
    final state = controller.followState.value;
    final items = state.dataOrNull;
    return Column(
      children: [
        PgcShelfHeading(
          anime ? l.homeRecentAnime(suffix) : l.homeRecentSeries(suffix),
          onTap: () => Get.toNamed(
            '/fav',
            arguments: (anime ? FavTabType.bangumi : FavTabType.cinema).index,
          ),
          onRefresh: controller.refreshPgcFollow,
        ),
        if (state is Loading)
          const GlassMotion.dots()
        else if (state is Error)
          TextButton(
            onPressed: controller.refreshPgcFollow,
            child: Text(l.commonRefresh),
          )
        else if (items != null && items.isNotEmpty)
          PgcShelfList(
            controller: controller.followController,
            count: items.length,
            builder: (context, i) {
              if (i == items.length - 1) controller.queryPgcFollow(false);
              final item = items[i];
              return MobilePgcTile(
                title: item.title,
                cover: item.cover,
                subtitle: item.progress ?? item.newEp?.indexShow,
                badge: item.badge,
                corner: item.isFinish == 0 ? item.renewalTime : null,
                onTap: () => PageUtils.browsePgc(seasonId: item.seasonId),
              );
            },
          )
        else
          Text(anime ? l.homeNoAnime : l.homeNoSeries),
      ],
    );
  }

  List<Widget> _buildRcmd() => [
    SliverToBoxAdapter(
      child: PgcShelfHeading(
        context.l10n.homeRecommendations,
        onTap: _openIndex,
      ),
    ),
    if (widget.tabType == HomeTabType.cinema)
      SliverToBoxAdapter(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(
            spacing: 8,
            children: [
              for (final (index, title) in [
                context.l10n.homeMovies,
                context.l10n.homeTvShows,
                context.l10n.homeDocumentaries,
                context.l10n.homeVarietyShows,
              ].indexed)
                ActionChip(
                  label: Text(title),
                  onPressed: () => _openIndex(index + 1),
                ),
            ],
          ),
        ),
      ),
    SliverPadding(
      padding: const EdgeInsets.only(
        left: Style.safeSpace,
        right: Style.safeSpace,
        bottom: 100,
      ),
      sliver: Obx(
        () => _buildRcmdBody(controller.loadingState.value),
      ),
    ),
  ];

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Grid.smallCardWidth * 0.6,
    childAspectRatio: 0.75,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(50),
  );

  Widget _buildRcmdBody(LoadingState<List<PgcIndexItem>?> loadingState) {
    return switch (loadingState) {
      Loading() => const SliverToBoxAdapter(
        child: SizedBox(height: 180, child: Center(child: GlassMotion.dots())),
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    controller.onLoadMore();
                  }
                  final item = response[index];
                  return MobilePgcTile(
                    title: item.title,
                    cover: item.cover,
                    subtitle: item.indexShow,
                    badge: item.badge,
                    corner: item.order,
                    onTap: () => PageUtils.browsePgc(seasonId: item.seasonId),
                  );
                },
                itemCount: response.length,
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }
}
