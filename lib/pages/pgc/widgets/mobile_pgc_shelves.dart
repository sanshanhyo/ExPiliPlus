import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/result.dart';
import 'package:ex_piliplus/pages/pgc/desktop_pgc_history.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class PgcShelfHeading extends StatelessWidget {
  const PgcShelfHeading(this.title, {super.key, this.onTap, this.onRefresh});
  final String title;
  final VoidCallback? onTap, onRefresh;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 2),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                        ),
                      ),
                    ),
                    if (onTap != null)
                      Icon(
                        Icons.chevron_right_rounded,
                        color: scheme.onSurfaceVariant,
                        size: 23,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (onRefresh != null)
            IconButton(
              tooltip: context.l10n.commonRefresh,
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
        ],
      ),
    );
  }
}

class MobilePgcTile extends StatelessWidget {
  const MobilePgcTile({
    super.key,
    required this.title,
    required this.cover,
    required this.onTap,
    this.subtitle,
    this.badge,
    this.corner,
    this.history,
  });

  final String? title, cover, subtitle, badge, corner;
  final VoidCallback onTap;
  final HistoryItemModel? history;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      onLongPress: () => showPgcCover(title: title, cover: cover),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetworkImgLayer(
                      src: cover,
                      width: box.maxWidth,
                      height: box.maxHeight,
                      borderRadius: BorderRadius.zero,
                    ),
                    PBadge(text: badge, top: 6, right: 6, size: .small),
                    if (corner?.isNotEmpty == true)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 16, 8, 7),
                            child: Text(
                              corner!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (history?.hasDuration == true)
                      ...history!.progressIndicator(scheme),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(48),
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      fontSize: 14,
                    ),
                  ),
                  if (subtitle?.isNotEmpty == true)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PgcShelfList extends StatelessWidget {
  const PgcShelfList({
    super.key,
    this.controller,
    this.landscape = false,
    required this.count,
    required this.builder,
  });
  final bool landscape;
  final int count;
  final IndexedWidgetBuilder builder;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = landscape
          ? (box.maxWidth * .58).clamp(174.0, 277.0)
          : (box.maxWidth * .30).clamp(104.0, 155.0);
      return SizedBox(
        height:
            width / (landscape ? 16 / 9 : .75) +
            MediaQuery.textScalerOf(context).scale(48),
        child: ListView.separated(
          primary: false,
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: count,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) =>
              SizedBox(width: width, child: builder(context, index)),
        ),
      );
    },
  );
}

class MobilePgcContinue extends StatelessWidget {
  const MobilePgcContinue({super.key, required this.items});
  final List<HistoryItemModel> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        PgcShelfHeading(context.l10n.statisticsContinueWatching),
        PgcShelfList(
          landscape: true,
          count: items.length,
          builder: (context, i) {
            final item = items[i];
            return MobilePgcTile(
              title: item.title,
              subtitle: item.showTitle,
              cover: item.cover,
              history: item,
              onTap: () => DesktopPgcHistory.open(item),
            );
          },
        ),
      ],
    );
  }
}

void _openEpisode(Episode item) {
  if ((item.episodeId ?? 0) > 0 && item.published != 0) {
    PageUtils.viewPgc(seasonId: item.seasonId, epId: item.episodeId);
  } else {
    PageUtils.browsePgc(seasonId: item.seasonId);
  }
}

class MobilePgcCalendar extends StatefulWidget {
  const MobilePgcCalendar({
    super.key,
    required this.days,
    this.full = false,
    this.initial,
    required this.onFollowChanged,
  });
  final List<TimelineResult> days;
  final VoidCallback onFollowChanged;
  final bool full;
  final int? initial;

  @override
  State<MobilePgcCalendar> createState() => _MobilePgcCalendarState();
}

class _MobilePgcCalendarState extends State<MobilePgcCalendar> {
  late int _day =
      widget.initial ??
      math.max(0, widget.days.indexWhere((day) => day.isToday == 1));
  final _busy = <int>{};

  Future<void> _subscribe(Episode episode) async {
    final id = episode.seasonId;
    if (id == null || !_busy.add(id)) return;
    setState(() {});
    try {
      final result = await VideoHttp.pgcAdd(seasonId: id);
      if (!mounted) return;
      if (result.isSuccess) {
        for (final day in widget.days) {
          for (final other in day.episodes ?? const <Episode>[]) {
            if (other.seasonId == id) other.follow = 1;
          }
        }
        widget.onFollowChanged();
      }
      result.toast();
    } catch (error) {
      if (mounted) SmartDialog.showToast(error.toString());
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    if (days.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final scheme = ColorScheme.of(context);
    final selected = math.min(_day, days.length - 1);
    final effects = VisualEffects.of(context);
    final episodes = [...?days[selected].episodes]
      ..sort((a, b) => (a.pubTime ?? '').compareTo(b.pubTime ?? ''));
    final weekdays = [
      l.weekdayMondayShort,
      l.weekdayTuesdayShort,
      l.weekdayWednesdayShort,
      l.weekdayThursdayShort,
      l.weekdayFridayShort,
      l.weekdaySaturdayShort,
      l.weekdaySundayShort,
    ];
    final dates = DefaultTabController(
      key: ValueKey(days.length),
      length: days.length,
      initialIndex: selected,
      animationDuration: effects.duration(220),
      child: TabBar(
        onTap: (i) => setState(() => _day = i),
        tabAlignment: TabAlignment.start,
        isScrollable: true,
        dividerHeight: 0,
        labelPadding: const EdgeInsets.symmetric(horizontal: 7),
        padding: const EdgeInsets.symmetric(horizontal: 9),
        indicatorSize: TabBarIndicatorSize.tab,
        indicatorPadding: const EdgeInsets.symmetric(
          horizontal: 2,
          vertical: 4,
        ),
        indicator: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.primary.withValues(alpha: .20)),
          color: scheme.primary.withValues(alpha: .15),
        ),
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        tabs: [
          for (final day in days)
            Tab(
              height: math.max(
                58,
                MediaQuery.textScalerOf(context).scale(41) + 13,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      day.isToday == 1
                          ? l.homeToday
                          : (day.dayOfWeek ?? 0) >= 1 && day.dayOfWeek! <= 7
                          ? weekdays[day.dayOfWeek! - 1]
                          : '',
                      style: const TextStyle(fontSize: 12, height: 1.25),
                    ),
                    Text(
                      day.date ?? '',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    return Column(
      children: [
        if (!widget.full)
          PgcShelfHeading(
            l.homePgcSchedule,
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => Scaffold(
                    appBar: LibraryAppBar(title: Text(l.homePgcSchedule)),
                    body: SafeArea(
                      top: false,
                      child: MobilePgcCalendar(
                        days: days,
                        full: true,
                        initial: selected,
                        onFollowChanged: widget.onFollowChanged,
                      ),
                    ),
                  ),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
        dates,
        const SizedBox(height: 10),
        if (episodes.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l.commonNoData),
          )
        else if (widget.full)
          Expanded(
            child: ListView.builder(
              key: ValueKey(selected),
              itemCount: episodes.length,
              itemBuilder: (context, i) {
                final ep = episodes[i];
                return ListTile(
                  onTap: () => _openEpisode(ep),
                  leading: Text(
                    ep.pubTime ?? '',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  title: Text(
                    ep.title ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: ep.pubIndex == null ? null : Text(ep.pubIndex!),
                  trailing: ep.follow == 1
                      ? Icon(Icons.check_circle_rounded, color: scheme.primary)
                      : IconButton.filledTonal(
                          tooltip: l.videoFollowAnime,
                          onPressed:
                              ep.seasonId == null || _busy.contains(ep.seasonId)
                              ? null
                              : () => _subscribe(ep),
                          icon: _busy.contains(ep.seasonId)
                              ? const GlassMotion.ring()
                              : const Icon(Icons.add_rounded),
                        ),
                );
              },
            ),
          )
        else
          PgcShelfList(
            key: ValueKey(selected),
            count: episodes.length,
            builder: (context, i) {
              final item = episodes[i];
              return MobilePgcTile(
                title: item.title,
                cover: item.cover,
                subtitle: item.pubIndex,
                corner: item.pubTime,
                badge: item.follow == 1 ? l.homeFollowingAnime : null,
                onTap: () => _openEpisode(item),
              );
            },
          ),
      ],
    );
  }
}
