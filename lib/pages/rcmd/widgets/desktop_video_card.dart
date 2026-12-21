import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/video_card/desktop_cover_watch_overlay.dart';
import 'package:ex_piliplus/common/widgets/video_card/desktop_video_thumbnail.dart';
import 'package:ex_piliplus/common/widgets/video_card/video_card_h.dart'
    show pushVideoH;
import 'package:ex_piliplus/common/widgets/video_card/video_card_v.dart';
import 'package:ex_piliplus/common/widgets/video_popup_menu.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/models/common/stat_type.dart';
import 'package:ex_piliplus/models/horizontal_video_model.dart';
import 'package:ex_piliplus/models/model_owner.dart';
import 'package:ex_piliplus/models/model_rec_video_item.dart';
import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_preview.dart';
import 'package:ex_piliplus/services/desktop_watch_history.dart';
import 'package:ex_piliplus/services/desktop_watch_later_changes.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:flutter/gestures.dart' show kMiddleMouseButton;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Desktop video card shared by recommendations and search results.
/// Grid height is 16:9 plus 90 scaled pixels.
class DesktopVideoCard extends StatefulWidget {
  const DesktopVideoCard({
    super.key,
    required this.videoItem,
    this.onRemove,
    this.listLayout = false,
  });

  final BaseVideoItemModel videoItem;
  final VoidCallback? onRemove;
  final bool listLayout;

  @override
  State<DesktopVideoCard> createState() => _DesktopVideoCardState();
}

class _DesktopVideoCardState extends State<DesktopVideoCard> {
  final _menuKey = GlobalKey<PopupMenuButtonState>();
  final _previewFraction = ValueNotifier<double>(0.5);
  Timer? _hoverTimer;
  bool _hovered = false;
  bool _focused = false;
  bool _preview = false;
  bool _savingLater = false;
  int? _savedLaterMid;
  StreamSubscription<DesktopWatchLaterRemoval>? _removals;

  BaseRcmdVideoItemModel? get _recommendation => switch (widget.videoItem) {
    final BaseRcmdVideoItemModel item => item,
    _ => null,
  };

  HorizontalVideoModel? get _searchResult => switch (widget.videoItem) {
    final HorizontalVideoModel item => item,
    _ => null,
  };

  bool get _isVideo => switch (widget.videoItem) {
    BaseRcmdVideoItemModel(goto: 'av') => true,
    HorizontalVideoModel(isLive: != true, isPugv: != true) => _bvid != null,
    _ => false,
  };

  bool get _showsVideoMenu => _isVideo || _searchResult != null;
  bool get _savedLater =>
      _savedLaterMid != null &&
      Accounts.main.isLogin &&
      Accounts.main.mid == _savedLaterMid;

  String? get _bvid =>
      widget.videoItem.bvid ??
      (widget.videoItem.aid == null
          ? null
          : IdUtils.av2bv(widget.videoItem.aid!));

  String? get _videoLink {
    if (_isVideo && _bvid != null) {
      return 'https://www.bilibili.com/video/$_bvid';
    }
    if (_recommendation
        case BaseRcmdVideoItemModel(goto: 'bangumi', param: final int episodeId)
        when episodeId > 0) {
      return 'https://www.bilibili.com/bangumi/play/ep$episodeId';
    }
    return null;
  }

  void _openVideo() {
    switch (widget.videoItem) {
      case final BaseRcmdVideoItemModel item:
        if (item.goto == 'av' && _bvid == null) return;
        VideoCardV(videoItem: item).onPushDetail();
      case final HorizontalVideoModel item:
        pushVideoH(item);
    }
  }

  void _startPreview() {
    if (!_isVideo || widget.videoItem.duration <= 0) {
      return;
    }
    _hoverTimer?.cancel();
    _hoverTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _preview = true);
    });
  }

  void _stopPreview() {
    _hoverTimer?.cancel();
    if (_preview && mounted) setState(() => _preview = false);
  }

  @override
  void didUpdateWidget(DesktopVideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoItem != widget.videoItem) {
      _hoverTimer?.cancel();
      _preview = false;
      _clearSavedLater();
    }
  }

  void _clearSavedLater() {
    _savedLaterMid = null;
    _removals?.cancel();
    _removals = null;
  }

  void _rememberSavedLater(int mid) {
    _savedLaterMid = mid;
    _removals ??= DesktopWatchLaterChanges.removals.listen((event) {
      if (event.mid == _savedLaterMid &&
          (event.aid == widget.videoItem.aid ||
              (event.bvid != null && event.bvid == _bvid))) {
        setState(_clearSavedLater);
      }
    });
  }

  Future<void> _watchLater() async {
    if (_savingLater || _savedLater) return;
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    final mid = Accounts.main.mid;
    final item = widget.videoItem;
    setState(() => _savingLater = true);
    try {
      final result = await UserHttp.toViewLater(
        bvid: _bvid,
        aid: widget.videoItem.aid,
      );
      if (mounted &&
          result.isSuccess &&
          identical(item, widget.videoItem) &&
          Accounts.main.mid == mid) {
        setState(() => _rememberSavedLater(mid));
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.commonSaveFailed);
    } finally {
      if (mounted) setState(() => _savingLater = false);
    }
  }

  void _openBrowser() {
    final bvid = _bvid;
    if (_isVideo && bvid != null) {
      PageUtils.launchURL('https://www.bilibili.com/video/$bvid');
    }
  }

  void _saveCover() => imageSaveDialog(
    title: widget.videoItem.title,
    cover: widget.videoItem.cover,
    bvid: _bvid,
  );

  @override
  void dispose() {
    _hoverTimer?.cancel();
    _previewFraction.dispose();
    _clearSavedLater();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.videoItem;
    final theme = Theme.of(context);
    final active = _hovered || _focused;
    final recommendation = _recommendation;
    final searchResult = _searchResult;
    final watchKey = _isVideo
        ? desktopWatchHistoryKey(aid: video.aid, bvid: video.bvid)
        : recommendation?.goto == 'bangumi' && (recommendation?.param ?? 0) > 0
        ? desktopWatchHistoryKey(episodeId: recommendation!.param)
        : null;
    final owner = video.owner;
    final mid = owner.mid;
    final avatar = owner is Owner ? owner.face : null;
    final date = DateFormatUtils.dateFormat(
      video.pubdate,
      localizations: context.l10n,
    );
    final ownerName = owner.name ?? '';
    Widget withUploaderCard(Widget child) {
      if (mid == null || mid <= 0) return child;
      return DesktopAuthorHoverCard(
        key: ValueKey((Accounts.main.mid, mid)),
        mid: mid,
        name: ownerName.isEmpty ? mid.toString() : ownerName,
        face: avatar,
        child: child,
      );
    }

    final ownerLabel = Text(
      ownerName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        height: 1.25,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final reason = [
      if (recommendation?.goto == 'bangumi' &&
          recommendation?.pgcBadge?.isNotEmpty == true)
        recommendation!.pgcBadge!,
      if (recommendation?.goto == 'picture') context.l10n.navigationFeed,
      if (video.isFollowed) context.l10n.memberFollowing,
      if (recommendation?.rcmdReason?.isNotEmpty == true)
        recommendation!.rcmdReason!,
      if (searchResult?.badge?.isNotEmpty == true) searchResult!.badge!,
    ].join(' · ');

    final titleStyle = theme.textTheme.bodyMedium?.copyWith(
      height: 1.35,
      fontWeight: FontWeight.w500,
      color: active ? theme.colorScheme.primary : null,
    );
    final titleParts = searchResult?.titleList;
    final title = titleParts?.isNotEmpty == true
        ? Text.rich(
            TextSpan(
              children: [
                for (final part in titleParts!)
                  TextSpan(
                    text: part.text,
                    style: part.isEm
                        ? TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          )
                        : null,
                  ),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          )
        : Text(
            video.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          );
    final description = widget.listLayout
        ? (video.desc ?? '').replaceAll(RegExp(r'\s+'), ' ').trim()
        : '';

    final cover = AspectRatio(
      aspectRatio: DesktopVideoThumbnail.ratio,
      child: LayoutBuilder(
        builder: (context, constraints) => MouseRegion(
          onEnter: (_) => _startPreview(),
          onExit: (_) => _stopPreview(),
          onHover: (event) {
            _previewFraction.value =
                (event.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
          },
          child: ClipRRect(
            borderRadius: DesktopVideoThumbnail.radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DesktopVideoThumbnail(
                  src: video.cover,
                  size: constraints.biggest,
                ),
                if (_preview)
                  ValueListenableBuilder<double>(
                    valueListenable: _previewFraction,
                    builder: (context, fraction, _) => DesktopVideoPreview(
                      key: ValueKey('$_bvid:${video.cid}'),
                      videoItem: video,
                      fraction: fraction,
                    ),
                  ),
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
                          colors: [
                            Colors.transparent,
                            Color(0xB3000000),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                DesktopCoverWatchOverlay(
                  watchKey: watchKey,
                  cid: video.cid,
                  duration: video.duration,
                  hovered: active,
                  rightInset: active && _isVideo ? 76 : 8,
                ),
                Positioned(
                  left: 9,
                  right: 9,
                  bottom: 7,
                  child: _CoverStats(
                    video: video,
                    showVideoStats:
                        recommendation?.goto != 'picture' &&
                        searchResult?.isLive != true,
                  ),
                ),
                if (_showsVideoMenu)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: IgnorePointer(
                      ignoring: !active,
                      child: AnimatedOpacity(
                        opacity: active ? 1 : 0,
                        curve: DesktopMotion.curve,
                        duration: DesktopMotion.durationOf(
                          context,
                          DesktopMotion.exit,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 5,
                          children: [
                            if (_isVideo && _bvid != null)
                              _CoverAction(
                                tooltip: _savedLater
                                    ? context.l10n.watchLaterAdded
                                    : context.l10n.videoAddToWatchLater,
                                icon: _savedLater
                                    ? Icons.check
                                    : Icons.watch_later_outlined,
                                onPressed: _savingLater ? null : _watchLater,
                              ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xCC202020),
                                borderRadius: BorderRadius.circular(
                                  7,
                                ),
                              ),
                              child: SizedBox.square(
                                dimension: 30,
                                child: IconTheme(
                                  data: const IconThemeData(
                                    color: Colors.white,
                                  ),
                                  child: VideoPopupMenu(
                                    popupMenuKey: _menuKey,
                                    iconSize: 18,
                                    iconColor: Colors.white,
                                    videoItem: video,
                                    onRemove: widget.onRemove,
                                    onSaveCover: _saveCover,
                                    videoLink: _videoLink,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    final details = Padding(
      padding: const EdgeInsets.fromLTRB(1, 9, 1, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (avatar?.isNotEmpty == true) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: withUploaderCard(
                InkResponse(
                  onTap: mid == null
                      ? null
                      : () => Get.toNamed('/member?mid=$mid'),
                  child: NetworkImgLayer(
                    src: avatar,
                    width: 30,
                    height: 30,
                    type: .avatar,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                const SizedBox(height: 4),
                if (ownerName.isNotEmpty || reason.isNotEmpty)
                  Row(
                    children: [
                      if (ownerName.isNotEmpty)
                        Flexible(
                          flex: 3,
                          child: avatar?.isNotEmpty == true
                              ? ownerLabel
                              : withUploaderCard(ownerLabel),
                        ),
                      if (reason.isNotEmpty) ...[
                        if (ownerName.isNotEmpty) const SizedBox(width: 6),
                        Flexible(
                          flex: 2,
                          child: Tooltip(
                            message: reason,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xFF46363B),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                child: Text(
                                  reason,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    height: 1.2,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFFFE2E9),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                if (date.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      date,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.2,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                if (description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) {
          _stopPreview();
          setState(() => _hovered = false);
        },
        child: Listener(
          onPointerDown: (event) {
            if (event.buttons == kMiddleMouseButton) _openBrowser();
          },
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: DesktopVideoThumbnail.radius,
              hoverColor: Colors.transparent,
              onTap: _openVideo,
              onLongPress: _saveCover,
              onSecondaryTapUp: (event) {
                if (_showsVideoMenu) {
                  final button = _menuKey.currentState;
                  if (button != null) {
                    VideoPopupMenu.showAtPointer(button, event.globalPosition);
                  }
                } else if (_videoLink case final link?) {
                  VideoPopupMenu.showLinkMenu(
                    context,
                    position: event.globalPosition,
                    link: link,
                    onSaveCover: _saveCover,
                  );
                } else {
                  _saveCover();
                }
              },
              child: widget.listLayout
                  ? LayoutBuilder(
                      builder: (context, constraints) =>
                          constraints.maxWidth < 300
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [cover, details],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 16,
                              children: [
                                SizedBox(
                                  width: (constraints.maxWidth * 0.36).clamp(
                                    96.0,
                                    260.0,
                                  ),
                                  child: cover,
                                ),
                                Expanded(child: details),
                              ],
                            ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cover,
                        Expanded(child: details),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverStats extends StatelessWidget {
  const _CoverStats({required this.video, required this.showVideoStats});
  final BaseVideoItemModel video;
  final bool showVideoStats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaled = MediaQuery.textScalerOf(context).scale(11);
      final showDanmaku = showVideoStats && constraints.maxWidth > scaled * 15;
      Widget stat(StatType type, int? count) => Flexible(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            Icon(
              type.iconData,
              size: 13,
              color: Colors.white,
              semanticLabel: type.localizedLabel(context.l10n),
            ),
            Flexible(
              child: Text(
                NumUtils.numFormat(count),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
      return DefaultTextStyle(
        style: const TextStyle(fontSize: 11, height: 1, color: Colors.white),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Row(
                spacing: 8,
                children: [
                  stat(StatType.play, video.stat.view),
                  if (showDanmaku) stat(StatType.danmaku, video.stat.danmu),
                ],
              ),
            ),
            if (video.duration > 0)
              Text(DurationUtils.formatDuration(video.duration)),
          ],
        ),
      );
    },
  );
}

class _CoverAction extends StatelessWidget {
  const _CoverAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 30,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: const Color(0xCC202020),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
      icon: Icon(icon, size: 18),
    ),
  );
}
