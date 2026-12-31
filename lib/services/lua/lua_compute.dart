part of 'lua_media.dart';

Never _invalid() => throw const FormatException('参数格式或范围无效');

String _text(Object? raw) {
  if (raw is! String || raw.length > 16384 || utf8.encode(raw).length > 16384) {
    _invalid();
  }
  return raw;
}

double _number(Object? raw, [double max = 1e12]) {
  if (raw is! num || !raw.isFinite || raw.abs() > max) _invalid();
  return raw.toDouble();
}

int _integer(Object? raw, int min, int max) {
  if (raw is! int || raw < min || raw > max) _invalid();
  return raw;
}

double _similarity(String a, String b) {
  final x = a.runes.take(257).toList();
  final y = b.runes.take(257).toList();
  if (x.length > 256 || y.length > 256) _invalid();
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
  if (list is! List || list.isEmpty || list.length > 1024) _invalid();
  final p = _number(args['percentile'] ?? .95, 1);
  if (p < 0) _invalid();
  final nums = list.map(_number).toList()..sort();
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
  if (raw != null && args['timestamp'] != null) _invalid();
  final date = raw == null
      ? DateTime.fromMillisecondsSinceEpoch(
          _integer(args['timestamp'], -62135596800, 253402300799) * 1000,
          isUtc: true,
        )
      : (raw is String &&
                raw.length <= 48 &&
                RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(raw)
            ? DateTime.tryParse(raw)?.toUtc() ?? _invalid()
            : _invalid());
  final shift = _integer(args['offsetMinutes'] ?? 0, -840, 840);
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
    if (raw is! List || raw.isEmpty || raw.length > 16) _invalid();
    final rows = raw.map((row) {
      if (row is! List || row.isEmpty || row.length > 16) _invalid();
      return row.map(_number).toList();
    }).toList();
    if (rows.any((r) => r.length != rows.first.length)) _invalid();
    return rows;
  }

  final a = parse(args['left']);
  final rhs = args['right'];
  if (rhs == null) {
    return List.generate(a.first.length, (i) => [for (final row in a) row[i]]);
  }
  final b = parse(rhs);
  if (a.first.length != b.length) _invalid();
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
    if (row.length >= 64) _invalid();
    row.add(buffer.toString());
    buffer.clear();
    closed = false;
  }

  void end() {
    if (result.length >= 128) _invalid();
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
      _invalid();
    } else if (c == '"') {
      if (buffer.isNotEmpty) _invalid();
      quoted = true;
    } else {
      buffer.write(c);
    }
  }
  if (quoted) _invalid();
  if (buffer.isNotEmpty || row.isNotEmpty || closed) end();
  return result;
}

Object _codec(Map args) {
  final v = args['value'];
  switch (args['format']) {
    case 'base64.encode':
      return base64Encode(utf8.encode(_text(v)));
    case 'base64.decode':
      return utf8.decode(base64Decode(_text(v)));
    case 'json.encode':
      return _text(jsonEncode(v));
    case 'json.decode':
      final item = jsonDecode(_text(v));
      var count = 0;
      void check(Object? n, int depth) {
        if (depth > 10 || ++count > 2048 || (n is num && !n.isFinite)) {
          _invalid();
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
      return item ?? _invalid();
    case 'csv.decode':
      return _readCsv(_text(v));
    case 'csv.encode':
      if (v is! List || v.length > 128) _invalid();
      return _text(
        v
            .map((row) {
              if (row is! List || row.length > 64) _invalid();
              return row
                  .map((c) => '"${_text(c).replaceAll('"', '""')}"')
                  .join(',');
            })
            .join('\r\n'),
      );
    default:
      _invalid();
  }
}

Object _compute(String method, Map<String, Object?> args) {
  switch (method) {
    case 'compute.stats':
      return _stats(args);
    case 'compute.similarity':
      return _similarity(_text(args['left']), _text(args['right']));
    case 'compute.text':
      final text = _text(args['text']);
      final find = args['find'];
      return {
        'codepoints': text.runes.length,
        'characters': text.characters.length,
        'upper': text.toUpperCase(),
        'lower': text.toLowerCase(),
        'trim': text.trim(),
        'compact': text.trim().replaceAll(RegExp(r'\s+'), ' '),
        if (find != null) 'contains': text.contains(_text(find)),
      };
    case 'compute.time':
      return _date(args);
    case 'compute.codec':
      return _codec(args);
    case 'compute.matrix':
      return _matrix(args);
    case 'compute.color':
      final hex = _text(args['hex']);
      if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) _invalid();
      final color = ui.Color(
        0xff000000 | int.parse(hex.substring(1), radix: 16),
      );
      final hsl = HSLColor.fromColor(color);
      return {
        'r': (color.r * 255).round(),
        'g': (color.g * 255).round(),
        'b': (color.b * 255).round(),
        'h': hsl.hue,
        's': hsl.saturation,
        'l': hsl.lightness,
        'luminance': color.computeLuminance(),
      };
    default:
      _invalid();
  }
}
