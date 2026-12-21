import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/fav_type.dart';
import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_index_result/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/result.dart';
import 'package:ex_piliplus/pages/pgc/controller.dart';
import 'package:ex_piliplus/pages/pgc/desktop_pgc_history.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopPgcRows extends StatelessWidget {
  const DesktopPgcRows({
    super.key,
    required this.controller,
    required this.inset,
  });
  final PgcController controller;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final anime = controller.tabType == HomeTabType.bangumi;
    final l = context.l10n;
    return Column(
      children: [
        Obx(() {
          if (!controller.accountService.isLogin.value) {
            return const SizedBox.shrink();
          }
          final state = controller.followState.value;
          final items = state.dataOrNull;
          if (items == null || items.isEmpty) {
            if (state is Error) {
              return TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: Text(l.commonRefresh),
              );
            }
            return const SizedBox.shrink();
          }
          final count = controller.followCount.value;
          final suffix = count > 0 ? '  $count' : '';
          return _Shelf(
            inset: inset,
            title: anime
                ? l.homeRecentAnime(suffix)
                : l.homeRecentSeries(suffix),
            external: controller.followController,
            actions: [
              IconButton(
                tooltip: l.commonRefresh,
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, size: 19),
              ),
              IconButton(
                tooltip: l.commonViewAll,
                onPressed: () => Get.toNamed(
                  '/fav',
                  arguments:
                      (anime ? FavTabType.bangumi : FavTabType.cinema).index,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 20),
              ),
            ],
            count: items.length,
            builder: (context, index) {
              if (index == items.length - 1) controller.queryPgcFollow(false);
              final item = items[index];
              return _Tile(
                title: item.title,
                cover: item.cover,
                subtitle: item.progress ?? item.newEp?.indexShow,
                badge: item.badge,
                corner: item.isFinish == 0 ? item.renewalTime : null,
                onTap: () => PageUtils.viewPgc(seasonId: item.seasonId),
              );
            },
          );
        }),
        if (controller.showPgcTimeline)
          Obx(() {
            final days = controller.timelineState.value.dataOrNull;
            if (days == null || days.isEmpty) return const SizedBox.shrink();
            return _Calendar(
              key: ValueKey(days.first.dateTs ?? days.first.date),
              days: days,
              inset: inset,
            );
          }),
      ],
    );
  }

  void _refresh() {
    if (controller.followLoading) return;
    controller
      ..followPage = 1
      ..followEnd = false
      ..queryPgcFollow();
  }
}

class DesktopPgcContinueRow extends StatelessWidget {
  const DesktopPgcContinueRow({
    super.key,
    required this.items,
    required this.inset,
  });
  final List<HistoryItemModel> items;
  final double inset;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return _Shelf(
      inset: inset,
      title: context.l10n.statisticsContinueWatching,
      landscape: true,
      count: items.length,
      builder: (context, index) {
        final item = items[index];
        return _Tile(
          title: item.title,
          subtitle: item.showTitle,
          cover: item.cover,
          history: item,
          onTap: () => DesktopPgcHistory.open(item),
        );
      },
    );
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({super.key, required this.days, required this.inset});
  final List<TimelineResult> days;
  final double inset;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late int selected = math.max(
    0,
    widget.days.indexWhere((day) => day.isToday == 1),
  );
  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    final index = math.min(days.length - 1, selected);
    final episodes = days[index].episodes;
    final l = context.l10n;
    final weekdays = [
      l.weekdayMondayShort,
      l.weekdayTuesdayShort,
      l.weekdayWednesdayShort,
      l.weekdayThursdayShort,
      l.weekdayFridayShort,
      l.weekdaySaturdayShort,
      l.weekdaySundayShort,
    ];
    final scheme = ColorScheme.of(context);
    return _Shelf(
      title: l.homePgcSchedule,
      inset: widget.inset,
      listKey: ValueKey(index),
      header: DefaultTabController(
        length: days.length,
        initialIndex: index,
        child: TabBar(
          onTap: (value) => setState(() => selected = value),
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerHeight: 0,
          indicatorSize: TabBarIndicatorSize.tab,
          indicatorPadding: const EdgeInsets.symmetric(
            horizontal: 3,
            vertical: 4,
          ),
          indicator: BoxDecoration(
            color: scheme.onSurface,
            borderRadius: BorderRadius.circular(24),
          ),
          labelColor: scheme.surface,
          unselectedLabelColor: scheme.onSurfaceVariant,
          tabs: [
            for (final day in days)
              Tab(
                height: 42,
                text: [
                  if (day.date != null) day.date!,
                  if (day.isToday == 1)
                    l.homeToday
                  else if (day.dayOfWeek case final int weekday
                      when weekday >= 1 && weekday <= 7)
                    l.homeWeekday(weekdays[weekday - 1]),
                ].join('  '),
              ),
          ],
        ),
      ),
      count: episodes?.length ?? 0,
      builder: (context, i) {
        final item = episodes![i];
        return _Tile(
          title: item.title,
          cover: item.cover,
          subtitle: item.pubIndex,
          corner: item.pubTime,
          badge: item.follow == 1 ? l.homeFollowingAnime : null,
          onTap: () =>
              PageUtils.viewPgc(seasonId: item.seasonId, epId: item.episodeId),
        );
      },
    );
  }
}

class _Shelf extends StatefulWidget {
  const _Shelf({
    required this.inset,
    required this.title,
    required this.count,
    required this.builder,
    this.landscape = false,
    this.actions = const [],
    this.header,
    this.external,
    this.listKey,
  });
  final String title;
  final double inset;
  final int count;
  final IndexedWidgetBuilder builder;
  final bool landscape;
  final List<Widget> actions;
  final Widget? header;
  final ScrollController? external;
  final Key? listKey;
  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  final _local = ScrollController(keepScrollOffset: false);
  ScrollController get _scroll => widget.external ?? _local;
  @override
  void dispose() {
    _local.dispose();
    super.dispose();
  }

  void _move(double delta) {
    if (!_scroll.hasClients) return;
    final target = (_scroll.offset + delta).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    if (DesktopMotion.reduced(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: DesktopMotion.enter,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 20, left: widget.inset, right: widget.inset),
    child: LayoutBuilder(
      builder: (context, box) {
        const gap = 16.0;
        final width = box.maxWidth;
        final n = math.max(
          1,
          ((width + gap) / (widget.landscape ? 300 : 176)).round(),
        );
        final size = (width + gap) / n - gap;
        final step = (size + gap) * n;
        final labels = MaterialLocalizations.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.4,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ...widget.actions,
                if (widget.count > n) ...[
                  IconButton(
                    tooltip: labels.previousPageTooltip,
                    onPressed: () => _move(-step),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    tooltip: labels.nextPageTooltip,
                    onPressed: () => _move(step),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ],
            ),
            if (widget.header != null) widget.header!,
            const SizedBox(height: 10),
            if (widget.count == 0)
              Text(context.l10n.commonNoData)
            else
              SizedBox(
                height:
                    size / (widget.landscape ? 16 / 9 : .75) +
                    MediaQuery.textScalerOf(context).scale(48),
                child: ListView.separated(
                  key: widget.listKey,
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.zero,
                  itemCount: widget.count,
                  separatorBuilder: (_, _) => const SizedBox(width: gap),
                  itemBuilder: (context, i) =>
                      SizedBox(width: size, child: widget.builder(context, i)),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class DesktopPgcPoster extends StatelessWidget {
  const DesktopPgcPoster({super.key, required this.item});
  final PgcIndexItem item;
  @override
  Widget build(BuildContext context) => _Tile(
    title: item.title,
    cover: item.cover,
    badge: item.badge,
    corner: item.order,
    subtitle: item.indexShow,
    onTap: () => PageUtils.viewPgc(seasonId: item.seasonId),
  );
}

class _Tile extends StatefulWidget {
  const _Tile({
    required this.title,
    required this.cover,
    required this.subtitle,
    required this.onTap,
    this.badge,
    this.corner,
    this.history,
  });
  final String? title, cover, subtitle, badge, corner;
  final VoidCallback onTap;
  final HistoryItemModel? history;
  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool active = false;
  void _show() => showPgcCover(title: widget.title, cover: widget.cover);
  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final history = widget.history;
    final ratio = history == null ? 0.75 : 16 / 9;
    return InkWell(
      onTap: widget.onTap,
      onSecondaryTap: _show,
      onLongPress: _show,
      onHighlightChanged: (value) => setState(() => active = value),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      onHover: (value) => setState(() => active = value),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: ratio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedScale(
                      scale: active ? 1.045 : 1,
                      duration: DesktopMotion.durationOf(context),
                      curve: Curves.easeOutCubic,
                      child: NetworkImgLayer(
                        src: widget.cover,
                        width: box.maxWidth,
                        height: box.maxHeight,
                        borderRadius: BorderRadius.zero,
                        desktopMotion: true,
                      ),
                    ),
                    PBadge(text: widget.badge, top: 8, right: 8),
                    PBadge(
                      text: widget.corner,
                      left: 8,
                      bottom: 8,
                      type: .gray,
                    ),
                    if (history != null && history.hasDuration)
                      ...history.progressIndicator(scheme),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.title ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: active ? scheme.primary : scheme.onSurface,
            ),
          ),
          if (widget.subtitle case final String text when text.isNotEmpty)
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
