import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/localized_server_text.dart';
import 'package:material_ui/material_ui.dart';

/// Neither sort nor paging mutates the server list used for autoplay.
class MobilePgcEpisodes extends StatefulWidget {
  const MobilePgcEpisodes({
    super.key,
    required this.item,
    required this.onPlay,
    required this.onSeason,
    this.current,
    this.controller,
    this.sliver = false,
    this.onOpenAll,
    this.playingIndicator,
    this.liveProgress,
  });

  final PgcInfoModel item;
  final EpisodeItem? current;
  final ValueChanged<EpisodeItem> onPlay;
  final ValueChanged<int> onSeason;
  final ScrollController? controller;
  final bool sliver;
  final VoidCallback? onOpenAll;
  final Widget? playingIndicator;
  final Widget? liveProgress;

  @override
  State<MobilePgcEpisodes> createState() => _EpisodesState();
}

class _EpisodesState extends State<MobilePgcEpisodes>
    with LibraryLayoutMixin<MobilePgcEpisodes> {
  static const _chunk = 50;
  int _group = -1;
  int _range = 0;
  bool _reverse = false;

  PgcInfoModel get item => widget.item;
  List<EpisodeItem> get episodes =>
      (_group < 0 ? item.episodes : item.sections?[_group].episodes) ??
      const [];

  @override
  LibraryLayout get defaultLibraryLayout => item.type == 2
      ? LibraryLayout.grid
      : episodes.length > _chunk
      ? LibraryLayout.compact
      : LibraryLayout.list;

  @override
  String get libraryKey => 'pgcEpisodes_${defaultLibraryLayout.name}';

  bool _selected(EpisodeItem ep) {
    final current = widget.current;
    if (current == null) return false;
    if (identical(current, ep)) return true;
    final id = ep.epId ?? ep.id;
    return id != null && id > 0 && id == (current.epId ?? current.id);
  }

  void _locate() {
    _group = -1;
    if (!item.hasEpisodes || !episodes.any(_selected)) {
      final sections = item.sections ?? const [];
      _group = sections.indexWhere((s) => s.episodes?.any(_selected) == true);
      if (_group == -1 && !item.hasEpisodes) {
        _group = sections.indexWhere((s) => s.episodes?.isNotEmpty == true);
      }
    }
    final index = episodes.indexWhere(_selected);
    _range = index < 0
        ? 0
        : (_reverse ? episodes.length - 1 - index : index) ~/ _chunk;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_rangeController.hasClients) return;
      final viewport = _rangeController.position;
      final offset = 106.0 * _range;
      if (offset < viewport.pixels ||
          offset + 106 > viewport.pixels + viewport.viewportDimension) {
        viewport.jumpTo(offset.clamp(0.0, viewport.maxScrollExtent));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void didUpdateWidget(MobilePgcEpisodes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.item != oldWidget.item || widget.current != oldWidget.current) {
      _locate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = episodes;
    final layout = libraryLayout;
    final length = list.length;
    final start = _range * _chunk;
    final visible = (length - start).clamp(0, _chunk);
    Widget tile(BuildContext context, int i) {
      final index = _reverse ? length - 1 - start - i : start + i;
      final episode = list[index];
      final active = _selected(episode);
      final progress = item.userStatus?.progress;
      final seconds = (episode.duration ?? 0) ~/ 1000;
      final watched = progress?.lastTime ?? 0;
      final recorded =
          progress?.lastEpId != null &&
          (episode.epId ?? episode.id) == progress?.lastEpId &&
          seconds > 0 &&
          (watched > 0 || watched == -1);
      return _EpisodeTile(
        key: ValueKey((item.seasonId, _group, index)),
        episode: episode,
        number: index + 1,
        fallback: item.cover,
        layout: layout,
        active: active,
        indicator: active ? widget.playingIndicator : null,
        progress: active && widget.liveProgress != null
            ? widget.liveProgress
            : recorded
            ? GlassProgress(
                value: watched == -1 ? 1 : watched / seconds,
                height: 3,
              )
            : null,
        onTap: () => widget.onPlay(episode),
      );
    }

    final slivers = [
      SliverToBoxAdapter(child: _toolbar(context, layout)),
      if (length == 0)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text(context.l10n.videoNoEpisodes)),
          ),
        )
      else if (layout == LibraryLayout.list)
        SliverList.builder(itemCount: visible, itemBuilder: tile)
      else
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.crossAxisExtent;
            final numbers = layout == LibraryLayout.compact;
            final text = MediaQuery.textScalerOf(context).scale(14);
            final columns = numbers
                ? (width / math.max(58, text * 3.8)).floor().clamp(1, 9)
                : (width / 165).round().clamp(2, 5);
            final cell = (width - (columns - 1) * 10) / columns;
            return SliverGrid.builder(
              itemCount: visible,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: numbers
                    ? math.max(48, text * 2.5)
                    : cell * .65 + text * 3.1 + 14,
              ),
              itemBuilder: tile,
            );
          },
        ),
    ];
    final content = SliverPadding(
      padding: EdgeInsets.fromLTRB(
        14,
        6,
        14,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      sliver: SliverMainAxisGroup(slivers: slivers),
    );
    if (widget.sliver) return content;
    return CustomScrollView(controller: widget.controller, slivers: [content]);
  }

  Widget _toolbar(BuildContext context, LibraryLayout layout) {
    final strings = context.l10n;
    final colors = ColorScheme.of(context);
    final seasons =
        item.seasons?.where((s) => s.seasonId != null).toList() ?? const [];
    final groups = {
      if (item.hasEpisodes) -1: strings.playerEpisodes,
      for (final (index, section) in (item.sections ?? const []).indexed)
        if (section.episodes?.isNotEmpty == true)
          index: section.title ?? strings.videoEpisodeNumber(index + 1),
    };
    final count = episodes.length;
    final pages = (count + _chunk - 1) ~/ _chunk;
    final descending = _reverse;
    final labels = {
      LibraryLayout.list: strings.desktopSettingsListLayout,
      LibraryLayout.compact: strings.settingsBadgeNumber,
      LibraryLayout.grid: strings.desktopSettingsGridLayout,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (seasons.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final season in seasons)
                  ChoiceChip(
                    label: Text(season.seasonTitle ?? '${season.seasonId}'),
                    selected: season.seasonId == item.seasonId,
                    showCheckmark: false,
                    onSelected: (selected) {
                      if (selected) widget.onSeason(season.seasonId!);
                    },
                  ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: groups.length > 1
                  ? glassPopupButton<int>(
                      onSelected: (index) => setState(() {
                        _group = index;
                        _range = 0;
                      }),
                      itemBuilder: (_) => [
                        for (final entry in groups.entries)
                          CheckedPopupMenuItem(
                            value: entry.key,
                            checked: _group == entry.key,
                            child: Text(entry.value),
                          ),
                      ],
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${groups[_group]}  $count',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    )
                  : Text(
                      strings.videoEpisodeCount(count),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            IconButton(
              tooltip: descending
                  ? strings.commonAscendingOrder
                  : strings.commonDescendingOrder,
              icon: Icon(
                descending ? Icons.south_rounded : Icons.north_rounded,
                size: 20,
              ),
              onPressed: () => setState(() {
                _reverse = !_reverse;
                _range = 0;
              }),
            ),
            glassPopupButton<LibraryLayout>(
              tooltip: strings.onboardingCategoryLayout,
              icon: Icon(layout.icon, size: 20),
              onSelected: setLibraryLayout,
              itemBuilder: (_) => [
                for (final mode in labels.keys)
                  CheckedPopupMenuItem(
                    value: mode,
                    checked: mode == layout,
                    child: Text(labels[mode]!),
                  ),
              ],
            ),
            if (widget.onOpenAll != null)
              IconButton(
                onPressed: widget.onOpenAll,
                tooltip: strings.commonViewAll,
                icon: const Icon(Icons.open_in_full_rounded, size: 18),
              ),
          ],
        ),
        if (pages > 1)
          SizedBox(
            height: 50,
            child: ListView.builder(
              key: ValueKey((item.seasonId, _group, _reverse)),
              controller: _rangeController,
              itemExtent: 106,
              scrollDirection: Axis.horizontal,
              itemCount: pages,
              itemBuilder: (_, page) {
                final a = page * _chunk;
                final b = math.min(count, a + _chunk);
                return Padding(
                  padding: const EdgeInsets.only(right: 6, bottom: 8),
                  child: Material(
                    color: page == _range
                        ? colors.secondaryContainer
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _range = page),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            descending
                                ? '${count - a}–${count - b + 1}'
                                : '${a + 1}–$b',
                            style: TextStyle(
                              color: page == _range
                                  ? colors.onSecondaryContainer
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 4),
      ],
    );
  }

  final _rangeController = ScrollController(keepScrollOffset: false);
  @override
  void dispose() {
    _rangeController.dispose();
    super.dispose();
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    super.key,
    required this.episode,
    required this.number,
    required this.layout,
    required this.active,
    required this.fallback,
    required this.indicator,
    required this.progress,
    required this.onTap,
  });
  final EpisodeItem episode;
  final int number;
  final LibraryLayout layout;
  final bool active;
  final String? fallback;
  final Widget? indicator;
  final Widget? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    final title = episode.title?.trim() ?? '';
    final short = title.isEmpty ? '$number' : title;
    final badge = l10n.localizedEpisodeBadge(episode.badge ?? '');
    final name = [episode.showTitle, episode.longTitle, title]
        .whereType<String>()
        .firstWhere(
          (s) => s.trim().isNotEmpty,
          orElse: () => l10n.videoEpisodeNumber(number),
        );
    final seconds = (episode.duration ?? 0) ~/ 1000;
    final tint = active ? colors.primary : colors.onSurface;
    final numeric = layout == LibraryLayout.compact;
    final poster = layout == LibraryLayout.grid;
    final src = episode.cover?.isNotEmpty == true ? episode.cover : fallback;

    Widget art() => LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (src != null && src.isNotEmpty)
                NetworkImgLayer(
                  src: src,
                  width: width,
                  height: height,
                  cacheWidth: true,
                )
              else
                ColoredBox(
                  color: colors.surfaceContainerHigh,
                  child: const Icon(Icons.movie_outlined),
                ),
              if (seconds > 0)
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        DurationUtils.formatDuration(seconds),
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              if (badge.isNotEmpty)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        color: colors.onPrimaryContainer,
                        fontSize: 11,
                      ),
                      textScaler: TextScaler.noScaling,
                    ),
                  ),
                ),
              if (progress != null)
                Positioned(left: 0, right: 0, bottom: 0, child: progress!),
            ],
          ),
        );
      },
    );

    final text = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (active) ...[
          indicator ?? Icon(Icons.play_arrow_rounded, color: tint, size: 18),
          const SizedBox(width: 5),
        ],
        Expanded(
          child: Text(
            l10n.localizedEpisodeTitle(name),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              height: 1.3,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: tint,
            ),
          ),
        ),
      ],
    );
    return Semantics(
      selected: active,
      button: true,
      label: numeric ? '$name $badge' : null,
      child: Material(
        color: active
            ? colors.primaryContainer.withValues(alpha: .55)
            : numeric
            ? colors.surfaceContainerHigh
            : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: numeric
              ? Stack(
                  children: [
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (active && indicator != null) indicator!,
                              Text(
                                short,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: tint,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (badge.isNotEmpty)
                      Positioned(
                        right: 3,
                        top: 0,
                        child: Text(
                          badge,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(fontSize: 9, color: colors.primary),
                        ),
                      ),
                    if (progress != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: progress!,
                      ),
                  ],
                )
              : poster
              ? Padding(
                  padding: const EdgeInsets.all(4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: art()),
                      const SizedBox(height: 6),
                      text,
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 5,
                  ),
                  child: Row(
                    spacing: 12,
                    children: [
                      SizedBox(width: 112, height: 66, child: art()),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (short != name && !name.startsWith(short))
                              Text(
                                int.tryParse(short) != null
                                    ? l10n.videoEpisodeLabel(short)
                                    : short,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            text,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
