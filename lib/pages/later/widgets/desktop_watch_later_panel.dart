import 'package:yuri/services/lua/lua_video_hooks.dart' show LuaContentOverlay;
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/widgets/glass_motion.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models_new/later/data.dart';
import 'package:yuri/models_new/later/list.dart';
import 'package:yuri/pages/later/widgets/video_card_h_later.dart';
import 'package:yuri/pages/mine/controller.dart';
import 'package:yuri/services/desktop_watch_later_changes.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const _pageSize = 20;

Future<void> showDesktopWatchLaterPanel(BuildContext context) =>
    showDesktopSidePanel(
      context,
      routeName: '/watchLaterPanel',
      builder: buildDesktopWatchLaterPanel,
    );

Widget buildDesktopWatchLaterPanel(BuildContext context) {
  final account = Accounts.main;
  final title = context.l10n.mineWatchLater;
  final close = DesktopSidePanelScope.maybeOf(context)!.close;
  return DesktopWatchLaterPanel(
    key: ObjectKey(account),
    isLoggedIn: account.isLogin,
    onClose: close,
    onLogin: () => close(() => Get.toNamed('/loginPage')),
    onOpenList: () => close(() {
      if (!identical(Accounts.main, account)) return;
      Get.toNamed('/later', parameters: {'fullscreen': '1'});
    }),
    loadPage: (page) async {
      if (!identical(Accounts.main, account)) {
        return const Error(null);
      }
      final result = await LuaDiscovery.display(
        UserHttp.seeYouLater(
          page: page,
          ps: _pageSize,
        ),
        'watchLater',
      );
      return identical(Accounts.main, account) ? result : const Error(null);
    },
    removeItem: (item) async {
      if (!identical(Accounts.main, account)) {
        return const Error(null);
      }
      final aid = item.aid!;
      final result = await UserHttp.toViewDel(aids: aid);
      if (result.isSuccess) {
        DesktopWatchLaterChanges.didRemove(
          mid: account.mid,
          aid: aid,
          bvid: item.bvid,
        );
        if (identical(Accounts.main, account) &&
            Get.isRegistered<MineController>()) {
          final later = Get.find<MineController>().laterCtr;
          if (later != null) {
            later.onRefresh(isManual: false).ignore();
          }
        }
      }
      return result;
    },
    onPlay: (item) => close(() {
      if (!identical(Accounts.main, account)) return;
      unawaited(
        onPushLater(
          item,
          onViewLater: (cid) {
            if (!identical(Accounts.main, account)) return;
            PageUtils.toVideoPage(
              aid: item.aid,
              bvid: _bvid(item),
              cid: cid,
              cover: item.pic,
              title: item.title,
              dimension: item.dimension,
              extraArguments: const {'viewLater': true},
            );
          },
        ),
      );
    }),
    onPlayAll: (item, count) => close(() {
      if (!identical(Accounts.main, account)) return;
      PageUtils.toVideoPage(
        aid: item.aid,
        bvid: _bvid(item),
        cid: item.cid!,
        cover: item.pic,
        title: item.title,
        dimension: item.dimension,
        extraArguments: {
          'oid': item.aid,
          'sourceType': SourceType.watchLater,
          'count': count,
          'favTitle': title,
          'mediaId': account.mid,
          'desc': false,
          'isContinuePlaying': true,
        },
      );
    }),
  );
}

String? _bvid(LaterItemModel item) =>
    item.bvid?.isNotEmpty == true ? item.bvid : null;

Object? _itemId(LaterItemModel item) => item.aid ?? _bvid(item);

bool _canPlay(LaterItemModel item) => item.isPugv == true
    ? item.aid != null
    : item.isPgc == true
    ? item.bangumi?.epId != null || item.redirectUrl?.isNotEmpty == true
    : _itemId(item) != null;

bool _canStartQueue(LaterItemModel item) =>
    item.aid != null &&
    item.cid != null &&
    item.isPgc != true &&
    item.isPugv != true &&
    item.pgcLabel?.isNotEmpty != true;

class DesktopWatchLaterPanel extends StatefulWidget {
  const DesktopWatchLaterPanel({
    super.key,
    required this.isLoggedIn,
    required this.loadPage,
    required this.removeItem,
    required this.onClose,
    required this.onLogin,
    required this.onOpenList,
    required this.onPlay,
    required this.onPlayAll,
  });

  final bool isLoggedIn;
  final Future<LoadingState<LaterData>> Function(int page) loadPage;
  final Future<LoadingState<void>> Function(LaterItemModel item) removeItem;
  final VoidCallback onClose;
  final VoidCallback onLogin;
  final VoidCallback onOpenList;
  final ValueChanged<LaterItemModel> onPlay;
  final void Function(LaterItemModel item, int? count) onPlayAll;

  @override
  State<DesktopWatchLaterPanel> createState() => _DesktopWatchLaterPanelState();
}

class _DesktopWatchLaterPanelState extends State<DesktopWatchLaterPanel> {
  final List<LaterItemModel> _items = [];
  int _nextPage = 1;
  final _hiddenPerPage = <int, int>{};
  int? _count;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadFailed = false;
  bool _retryFromFirstPage = true;
  int? _removing;
  int? _failedRemoval;

  @override
  void initState() {
    super.initState();
    if (widget.isLoggedIn) unawaited(_load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading || _removing != null) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
      _retryFromFirstPage = reset;
    });
    final page = reset ? 1 : _nextPage;
    try {
      final result = await widget.loadPage(page);
      if (!mounted) return;
      if (result case Success(:final response)) {
        final nextItems = response.list ?? const [];
        setState(() {
          if (reset) {
            _items.clear();
            _hiddenPerPage.clear();
            _failedRemoval = null;
          }
          final seen = _items.map(_itemId).whereType<Object>().toSet();
          for (final item in nextItems) {
            final id = _itemId(item);
            if (id == null || seen.add(id)) _items.add(item);
          }
          final count = response.count ?? (reset ? null : _count);
          _count = count;
          _nextPage = page + 1;
          final removed = LuaDiscovery.removed(response);
          if (removed > 0) {
            _hiddenPerPage[page] = removed;
          } else {
            _hiddenPerPage.remove(page);
          }
          final raw = nextItems.length + removed;
          _hasMore =
              raw > 0 &&
              (count != null
                  ? _items.length +
                            _hiddenPerPage.values.fold<int>(
                              0,
                              (a, b) => a + b,
                            ) <
                        count
                  : raw >= _pageSize);
        });
      } else {
        setState(() => _loadFailed = true);
      }
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(LaterItemModel item) async {
    final aid = item.aid;
    if (aid == null || _loading || _removing != null) return;
    setState(() {
      _removing = aid;
      _failedRemoval = null;
    });
    try {
      final result = await widget.removeItem(item);
      if (!mounted) return;
      setState(() {
        if (result.isSuccess) {
          _items.removeWhere((current) => current.aid == aid);
          if (_count != null) _count = math.max(0, _count! - 1);
          // Page numbers shift after deletion. Recheck the last page so the
          // next load includes entries that just moved across that boundary.
          _nextPage = math.max(1, _nextPage - 1);
        } else {
          _failedRemoval = aid;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _failedRemoval = aid);
    } finally {
      if (mounted) setState(() => _removing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final editable = !_loading && _removing == null;
    final firstPlayable = _items.where(_canStartQueue).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: DesktopExpandableTitle(
                  onExpand: widget.isLoggedIn
                      ? widget.onOpenList
                      : widget.onLogin,
                  child: Text(
                    l10n.mineWatchLater,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
              if (widget.isLoggedIn)
                IconButton(
                  tooltip: l10n.commonRefresh,
                  onPressed: editable ? () => _load(reset: true) : null,
                  icon: const Icon(Icons.refresh),
                ),
              IconButton(
                tooltip: l10n.commonClose,
                onPressed: widget.onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        if (widget.isLoggedIn)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FilledButton.tonalIcon(
                    onPressed: firstPlayable != null && editable
                        ? () => widget.onPlayAll(firstPlayable, _count)
                        : null,
                    icon: const Icon(Icons.playlist_play),
                    label: Text(
                      l10n.commonPlayAll,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: TextButton(
                    onPressed: widget.onOpenList,
                    child: Text(
                      l10n.commonViewAll,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const Divider(height: 1),
        Expanded(child: _buildContent(context)),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    final l10n = context.l10n;
    if (!widget.isLoggedIn) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.accountPleaseSignIn),
            const SizedBox(height: 8),
            TextButton(
              onPressed: widget.onLogin,
              child: Text(l10n.commonLogin),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty && !_hasMore && !_loadFailed) {
      return Center(
        child: _loading ? const GlassMotion.dots() : Text(l10n.commonNoData),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _items.length + 1,
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return Center(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: GlassMotion.ring(),
                    ),
                  )
                : _loadFailed
                ? TextButton.icon(
                    onPressed: () => _load(reset: _retryFromFirstPage),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.commonTapToRetry),
                  )
                : _hasMore
                ? TextButton(
                    onPressed: _removing == null ? _load : null,
                    child: Text(l10n.commonSeeMore),
                  )
                : const SizedBox.shrink(),
          );
        }
        final item = _items[index];
        final owner = item.owner?.name;
        final isRemoving = _removing != null && _removing == item.aid;
        final removeFailed =
            _failedRemoval != null && _failedRemoval == item.aid;
        final template = StudioVideoTemplate.of(context);
        final remove = IconButton(
          tooltip: l10n.commonRemove,
          onPressed: item.aid != null && !_loading && _removing == null
              ? () => _remove(item)
              : null,
          icon: isRemoving
              ? const SizedBox.square(
                  dimension: 16,
                  child: GlassMotion.ring(),
                )
              : const Icon(Icons.remove_circle_outline, size: 20),
        );
        final thumb = Stack(
          children: [
            NetworkImgLayer(src: item.pic, width: 88, height: 49.5),
            LuaContentOverlay(item: item),
          ],
        );
        if (template.reordered) {
          return InkWell(
            onTap: _canPlay(item) && !isRemoving
                ? () => widget.onPlay(item)
                : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  ...template.pair(
                    thumb,
                    Expanded(
                      child: template.metadata(
                        context,
                        title: Text(item.title ?? ''),
                        author: owner,
                        extra: removeFailed
                            ? Text(l10n.commonTapToRetry)
                            : null,
                        stats: item.stat?.view == null
                            ? null
                            : Text('▷ ${item.stat!.view}'),
                      ),
                    ),
                    gap: const SizedBox(width: 10),
                  ),
                  remove,
                ],
              ),
            ),
          );
        }
        return ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 8),
          minLeadingWidth: 88,
          leading: thumb,
          title: Text(
            item.title ?? '',
            style: template.titleSize == null
                ? null
                : TextStyle(fontSize: template.titleSize),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: removeFailed
              ? Text(l10n.commonTapToRetry)
              : owner != null
              ? Text(owner, maxLines: 1, overflow: TextOverflow.ellipsis)
              : null,
          trailing: remove,
          onTap: _canPlay(item) && !isRemoving
              ? () => widget.onPlay(item)
              : null,
        );
      },
    );
  }
}
