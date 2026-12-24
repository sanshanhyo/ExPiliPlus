import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/keep_alive_wrapper.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/pages/pgc_detail/season_art.dart';
import 'package:ex_piliplus/pages/pgc_detail/season_tabs.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/intro_detail.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/mobile_pgc_episodes.dart';
import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/share_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Browsing a season must never create a player or start a heartbeat.
class MobilePgcDetailPage extends StatefulWidget {
  const MobilePgcDetailPage({super.key, this.seasonId, this.epId});

  final int? seasonId;
  final int? epId;

  @override
  State<MobilePgcDetailPage> createState() => _MobilePgcDetailPageState();
}

class _MobilePgcDetailPageState extends State<MobilePgcDetailPage> {
  late Future<LoadingState<PgcInfoModel>> _request = _load();

  Future<LoadingState<PgcInfoModel>> _load() => SearchHttp.pgcInfo(
    seasonId: widget.seasonId,
    epId: widget.seasonId == null ? widget.epId : null,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: FutureBuilder(
      future: _request,
      builder: (context, snapshot) {
        final item = snapshot.data?.dataOrNull;
        if (item?.seasonId != null) {
          return _Season(
            key: ValueKey(item!.seasonId),
            item: item,
            requested: widget.epId,
          );
        }
        return SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BackButton(),
              Expanded(
                child: snapshot.connectionState != ConnectionState.done
                    ? const Center(child: GlassMotion.dots())
                    : HttpError(
                        isSliver: false,
                        errMsg: switch (snapshot.data) {
                          Error(:final errMsg) => errMsg,
                          _ => context.l10n.commonServerError,
                        },
                        onReload: () => setState(() => _request = _load()),
                      ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _Season extends StatefulWidget {
  const _Season({super.key, required this.item, this.requested});
  final PgcInfoModel item;
  final int? requested;

  @override
  State<_Season> createState() => _SeasonState();
}

class _SeasonState extends State<_Season> with SingleTickerProviderStateMixin {
  PgcInfoModel get item => widget.item;
  late EpisodeItem? _current = item.findEpisode(widget.requested).$1;
  late bool _resume =
      _current?.epId != null &&
      item.userStatus?.progress?.lastEpId == _current?.epId;
  late final _replies = Pref.showBangumiReply && (_current?.aid ?? 0) > 0;
  late final _related =
      Pref.showRelatedVideo && _current?.bvid?.isNotEmpty == true;
  TabController? _controller;
  String get _url => '${HttpString.baseUrl}/bangumi/play/ss${item.seasonId}';
  bool _opening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= TabController(
      vsync: this,
      length: 1 + (_replies ? 1 : 0) + (_related ? 1 : 0),
      animationDuration: MobilePageRoute.tabDuration(context),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _showInfo() {
    showGlassSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .82,
        child:
            item.mediaId != null &&
                item.stat != null &&
                (item.areas?.isNotEmpty != true ||
                    item.areas?.first.name != null) &&
                item.publish?.pubTimeShow != null &&
                item.newEp?.desc != null &&
                item.title != null
            ? PgcIntroPanel(item: item)
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Align(
                    alignment: Alignment.centerRight,
                    child: CloseButton(),
                  ),
                  Text(
                    item.title ?? '',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  SelectableText(item.evaluate ?? ''),
                  if (item.actors?.isNotEmpty == true) ...[
                    const SizedBox(height: 16),
                    SelectableText(item.actors!),
                  ],
                ],
              ),
      ),
    );
  }

  Future<void> _play(EpisodeItem episode) async {
    if (_opening) return;
    final ep = episode.epId ?? episode.id;
    if (episode.bvid?.isNotEmpty != true && (episode.aid ?? 0) <= 0) {
      SmartDialog.showToast(context.l10n.videoNoEpisodes);
      return;
    }
    // Trailers without an episode CID are regular videos, as in SectionPanel.
    if ((episode.cid ?? 0) <= 0) {
      await PiliScheme.videoPush(episode.aid, episode.bvid);
      return;
    }
    if (ep == null) {
      SmartDialog.showToast(context.l10n.videoNoEpisodes);
      return;
    }
    _opening = true;
    try {
      final section = item.sections?.indexWhere(
        (s) => s.episodes?.contains(episode) == true,
      );
      final progress = item.userStatus?.progress;
      final seconds = progress?.lastEpId == ep ? progress?.lastTime : null;
      await PageUtils.toVideoPage(
        videoType: .pgc,
        seasonId: item.seasonId,
        epId: ep,
        bvid: episode.bvid?.isNotEmpty == true ? episode.bvid : null,
        aid: episode.aid,
        cid: episode.cid!,
        cover: episode.cover ?? item.cover,
        progress: seconds != null && seconds > 0 ? seconds * 1000 : null,
        extraArguments: {
          'pgcItem': item,
          if (section != null && section >= 0) 'sectionIndex': section,
        },
      );
      if (!mounted) return;
      setState(() {
        _current = episode;
        _resume = true;
        // A later play must not seek to the stale timestamp from page entry.
        item.userStatus?.progress = null;
      });
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = item.title ?? item.seasonTitle ?? '';
    final current = _current;
    return MobileMemberShell(
      name: title,
      heroBuilder: (stretch) => PgcSeasonArtwork(
        item: item,
        current: current,
        resume: _resume,
        stretch: stretch,
        onDetails: _showInfo,
        onPlay: current == null ? null : () => _play(current),
      ),
      onShare: () => ShareUtils.shareText('$title\n$_url'),
      menu: glassPopupButton<int>(
        icon: const Icon(Icons.more_horiz_rounded),
        itemBuilder: (_) => [
          PopupMenuItem(value: 0, child: Text(l10n.commonDetails)),
          PopupMenuItem(value: 1, child: Text(l10n.commonCopyLink)),
        ],
        onSelected: (choice) {
          if (choice == 0) {
            _showInfo();
          } else {
            Utils.copyText(_url);
          }
        },
      ),
      tabs: [
        Tab(text: l10n.playerEpisodes),
        if (_replies) Tab(text: l10n.videoComments),
        if (_related) Tab(text: l10n.videoRelatedVideos),
      ],
      tabController: _controller,
      content: TabBarView(
        controller: _controller,
        children: [
          KeepAliveWrapper(
            child: MobilePgcEpisodes(
              item: item,
              current: current,
              onPlay: _play,
              onSeason: (id) {
                if (id != item.seasonId) PageUtils.browsePgc(seasonId: id);
              },
            ),
          ),
          if (_replies)
            if (current?.aid != null)
              SeasonReplies(key: ValueKey(current!.aid), aid: current.aid!)
            else
              const HttpError(isSliver: false),
          if (_related)
            if (current?.bvid != null)
              SeasonRelated(key: ValueKey(current!.bvid), bvid: current.bvid!)
            else
              const HttpError(isSliver: false),
        ],
      ),
    );
  }
}
