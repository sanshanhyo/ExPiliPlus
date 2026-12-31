import 'package:yuri/common/widgets/glass_motion.dart';

import 'dart:async';

import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/member/archive_order_type_app.dart';
import 'package:yuri/models_new/space/space_archive/data.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

typedef UploaderPageLoader = Future<LoadingState<SpaceArchiveData>> Function(
  ArchiveOrderTypeApp order, {
  String? aid,
  bool newer,
  bool inclusive,
});

/// Always start with the real newest page. For an older video, open a
/// contiguous window around its cursor instead of pinning it above newer posts.
class DesktopUploaderArchive extends StatefulWidget {
  const DesktopUploaderArchive({
    super.key,
    required this.aid,
    required this.bvid,
    required this.load,
    required this.buildRow,
  });

  final String? aid;
  final String? bvid;
  final UploaderPageLoader load;
  final Widget Function(SpaceArchiveItem, bool current) buildRow;

  @override
  State<DesktopUploaderArchive> createState() => _DesktopUploaderArchiveState();
}

class _DesktopUploaderArchiveState extends State<DesktopUploaderArchive> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _items = <SpaceArchiveItem>[];
  ArchiveOrderTypeApp _order = .pubdate;
  int? _count;
  String? _firstCursor, _lastCursor;
  bool _loading = true;
  bool _newer = false;
  bool _older = false;
  bool? _pending;
  bool? _retry;
  bool _failed = false;
  bool _positioning = false;
  int _generation = 0;

  static const _edgeHeight = 42.0;

  @override
  void initState() {
    super.initState();
    unawaited(_open(locate: true));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _current(SpaceArchiveItem item) =>
      (widget.aid != null && item.param == widget.aid) ||
      (widget.bvid != null && item.bvid == widget.bvid);

  void _position(double Function(ScrollPosition) offset) {
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation || !_scroll.hasClients) return;
      final pos = _scroll.position;
      _positioning = true;
      try {
        pos.jumpTo(offset(pos).clamp(0.0, pos.maxScrollExtent));
      } finally {
        _positioning = false;
      }
    });
  }

  Future<SpaceArchiveData?> _fetch({
    String? aid,
    bool newer = false,
    bool inclusive = false,
  }) async {
    try {
      return (await widget.load(
        _order,
        aid: aid,
        newer: newer,
        inclusive: inclusive,
      )).dataOrNull;
    } catch (_) {
      return null;
    }
  }

  List<SpaceArchiveItem> _deduplicate(Iterable<SpaceArchiveItem> items) {
    final seen = <String>{};
    return [
      for (final item in items)
        if (seen.add(item.param ?? item.bvid ?? item.uri ?? item.title)) item,
    ];
  }

  Future<void> _open({required bool locate}) async {
    final generation = ++_generation;
    if (!_loading) setState(() => _loading = true);
    _pending = _retry = null;
    final latest = await _fetch();
    if (!mounted || generation != _generation) return;
    var items = _deduplicate(latest?.item ?? []);
    var firstCursor = latest?.firstCursor;
    var lastCursor = latest?.lastCursor;
    var newer = false;
    var older = latest?.hasNext ?? false;
    if (locate &&
        widget.aid != null &&
        latest != null &&
        !items.any(_current) &&
        older) {
      // Never walk every intermediate page just to locate a years-old post.
      final around = await _fetch(aid: widget.aid, inclusive: true);
      if (!mounted || generation != _generation) return;
      if (around?.item?.any(_current) == true) {
        items = _deduplicate(around!.item!);
        older = around.hasNext ?? false;
        newer = around.hasPrev ?? true;
        firstCursor = around.firstCursor;
        lastCursor = around.lastCursor;
        final first = firstCursor;
        if (newer && first != null && items.indexWhere(_current) < 8) {
          final before = await _fetch(aid: first, newer: true);
          if (!mounted || generation != _generation) return;
          if (before != null) {
            firstCursor = before.firstCursor ?? firstCursor;
            items = _deduplicate([...?before.item, ...items]);
            newer = before.hasPrev ?? false;
          }
        }
      }
    }
    // If the current post is near the bottom of this page, add older
    // neighbours before centring. A failed neighbour request stays retryable.
    final index = locate ? items.indexWhere(_current) : -1;
    if (index >= 0 && older && items.length - index < 8 && lastCursor != null) {
      final after = await _fetch(aid: lastCursor);
      if (!mounted || generation != _generation) return;
      if (after != null) {
        lastCursor = after.lastCursor ?? lastCursor;
        items = _deduplicate([...items, ...?after.item]);
        older = after.hasNext ?? false;
      }
    }
    setState(() {
      _items
        ..clear()
        ..addAll(items);
      _firstCursor = firstCursor;
      _lastCursor = lastCursor;
      _count = latest?.count;
      _newer = newer;
      _older = older;
      _loading = false;
      _failed = latest == null;
    });
    if (index >= 0) {
      _center(index);
    } else {
      // A cached response can arrive before the loading frame. Flutter then
      // retains the existing scroll position when the query changes.
      _position((_) => 0);
    }
  }

  void _center(int index) {
    final extent = _rowExtent(context);
    _position(
      (pos) =>
          (_newer ? _edgeHeight : 0) +
          (index + .5) * extent -
          pos.viewportDimension / 2,
    );
  }

  Future<void> _more(bool newer) async {
    if (_pending != null || _loading) return;
    final generation = _generation;
    final aid = newer ? _firstCursor : _lastCursor;
    if (aid == null) return;
    setState(() {
      _retry = null;
      _pending = newer;
    });
    final result = await _fetch(aid: aid, newer: newer);
    if (!mounted || generation != _generation) return;
    setState(() {
      _pending = null;
      if (result == null) {
        _retry = newer;
        return;
      }
      final seen = _items.map((item) => item.param ?? item.bvid).toSet();
      final rows = (result.item ?? <SpaceArchiveItem>[])
          .where((item) => seen.add(item.param ?? item.bvid))
          .toList();
      if (newer) {
        _firstCursor = result.firstCursor ?? _firstCursor;
        _newer =
            (rows.isNotEmpty ||
                (result.filteredEmpty && _firstCursor != aid)) &&
            result.hasPrev == true;
        if (_newer && rows.isEmpty) _retry = true;
        final shift =
            rows.length * _rowExtent(context) - (_newer ? 0.0 : _edgeHeight);
        _items.insertAll(0, rows);
        _position((pos) => pos.pixels + shift);
      } else {
        _lastCursor = result.lastCursor ?? _lastCursor;
        _older =
            (rows.isNotEmpty || (result.filteredEmpty && _lastCursor != aid)) &&
            result.hasNext == true;
        if (_older && rows.isEmpty) _retry = false;
        _items.addAll(rows);
      }
    });
  }

  bool _scrolling(ScrollUpdateNotification event) {
    if (_positioning || event.depth != 0 || _pending != null || _loading) {
      return false;
    }
    final delta = event.scrollDelta ?? 0;
    if (_newer &&
        _retry != true &&
        delta < 0 &&
        event.metrics.extentBefore < 100) {
      unawaited(_more(true));
    } else if (_older &&
        _retry != false &&
        delta > 0 &&
        event.metrics.extentAfter < 100) {
      unawaited(_more(false));
    }
    return false;
  }

  Widget _edge(bool newer) => SliverToBoxAdapter(
    child: SizedBox(
      height: _edgeHeight,
      child: Center(
        child: _pending == newer
            ? const SizedBox.square(
                dimension: 18,
                child: GlassMotion.dots(),
              )
            : TextButton.icon(
                onPressed: () => _more(newer),
                icon: Icon(newer ? Icons.expand_less : Icons.expand_more),
                label: Text(
                  _retry == newer
                      ? context.l10n.commonTapToRetry
                      : context.l10n.commonSeeMore,
                ),
              ),
      ),
    ),
  );

  double _rowExtent(BuildContext context) =>
      112 + (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(0, 20) * 3;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_loading) return const Center(child: GlassMotion.dots());
    if (_failed) {
      return Center(
        child: TextButton(
          onPressed: () => _open(locate: _order == .pubdate),
          child: Text(l10n.commonTapToRetry),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _count == null
                      ? l10n.memberHomeVideos
                      : l10n.videoCount(_count!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              if (_order == .pubdate) ...[
                IconButton(
                  tooltip: l10n.desktopShortcutBackToTop,
                  icon: const Icon(Icons.vertical_align_top, size: 18),
                  onPressed: () {
                    if (_newer) {
                      unawaited(_open(locate: false));
                    } else if (_scroll.hasClients) {
                      _scroll.jumpTo(0);
                    }
                  },
                ),
                if (widget.aid != null)
                  IconButton(
                    tooltip: l10n.memberLocateLastWatched,
                    icon: const Icon(Icons.my_location_outlined, size: 18),
                    onPressed: () {
                      final index = _items.indexWhere(_current);
                      if (index < 0) {
                        unawaited(_open(locate: true));
                      } else {
                        _center(index);
                      }
                    },
                  ),
              ],
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .46,
                ),
                child: TextButton.icon(
                  onPressed: () {
                    _order = _order == .pubdate ? .click : .pubdate;
                    unawaited(_open(locate: false));
                  },
                  icon: const Icon(Icons.sort, size: 16),
                  label: Text(
                    _order.localizedLabel(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child:
              _items.isEmpty &&
                  !(_older && _lastCursor != null ||
                      _newer && _firstCursor != null)
              ? Center(child: Text(l10n.memberNoPlayableVideos))
              : NotificationListener<ScrollUpdateNotification>(
                  onNotification: _scrolling,
                  child: CustomScrollView(
                    controller: _scroll,
                    slivers: [
                      if (_newer) _edge(true),
                      SliverFixedExtentList.builder(
                        itemExtent: _rowExtent(context),
                        itemCount: _items.length,
                        itemBuilder: (context, index) {
                          final item = _items[index];
                          final current = _current(item);
                          return ColoredBox(
                            color: current
                                ? Theme.of(context).colorScheme.primary
                                      .withValues(alpha: .08)
                                : Colors.transparent,
                            child: widget.buildRow(item, current),
                          );
                        },
                      ),
                      if (_older) _edge(false),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
