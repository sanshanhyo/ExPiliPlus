import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/pgc.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart';
import 'package:ex_piliplus/pages/video/download_panel/view.dart';
import 'package:ex_piliplus/services/download/download_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

String seasonArtwork(PgcInfoModel item) => [
  item.landscapeCover,
  item.episodes?.firstOrNull?.cover,
  item.cover,
].whereType<String>().where((url) => url.isNotEmpty).firstOrNull.http2https;

class PgcSeasonArtwork extends StatefulWidget {
  const PgcSeasonArtwork({
    super.key,
    required this.item,
    required this.current,
    required this.resume,
    required this.stretch,
    required this.onDetails,
    required this.onPlay,
    this.initialFollowStatus,
  });
  final PgcInfoModel item;
  final EpisodeItem? current;
  final bool resume;
  final ValueListenable<double> stretch;
  final VoidCallback onDetails;
  final VoidCallback? onPlay;
  final int? initialFollowStatus;

  @override
  State<PgcSeasonArtwork> createState() => _PgcSeasonArtworkState();
}

class _PgcSeasonArtworkState extends State<PgcSeasonArtwork> {
  PgcInfoModel get item => widget.item;
  late final _src = seasonArtwork(item);
  int? _status;
  bool _busy = false;
  bool _openingDownload = false;
  Color? _seed;

  @override
  void initState() {
    super.initState();
    _status = widget.initialFollowStatus;
    if (_status == null && Accounts.main.isLogin) _queryStatus();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final fallback = ColorScheme.of(context).primary;
    if (_seed == null) {
      _seed = fallback;
      if (_src.isNotEmpty &&
          !VisualEffects.of(context).lightweight &&
          !MediaQuery.highContrastOf(context)) {
        _extract();
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MobileMemberBackdrop.setSeed(context, _seed!);
    });
  }

  Future<void> _extract() async {
    try {
      final palette = await ColorScheme.fromImageProvider(
        provider: ResizeImage(
          CachedNetworkImageProvider(ImageUtils.thumbnailUrl(_src)),
          width: 96,
        ),
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
      if (!mounted) return;
      _seed = palette.primary;
      MobileMemberBackdrop.setSeed(context, _seed!);
    } catch (_) {
      // Artwork errors never block metadata, playback, or episode selection.
    }
  }

  Future<void> _queryStatus() async {
    final revision = Accounts.mainRevision.value;
    try {
      final status = (await PgcHttp.seasonStatus(item.seasonId!)).dataOrNull;
      if (!mounted ||
          status == null ||
          revision != Accounts.mainRevision.value) {
        return;
      }
      setState(() {
        _status = status['follow'] == 1
            ? (status['follow_status'] as int? ?? 2)
            : 0;
      });
    } catch (_) {
      // Keep the action retryable without assuming that the user is following.
    }
  }

  String get _type => item.type == 1 || item.type == 4
      ? context.l10n.videoFollowAnime
      : context.l10n.videoFollowSeries;

  Future<void> _follow() async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    if (_status == null) {
      setState(() => _busy = true);
      await _queryStatus();
      if (!mounted) return;
      setState(() => _busy = false);
      if (_status == null) {
        SmartDialog.showToast(context.l10n.commonServerError);
        return;
      }
    }
    if (_status == 0) {
      await _setFollow(2);
    } else {
      showPgcFollowDialog(
        context: context,
        type: _type,
        followStatus: _status!,
        onUpdateStatus: _setFollow,
      );
    }
  }

  Future<void> _setFollow(int status) async {
    if (_busy || !mounted || !Accounts.main.isLogin) return;
    setState(() => _busy = true);
    try {
      final res = await (status == -1
          ? VideoHttp.pgcDel(seasonId: item.seasonId)
          : _status == 0
          ? VideoHttp.pgcAdd(seasonId: item.seasonId)
          : VideoHttp.pgcUpdate(
              seasonId: item.seasonId.toString(),
              status: status,
            ));
      if (!mounted) return;
      if (res case Success(:final response)) {
        setState(() => _status = status == -1 ? 0 : status);
        SmartDialog.showToast(response);
      } else {
        res.toast();
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.commonServerError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() async {
    if (_openingDownload) return;
    final episodes = item.episodes
        ?.where(
          (e) =>
              (e.cid ?? 0) > 0 &&
              (e.aid ?? 0) > 0 &&
              e.id != null &&
              e.cover != null &&
              e.title != null,
        )
        .toList();
    if (episodes == null ||
        episodes.isEmpty ||
        !Get.isRegistered<DownloadService>()) {
      SmartDialog.showToast(context.l10n.videoNoEpisodes);
      return;
    }
    _openingDownload = true;
    try {
      final downloads = Get.find<DownloadService>();
      await downloads.waitForInitialization;
      if (!mounted) return;
      final cids = downloads.downloadList
          .followedBy(downloads.waitDownloadQueue)
          .map((e) => e.cid)
          .toSet();
      await showGlassSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 640),
        builder: (_) => DraggableScrollableSheet(
          minChildSize: 0,
          initialChildSize: .74,
          maxChildSize: 1,
          expand: false,
          builder: (_, scroll) => DownloadPanel(
            index: episodes.indexWhere((ep) => identical(ep, widget.current)),
            pgcItem: item,
            episodes: episodes,
            scrollController: scroll,
            cidSet: cids,
          ),
        ),
      );
    } finally {
      _openingDownload = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tint = MobileMemberBackdrop.colorOf(context);
    final size = MediaQuery.sizeOf(context);
    final l10n = context.l10n;
    final h = (size.width * .82).clamp(
      200.0,
      size.height.clamp(400.0, 960.0) * .52,
    );
    final year = RegExp(r'\d{4}')
        .firstMatch(item.publish?.pubTimeShow ?? '')
        ?.group(0);
    final meta = [
      ?year,
      ...?item.areas?.map((area) => area.name).whereType<String>().take(2),
      ...item.styles.take(3),
      ?item.newEp?.desc,
    ].where((text) => text.isNotEmpty);
    final followed = (_status ?? 0) > 0;
    Widget circle(String tip, Widget icon, VoidCallback? action) => IconButton(
      tooltip: tip,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        backgroundColor: Colors.white.withValues(alpha: .14),
        foregroundColor: Colors.white,
        side: BorderSide(color: Colors.white.withValues(alpha: .2)),
      ),
      onPressed: action,
      icon: icon,
    );
    return Column(
      children: [
        ColoredBox(
          color: tint,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                top: -size.height,
                child: IgnorePointer(child: ColoredBox(color: tint)),
              ),
              Column(
                children: [
                  SizedBox(
                    height: h,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_src.isNotEmpty)
                          ValueListenableBuilder<double>(
                            valueListenable: widget.stretch,
                            child: NetworkImgLayer(
                              src: _src,
                              width: size.width,
                              height: h,
                              borderRadius: BorderRadius.zero,
                            ),
                            builder: (_, d, child) => Transform.scale(
                              scale: 1 + d.clamp(0, 110) / h,
                              alignment: Alignment.bottomCenter,
                              child: child,
                            ),
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black45,
                                Colors.transparent,
                                tint.withValues(alpha: .05),
                                tint.withValues(alpha: .38),
                                tint.withValues(alpha: .82),
                                tint,
                              ],
                              stops: const [0, .33, .48, .67, .85, 1],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Column(
                      children: [
                        Text(
                          item.title ?? item.seasonTitle ?? '',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 29,
                            height: 1.16,
                            letterSpacing: -.6,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          alignment: WrapAlignment.center,
                          children: [
                            if (item.rating?.score case final score?)
                              Text(
                                '★ ${score.toStringAsFixed(1)}',
                                style: const TextStyle(
                                  color: Color(0xffffdf9d),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            for (final label in meta)
                              Text(
                                label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13.5,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 14,
                          children: [
                            circle(
                              followed
                                  ? l10n.videoCancelFollowingType(_type)
                                  : _type,
                              _busy
                                  ? const GlassMotion.ring(color: Colors.white)
                                  : Icon(
                                      followed
                                          ? Icons.check_rounded
                                          : Icons.add_rounded,
                                    ),
                              _busy ? null : _follow,
                            ),
                            Flexible(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: tint,
                                  minimumSize: const Size(144, 54),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: widget.onPlay,
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 30,
                                ),
                                label: Text(
                                  widget.resume
                                      ? l10n.statisticsContinueWatching
                                      : l10n.videoPlayNow,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            if (Pref.showIntroDownload)
                              circle(
                                l10n.videoDownload,
                                const Icon(Icons.download_rounded),
                                _download,
                              ),
                          ],
                        ),
                        if (item.evaluate?.trim().isNotEmpty == true)
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: widget.onDetails,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(2, 18, 2, 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.evaluate!.trim(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 19,
                                    color: Colors.white70,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const MobileMemberFade.header(),
      ],
    );
  }
}
