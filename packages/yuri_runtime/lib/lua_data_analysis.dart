import 'dart:convert';

import 'package:yuri_runtime/lua_storage_contract.dart';

typedef LuaRow = Map<String, Object?>;

Never _bad(String key) => throw FormatException('Invalid $key');
String _name(Object? v) =>
    v is String && v.isNotEmpty && v.length <= 96 ? v : _bad('field');
List<String> _path(Object? v) {
  final parts = _name(v).split('.');
  if (parts.length > 6 || parts.contains('')) _bad('path');
  return parts;
}

Object? _at(Object? value, List<String> path) {
  for (final k in path) {
    if (value is! Map) return null;
    value = value[k];
  }
  return value;
}

List<LuaRow> _list(Object? raw, int max) {
  if (raw is! List || raw.length > max) _bad('list');
  return [
    for (final row in raw)
      if (row is Map) Map<String, Object?>.from(row) else _bad('row'),
  ];
}

bool _scalar(Object? v) => v is String || v is bool || v is num && v.isFinite;

int? _compare(Object? a, Object? b) {
  if (a is num && b is num) return a.compareTo(b);
  if (a is String && b is String) return a.compareTo(b);
  if (a is bool && b is bool) {
    return a == b
        ? 0
        : a
        ? 1
        : -1;
  }
  return null;
}

bool Function(LuaRow) _predicate(LuaRow rule) {
  final field = _path(rule['field']);
  final op = rule['op'];
  final expected = rule['value'];
  if (op == 'exists') {
    if (expected is! bool) _bad('exists');
    return (r) => (_at(r, field) != null) == expected;
  }
  if (op == 'prefix') {
    if (expected is! String) _bad('prefix');
    return (r) {
      final v = _at(r, field);
      return v is String && v.startsWith(expected);
    };
  }
  if (op == 'in') {
    if (expected is! List ||
        expected.length > 128 ||
        !expected.every(_scalar)) {
      _bad('in');
    }
    final set = expected.toSet();
    return (r) => set.contains(_at(r, field));
  }
  if (!_scalar(expected) ||
      !const {'eq', 'ne', 'gt', 'gte', 'lt', 'lte', 'contains'}.contains(op)) {
    _bad('where');
  }
  if (op == 'contains' && expected is! String) _bad('contains');
  return (r) {
    final v = _at(r, field);
    if (op == 'contains') return v is String && v.contains(expected as String);
    if (op == 'eq') return v == expected;
    if (op == 'ne') return v != expected;
    final cmp = _compare(v, expected);
    if (cmp == null) return false;
    return switch (op) {
      'gt' => cmp > 0,
      'gte' => cmp >= 0,
      'lt' => cmp < 0,
      'lte' => cmp <= 0,
      _ => false,
    };
  };
}

List<LuaRow> _group(List<LuaRow> rows, LuaRow args) {
  final by = args['groupBy'] == null ? null : _path(args['groupBy']);
  final groups = <Object?, List<LuaRow>>{};
  if (by == null) {
    groups[null] = rows;
  } else {
    for (final row in rows) {
      final key = _at(row, by);
      if (key != null && !_scalar(key)) _bad('groupBy');
      (groups[key] ??= []).add(row);
    }
  }
  final metrics = _list(
    args['metrics'] ??
        const [
          {'name': 'count', 'op': 'count'},
        ],
    luaStorageLimits['criteria']!,
  );
  final names = <String>{'group'};
  final processors = <String, num? Function(List<LuaRow>)>{};
  for (final m in metrics) {
    final name = _name(m['name']);
    if (!names.add(name)) _bad('duplicate metric');
    final op = m['op'];
    if (op == 'count') {
      processors[name] = (items) => items.length;
      continue;
    }
    if (!const {'min', 'max', 'sum', 'avg'}.contains(op)) _bad('metric');
    final path = _path(m['field']);
    processors[name] = (items) {
      num? value;
      var count = 0;
      for (final row in items) {
        final v = _at(row, path);
        if (v is! num || !v.isFinite) continue;
        count++;
        value = switch (op) {
          'min' => value == null || v < value ? v : value,
          'max' => value == null || v > value ? v : value,
          _ => (value?.toDouble() ?? 0.0) + v,
        };
      }
      if (value == null) return op == 'sum' ? 0 : null;
      if (!value.isFinite) _bad('aggregate overflow');
      return op == 'avg' ? value / count : value;
    };
  }
  return [
    for (final pair in groups.entries)
      {
        if (pair.key != null) 'group': pair.key,
        for (final m in processors.entries) m.key: ?m.value(pair.value),
      },
  ];
}

List<LuaRow> filterLuaRows(
  List<LuaRow> rows,
  LuaRow args, {
  bool required = false,
}) {
  final max = luaStorageLimits['criteria']!;
  final all = _list(args['where'] ?? const [], max).map(_predicate).toList();
  final any = _list(args['any'] ?? const [], max).map(_predicate).toList();
  if (all.isEmpty && any.isEmpty) {
    if (required) _bad('empty mutation filter');
    return rows;
  }
  return rows
      .where(
        (r) => all.every((f) => f(r)) && (any.isEmpty || any.any((f) => f(r))),
      )
      .toList();
}

Object? Function(LuaRow) luaRowAccessor(String field) {
  final path = _path(field);
  return (row) => _at(row, path);
}

/// Pure, bounded evaluation; no expression parser, runtime code or SQL.
LuaRow analyzeLuaRows(
  LuaRow args, {
  List<LuaRow>? stored,
  List<LuaRow>? rightRows,
}) {
  final bound = luaStorageLimits['rows']!;
  var rows = stored ?? _list(args['items'], bound);
  if (args['join'] != null) {
    if (args['join'] is! Map || stored != null && rightRows == null) {
      _bad('join');
    }
    final join = args['join'] as Map;
    final left = _path(join['left']);
    final right = _path(join['right']);
    final name = _name(join['as'] ?? 'joined');
    if (stored != null && (name == 'key' || name == 'value')) {
      _bad('join alias');
    }
    final lookup = <Object, LuaRow>{};
    for (final r in rightRows ?? _list(join['items'], bound)) {
      final value = _at(r, right);
      if (_scalar(value)) lookup.putIfAbsent(value!, () => r);
    }
    rows = [
      for (final r in rows) {...r, name: ?lookup[_at(r, left)]},
    ];
  }
  rows = filterLuaRows(rows, args);
  if (args['groupBy'] != null || args['metrics'] != null) {
    rows = _group(rows, args);
    if (args['having'] != null) {
      rows = filterLuaRows(rows, {'where': args['having']});
    }
  } else if (args['having'] != null) {
    _bad('having requires grouping');
  }
  if (args['sort'] != null) {
    final order = args['sort'];
    final specs = order is List ? order : [order];
    if (specs.isEmpty || specs.length > luaStorageLimits['criteria']!) {
      _bad('sort');
    }
    final fields = [
      for (final item in specs)
        (
          _name(item).startsWith('-'),
          _path(_name(item).replaceFirst(RegExp(r'^-'), '')),
        ),
    ];
    final indexed = rows.indexed
        .map(
          (e) => (e.$1, e.$2, [for (final spec in fields) _at(e.$2, spec.$2)]),
        )
        .toList();
    int kind(Object? value) => switch (value) {
      num() => 0,
      String() => 1,
      bool() => 2,
      _ => 3,
    };
    indexed.sort((a, b) {
      for (var i = 0; i < fields.length; i++) {
        final x = a.$3[i], y = b.$3[i];
        final rank = kind(x).compareTo(kind(y));
        if (rank != 0) return rank;
        final cmp = _compare(x, y) ?? 0;
        if (cmp != 0) return fields[i].$1 ? -cmp : cmp;
      }
      return a.$1.compareTo(b.$1);
    });
    rows = [for (final row in indexed) row.$2];
  }
  final offset = args['offset'] ?? 0;
  final limit = args['limit'] ?? (stored == null ? bound : 20);
  if (offset is! int ||
      offset < 0 ||
      offset > luaStorageLimits['records']! ||
      limit is! int ||
      limit < 1 ||
      limit > bound) {
    _bad('page');
  }
  final keys = args['select'] ?? const [];
  if (keys is! List || keys.length > 24) _bad('select');
  final projection = {for (final k in keys) _name(k): _path(k)};
  final result = <LuaRow>[];
  var size = 0;
  for (final row in rows.skip(offset).take(limit)) {
    final selected = projection.isEmpty
        ? row
        : <String, Object?>{
            for (final p in projection.entries) p.key: ?_at(row, p.value),
          };
    size += utf8.encode(jsonEncode(selected)).length;
    if (size > 96 * 1024) _bad('result size; lower limit');
    result.add(selected);
  }
  return {
    'total': rows.length,
    'items': result,
    if (rows.length > offset + limit) 'nextOffset': offset + limit,
  };
}
