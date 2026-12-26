import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/image_viewer/hero.dart';
import 'package:ex_piliplus/common/widgets/keep_alive_wrapper.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/music.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models_new/music/bgm_detail.dart';
import 'package:ex_piliplus/models_new/music/bgm_recommend_list.dart';
import 'package:ex_piliplus/pages/audio/audio_palette.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/pages/music/widget/music_video_card_h.dart';
import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileMusicPage extends StatefulWidget {
  const MobileMusicPage({
    super.key,
    required this.item,
    required this.musicId,
    required this.onShare,
    required this.shareUrl,
    required this.onSearch,
    required this.commentBody,
  });
  final MusicDetail item;
  final String musicId, shareUrl;
  final VoidCallback onShare, onSearch;
  final Widget? commentBody;

  @override
  State<MobileMusicPage> createState() => _MobileMusicPageState();
}

class _MobileMusicPageState extends State<MobileMusicPage>
    with SingleTickerProviderStateMixin {
  TabController? _tabs;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabs ??= TabController(
      length: widget.commentBody == null ? 1 : 2,
      vsync: this,
      animationDuration: MobilePageRoute.tabDuration(context),
    );
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = widget.item.musicTitle ?? '';
    return MobileMemberShell(
      name: title,
      onShare: widget.onShare,
      menu: glassPopupButton<int>(
        icon: const Icon(Icons.more_horiz_rounded),
        itemBuilder: (_) => [
          PopupMenuItem(value: 0, child: Text(l10n.commonCopyLink)),
          if (title.isNotEmpty)
            PopupMenuItem(value: 1, child: Text(l10n.commonCopy)),
        ],
        onSelected: (v) => Utils.copyText(v == 0 ? widget.shareUrl : title),
      ),
      heroBuilder: (stretch) => MusicArtwork(
        item: widget.item,
        musicId: widget.musicId,
        stretch: stretch,
        onSearch: widget.onSearch,
      ),
      tabController: _tabs,
      tabs: [
        Tab(text: l10n.videoRelatedVideos),
        if (widget.commentBody != null) Tab(text: l10n.feedComment),
      ],
      content: TabBarView(
        controller: _tabs,
        children: [
          MusicVideos(musicId: widget.musicId),
          if (widget.commentBody case final body?)
            KeepAliveWrapper(child: body),
        ],
      ),
    );
  }
}

class MusicArtwork extends StatefulWidget {
  const MusicArtwork({
    super.key,
    required this.item,
    required this.musicId,
    required this.stretch,
    required this.onSearch,
  });
  final MusicDetail item;
  final String musicId;
  final ValueListenable<double> stretch;
  final VoidCallback onSearch;

  @override
  State<MusicArtwork> createState() => _MusicArtworkState();
}

class _MusicArtworkState extends State<MusicArtwork> {
  String? _artwork;
  Color? _base;
  bool _pending = false;
  MusicDetail get item => widget.item;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final base = ColorScheme.of(context).primary;
    final url =
        VisualEffects.of(context).lightweight ||
            MediaQuery.highContrastOf(context)
        ? ''
        : item.mvCover.http2https;
    if (_artwork == url && base == _base) return;
    _artwork = url;
    _base = base;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final color = await audioCoverSeed(url);
      if (mounted && _artwork == url && _base == base) {
        MobileMemberBackdrop.setSeed(context, color ?? base);
      }
    });
  }

  Future<void> _wish() async {
    if (_pending) return;
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    final revision = Accounts.mainRevision.value;
    setState(() => _pending = true);
    try {
      final old = item.wishListen ?? false;
      final result = await MusicHttp.wishUpdate(widget.musicId, old);
      if (!mounted || revision != Accounts.mainRevision.value) return;
      if (result.isSuccess) {
        item.wishListen = !old;
        item.wishCount = math.max(0, (item.wishCount ?? 0) + (old ? -1 : 1));
      } else {
        result.toast();
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.commonServerError);
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Widget _artist(Artist artist) => GestureDetector(
    onTap: (artist.mid ?? 0) <= 0
        ? () => Utils.copyText(artist.name!)
        : () => Get.toNamed('/member', parameters: {'mid': '${artist.mid}'}),
    child: Text(
      [
        if (!artist.identity.isNullOrEmpty) artist.identity,
        artist.name,
      ].join(' '),
      style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
      textAlign: TextAlign.center,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final surface = MobileMemberBackdrop.colorOf(context);
    final art = item.mvCover ?? '';
    final title = item.musicTitle ?? '';
    final artists =
        item.artistsList?.where((a) => !a.name.isNullOrEmpty).toList() ?? [];
    final original = item.originArtist ?? item.originArtistList;
    final lines = [
      if (!original.isNullOrEmpty && !artists.any((a) => a.name == original))
        l10n.musicOriginalArtist(original!),
      if (!item.album.isNullOrEmpty) l10n.musicAlbum(item.album!),
      if (!item.musicSource.isNullOrEmpty) l10n.musicSource(item.musicSource!),
      if (!item.musicPublish.isNullOrEmpty)
        l10n.musicReleaseDate(item.musicPublish!),
    ];
    final side = (MediaQuery.sizeOf(context).width * .39).clamp(104.0, 185.0);
    final heat = item.hotSongHeat?.songHeat;
    final hasMv =
        item.mvCid > 0 && (item.mvAid != null || !item.mvBvid.isNullOrEmpty);
    final metrics = [
      if (item.hotSongHeat?.lastHeat case final h?) (l10n.musicPopularity, h),
      if (item.listenPv case final p?) (l10n.musicTotalPlays, p),
      if (item.musicRelation case final r?) (l10n.musicVideosUsingTrack, r),
    ];
    return Column(
      children: [
        ColoredBox(
          color: surface,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                18,
                kToolbarHeight + 14,
                18,
                0,
              ),
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ValueListenableBuilder<double>(
                        valueListenable: widget.stretch,
                        builder: (_, offset, child) => Transform.scale(
                          scale: 1 + (offset / 1800).clamp(0.0, .1),
                          child: child,
                        ),
                        child: GestureDetector(
                          onTap: art.isEmpty
                              ? null
                              : () => PageUtils.imageView(
                                  imgList: [SourceModel(url: art)],
                                ),
                          child: Container(
                            width: side,
                            height: side,
                            decoration: BoxDecoration(
                              color: Colors.white12,
                              borderRadius: BorderRadius.circular(19),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 26,
                                  offset: Offset(0, 10),
                                ),
                              ],
                            ),
                            child: art.isEmpty
                                ? const Icon(
                                    Icons.music_note_rounded,
                                    size: 64,
                                    color: Colors.white,
                                  )
                                : fromHero(
                                    tag: art,
                                    child: NetworkImgLayer(
                                      src: art,
                                      width: side,
                                      height: side,
                                      borderRadius: BorderRadius.circular(19),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    GestureDetector(
                      onTap: title.isEmpty ? null : widget.onSearch,
                      onLongPress: title.isEmpty
                          ? null
                          : () => Utils.copyText(title),
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.2,
                        ),
                      ),
                    ),
                    if (artists.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          runSpacing: 4,
                          children: artists.map(_artist).toList(),
                        ),
                      ),
                    if (lines.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: SelectableText(
                          lines.join('\n'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    if (item.achievement.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final badge in item.achievement.where(
                              (b) => b.isNotEmpty,
                            ))
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.white12,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  child: Text(badge),
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      children: [
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            backgroundColor: item.wishListen == true
                                ? Colors.white
                                : Colors.white12,
                            foregroundColor: item.wishListen == true
                                ? surface
                                : Colors.white,
                          ),
                          onPressed: _wish,
                          icon: _pending
                              ? const SizedBox.square(
                                  dimension: 17,
                                  child: GlassMotion.ring(),
                                )
                              : Icon(
                                  item.wishListen == true
                                      ? Icons.thumb_up_rounded
                                      : Icons.thumb_up_outlined,
                                  size: 18,
                                ),
                          label: Text(
                            item.wishCount == null
                                ? l10n.commonLike
                                : NumUtils.numFormat(item.wishCount),
                          ),
                        ),
                        if (hasMv)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.white12,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => PageUtils.toVideoPage(
                              bvid: item.mvBvid,
                              cid: item.mvCid,
                              aid: item.mvAid,
                            ),
                            icon: const Icon(
                              Icons.play_circle_outline_rounded,
                              size: 20,
                            ),
                            label: Text(l10n.audioWatchMv),
                          ),
                      ],
                    ),
                    if (metrics.isNotEmpty || heat?.isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .09),
                          border: Border.all(color: Colors.white12),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            children: [
                              if (metrics.isNotEmpty)
                                Row(
                                  children: [
                                    for (final (label, number) in metrics)
                                      Expanded(
                                        child: Column(
                                          children: [
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                NumUtils.numFormat(number),
                                                style: const TextStyle(
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              label,
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              if (heat != null && heat.isNotEmpty) ...[
                                if (metrics.isNotEmpty)
                                  const Divider(
                                    color: Colors.white12,
                                    height: 24,
                                  ),
                                Text(
                                  l10n.musicRecentPopularityTrend(heat.length),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                MusicHeatChart(points: heat),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        const MobileMemberFade.header(),
      ],
    );
  }
}

class MusicHeatChart extends StatelessWidget {
  const MusicHeatChart({super.key, required this.points});
  final List<SongHeat> points;
  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    final low = points.map((e) => e.heat).reduce(math.min).toDouble();
    final high = points.map((e) => e.heat).reduce(math.max).toDouble();
    final delta = math.max(1.0, (high - low) * .1);
    String stamp(SongHeat point) {
      final d = DateTime.fromMillisecondsSinceEpoch(point.date * 1000);
      return '${d.month}/${d.day}';
    }

    return Column(
      children: [
        SizedBox(
          height: 82,
          child: LineChart(
            LineChartData(
              minX: points.length == 1 ? -1 : 0,
              maxX: math.max(1, points.length - 1).toDouble(),
              minY: low - delta,
              maxY: high + delta,
              titlesData: const FlTitlesData(show: false),
              borderData: FlBorderData(show: false),
              gridData: const FlGridData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipItems: (spots) => [
                    for (final spot in spots)
                      LineTooltipItem(
                        '${stamp(points[spot.spotIndex])}  ${spot.y.toInt()}',
                        const TextStyle(color: Colors.white),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (int i = 0; i < points.length; i++)
                      FlSpot(i.toDouble(), points[i].heat.toDouble()),
                  ],
                  color: Colors.white,
                  isCurved: true,
                  preventCurveOverShooting: true,
                  barWidth: 2.2,
                  dotData: FlDotData(show: points.length == 1),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white24, Colors.transparent],
                    ),
                  ),
                ),
              ],
            ),
            duration: VisualEffects.of(context).duration(250),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(stamp(points.first)),
            if (points.length > 1) Text(stamp(points.last)),
          ],
        ),
      ],
    );
  }
}

class MusicVideos extends StatefulWidget {
  const MusicVideos({super.key, required this.musicId});
  final String musicId;
  @override
  State<MusicVideos> createState() => _MusicVideosState();
}

class _MusicVideosState extends State<MusicVideos>
    with LibraryLayoutMixin<MusicVideos>, AutomaticKeepAliveClientMixin {
  @override
  String get libraryKey => 'bgmVideos';
  @override
  bool get wantKeepAlive => true;
  late Future<LoadingState<List<BgmRecommend>?>> _request =
      MusicHttp.bgmRecommend(widget.musicId);

  Future<void> _reload() async {
    setState(() => _request = MusicHttp.bgmRecommend(widget.musicId));
    try {
      await _request;
    } catch (_) {
      /* The snapshot handles errors. */
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final layout = libraryLayout;
    return refreshIndicator(
      onRefresh: _reload,
      child: CustomScrollView(
        key: PageStorageKey('music-video-${widget.musicId}'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          FutureBuilder(
            future: _request,
            builder: (context, snapshot) {
              final videos = snapshot.data?.dataOrNull;
              if (videos == null || videos.isEmpty) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(child: GlassMotion.dots()),
                    ),
                  );
                }
                return HttpError(
                  onReload: _reload,
                  errMsg: snapshot.hasError
                      ? context.l10n.commonServerError
                      : switch (snapshot.data) {
                          Error(:final errMsg) => errMsg,
                          _ => null,
                        },
                );
              }
              return SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 16, right: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(context.l10n.videoCount(videos.length)),
                          ),
                          libraryLayoutButton(),
                        ],
                      ),
                    ),
                  ),
                  LibrarySliver(
                    layout: layout,
                    itemCount: videos.length,
                    itemBuilder: (_, i) =>
                        MusicVideoCardH(videoItem: videos[i], layout: layout),
                  ),
                ],
              );
            },
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: MediaQuery.viewPaddingOf(context).bottom + 28,
            ),
          ),
        ],
      ),
    );
  }
}
