import 'dart:convert';
import 'dart:math' as math;

import 'package:yuri_runtime/lua_signal_contract.dart';

Never invalidLuaArgument() => throw const FormatException('参数格式或范围无效');

String boundedLuaText(Object? raw) {
  if (raw is! String ||
      raw.length > luaSignalLimits['maxTextBytes']! ||
      utf8.encode(raw).length > luaSignalLimits['maxTextBytes']!) {
    invalidLuaArgument();
  }
  return raw;
}

double boundedLuaNumber(Object? raw, [double max = 1e12]) {
  if (raw is! num || !raw.isFinite || raw.abs() > max) invalidLuaArgument();
  return raw.toDouble();
}

int boundedLuaInteger(Object? raw, int min, int max) {
  if (raw is! int || raw < min || raw > max) invalidLuaArgument();
  return raw;
}

double _similarity(String a, String b) {
  final x = a.runes.take(257).toList();
  final y = b.runes.take(257).toList();
  if (x.length > 256 || y.length > 256) invalidLuaArgument();
  if (x.isEmpty && y.isEmpty) return 1;
  final costs = List<int>.generate(y.length + 1, (i) => i);
  for (var i = 1; i <= x.length; i++) {
    var prev = costs[0];
    costs[0] = i;
    for (var j = 1; j <= y.length; j++) {
      final d = costs[j];
      costs[j] = math.min(
        math.min(d, costs[j - 1]) + 1,
        prev + (x[i - 1] == y[j - 1] ? 0 : 1),
      );
      prev = d;
    }
  }
  return 1 - costs.last / math.max(x.length, y.length);
}

Map<String, Object> _stats(Map args) {
  final list = args['values'];
  if (list is! List || list.isEmpty || list.length > 1024) invalidLuaArgument();
  final p = boundedLuaNumber(args['percentile'] ?? .95, 1);
  if (p < 0) invalidLuaArgument();
  final nums = list.map(boundedLuaNumber).toList()..sort();
  final sum = nums.fold<double>(0, (v, x) => v + x);
  final mean = sum / nums.length;
  final variance =
      nums.fold<double>(0, (v, x) => v + (x - mean) * (x - mean)) / nums.length;
  double quantile(double f) {
    final at = f * (nums.length - 1);
    final a = nums[at.floor()];
    return a + (nums[at.ceil()] - a) * (at - at.floor());
  }

  return {
    'count': nums.length,
    'sum': sum,
    'min': nums.first,
    'max': nums.last,
    'mean': mean,
    'median': quantile(.5),
    'variance': variance,
    'stddev': math.sqrt(variance),
    'quantile': quantile(p),
  };
}

Object _date(Map args) {
  final raw = args['iso'];
  if (raw != null && args['timestamp'] != null) invalidLuaArgument();
  final date = raw == null
      ? DateTime.fromMillisecondsSinceEpoch(
          boundedLuaInteger(args['timestamp'], -62135596800, 253402300799) *
              1000,
          isUtc: true,
        )
      : (raw is String &&
                raw.length <= 48 &&
                RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(raw)
            ? DateTime.tryParse(raw)?.toUtc() ?? invalidLuaArgument()
            : invalidLuaArgument());
  final shift = boundedLuaInteger(args['offsetMinutes'] ?? 0, -840, 840);
  final d = date.add(Duration(minutes: shift));
  return {
    'timestamp': date.millisecondsSinceEpoch ~/ 1000,
    'iso': date.toIso8601String(),
    'year': d.year,
    'month': d.month,
    'day': d.day,
    'weekday': d.weekday,
    'hour': d.hour,
    'minute': d.minute,
    'second': d.second,
    'offsetMinutes': shift,
  };
}

List<List<double>> _matrix(Map args) {
  List<List<double>> parse(Object? raw) {
    if (raw is! List || raw.isEmpty || raw.length > 16) invalidLuaArgument();
    final rows = raw.map((row) {
      if (row is! List || row.isEmpty || row.length > 16) invalidLuaArgument();
      return row.map(boundedLuaNumber).toList();
    }).toList();
    if (rows.any((r) => r.length != rows.first.length)) invalidLuaArgument();
    return rows;
  }

  final a = parse(args['left']);
  final rhs = args['right'];
  if (rhs == null) {
    return List.generate(a.first.length, (i) => [for (final row in a) row[i]]);
  }
  final b = parse(rhs);
  if (a.first.length != b.length) invalidLuaArgument();
  return List.generate(
    a.length,
    (i) => List.generate(b.first.length, (j) {
      double v = 0;
      for (int n = 0; n < b.length; n++) {
        v += a[i][n] * b[n][j];
      }
      return v;
    }),
  );
}

// RFC 4180-style quoting; keep every cell textual and never evaluate formulas.
List<List<String>> _readCsv(String input) {
  final result = <List<String>>[];
  var row = <String>[];
  final buffer = StringBuffer();
  bool quoted = false, closed = false;
  void cell() {
    if (row.length >= 64) invalidLuaArgument();
    row.add(buffer.toString());
    buffer.clear();
    closed = false;
  }

  void end() {
    if (result.length >= 128) invalidLuaArgument();
    cell();
    result.add(row);
    row = [];
  }

  for (int i = 0; i < input.length; i++) {
    final c = input[i];
    if (quoted) {
      if (c != '"') {
        buffer.write(c);
        continue;
      }
      if (i + 1 < input.length && input[i + 1] == '"') {
        buffer.write('"');
        i++;
      } else {
        quoted = false;
        closed = true;
      }
    } else if (c == ',') {
      cell();
    } else if (c == '\r' || c == '\n') {
      if (c == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
      end();
    } else if (closed) {
      invalidLuaArgument();
    } else if (c == '"') {
      if (buffer.isNotEmpty) invalidLuaArgument();
      quoted = true;
    } else {
      buffer.write(c);
    }
  }
  if (quoted) invalidLuaArgument();
  if (buffer.isNotEmpty || row.isNotEmpty || closed) end();
  return result;
}

Object _codec(Map args) {
  final v = args['value'];
  switch (args['format']) {
    case 'base64.encode':
      return base64Encode(utf8.encode(boundedLuaText(v)));
    case 'base64.decode':
      return utf8.decode(base64Decode(boundedLuaText(v)));
    case 'json.encode':
      return boundedLuaText(jsonEncode(v));
    case 'json.decode':
      final item = jsonDecode(boundedLuaText(v));
      var count = 0;
      void check(Object? n, int depth) {
        if (depth > 10 || ++count > 2048 || (n is num && !n.isFinite)) {
          invalidLuaArgument();
        }
        if (n is Map) {
          for (final x in n.values) {
            check(x, depth + 1);
          }
        }
        if (n is List) {
          for (final x in n) {
            check(x, depth + 1);
          }
        }
      }
      check(item, 0);
      return item ?? invalidLuaArgument();
    case 'csv.decode':
      return _readCsv(boundedLuaText(v));
    case 'csv.encode':
      if (v is! List || v.length > 128) invalidLuaArgument();
      return boundedLuaText(
        v
            .map((row) {
              if (row is! List || row.length > 64) invalidLuaArgument();
              return row
                  .map((c) => '"${boundedLuaText(c).replaceAll('"', '""')}"')
                  .join(',');
            })
            .join('\r\n'),
      );
    default:
      invalidLuaArgument();
  }
}

Object runLuaCompute(String method, Map<String, Object?> args) {
  switch (method) {
    case 'compute.stats':
      return _stats(args);
    case 'compute.similarity':
      return _similarity(
        boundedLuaText(args['left']),
        boundedLuaText(args['right']),
      );
    case 'compute.time':
      return _date(args);
    case 'compute.codec':
      return _codec(args);
    case 'compute.matrix':
      return _matrix(args);
    default:
      invalidLuaArgument();
  }
}
