import 'dart:async';

import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/video_card/desktop_cover_watch_overlay.dart';
import 'package:yuri/common/widgets/video_popup_menu.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_video_preview.dart';
import 'package:yuri/services/desktop_watch_history.dart';
import 'package:yuri/services/desktop_watch_later_changes.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/id_utils.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Dynamic responses contain a formatted duration rather than seconds.
int desktopDynamicVideoDuration(String? text) {
  if (text == null || text.isEmpty) return 0;
  final parts = text.split(':');
  if (parts.length > 3) return 0;
  var result = 0;
  for (final part in parts) {
    final value = int.tryParse(part);
    if (value == null || value < 0) return 0;
    result = result * 60 + value;
  }
  return result;
}

/// Reuses the recommendation feed's thumbnail loader and bounded cache.
class DesktopDynamicVideo extends StatefulWidget {
  const DesktopDynamicVideo({
    super.key,
    required this.video,
    required this.item,
    this.showStats = true,
  });

  final bool showStats;
  final DynamicArchiveModel video;
  final DynamicItemModel item;

  @override
  State<DesktopDynamicVideo> createState() => _DesktopDynamicVideoState();
}

class _DesktopDynamicVideoState extends State<DesktopDynamicVideo> {
  Timer? _hoverTimer;
  final _fraction = ValueNotifier<double>(0.5);
  bool _hovered = false;
  bool _preview = false;
  bool _saving = false;
  int? _savedMid;
  StreamSubscription<DesktopWatchLaterRemoval>? _removals;
  late RcmdVideoItemModel _previewVideo;

  bool get _isVideo => const {
    'DYNAMIC_TYPE_AV',
    'DYNAMIC_TYPE_UGC_SEASON',
  }.contains(widget.item.type);

  bool get _saved =>
      _savedMid != null &&
      Accounts.main.isLogin &&
      Accounts.main.mid == _savedMid;

  bool get _isEpisode => switch (widget.item.type) {
    'DYNAMIC_TYPE_PGC' || 'DYNAMIC_TYPE_PGC_UNION' => true,
    _ => false,
  };

  String? get _videoLink {
    if (_isVideo && _previewVideo.bvid != null) {
      return 'https://www.bilibili.com/video/${_previewVideo.bvid}';
    }
    final episode = widget.video.epid;
    if (_isEpisode && episode != null && episode > 0) {
      return 'https://www.bilibili.com/bangumi/play/ep$episode';
    }
    return null;
  }

  void _setVideo() {
    final video = widget.video;
    final bvid = video.bvid?.startsWith('BV') == true
        ? video.bvid
        : video.aid != null
        ? IdUtils.av2bv(video.aid!)
        : null;
    _previewVideo = RcmdVideoItemModel.fromJson({
      'id': video.aid,
      'bvid': bvid,
      'goto': 'av',
      'pic': video.cover,
      'title': video.title ?? '',
      'duration': desktopDynamicVideoDuration(video.durationText),
      'owner': <String, dynamic>{},
      'stat': <String, dynamic>{},
    });
  }

  @override
  void initState() {
    super.initState();
    _setVideo();
  }

  @override
  void didUpdateWidget(DesktopDynamicVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.video != widget.video || oldWidget.item != widget.item) {
      _hoverTimer?.cancel();
      _preview = false;
      _clearSaved();
      _setVideo();
    }
  }

  void _clearSaved() {
    _savedMid = null;
    _removals?.cancel();
    _removals = null;
  }

  void _rememberSaved(int mid) {
    _savedMid = mid;
    _removals ??= DesktopWatchLaterChanges.removals.listen((event) {
      if (event.mid == _savedMid &&
          (event.aid == _previewVideo.aid ||
              (event.bvid != null && event.bvid == _previewVideo.bvid))) {
        setState(_clearSaved);
      }
    });
  }

  void _enter() {
    setState(() => _hovered = true);
    if (!_isVideo ||
        _previewVideo.bvid == null ||
        _previewVideo.duration <= 0) {
      return;
    }
    _hoverTimer?.cancel();
    _hoverTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted && _hovered) setState(() => _preview = true);
    });
  }

  void _exit() {
    _hoverTimer?.cancel();
    setState(() {
      _hovered = false;
      _preview = false;
    });
  }

  Future<void> _watchLater() async {
    if (_saving || _saved) return;
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    final mid = Accounts.main.mid;
    final video = _previewVideo;
    setState(() => _saving = true);
    try {
      final result = await UserHttp.toViewLater(
        bvid: video.bvid,
        aid: video.aid,
      );
      if (mounted &&
          result.isSuccess &&
          identical(video, _previewVideo) &&
          Accounts.main.mid == mid) {
        setState(() => _rememberSaved(mid));
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.commonSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _hoverTimer?.cancel();
    _fraction.dispose();
    _clearSaved();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.video;
    final watchKey = _isVideo
        ? desktopWatchHistoryKey(aid: video.aid, bvid: _previewVideo.bvid)
        : _isEpisode
        ? desktopWatchHistoryKey(episodeId: video.epid)
        : null;
    final link = _videoLink;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _enter(),
      onExit: (_) => _exit(),
      child: AspectRatio(
        aspectRatio: Style.aspectRatio16x9,
        child: LayoutBuilder(
          builder: (context, constraints) => MouseRegion(
            onHover: (event) {
              _fraction.value = (event.localPosition.dx / constraints.maxWidth)
                  .clamp(0.0, 1.0);
            },
            child: ClipRRect(
              borderRadius: Style.mdRadius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  NetworkImgLayer(
                    key: ValueKey(video.cover),
                    src: video.cover,
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                    type: .emote,
                    desktopMotion: true,
                    sourceAspectRatio: Style.aspectRatio16x9,
                  ),
                  if (_preview)
                    ValueListenableBuilder<double>(
                      valueListenable: _fraction,
                      builder: (context, fraction, _) => DesktopVideoPreview(
                        key: ValueKey(_previewVideo.bvid),
                        videoItem: _previewVideo,
                        fraction: fraction,
                      ),
                    ),
                  if (widget.showStats)
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 48,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xB3000000)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  DesktopCoverWatchOverlay(
                    watchKey: watchKey,
                    duration: _previewVideo.duration,
                    hovered: _hovered,
                    badge: video.badge?.text,
                    rightInset: _hovered && _isVideo ? 44 : 8,
                  ),
                  Positioned.fill(
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        hoverColor: Colors.transparent,
                        onTap: () => PageUtils.pushDynDetail(widget.item),
                        onSecondaryTapUp: link == null
                            ? null
                            : (event) => VideoPopupMenu.showLinkMenu(
                                context,
                                position: event.globalPosition,
                                link: link,
                              ),
                      ),
                    ),
                  ),
                  if (widget.showStats)
                    Positioned(
                      left: 9,
                      right: 9,
                      bottom: 7,
                      child: IgnorePointer(
                        child: DefaultTextStyle(
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            height: 1.2,
                          ),
                          child: Row(
                            spacing: 8,
                            children: [
                              Expanded(
                                child: Row(
                                  spacing: 5,
                                  children: [
                                    if (video.stat?.play case final play?) ...[
                                      const Icon(
                                        Icons.play_circle_outline,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                      Flexible(
                                        child: Text(
                                          play,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                    if (video.stat?.danmu
                                        case final danmu?) ...[
                                      const Icon(
                                        Icons.subtitles_outlined,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                      Flexible(
                                        child: Text(
                                          danmu,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (video.durationText case final duration?)
                                Text(duration),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_isVideo && _previewVideo.bvid != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: IgnorePointer(
                        ignoring: !_hovered,
                        child: AnimatedOpacity(
                          opacity: _hovered ? 1 : 0,
                          curve: DesktopMotion.curve,
                          duration: DesktopMotion.durationOf(
                            context,
                            DesktopMotion.exit,
                          ),
                          child: IconButton.filledTonal(
                            tooltip: _saved
                                ? context.l10n.watchLaterAdded
                                : context.l10n.videoAddToWatchLater,
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black.withValues(
                                alpha: 0.72,
                              ),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(30, 30),
                              padding: const EdgeInsets.all(6),
                            ),
                            onPressed: _saving || !_hovered
                                ? null
                                : _watchLater,
                            icon: Icon(
                              _saved
                                  ? Icons.check_rounded
                                  : Icons.watch_later_outlined,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
