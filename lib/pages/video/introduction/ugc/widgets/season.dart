import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/mobile_episode_rail.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart';
import 'package:ex_piliplus/models_new/video/video_detail/ugc_season.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:material_ui/material_ui.dart';

class SeasonPanel extends StatefulWidget {
  const SeasonPanel({
    super.key,
    this.mobileGlass = false,
    this.canTap = true,
    required this.showEpisodes,
    required this.ugcIntroController,
  });

  final bool canTap;
  final bool mobileGlass;
  final ShowEpisodes showEpisodes;
  final UgcIntroController ugcIntroController;

  @override
  State<SeasonPanel> createState() => _SeasonPanelState();
}

class _SeasonPanelState extends State<SeasonPanel> {
  late UgcSeason _ugcSeason;
  int get _sectionIndex => _ugcController.sectionIndex;
  int get _seasonIndex => _ugcController.seasonIndex;

  late ColorScheme colorScheme;
  late final _ugcController = widget.ugcIntroController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  void dispose() {
    _ugcController.indexNotifier.removeListener(_listener);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initIfNeeded();
    _ugcController.indexNotifier.addListener(_listener);
  }

  bool _initIfNeeded() {
    final ugcSeason = _ugcController.videoDetail.rawValue.ugcSeason;
    if (ugcSeason == null) return true;
    _ugcSeason = ugcSeason;
    return false;
  }

  void _listener() {
    final dispose = _initIfNeeded();
    if (dispose || !mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mobileGlass) {
      final episodes = _ugcSeason.sections
          ?.elementAtOrNull(_sectionIndex)
          ?.episodes;
      if (episodes == null || episodes.isEmpty) return const SizedBox.shrink();
      final name = _ugcSeason.title;
      return MobileEpisodeRail(
        title: name == null || name.isEmpty
            ? context.l10n.videoCollectionLabel
            : context.l10n.videoCollection(name),
        current: _seasonIndex,
        episodes: episodes,
        onOpen: () => widget.showEpisodes(type: .season),
        onSelect: (index) => _ugcController.onChangeEpisode(episodes[index]),
        progress: mobileEpisodeProgress(_ugcController),
      );
    }
    return Padding(
      padding: const .only(top: 8, left: 2, right: 2),
      child: Material(
        color: colorScheme.onInverseSurface,
        borderRadius: const .all(.circular(6)),
        child: InkWell(
          borderRadius: const .all(.circular(6)),
          onTap: widget.canTap
              ? () => widget.showEpisodes(type: .season)
              : null,
          child: Padding(
            padding: const .fromLTRB(8, 12, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.videoCollection(_ugcSeason.title!),
                    style: Theme.of(context).textTheme.labelMedium,
                    maxLines: 1,
                    overflow: .ellipsis,
                  ),
                ),
                const SizedBox(width: 15),
                Image.asset(
                  Assets.livingStatic,
                  color: colorScheme.primary,
                  height: 12,
                  cacheHeight: 12.cacheSize(context),
                  semanticLabel: context.l10n.playerNowPlaying,
                ),
                const SizedBox(width: 10),
                Text(
                  '${_seasonIndex + 1}/${_ugcSeason.sections![_sectionIndex].episodes!.length}',
                  style: Theme.of(context).textTheme.labelMedium,
                  semanticsLabel: context.l10n.videoEpisodePosition(
                    _seasonIndex + 1,
                    _ugcSeason.sections![_sectionIndex].episodes!.length,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.arrow_forward_ios_outlined,
                  size: 13,
                  semanticLabel: context.l10n.commonView,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
