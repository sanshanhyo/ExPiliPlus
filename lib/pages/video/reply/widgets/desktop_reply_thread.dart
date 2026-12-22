import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';

import 'dart:math' show max;

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show FoldCard, Mode, ReplyInfo;
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';

typedef DesktopThreadPage = ({
  List<ReplyInfo> replies,
  String? next,
  FoldCard? fold,
});

Future<DesktopThreadPage> _fetchReplies(
  ReplyInfo root,
  String? offset,
  FoldCard? fold,
  bool Function() isCurrent,
) async {
  final type = root.type.toInt();
  final oid = root.oid.toInt();
  // The desktop toolbar applies the same scan policy to posts and videos.
  if (fold != null) {
    final page = (await ReplyGrpc.foldList(
      type: type,
      oid: oid,
      pagination: fold.foldPagination,
      isCurrent: isCurrent,
      nested: true,
      scanAi: true,
    )).data;
    return (replies: page.replies, next: null, fold: null);
  }
  final data = (await ReplyGrpc.detailList(
    type: type,
    oid: oid,
    root: root.id.toInt(),
    isCurrent: isCurrent,
    rpid: 0,
    mode: Pref.reply2SortType == .time
        ? Mode.MAIN_LIST_TIME
        : Mode.MAIN_LIST_HOT,
    offset: offset,
    scanAi: true,
  )).data;
  final next = data.paginationReply.nextOffset;
  return (
    replies: data.root.replies,
    next: data.cursor.isEnd || next.isEmpty ? null : next,
    fold: data.mixedCards.where((card) => card.type == .FOLD).firstOrNull?.fold,
  );
}

/// A root and its expanded pages share the surrounding comment scroll view.
/// The dedicated detail view remains available for deep links and tree mode.
class DesktopReplyThread extends StatefulWidget {
  const DesktopReplyThread({
    super.key,
    required this.root,
    required this.upMid,
    required this.heroTag,
    required this.onRespond,
    required this.onPublished,
    required this.onRemove,
    required this.onOpenDetail,
    required this.onToggleTop,
    required this.onCheckReply,
    required this.onCommentPlusOne,
    this.mobile = false,
    this.fetch,
  });

  final bool mobile;
  final ReplyInfo root;
  final Int64? upMid;
  final String? heroTag;
  final void Function(ReplyInfo, ReplyInfo, ValueChanged<ReplyInfo?>) onRespond;
  final ValueChanged<ReplyInfo?> onPublished;
  final ValueChanged<ReplyInfo> onRemove;
  final void Function(ReplyInfo, int?) onOpenDetail;
  final ValueChanged<ReplyInfo> onToggleTop;
  final ValueChanged<ReplyInfo> onCheckReply;
  final Future<void> Function(ReplyInfo) onCommentPlusOne;
  final Future<DesktopThreadPage> Function(ReplyInfo, String?, FoldCard?)?
  fetch;

  @override
  State<DesktopReplyThread> createState() => _DesktopReplyThreadState();
}

class _DesktopReplyThreadState extends State<DesktopReplyThread>
    with AutomaticKeepAliveClientMixin {
  int _revision = 0;
  bool _expanded = false;
  bool _loaded = false;
  bool _loading = false;
  bool _failed = false;
  String? _next;
  FoldCard? _fold;
  final _visited = <String>{};
  final _items = <Int64, ReplyInfo>{};
  final _removed = <Int64>{};

  @override
  bool get wantKeepAlive => _expanded;

  @override
  void didUpdateWidget(DesktopReplyThread oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.root, widget.root)) return;
    _revision++;
    _expanded = _loaded = _loading = _failed = false;
    _next = null;
    _fold = null;
    _visited.clear();
    _items.clear();
    _removed.clear();
    updateKeepAlive();
  }

  void _toggle() {
    if (_expanded) {
      _restoreAnchor();
      if (_loading) {
        _revision++;
        _loading = false;
      }
    }
    setState(() => _expanded = !_expanded);
    updateKeepAlive();
    if (_expanded && !_loaded) _load();
  }

  /// The bottom button can be many viewports below the root. Bring the
  /// beginning back as the thread closes, without pulling an already-visible
  /// comment away from its current position or moving an outer page.
  void _restoreAnchor() {
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    final box = context.findRenderObject();
    if (scrollable == null || box == null || !box.attached) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    final position = scrollable.position;
    if (viewport == null || !position.hasContentDimensions) return;
    final anchor = viewport.getOffsetToReveal(box, 0).offset;
    if (!anchor.isFinite || anchor >= position.pixels) return;
    final target = anchor.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (DesktopMotion.reduced(context)) {
      position.jumpTo(target);
    } else {
      position.animateTo(
        target,
        duration: DesktopMotion.exit,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _load({bool folded = false}) async {
    if (_loading) return;
    final source = widget.root;
    final revision = ++_revision;
    final account = Accounts.mainRevision.value;
    bool isCurrent() =>
        mounted &&
        _revision == revision &&
        Accounts.mainRevision.value == account &&
        identical(source, widget.root);
    final offset = _next;
    final fold = folded ? _fold : null;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page =
          await (widget.fetch?.call(source, offset, fold) ??
              _fetchReplies(source, offset, fold, isCurrent));
      if (!isCurrent()) return;
      setState(() {
        _loaded = true;
        if (fold != null) {
          _fold = null;
        } else {
          if (offset != null) _visited.add(offset);
          _next = _visited.contains(page.next) ? null : page.next;
          _fold = page.fold ?? _fold;
        }
        for (final item in page.replies) {
          if (!_removed.contains(item.id)) {
            _items.putIfAbsent(item.id, () => item);
          }
        }
        // Reconcile stale previews only after a successful terminal page.
        // A repeated cursor is a safety stop, not proof of completeness.
        if (page.next == null && _next == null && _fold == null) {
          final visible = _items.values.where(_visible).toList();
          source.count = Int64(visible.length);
          source.replies
            ..clear()
            ..addAll(visible.take(2));
          if (visible.isEmpty) _expanded = false;
        }
      });
      updateKeepAlive();
    } catch (_) {
      if (isCurrent()) {
        setState(() => _failed = true);
      }
    } finally {
      if (isCurrent()) {
        setState(() => _loading = false);
      }
    }
  }

  static bool _visible(ReplyInfo reply) =>
      !ReplyGrpc.needRemoveAuthorGrpc(reply) &&
      !FollowedUploaderCommentSettings.replyFilter.isHidden(reply);

  void _respond(ReplyInfo target) {
    final root = widget.root;
    final publish = widget.onPublished;
    widget.onRespond(root, target, (reply) {
      publish(reply);
      if (!mounted || !identical(root, widget.root) || reply == null) return;
      if (_items.containsKey(reply.id)) return;
      setState(() {
        final entries = _items.entries.toList();
        final parent = entries.indexWhere((e) => e.key == target.id);
        entries.insert(parent + 1, MapEntry(reply.id, reply));
        _items
          ..clear()
          ..addEntries(entries);
      });
    });
  }

  void _remove(ReplyInfo reply) {
    if (!mounted) return;
    widget.onRemove(reply);
    if (reply.id == widget.root.id) return;
    setState(() {
      _removed.add(reply.id);
      _items.remove(reply.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final root = widget.root;
    final expandable = root.count > Int64.ZERO || root.replies.isNotEmpty;
    return ReplyItemGrpc(
      replyItem: root,
      replyLevel: 1,
      upMid: widget.upMid,
      desktopLightbox: !widget.mobile,
      mobileThread: widget.mobile,
      getTag: widget.heroTag == null ? null : () => widget.heroTag!,
      onCheckReply: widget.onCheckReply,
      onCommentPlusOne: widget.onCommentPlusOne,
      onToggleTop: widget.onToggleTop,
      onReply: _respond,
      onDelete: (item, _) => _remove(item),
      onOpenDetail: () => widget.onOpenDetail(root, null),
      replyReply: expandable ? (_, _) => _toggle() : null,
      desktopThreadBuilder: (previews, hasMore) =>
          _thread(context, previews, hasMore),
    );
  }

  Widget _resize(BuildContext context, bool showReplies, Widget child) {
    // A zero-duration RenderAnimatedSize can re-dirty itself during layout.
    if (DesktopMotion.reduced(context)) return child;
    return ClipRect(
      child: AnimatedSize(
        alignment: Alignment.topCenter,
        duration: showReplies ? DesktopMotion.enter : DesktopMotion.exit,
        curve: Curves.easeOutCubic,
        child: child,
      ),
    );
  }

  Widget _thread(BuildContext context, List<Widget> previews, bool hasMore) {
    if (!_expanded && previews.isEmpty && !hasMore) {
      return const SizedBox.shrink();
    }
    final colors = ColorScheme.of(context);
    final l10n = context.l10n;
    final root = widget.root;
    final hidden = root.replies.where((child) => !_visible(child)).length;
    final count = max(root.count.toInt(), root.replies.length) - hidden;
    final morePages = _expanded && (_failed || _next != null || _fold != null);
    final style = TextButton.styleFrom(
      foregroundColor: colors.onSurfaceVariant,
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: Size(0, widget.mobile ? 42 : 34),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      textStyle: TextStyle(
        fontSize: widget.mobile ? 13 : 12,
        fontWeight: FontWeight.w500,
      ),
    );
    // Keep the compact preview at its current height while the first page
    // is in flight, then reveal the result in a single top-anchored resize.
    final showReplies = _expanded && _loaded;
    final pending = _expanded && _loading;
    final toggle = TextButton.icon(
      style: style,
      onPressed: pending && !widget.mobile ? null : _toggle,
      iconAlignment: IconAlignment.end,
      icon: pending
          ? const SizedBox.square(
              dimension: 14,
              child: GlassMotion.dots(),
            )
          : AnimatedRotation(
              turns: _expanded ? .5 : 0,
              curve: Curves.easeOutCubic,
              duration: DesktopMotion.durationOf(context, DesktopMotion.exit),
              child: const Icon(Icons.keyboard_arrow_down, size: 16),
            ),
      label: Text(
        _expanded && !pending
            ? l10n.replyDesktopCollapse
            : previews.isEmpty && count == 1
            ? l10n.commonViewAll
            : l10n.replyDesktopExpandCount(count),
        textAlign: TextAlign.center,
      ),
    );
    return Material(
      key: const ValueKey('desktop-reply-surface'),
      color: desktopReplySurface(colors),
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _resize(
            context,
            showReplies,
            AnimatedSwitcher(
              duration: DesktopMotion.durationOf(
                context,
                showReplies ? DesktopMotion.enter : DesktopMotion.exit,
              ),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, outgoing) => Stack(
                alignment: Alignment.topCenter,
                fit: StackFit.passthrough,
                clipBehavior: Clip.none,
                children: [
                  for (final previous in outgoing)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ExcludeSemantics(
                        child: IgnorePointer(child: previous),
                      ),
                    ),
                  ?current,
                ],
              ),
              child: showReplies
                  ? Padding(
                      key: const ValueKey('desktop-reply-expanded'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final child in _items.values)
                            ReplyItemGrpc(
                              key: ValueKey(child.id),
                              replyItem: child,
                              getReplyChain: () => replyAncestorChain(
                                root,
                                child,
                                _items.values.where(
                                  (reply) =>
                                      !ReplyGrpc.needRemoveAuthorGrpc(reply) &&
                                      !FollowedUploaderCommentSettings
                                          .replyFilter
                                          .isHidden(reply),
                                ),
                              ),
                              replyLevel: 2,
                              needDivider: false,
                              upMid: widget.upMid,
                              desktopLightbox: !widget.mobile,
                              mobileThread: widget.mobile,
                              onReply: _respond,
                              onDelete: (item, _) => _remove(item),
                              onCheckReply: widget.onCheckReply,
                              onCommentPlusOne: widget.onCommentPlusOne,
                              onOpenDetail: () =>
                                  widget.onOpenDetail(root, child.id.toInt()),
                              getTag: widget.heroTag == null
                                  ? null
                                  : () => widget.heroTag!,
                            ),
                        ],
                      ),
                    )
                  : previews.isNotEmpty
                  ? Padding(
                      key: const ValueKey('desktop-reply-preview'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 2,
                        children: previews,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          if (_expanded || hasMore || widget.mobile && previews.isNotEmpty) ...[
            if (showReplies || previews.isNotEmpty)
              Divider(
                height: 1,
                thickness: .5,
                color: colors.onSurface.withValues(alpha: .09),
              ),
            if (morePages)
              Center(
                child: TextButton(
                  style: style,
                  onPressed: _loading
                      ? null
                      : () => _load(folded: _loaded && _next == null),
                  child: Text(
                    _failed
                        ? l10n.commonTapToRetry
                        : _next == null &&
                              (_fold?.bottomText.isNotEmpty ?? false)
                        ? _fold!.bottomText
                        : l10n.replyDesktopLoadMore,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            if (widget.mobile || !morePages) toggle,
          ],
        ],
      ),
    );
  }
}

// Darken the surrounding surface subtly. Near black, lift it instead so the
// thread stays distinguishable even on the pure black theme.
Color desktopReplySurface(ColorScheme colors) {
  final base = colors.surface;
  if (colors.brightness == Brightness.light) {
    return Color.lerp(base, Colors.black, .04)!;
  }
  return base.computeLuminance() < .005
      ? Color.lerp(base, Colors.white, .07)!
      : Color.lerp(base, Colors.black, .17)!;
}
