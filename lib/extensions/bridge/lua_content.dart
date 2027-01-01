import 'dart:convert';
import 'dart:math' as math;

import 'package:yuri/extensions/bridge/lua_contract.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/extensions/bridge/lua_media.dart';

/// Results live only as long as their exact source model. No global map keyed
/// by video IDs: a badge computed in private history must not follow the BV.
typedef _Badge = ({String label, LuaService host, int revision});

final class _Row<T> {
  _Row(this.value, this.data);
  final T value;
  final Map<String, Object?>? data;
  String? badge;
}

abstract final class LuaContent {
  static final _badges = Expando<_Badge>('content.badge');
  static bool _attachable(Object? item) =>
      item != null &&
      item is! num &&
      item is! String &&
      item is! bool &&
      item is! Record;
  static String? badge(Object? item, {LuaService? service}) {
    if (!_attachable(item)) return null;
    final record = _badges[item!];
    final host = service ?? LuaService.instance;
    return record != null &&
            record.host == host &&
            record.revision == host.revision
        ? record.label
        : null;
  }

  static void copyBadge(Object? from, Object? to) {
    if (_attachable(to)) {
      _badges[to!] = _attachable(from) ? _badges[from!] : null;
    }
  }

  /// Fast gate: no description, list copy, timers or projections when unused.
  static bool has(String source, {LuaService? service}) =>
      (service ?? LuaService.instance).hasContentSource(source);

  /// Scripts see matching rows only. Scores are applied over all matching
  /// batches while leaving non-target positions (ads/pinned rows) alone.
  /// Effects, including weak badges, commit only after the last batch.
  static Future<List<T>> process<T>(
    List<T> items, {
    required String source,
    required Map<String, Object?>? Function(T) describe,
    bool allowSort = true,
    bool allowBadge = true,
    bool Function()? stillCurrent,
    void Function()? onFailure,
    LuaService? service,
    Duration timeout = const Duration(seconds: 1),
  }) async {
    final host = service ?? LuaService.instance;
    if (items.isEmpty || !host.hasContentSource(source)) return items;
    final revision = host.revision;
    final epoch = host.accountEpoch;
    final watch = Stopwatch()..start();
    bool current() =>
        host.revision == revision &&
        host.accountEpoch == epoch &&
        watch.elapsed < timeout &&
        (stillCurrent?.call() ?? true);
    final actions = luaContentActions[source]!;
    final canSort = allowSort && actions.contains('score');
    final canBadge = allowBadge && actions.contains('badge');
    List<T> fallback() {
      onFailure?.call();
      return items;
    }

    try {
      if (!current()) return fallback();
      final initialLength = items.length;
      final limit = math.min(initialLength, luaLimits['contentPage']!);
      final original = [
        for (final value in items.take(limit)) _Row(value, describe(value)),
      ];
      var rows = original;
      for (final script in host.active('content')) {
        if (!script.contentSources.contains(source)) continue;
        final types = script.contentTypes;
        final selected = <int>[];
        for (var i = 0; i < rows.length; i++) {
          final kind = rows[i].data?['type'];
          if (kind != null &&
              luaContentTypes[source]!.contains(kind) &&
              (types.isEmpty || types.contains(kind))) {
            selected.add(i);
          }
        }
        if (selected.isEmpty) continue;
        final mediaScope = script.permissions.contains('media.read')
            ? host.operationScope(script)
            : null;
        final responses = <LuaContentDecision>[];
        final batchSize = luaContentBatchSize(source);
        for (var offset = 0; offset < selected.length;) {
          if (!current()) return fallback();
          final chunk = <Map<String, Object?>>[];
          int bytes = 2, nodes = 0;
          final stop = math.min(offset + batchSize, selected.length);
          for (var i = offset; i < stop; i++) {
            final data = rows[selected[i]].data!;
            // Split before dispatch. Never serialize the raw source model.
            final clean = projectLuaContentItem(
              mediaScope == null
                  ? data
                  : LuaMedia.project(
                      data,
                      scope: mediaScope,
                      permissions: script.permissions,
                      fields: script.contentFields,
                    ),
              source,
              script.contentFields,
              permissions: script.permissions,
            );
            final size = utf8.encode(jsonEncode(clean)).length + 1;
            final cost = _nodes(clean);
            if (bytes + size > luaLimits['contentBatchBytes']! ||
                nodes + cost > 4096) {
              break;
            }
            bytes += size;
            nodes += cost;
            chunk.add(clean);
          }
          if (chunk.isEmpty || !current()) return fallback();
          final output = await host
              .call(script.id, 'content', {
                'source': source,
                'items': chunk,
                'offset': offset,
                'total': selected.length,
                'canSort': canSort,
                'canBadge': canBadge,
              }, stillCurrent: current)
              .timeout(timeout - watch.elapsed, onTimeout: () => null);
          if (output == null || !current()) return fallback();
          responses.addAll(
            validateLuaContentOutput(
              output,
              count: chunk.length,
              canSort: canSort,
              canBadge: canBadge,
            ),
          );
          offset += chunk.length;
        }
        final kept = <int>[];
        var scored = false;
        for (var i = 0; i < responses.length; i++) {
          final result = responses[i];
          if (!result.keep) continue;
          if (result.score != 0) scored = true;
          if (result.badge?.isNotEmpty == true) {
            rows[selected[i]].badge = result.badge;
          }
          kept.add(i);
        }
        if (scored) {
          kept.sort((a, b) {
            final lhs = responses[a].score;
            final rhs = responses[b].score;
            return lhs == rhs ? a.compareTo(b) : rhs.compareTo(lhs);
          });
        }
        if (!scored && kept.length == selected.length) continue;
        var cursor = 0, next = 0;
        final updated = <_Row<T>>[];
        for (var i = 0; i < rows.length; i++) {
          if (cursor == selected.length || selected[cursor] != i) {
            updated.add(rows[i]);
          } else if (responses[cursor++].keep) {
            updated.add(rows[selected[kept[next++]]]);
          }
        }
        rows = updated;
      }
      if (!current() || initialLength != items.length) return fallback();
      for (var i = 0; i < original.length; i++) {
        if (!identical(items[i], original[i].value)) return fallback();
      }
      if (canBadge) {
        for (final row in original) {
          final target = row.value;
          if (!_attachable(target) || row.data == null) continue;
          final text = row.badge;
          _badges[target as Object] = text == null
              ? null
              : (host: host, revision: revision, label: text);
        }
      }
      if (identical(rows, original)) return items;
      return [for (final row in rows) row.value, ...items.skip(limit)];
    } on Object {
      // Disposal, unavailable fields, deadlines and bad decisions must never
      // truncate a page or apply only half a ranking.
      return fallback();
    }
  }

  static int _nodes(Object? value) {
    if (value is Map) {
      return value.values.fold<int>(1, (n, item) => n + _nodes(item));
    }
    if (value is List) return value.length + 1;
    return 1;
  }
}
