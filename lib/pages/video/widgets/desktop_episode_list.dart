import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:collection/collection.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:ex_piliplus/models_new/video/video_detail/page.dart';
import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/controller.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/models/play_repeat.dart';
import 'package:ex_piliplus/services/desktop_watch_history.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/localized_server_text.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopEpisodeList extends StatefulWidget {
  const DesktopEpisodeList({super.key, required this.introController});

  final CommonIntroController introController;

  static bool available(CommonIntroController controller) =>
      switch (controller) {
        UgcIntroController() =>
          controller.videoDetail.value.hasParts ||
              (controller.videoDetail.value.ugcSeason?.sections?.any(
                    (item) => item.episodes?.isNotEmpty == true,
                  ) ??
                  false),
        PgcIntroController() =>
          controller.pgcItem.hasEpisodesOrSeasons ||
              controller.pgcItem.hasSections,
        _ => false,
      };

  @override
  State<DesktopEpisodeList> createState() => _DesktopEpisodeListState();
}

typedef _EpisodeGroup = ({
  String id,
  String title,
  List<ugc.BaseEpisodeItem> items,
  int? section,
});

class _DesktopEpisodeListState extends State<DesktopEpisodeList> {
  final _scroll = ScrollController();
  String? _selectedGroup;
  (String, int)? _lastScrollTarget;

  CommonIntroController get _intro => widget.introController;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<_EpisodeGroup> _groups(BuildContext context) {
    final l10n = context.l10n;
    switch (_intro) {
      case final UgcIntroController ugc:
        final data = ugc.videoDetail.value;
        return [
          if (data.hasParts)
            (
              id: 'parts',
              title: l10n.videoParts,
              items: data.pages!,
              section: null,
            ),
          for (final (i, section) in (data.ugcSeason?.sections ?? []).indexed)
            if (section.episodes case final items? when items.isNotEmpty)
              (
                id: 'ugc:$i',
                title: section.title?.trim().isNotEmpty == true
                    ? section.title!
                    : l10n.videoCollectionLabel,
                items: items,
                section: i,
              ),
        ];
      case final PgcIntroController pgc:
        final item = pgc.pgcItem;
        return [
          if (item.episodes case final episodes? when episodes.isNotEmpty)
            (
              id: 'episodes',
              title: l10n.playerEpisodes,
              items: episodes,
              section: null,
            ),
          for (final (i, section) in (item.sections ?? []).indexed)
            if (section.episodes case final items? when items.isNotEmpty)
              (
                id: 'pgc:$i',
                title: section.title?.trim().isNotEmpty == true
                    ? section.title!
                    : l10n.videoEpisodeNumber(i + 1),
                items: items,
                section: i,
              ),
        ];
      default:
        return [];
    }
  }

  bool _isPlaying(ugc.BaseEpisodeItem episode) =>
      episode.cid == _intro.cid.rawValue ||
      (_intro is UgcIntroController &&
          episode is ugc.EpisodeItem &&
          episode.bvid?.isNotEmpty == true &&
          episode.bvid == _intro.bvid);

  _EpisodeGroup _currentGroup(List<_EpisodeGroup> groups) =>
      groups.firstWhereOrNull((group) => group.id == _selectedGroup) ??
      groups.firstWhereOrNull((group) => group.items.any(_isPlaying)) ??
      groups.first;

  void _revealCurrent(_EpisodeGroup group, int index, double extent, int cid) {
    final target = (group.id, cid);
    if (_lastScrollTarget == target) return;
    final reset = _lastScrollTarget?.$1 != group.id;
    _lastScrollTarget = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _lastScrollTarget != target || !_scroll.hasClients) {
        return;
      }
      final position = _scroll.position;
      if (index < 0) {
        if (reset) position.jumpTo(0);
        return;
      }
      final rowStart = index * extent;
      final rowEnd = rowStart + extent;
      if (!reset &&
          rowStart >= position.pixels &&
          rowEnd <= position.pixels + position.viewportDimension) {
        return;
      }
      final offset = rowStart - (position.viewportDimension - extent) * 0.25;
      position.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
    });
  }

  Future<void> _play(_EpisodeGroup group, ugc.BaseEpisodeItem item) async {
    if (_isPlaying(item)) return;
    switch (_intro) {
      case final UgcIntroController intro:
        await intro.onChangeEpisode(item);
      case final PgcIntroController intro:
        await intro.onChangeEpisode(
          item,
          episodeType: group.section == null ? .episode : .section,
          sectionIndex: group.section,
        );
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final cid = _intro.cid.value;
    final groups = _groups(context);
    final pgcIntro = _intro is PgcIntroController
        ? _intro as PgcIntroController
        : null;
    final player = _intro.videoDetailCtr.plPlayerController;
    final previousCid = _lastScrollTarget?.$2;
    if (previousCid != null && previousCid != cid) {
      _selectedGroup = null;
    }
    final selected = groups.isEmpty ? null : _currentGroup(groups);
    final extent =
        18 +
        (MediaQuery.textScalerOf(context).scale(14) * 3.5).clamp(57.0, 148.0);
    final currentIndex = selected?.items.indexWhere(_isPlaying) ?? -1;
    if (selected != null) _revealCurrent(selected, currentIndex, extent, cid);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(9, 3, 6, 3),
          child: Row(
            spacing: 5,
            children: [
              Expanded(
                child: pgcIntro?.pgcItem.hasSeasons == true
                    ? _seasonMenu(context, pgcIntro!)
                    : Text(
                        selected?.title ?? context.l10n.playerEpisodes,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
              ),
              if (groups.length > 1)
                glassPopupButton<String>(
                  tooltip: context.l10n.videoPlaylist,
                  initialValue: selected?.id,
                  icon: const Icon(Icons.playlist_play, size: 21),
                  onSelected: (id) => setState(() => _selectedGroup = id),
                  itemBuilder: (context) => [
                    for (final group in groups)
                      CheckedPopupMenuItem(
                        value: group.id,
                        checked: group.id == selected?.id,
                        child: Text(group.title),
                      ),
                  ],
                ),
              glassPopupButton<PlayRepeat>(
                tooltip: player.playRepeat.localizedLabel(context.l10n),
                icon: Icon(
                  player.playRepeat == .singleCycle
                      ? Icons.repeat_one
                      : Icons.repeat,
                  color: player.playRepeat == .pause
                      ? null
                      : ColorScheme.of(context).primary,
                  size: 20,
                ),
                onSelected: (mode) =>
                    setState(() => player.setPlayRepeat(mode)),
                itemBuilder: (context) => [
                  for (final mode in PlayRepeat.values)
                    CheckedPopupMenuItem(
                      value: mode,
                      checked: player.playRepeat == mode,
                      child: Text(mode.localizedLabel(context.l10n)),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: selected == null
              ? Center(child: Text(context.l10n.videoNoEpisodes))
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  itemCount: selected.items.length,
                  itemExtent: extent,
                  itemBuilder: (context, index) => _episodeTile(
                    context,
                    selected.items[index],
                    selected,
                    index,
                    isCurrent: index == currentIndex,
                  ),
                ),
        ),
      ],
    );
  });

  Widget _seasonMenu(BuildContext context, PgcIntroController intro) {
    final seasons = intro.pgcItem.seasons!;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: glassPopupButton<int>(
        tooltip: context.l10n.videoPlaylist,
        enabled: !intro.changingSeason,
        onSelected: (index) async {
          if (index == intro.seasonIndex) return;
          final season = seasons[index];
          final seasonId = season.seasonId;
          if (seasonId != null &&
              await intro.changeSeason(seasonId, index) &&
              mounted) {
            setState(() => _selectedGroup = null);
          }
        },
        itemBuilder: (context) => [
          for (final (index, season) in seasons.indexed)
            if (season.seasonId != null)
              CheckedPopupMenuItem(
                value: index,
                checked: index == intro.seasonIndex,
                child: Text(season.seasonTitle ?? '${index + 1}'),
              ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  seasons.elementAtOrNull(intro.seasonIndex)?.seasonTitle ??
                      context.l10n.playerEpisodes,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Icon(Icons.expand_more, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _episodeTile(
    BuildContext context,
    ugc.BaseEpisodeItem item,
    _EpisodeGroup group,
    int index, {
    required bool isCurrent,
  }) {
    final l10n = context.l10n;
    final intro = _intro;
    final (title, cover, seconds, key) = switch (item) {
      Part() => (
        item.part ?? l10n.videoEpisodeNumber(index + 1),
        item.firstFrame ?? intro.videoDetail.rawValue.pic,
        item.duration ?? 0,
        desktopWatchHistoryKey(aid: intro.aid, bvid: intro.bvid),
      ),
      ugc.EpisodeItem() => (
        item.title ?? l10n.videoEpisodeNumber(index + 1),
        item.arc?.pic,
        item.arc?.duration?.toInt() ?? 0,
        desktopWatchHistoryKey(aid: item.aid, bvid: item.bvid),
      ),
      pgc.EpisodeItem() => (
        l10n.localizedEpisodeTitle(
          item.showTitle ??
              item.longTitle ??
              item.title ??
              l10n.videoEpisodeNumber(index + 1),
        ),
        item.cover,
        item.from == 'pugv'
            ? (item.duration ?? 0)
            : (item.duration ?? 0) ~/ 1000,
        desktopWatchHistoryKey(episodeId: item.epId ?? item.id),
      ),
      _ => (
        item.title ?? l10n.videoEpisodeNumber(index + 1),
        item.cover,
        0,
        null,
      ),
    };
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final history = DesktopWatchHistory.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: isCurrent ? colors.secondaryContainer : Colors.transparent,
        borderRadius: Style.mdRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isCurrent ? null : () => _play(group, item),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            child: Row(
              spacing: 8,
              children: [
                if (cover != null && cover.isNotEmpty)
                  NetworkImgLayer(
                    src: cover,
                    width: 96,
                    height: 54,
                    cacheWidth: true,
                  )
                else
                  SizedBox(
                    width: 26,
                    child: Icon(
                      isCurrent
                          ? Icons.play_arrow_rounded
                          : Icons.movie_outlined,
                      color: colors.primary,
                      size: 17,
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 2,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.18,
                          fontWeight: isCurrent
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isCurrent ? colors.onSecondaryContainer : null,
                        ),
                      ),
                      ListenableBuilder(
                        listenable: history,
                        builder: (context, _) {
                          final recorded = key == null
                              ? null
                              : history.progressFor(
                                  key,
                                  cid: item.cid,
                                  duration: seconds,
                                  keepRecentParts: true,
                                );
                          return isCurrent
                              ? Obx(() {
                                  final player =
                                      intro.videoDetailCtr.plPlayerController;
                                  final duration = player.duration.value;
                                  final position = player.position.value;
                                  final current =
                                      player.cid == intro.cid.rawValue;
                                  final showLiveProgress =
                                      current &&
                                      !Pref.historyPause &&
                                      duration > 0 &&
                                      position > 0;
                                  return _progress(
                                    context,
                                    seconds: current && duration > 0
                                        ? duration
                                        : seconds,
                                    fraction: showLiveProgress
                                        ? (position / duration).clamp(0.0, 1.0)
                                        : recorded?.fraction,
                                    finished: showLiveProgress
                                        ? position >= duration
                                        : recorded?.finished == true,
                                    current: true,
                                  );
                                })
                              : _progress(
                                  context,
                                  seconds: seconds,
                                  fraction: recorded?.fraction,
                                  finished: recorded?.finished == true,
                                  current: false,
                                );
                        },
                      ),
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

  Widget _progress(
    BuildContext context, {
    required int seconds,
    required double? fraction,
    required bool finished,
    required bool current,
  }) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final info = [
      if (current) l10n.playerNowPlaying,
      if (seconds > 0) DurationUtils.formatDuration(seconds),
      if (finished && !current) l10n.downloadWatched,
    ].join(' · ');
    return Column(
      spacing: 2,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (info.isNotEmpty)
          Text(
            info,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        if (fraction != null)
          LinearProgressIndicator(
            value: fraction,
            minHeight: 2,
            borderRadius: BorderRadius.circular(2),
          ),
      ],
    );
  }
}
