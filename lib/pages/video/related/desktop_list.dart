import 'package:ex_piliplus/common/widgets/glass_motion.dart';

import 'dart:async';

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/common/widgets/video_card/desktop_cover_watch_overlay.dart';
import 'package:ex_piliplus/common/widgets/video_card/video_card_h.dart';
import 'package:ex_piliplus/common/widgets/video_popup_menu.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_preview.dart';
import 'package:ex_piliplus/pages/video/related/controller.dart';
import 'package:ex_piliplus/services/desktop_watch_history.dart';
import 'package:ex_piliplus/services/desktop_watch_later_changes.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopRelatedVideoList extends StatelessWidget {
  const DesktopRelatedVideoList({super.key, required this.controller});

  final RelatedController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final items = controller.loadingState.value;
    return CustomScrollView(
      controller: controller.scrollController,
      slivers: [
        switch (items) {
          Loading() => const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: GlassMotion.dots()),
          ),
          Error(:final errMsg) => HttpError(
            errMsg: errMsg,
            onReload: controller.onReload,
          ),
          Success(response: final videos?) when videos.isNotEmpty =>
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 18),
              sliver: SliverList.builder(
                itemCount: videos.length,
                itemBuilder: (context, index) {
                  final video = videos[index];
                  return DesktopRelatedVideoTile(
                    key: ObjectKey(video),
                    item: video,
                    onRemove: () {
                      final current = controller.loadingState.value.dataOrNull;
                      if (current?.remove(video) == true) {
                        controller.loadingState.refresh();
                      }
                    },
                  );
                },
              ),
            ),
          Success() => SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(context.l10n.videoNoRelatedVideosStopAutoplay),
            ),
          ),
        },
      ],
    );
  });
}

class DesktopRelatedVideoTile extends StatefulWidget {
  const DesktopRelatedVideoTile({
    super.key,
    required this.item,
    this.onOpen,
    this.onRemove,
  });

  final HotVideoItemModel item;
  final VoidCallback? onOpen;
  final VoidCallback? onRemove;

  @override
  State<DesktopRelatedVideoTile> createState() =>
      _DesktopRelatedVideoTileState();
}

class _DesktopRelatedVideoTileState extends State<DesktopRelatedVideoTile> {
  final _previewFraction = ValueNotifier<double>(0.5);
  final _menuKey = GlobalKey<PopupMenuButtonState>();
  Timer? _previewTimer;
  StreamSubscription<DesktopWatchLaterRemoval>? _removals;
  bool _hovered = false;
  bool _focused = false;
  bool _showPreview = false;
  bool _saving = false;
  int? _savedForMid;

  HotVideoItemModel get _item => widget.item;
  String? get _bvid =>
      _item.bvid ?? (_item.aid == null ? null : IdUtils.av2bv(_item.aid!));
  bool get _saved => _savedForMid != null && Accounts.main.mid == _savedForMid;

  void _saveCover() => imageSaveDialog(
    title: _item.title,
    cover: _item.cover,
    bvid: _bvid,
  );

  void _startPreview(double initialFraction) {
    if (_item.duration <= 0 || _bvid == null || _item.isLive == true) return;
    _previewFraction.value = initialFraction;
    _previewTimer?.cancel();
    _previewTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _showPreview = true);
    });
  }

  void _stopPreview() {
    _previewTimer?.cancel();
    if (_showPreview && mounted) setState(() => _showPreview = false);
  }

  Future<void> _saveForLater() async {
    if (_saving || _saved) return;
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    setState(() => _saving = true);
    final mid = Accounts.main.mid;
    final video = _item;
    try {
      final result = await UserHttp.toViewLater(aid: video.aid, bvid: _bvid);
      if (mounted &&
          identical(video, _item) &&
          Accounts.main.mid == mid &&
          result.isSuccess) {
        setState(() => _savedForMid = mid);
        _removals ??= DesktopWatchLaterChanges.removals.listen((event) {
          if (_savedForMid == event.mid &&
              (event.aid == _item.aid ||
                  (event.bvid != null && event.bvid == _bvid))) {
            setState(() => _savedForMid = null);
          }
        });
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.commonSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void didUpdateWidget(DesktopRelatedVideoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.item, _item)) {
      _previewTimer?.cancel();
      _showPreview = false;
      _savedForMid = null;
    }
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _previewFraction.dispose();
    _removals?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = _hovered || _focused;
    final bvid = _bvid;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: Style.mdRadius,
        clipBehavior: Clip.antiAlias,
        child: GestureDetector(
          onSecondaryTap: () => _menuKey.currentState?.showButtonMenu(),
          child: InkWell(
            onFocusChange: (value) => setState(() => _focused = value),
            onTap: widget.onOpen ?? () => pushVideoH(_item),
            onLongPress: _saveCover,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final coverWidth = (constraints.maxWidth * 0.39).clamp(
                    84.0,
                    145.0,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 9,
                    children: [
                      SizedBox(
                        width: coverWidth,
                        height: coverWidth / Style.aspectRatio16x9,
                        child: _cover(context, coverWidth, active),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 3,
                              children: [
                                Expanded(
                                  child: Text(
                                    _item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                                SizedBox.square(
                                  dimension: 25,
                                  child: VideoPopupMenu(
                                    popupMenuKey: _menuKey,
                                    iconSize: 15,
                                    videoItem: _item,
                                    videoLink: bvid == null
                                        ? null
                                        : 'https://www.bilibili.com/video/$bvid',
                                    onSaveCover: _saveCover,
                                    onRemove: widget.onRemove,
                                  ),
                                ),
                              ],
                            ),
                            if (_item.owner.name case final name?
                                when name.isNotEmpty)
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 2,
                              children: [
                                if (_item.stat.view case final count?)
                                  StatWidget(type: .play, value: count),
                                if (_item.stat.danmu case final count?)
                                  StatWidget(type: .danmaku, value: count),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cover(BuildContext context, double width, bool active) {
    final height = width / Style.aspectRatio16x9;
    return MouseRegion(
      onEnter: (event) =>
          _startPreview((event.localPosition.dx / width).clamp(0.0, 1.0)),
      onHover: (event) => _previewFraction.value =
          (event.localPosition.dx / width).clamp(0.0, 1.0),
      onExit: (_) => _stopPreview(),
      child: ClipRRect(
        borderRadius: Style.mdRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            NetworkImgLayer(
              src: _item.cover,
              width: width,
              height: height,
              type: .emote,
              desktopMotion: true,
            ),
            if (_showPreview)
              ValueListenableBuilder<double>(
                valueListenable: _previewFraction,
                builder: (context, value, _) => DesktopVideoPreview(
                  key: ValueKey((_bvid, _item.cid)),
                  videoItem: _item,
                  fraction: value,
                ),
              ),
            DesktopCoverWatchOverlay(
              watchKey: desktopWatchHistoryKey(
                aid: _item.aid,
                bvid: _item.bvid,
              ),
              cid: _item.cid,
              duration: _item.duration,
              hovered: active,
              badge: _item.badge,
              rightInset: active ? 32 : 8,
            ),
            if (_item.duration > 0)
              Positioned(
                right: 4,
                bottom: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xB3000000),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      DurationUtils.formatDuration(_item.duration),
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                ),
              ),
            if ((_item.aid != null || _bvid != null) && _item.isLive != true)
              Positioned(
                top: 4,
                right: 4,
                child: IgnorePointer(
                  ignoring: !active,
                  child: AnimatedOpacity(
                    opacity: active ? 1 : 0,
                    curve: DesktopMotion.curve,
                    duration: DesktopMotion.durationOf(
                      context,
                      DesktopMotion.exit,
                    ),
                    child: IconButton(
                      tooltip: _saved
                          ? context.l10n.watchLaterAdded
                          : context.l10n.videoAddToWatchLater,
                      onPressed: _saving || !active ? null : _saveForLater,
                      constraints: const BoxConstraints.tightFor(
                        width: 25,
                        height: 25,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: const Color(0xCD202020),
                        disabledForegroundColor: Colors.white60,
                      ),
                      icon: Icon(
                        _saved ? Icons.check : Icons.watch_later_outlined,
                        size: 17,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
