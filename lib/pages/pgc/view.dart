import 'package:ex_piliplus/common/widgets/glass_motion.dart';

import 'dart:math';

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/button/more_btn.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/fav_type.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models_new/fav/fav_pgc/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_index_result/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/result.dart';
import 'package:ex_piliplus/pages/pgc/controller.dart';
import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_hero.dart';
import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_rows.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/pages/pgc/widgets/pgc_card_v.dart';
import 'package:ex_piliplus/pages/pgc/widgets/pgc_card_v_timeline.dart';
import 'package:ex_piliplus/pages/pgc_index/controller.dart';
import 'package:ex_piliplus/pages/pgc_index/view.dart';
import 'package:ex_piliplus/pages/pgc_index/widgets/pgc_card_v_pgc_index.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart' show tabBarView;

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
    final ThemeData theme = Theme.of(context);
    return refreshIndicator(
      key: controller.refreshKey,
      onRefresh: controller.onRefresh,
      child: CustomScrollView(
        controller: controller.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          _buildFollow(theme),
          if (controller.showPgcTimeline)
            SliverToBoxAdapter(
              child: SizedBox(
                height:
                    Grid.smallCardWidth / 2 / 0.75 +
                    MediaQuery.textScalerOf(context).scale(96),
                child: Obx(
                  () => _buildTimeline(theme, controller.timelineState.value),
                ),
              ),
            ),
          ..._buildRcmd(theme),
        ],
      ),
    );
  }

  void _openIndex([int selected = 0]) {
    if (widget.tabType == HomeTabType.bangumi) {
      Get.to(const PgcIndexPage());
    } else {
      final titles = [
        context.l10n.homeAllMedia,
        context.l10n.homeMovies,
        context.l10n.homeTvShows,
        context.l10n.homeDocumentaries,
        context.l10n.homeVarietyShows,
      ];
      List<int> types = const [102, 2, 5, 3, 7];
      Get.to(
        Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            title: Text(context.l10n.homeMediaIndex),
          ),
          body: DefaultTabController(
            length: types.length,
            initialIndex: selected,
            child: Builder(
              builder: (context) {
                return Column(
                  children: [
                    ViewSafeArea(
                      child: TabBar(
                        isScrollable: PlatformUtils.isDesktop,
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

  Widget _buildTimeline(
    ThemeData theme,
    LoadingState<List<TimelineResult>?> loadingState,
  ) => switch (loadingState) {
    Loading() => m3eLoading,
    Success(:final response) =>
      response != null && response.isNotEmpty
          ? Builder(
              builder: (context) {
                final initialIndex = max(
                  0,
                  response.indexWhere((item) => item.isToday == 1),
                );
                return DefaultTabController(
                  initialIndex: initialIndex,
                  length: response.length,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 16),
                          Text(
                            context.l10n.homePgcSchedule,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TabBar(
                              isScrollable: true,
                              tabAlignment: TabAlignment.start,
                              dividerHeight: 0,
                              overlayColor: const WidgetStatePropertyAll(
                                Colors.transparent,
                              ),
                              splashFactory: NoSplash.splashFactory,
                              padding: const EdgeInsets.only(right: 10),
                              indicatorPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 10,
                              ),
                              indicator: BoxDecoration(
                                color: theme.colorScheme.secondaryContainer,
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(20),
                                ),
                              ),
                              indicatorSize: TabBarIndicatorSize.tab,
                              labelColor:
                                  theme.colorScheme.onSecondaryContainer,
                              labelStyle:
                                  TabBarTheme.of(
                                    context,
                                  ).labelStyle?.copyWith(fontSize: 14) ??
                                  const TextStyle(fontSize: 14),
                              dividerColor: Colors.transparent,
                              tabs: response.map(
                                (item) {
                                  return Tab(
                                    text:
                                        '${item.date} ${item.isToday == 1 ? context.l10n.homeToday : context.l10n.homeWeekday(
                                                [
                                                  context.l10n.weekdayMondayShort,
                                                  context.l10n.weekdayTuesdayShort,
                                                  context.l10n.weekdayWednesdayShort,
                                                  context.l10n.weekdayThursdayShort,
                                                  context.l10n.weekdayFridayShort,
                                                  context.l10n.weekdaySaturdayShort,
                                                  context.l10n.weekdaySundayShort,
                                                ][item.dayOfWeek! - 1],
                                              )}',
                                  );
                                },
                              ).toList(),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          physics: const NeverScrollableScrollPhysics(),
                          children: response.map((item) {
                            final episodes = item.episodes;
                            if (episodes == null || episodes.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              scrollDirection: Axis.horizontal,
                              itemCount: episodes.length,
                              padding: EdgeInsets.zero,
                              itemBuilder: (context, index) {
                                return Container(
                                  width: Grid.smallCardWidth / 2,
                                  margin: EdgeInsets.only(
                                    left: Style.safeSpace,
                                    right: index == episodes.length - 1
                                        ? Style.safeSpace
                                        : 0,
                                  ),
                                  child: PgcCardVTimeline(
                                    item: episodes[index],
                                  ),
                                );
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                );
              },
            )
          : const SizedBox.shrink(),
    Error(:final errMsg) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: controller.queryPgcTimeline,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        child: Text(
          errMsg ?? '',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  };

  List<Widget> _buildRcmd(ThemeData theme) => [
    _buildRcmdTitle(theme),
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

  Widget _buildRcmdTitle(ThemeData theme) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.only(
        top: 10,
        bottom: 10,
        left: 16,
        right: 10,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            context.l10n.homeRecommendations,
            style: theme.textTheme.titleMedium,
          ),
          moreTextButton(
            padding: const EdgeInsets.symmetric(vertical: 2),
            onTap: _openIndex,
            text: context.l10n.commonViewAll,
            color: theme.colorScheme.secondary,
          ),
        ],
      ),
    ),
  );

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Grid.smallCardWidth * 0.6,
    childAspectRatio: 0.75,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(50),
  );

  Widget _buildRcmdBody(LoadingState<List<PgcIndexItem>?> loadingState) {
    return switch (loadingState) {
      Loading() => const SliverToBoxAdapter(),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverGrid.builder(
                gridDelegate: gridDelegate,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    controller.onLoadMore();
                  }
                  return PgcCardVPgcIndex(item: response[index]);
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

  Widget _buildFollow(ThemeData theme) => SliverToBoxAdapter(
    child: Obx(
      () => controller.accountService.isLogin.value
          ? Column(
              children: [
                _buildFollowTitle(theme),
                SizedBox(
                  height:
                      Grid.smallCardWidth / 2 / 0.75 +
                      MediaQuery.textScalerOf(context).scale(50),
                  child: Obx(
                    () => _buildFollowBody(controller.followState.value),
                  ),
                ),
              ],
            )
          : const SizedBox.shrink(),
    ),
  );

  Widget _buildFollowTitle(ThemeData theme) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: Row(
      children: [
        Obx(
          () => Text(
            widget.tabType == HomeTabType.bangumi
                ? context.l10n.homeRecentAnime(
                    controller.followCount.value == -1
                        ? ''
                        : ' ${controller.followCount.value}',
                  )
                : context.l10n.homeRecentSeries(
                    controller.followCount.value == -1
                        ? ''
                        : ' ${controller.followCount.value}',
                  ),
            style: theme.textTheme.titleMedium,
          ),
        ),
        const Spacer(),
        IconButton(
          tooltip: context.l10n.commonRefresh,
          onPressed: () => controller
            ..followPage = 1
            ..followEnd = false
            ..queryPgcFollow(),
          icon: const Icon(
            Icons.refresh,
            size: 20,
          ),
        ),
        Obx(
          () => controller.accountService.isLogin.value
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: moreTextButton(
                    text: context.l10n.commonViewAll,
                    onTap: () => Get.toNamed(
                      '/fav',
                      arguments: widget.tabType == HomeTabType.bangumi
                          ? FavTabType.bangumi.index
                          : FavTabType.cinema.index,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: theme.colorScheme.secondary,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );

  Widget _buildFollowBody(LoadingState<List<FavPgcItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => m3eLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? ListView.builder(
                controller: controller.followController,
                scrollDirection: Axis.horizontal,
                itemCount: response.length,
                padding: EdgeInsets.zero,
                itemBuilder: (context, index) {
                  if (index == response.length - 1) {
                    controller.queryPgcFollow(false);
                  }
                  return Container(
                    width: Grid.smallCardWidth / 2,
                    margin: EdgeInsets.only(
                      left: Style.safeSpace,
                      right: index == response.length - 1 ? Style.safeSpace : 0,
                    ),
                    child: PgcCardV(item: response[index]),
                  );
                },
              )
            : Center(
                child: Text(
                  widget.tabType == HomeTabType.bangumi
                      ? context.l10n.homeNoAnime
                      : context.l10n.homeNoSeries,
                ),
              ),
      Error(:final errMsg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        child: Text(
          errMsg ?? '',
          textAlign: TextAlign.center,
        ),
      ),
    };
  }
}
