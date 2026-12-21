import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/related/controller.dart';
import 'package:ex_piliplus/pages/video/related/desktop_list.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/view.dart';
import 'package:ex_piliplus/pages/video/reply_reply/view.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_episode_list.dart';
import 'package:ex_piliplus/pages/video/widgets/desktop_sidebar_swipe.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/reply_scheme_helper.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

bool showDesktopRelatedVideos({
  required bool isUgc,
  required bool enabled,
  required String bvid,
}) => isUgc && enabled && bvid.isNotEmpty;

enum _SidebarTab { related, comments, playlist, offline }

typedef _Thread = ({
  ReplyInfo reply,
  int? id,
  bool conversation,
});

class _SidebarVisit {
  _SidebarTab? tab;
  (int oid, double offset)? commentPosition;
}

class DesktopPlaybackSidebar extends StatefulWidget {
  const DesktopPlaybackSidebar({
    super.key,
    required this.controller,
    required this.introController,
    required this.onClose,
    this.localPanel,
  });

  final VideoDetailController controller;
  final CommonIntroController introController;
  final VoidCallback onClose;
  final Widget? localPanel;

  @override
  State<DesktopPlaybackSidebar> createState() => DesktopPlaybackSidebarState();
}

class DesktopPlaybackSidebarState extends State<DesktopPlaybackSidebar> {
  // Recover the sidebar when the same controller returns from the mini player.
  static final _visits = Expando<_SidebarVisit>();
  final _visited = <_SidebarTab>{};
  final _threads = <_Thread>[];
  final _focus = FocusScopeNode(debugLabel: 'Player sidebar');
  RelatedController? _related;
  String? _boundBvid;

  bool get _canShowRelated => showDesktopRelatedVideos(
    isUgc: _video.isUgc,
    enabled: _video.showRelatedVideo,
    bvid: _video.bvid,
  );
  VideoReplyController? _reply;
  late final StreamSubscription<int> _mediaChanges;
  late final void Function(ReplyInfo, int?) _threadOpener = _openThread;
  late final _visit = _visits[_video] ??= _SidebarVisit();
  bool _restoredCommentPosition = false;
  _SidebarTab? _selected;
  int? _replyOid;

  VideoDetailController get _video => widget.controller;

  @override
  void initState() {
    super.initState();
    _selected = _visit.tab;
    if (_video.showReply) {
      _reply = Get.find<VideoReplyController>(tag: _video.heroTag)
        ..openDesktopThread = _threadOpener;
      final reply = _reply!;
      _replyOid = reply.oid;
      reply.scrollController.addListener(_rememberCommentPosition);
      if (_selected == null &&
          (Pref.defaultShowComment || _video.args.containsKey(rootRpIdKey))) {
        _selected = .comments;
      }
    }
    _mediaChanges = _video.cid.listen(_onMediaChanged);
  }

  void _rememberCommentPosition() {
    if (_reply case final reply?) {
      if (reply.scrollController.positions.singleOrNull case final position?) {
        _visit.commentPosition = (reply.oid, position.pixels);
      }
    }
  }

  void _restoreCommentPosition() {
    if (_restoredCommentPosition) return;
    _restoredCommentPosition = true;
    if (_visit.commentPosition case (final oid, final offset) when offset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _reply?.oid != oid) return;
        if (_reply?.scrollController.positions.singleOrNull
            case final position?) {
          position.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
        }
      });
    }
  }

  void _onMediaChanged(int _) {
    final current = _reply?.oid;
    if (current != _replyOid) {
      _replyOid = current;
      if (_threads.isNotEmpty && mounted) setState(_threads.clear);
    }
    final related = _related;
    if (_canShowRelated && related != null && related.bvid != _video.bvid) {
      if (related.scrollController.hasClients) {
        related.scrollController.jumpTo(0);
      }
      _boundBvid = _video.bvid;
      related.bindDesktopVideo(_video.bvid);
    }
  }

  void _openThread(ReplyInfo item, int? id) {
    if (!mounted || item.oid.toInt() != _reply?.oid) return;
    _focus.unfocus();
    setState(() {
      _visit.tab = _selected = .comments;
      _threads
        ..clear()
        ..add((reply: item, id: id, conversation: false));
    });
  }

  void _openConversation(ReplyInfo item) {
    _focus.unfocus();
    setState(() => _threads.add((reply: item, id: null, conversation: true)));
  }

  /// Handles a desktop back gesture while a comment thread is visible.
  bool tryPopThread() {
    if (_selected != .comments || _threads.isEmpty) return false;
    _focus.unfocus();
    setState(_threads.removeLast);
    return true;
  }

  @override
  void dispose() {
    _mediaChanges.cancel();
    if (_reply case final reply?) {
      reply.scrollController.removeListener(_rememberCommentPosition);
      if (identical(reply.openDesktopThread, _threadOpener)) {
        reply.openDesktopThread = null;
      }
    }
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    node: _focus,
    child: Material(
      color: ColorScheme.of(context).surface,
      child: Obx(() {
        // PGC series/episode metadata is replaced when the media changes.
        _video.cid.value;
        final tabLabels = _tabLabels(context);
        final current = tabLabels.containsKey(_selected)
            ? _selected
            : tabLabels.keys.firstOrNull;
        if (current != null) _visited.add(current);
        final index = tabLabels.keys.toList().indexWhere(
          (tab) => tab == current,
        );
        void select(int next) {
          if (next == index) return;
          _focus.unfocus();
          setState(
            () => _visit.tab = _selected = tabLabels.keys.elementAt(next),
          );
        }

        return Column(
          children: [
            if (_reply case final reply?)
              Obx(() => _header(tabLabels, index, select, reply.count.value))
            else
              _header(tabLabels, index, select, -1),
            const Divider(height: 1),
            Expanded(
              child: DesktopSidebarSwipe(
                index: index,
                count: tabLabels.length,
                onSelected: select,
                onBack: current == _SidebarTab.comments && _threads.isNotEmpty
                    ? tryPopThread
                    : null,
                child: DesktopSidebarPages(
                  index: index,
                  pages: [
                    for (final tab in tabLabels.keys)
                      if (_visited.contains(tab))
                        KeyedSubtree(
                          key: ValueKey(tab),
                          child: _tabBody(tab),
                        )
                      else
                        SizedBox.shrink(key: ValueKey(tab)),
                  ],
                ),
              ),
            ),
          ],
        );
      }),
    ),
  );

  Widget _header(
    Map<_SidebarTab, String> tabs,
    int index,
    ValueChanged<int> select,
    int count,
  ) => DesktopPlaybackSidebarHeader(
    labels: [
      for (final entry in tabs.entries)
        if (entry.key == _SidebarTab.comments && count >= 0)
          context.l10n.videoCommentsCount(NumUtils.numFormat(count))
        else
          entry.value,
    ],
    selectedIndex: index,
    onSelected: select,
    onClose: () {
      _focus.unfocus();
      widget.onClose();
    },
  );

  Map<_SidebarTab, String> _tabLabels(BuildContext context) {
    final l10n = context.l10n;
    return {
      if (widget.localPanel != null) .offline: l10n.videoOfflineVideo,
      if (_canShowRelated) .related: l10n.videoRelatedVideos,
      if (_reply != null) .comments: l10n.videoComments,
      if (DesktopEpisodeList.available(widget.introController))
        .playlist: l10n.videoPlaylist,
    };
  }

  Widget _tabBody(_SidebarTab tab) {
    switch (tab) {
      case .offline:
        return widget.localPanel!;
      case .related:
        final related = _related ??= Get.putOrFind<RelatedController>(
          () => RelatedController(autoQuery: false, initialBvid: _video.bvid),
          tag: _video.heroTag,
        );
        if (_boundBvid != _video.bvid) {
          final bvid = _boundBvid = _video.bvid;
          // Do not change the reactive load state during this subtree's build.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _canShowRelated && bvid == _video.bvid) {
              related.bindDesktopVideo(bvid);
            }
          });
        }
        return DesktopRelatedVideoList(controller: related);
      case .comments:
        _restoreCommentPosition();
        return _commentStack();
      case .playlist:
        return DesktopEpisodeList(introController: widget.introController);
    }
  }

  Widget _commentStack() => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        key: const ValueKey('comments'),
        child: _showOnly(
          visible: _threads.isEmpty,
          child: VideoReplyPanel(
            heroTag: _video.heroTag,
            isNested: false,
            desktopSidebar: true,
          ),
        ),
      ),
      for (final (index, thread) in _threads.indexed)
        Positioned.fill(
          key: ValueKey((thread.reply.id, thread.conversation)),
          child: _showOnly(
            visible: index == _threads.length - 1,
            child: VideoReplyReplyPanel(
              enableSlide: false,
              oid: thread.reply.oid.toInt(),
              rpid: (thread.conversation ? thread.reply.root : thread.reply.id)
                  .toInt(),
              id: thread.id,
              dialog: thread.conversation ? thread.reply.dialog.toInt() : null,
              firstFloor:
                  thread.conversation || thread.reply.replyControl.isNote
                  ? null
                  : thread.reply,
              isVideoDetail: true,
              replyType: _reply!.replyType,
              upMid: _reply!.upMid,
              videoHeroTag: _video.heroTag,
              onDesktopBack: tryPopThread,
              onDesktopConversation: _openConversation,
              onDesktopReplyPublished: _onThreadReplyPublished,
            ),
          ),
        ),
    ],
  );

  void _onThreadReplyPublished(ReplyInfo newReply) {
    final reply = _reply;
    if (_threads.isEmpty ||
        reply == null ||
        reply.oid != newReply.oid.toInt()) {
      return;
    }
    final root = _threads.first.reply;
    if (newReply.parent == root.id &&
        root.replies.every((item) => item.id != newReply.id)) {
      root.replies.add(newReply);
    }
    root.count += 1;
    reply.loadingState.refresh();
  }

  Widget _showOnly({required bool visible, required Widget child}) => Offstage(
    offstage: !visible,
    child: TickerMode(
      enabled: visible,
      child: ExcludeFocus(excluding: !visible, child: child),
    ),
  );
}

class DesktopPlaybackSidebarHeader extends StatelessWidget {
  const DesktopPlaybackSidebarHeader({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    required this.onClose,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                for (final (index, label) in labels.indexed)
                  Flexible(
                    child: Tooltip(
                      message: label,
                      child: Semantics(
                        selected: index == selectedIndex,
                        button: true,
                        child: InkWell(
                          onTap: () => onSelected(index),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 45),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    width: 2,
                                    color: index == selectedIndex
                                        ? colors.primary
                                        : Colors.transparent,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 11,
                                ),
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: index == selectedIndex
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: context.l10n.commonClose,
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 19),
          ),
        ],
      ),
    );
  }
}
