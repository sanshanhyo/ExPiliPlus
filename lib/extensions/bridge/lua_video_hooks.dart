import 'package:yuri/extensions/bridge/lua_content.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/models/model_video.dart';
import 'package:yuri/services/lua/lua_service.dart';

/// A stored result only. This widget cannot send the item to a script.
class LuaContentBadge extends StatelessWidget {
  const LuaContentBadge({super.key, required this.item});
  final Object item;

  @override
  Widget build(BuildContext context) {
    if (LuaContent.badge(item) == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: LuaService.instance.configuration,
      builder: (context, _, _) {
        final label = LuaContent.badge(item);
        if (label == null || label.isEmpty) return const SizedBox.shrink();
        return IgnorePointer(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 128),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class LuaContentOverlay extends StatelessWidget {
  const LuaContentOverlay({super.key, required this.item, this.trailing = 6});
  final Object item;
  final double trailing;
  @override
  Widget build(BuildContext context) => Positioned(
    top: 5,
    left: 5,
    right: trailing,
    child: Align(
      alignment: Alignment.topLeft,
      child: LuaContentBadge(item: item),
    ),
  );
}

/// The only public metadata available to legacy card and recommendation handlers.
/// Never pass model objects, owner IDs, URLs, account state or progress.
typedef LuaVideoData = ({String title, int duration, int views, int coins});

LuaVideoData luaPublicVideo(BaseSimpleVideoItemModel video) {
  final stat = video.stat;
  return (
    title: String.fromCharCodes(video.title.runes.take(180)),
    duration: math.max(video.duration, 0),
    views: math.max(stat.view ?? 0, 0),
    coins: math.max(stat is HotStat ? stat.coin?.toInt() ?? 0 : 0, 0),
  );
}

Map<String, Object?> _batch(Iterable<LuaVideoData> videos) => {
  'videos': [
    for (final v in videos)
      {
        'title': v.title,
        'duration': v.duration,
        'views': v.views,
        'coins': v.coins,
      },
  ],
};

/// Filter results must match the input exactly. A bad result cannot truncate
/// the feed and changing scripts in flight cannot apply a stale decision.
List<T> applyLuaMask<T>(List<T> values, Object? mask) {
  if (mask is! List ||
      mask.length != values.length ||
      mask.any((v) => v is! bool)) {
    return values;
  }
  return [
    for (var i = 0; i < values.length; i++)
      if (mask[i] == true) values[i],
  ];
}

Future<List<BaseVideoItemModel>> filterLuaRecommendations(
  List<BaseVideoItemModel> items,
  bool Function() current,
) async {
  final service = LuaService.instance;
  final scripts = service.active('filter');
  if (items.isEmpty || scripts.isEmpty) return items;
  final revision = service.revision;
  final budget = Stopwatch()..start();
  final result = <BaseVideoItemModel>[];
  const size = 32;
  for (var start = 0; start < items.length; start += size) {
    var part = items.sublist(start, math.min(start + size, items.length));
    for (final script in scripts) {
      if (part.isEmpty) break;
      if (!current() || revision != service.revision) return items;
      final remaining = const Duration(seconds: 1) - budget.elapsed;
      if (remaining <= Duration.zero) return items;
      final mask = await service
          .call(
            script.id,
            'filter',
            _batch(part.map(luaPublicVideo)),
          )
          .timeout(remaining, onTimeout: () => null);
      if (!current() || revision != service.revision) return items;
      part = applyLuaMask(part, mask);
    }
    result.addAll(part);
  }
  return result;
}

typedef LuaBadgeCall = Future<Object?> Function(
  String id,
  String hook,
  Map<String, Object?> data,
);

/// One bounded, coalescing badge queue for the visible viewport. It never
/// schedules script work for hover events or for each individual build.
class LuaBadgeQueue {
  LuaBadgeQueue(this._call, this._revision);

  final LuaBadgeCall _call;
  final int Function() _revision;
  static const _limit = 256;
  final _cache = <(int, String, LuaVideoData), Future<String>>{};
  final _pending = <(int, String), Map<LuaVideoData, Completer<String>>>{};
  bool _scheduled = false;
  int _queued = 0;

  Future<String> request(String id, LuaVideoData video) {
    final revision = _revision();
    final key = (revision, id, video);
    final hit = _cache[key] ?? _pending[(revision, id)]?[video]?.future;
    if (hit != null) return hit;
    if (_queued >= _limit) return Future.value('');
    final completer = Completer<String>();
    final group = _pending.putIfAbsent((revision, id), () => {});
    group[video] = completer;
    _queued++;
    if (_cache.length >= _limit) _cache.remove(_cache.keys.first);
    _cache[key] = completer.future;
    if (!_scheduled) {
      _scheduled = true;
      scheduleMicrotask(_drain);
    }
    return completer.future;
  }

  Future<void> _drain() async {
    while (_pending.isNotEmpty) {
      final key = _pending.keys.first;
      final group = _pending[key]!;
      final items = group.keys.take(32).toList();
      final waiters = [for (final value in items) group.remove(value)!];
      if (group.isEmpty) _pending.remove(key);
      Object? raw;
      try {
        if (key.$1 == _revision()) {
          raw = await _call(key.$2, 'card', _batch(items));
        }
      } catch (_) {
        // No badge is preferable to breaking scrolling if a helper exits.
      }
      final outputs =
          key.$1 == _revision() && raw is List && raw.length == items.length
          ? raw
          : null;
      for (var i = 0; i < items.length; i++) {
        final value = outputs?[i];
        waiters[i].complete(
          value is String
              ? String.fromCharCodes(value.runes.take(60)).trim()
              : '',
        );
      }
      _queued -= items.length;
    }
    _scheduled = false;
  }
}

class LuaVideoBadge extends StatelessWidget {
  const LuaVideoBadge({super.key, required this.id, required this.video});
  final String id;
  final BaseSimpleVideoItemModel video;

  static final _queue = LuaBadgeQueue(
    LuaService.instance.call,
    () => LuaService.instance.revision,
  );

  @override
  Widget build(BuildContext context) {
    final metadata = luaPublicVideo(video);
    final theme = ColorScheme.of(context);
    return FutureBuilder<String>(
      key: ValueKey((id, metadata, LuaService.instance.revision)),
      future: _queue.request(id, metadata),
      builder: (context, snapshot) {
        final text = snapshot.data;
        if (text == null || text.isEmpty) return const SizedBox.shrink();
        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.secondaryContainer,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                color: theme.onSecondaryContainer,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Bounded overlays on public mobile thumbnails. Private library rows
/// (history, downloads, favourites) deliberately never instantiate these.
class LuaCoverBadges extends StatelessWidget {
  const LuaCoverBadges({super.key, required this.video});

  final BaseSimpleVideoItemModel video;

  @override
  Widget build(BuildContext context) {
    final service = LuaService.instance;
    return ValueListenableBuilder(
      valueListenable: service.configuration,
      builder: (context, _, _) {
        final scripts = service.active('card');
        if (scripts.isEmpty && LuaContent.badge(video) == null) {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          child: ClipRect(
            child: Wrap(
              spacing: 3,
              runSpacing: 3,
              children: [
                if (LuaContent.badge(video) != null)
                  LuaContentBadge(item: video),
                for (final script in scripts.take(3))
                  LuaVideoBadge(id: script.id, video: video),
              ],
            ),
          ),
        );
      },
    );
  }
}
