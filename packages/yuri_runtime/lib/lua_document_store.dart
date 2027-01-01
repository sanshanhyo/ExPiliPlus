part of 'lua_data_store.dart';

// All persistent indexes and records live in the same atomic file. A mutation
// works on a private decoded snapshot; on validation failure nothing is saved.
Never _invalid(String field) => throw FormatException('storage.$field');

String _identifier(Object? value, int limit) =>
    value is String && value.isNotEmpty && value.length <= limit
    ? value
    : _invalid('identifier');

int _size(Object? value) => utf8.encode(jsonEncode(value)).length;

String? _term(Object? v) {
  if (v == null) return null;
  if (v is bool) return v ? 'b1' : 'b0';
  if (v is num && v.isFinite) {
    if (v is int || v == v.toInt()) return 'n${v.toInt()}';
    return 'n$v';
  }
  if (v is String &&
      utf8.encode(v).length <= luaStorageLimits['indexedBytes']!) {
    return 's$v';
  }
  _invalid('index term');
}

final class _DocumentStore {
  _DocumentStore(Uint8List? bytes) {
    if (bytes == null) return;
    final raw = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (raw['_format'] == 2) {
      revision = raw['revision'] as int;
      collections = raw['collections'] as Map<String, dynamic>;
      indexes = raw['indexes'] as Map<String, dynamic>;
    } else {
      // V1 values are records of the form {data: value}.
      collections = raw;
    }
    // Never replace an unreadable database with a partially recovered view.
    if (revision < 0 ||
        collections.values.any((v) => v is! Map) ||
        indexes.values.any((v) => v is! Map)) {
      _invalid('database');
    }
    for (final bucket in collections.values.cast<Map>()) {
      if (bucket.values.any((v) => v is! Map || v['data'] == null)) {
        _invalid('record');
      }
    }
  }

  var revision = 0;
  var collections = <String, dynamic>{};
  var indexes = <String, dynamic>{};
  final _dirty = <String>{};
  int _workBytes = 0;

  int get _count =>
      collections.values.cast<Map>().fold<int>(0, (n, v) => n + v.length);
  Set<String> get _names => {...collections.keys, ...indexes.keys};
  Map<String, dynamic> _bucket(String name) =>
      collections[name] as Map<String, dynamic>? ?? <String, dynamic>{};
  Map<String, dynamic> _meta(String name) =>
      indexes[name] as Map<String, dynamic>? ?? <String, dynamic>{};

  List<LuaRow> _rows(String name, [List? keys]) {
    final bucket = _bucket(name);
    return [
      for (final k in keys ?? bucket.keys)
        if (bucket.containsKey(k)) {'key': k, 'value': bucket[k]['data']},
    ];
  }

  void _rebuild(String name) {
    final fields = _meta(name);
    for (final entry in fields.entries) {
      final getter = luaRowAccessor(entry.key);
      final definition = entry.value as Map;
      final postings = <String, List<String>>{};
      for (final row in _rows(name)) {
        final key = _term(getter(row));
        if (key == null) continue;
        final found = postings.putIfAbsent(key, () => []);
        if (definition['unique'] == true && found.isNotEmpty) {
          _invalid('duplicate index value');
        }
        found.add(row['key'] as String);
      }
      definition['postings'] = postings;
      if (_size(postings) > luaStorageLimits['storageBytes']!) {
        _invalid('index quota');
      }
    }
  }

  LuaRow _query(String name, LuaRow args) {
    final join = args['join'];
    List<LuaRow>? right;
    if (join != null) {
      if (join is! Map ||
          join.keys.any(
            (k) => !const {'collection', 'left', 'right', 'as'}.contains(k),
          )) {
        _invalid('join');
      }
      right = _rows(_identifier(join['collection'], 64));
    }
    final where = args['where'];
    String? index;
    List? keys;
    if (where is List && where.length <= luaStorageLimits['criteria']!) {
      for (final rule in where) {
        if (rule is! Map || rule['op'] != 'eq') continue;
        final field = rule['field'];
        final definition = _meta(name)[field];
        if (definition == null) continue;
        final term = _term(rule['value']);
        if (term == null) continue;
        final postings = definition['postings'] as Map;
        final matches = postings[term] as List? ?? const [];
        if (keys == null || matches.length < keys.length) {
          index = field as String;
          keys = matches;
        }
      }
    }
    final rows = _rows(name, keys);
    final page = analyzeLuaRows(args, stored: rows, rightRows: right);
    if (args['explain'] == true) {
      page['plan'] = {
        'index': ?index,
        'candidates': rows.length,
        'revision': revision,
      };
    }
    return page;
  }

  void _checkValue(Object? value) {
    if (value == null) _invalid('value');
    final size = _size(value);
    _workBytes += size;
    if (size > luaStorageLimits['recordBytes']! ||
        _workBytes > luaStorageLimits['storageBytes']! * 2) {
      _invalid('value quota');
    }
  }

  static const _writes = {
    'put',
    'insert',
    'remove',
    'clear',
    'update',
    'delete',
    'index',
    'dropIndex',
    'assert',
  };

  int _change(String op, LuaRow args) {
    if (!_writes.contains(op)) _invalid('operation');
    final valid = op == 'assert'
        ? const {'collection', 'where', 'any', 'expect'}
        : luaStorageOperations['storage.$op']!.args.keys;
    if (args.keys.any((key) => !valid.contains(key))) _invalid('step argument');
    final name = _identifier(args['collection'] ?? 'main', 64);
    final bucket = _bucket(name);
    int affected;
    switch (op) {
      case 'assert':
      case 'update':
      case 'delete':
        final matches = filterLuaRows(
          _rows(name),
          args,
          required: op != 'assert',
        );
        final expect = args['expect'];
        if ((op == 'assert' || expect != null) &&
            (expect is! int || expect != matches.length)) {
          _invalid('condition');
        }
        if (op == 'assert') return 0;
        if (matches.length > luaStorageLimits['mutationRows']!) {
          _invalid('mutation quota');
        }
        final patch = args['patch'];
        if (op == 'update' && (patch is! Map || patch.isEmpty)) {
          _invalid('patch');
        }
        for (final row in matches) {
          final key = row['key'] as String;
          if (op == 'delete') {
            bucket.remove(key);
          } else {
            final previous = row['value'];
            if (previous is! Map) _invalid('not object');
            final value = {...previous, ...patch as Map};
            _checkValue(value);
            bucket[key] = {'data': value};
          }
        }
        affected = matches.length;
      case 'index':
      case 'dropIndex':
        final field = _identifier(args['field'], 96);
        if (!field.startsWith('value.')) _invalid('index field');
        luaRowAccessor(field);
        final meta = _meta(name);
        if (op == 'index') {
          final unique = args['unique'] ?? false;
          if (unique is! bool) _invalid('unique');
          meta[field] = <String, Object?>{'unique': unique};
          indexes[name] = meta;
          affected = 1;
        } else {
          affected = meta.remove(field) == null ? 0 : 1;
          if (meta.isEmpty) indexes.remove(name);
        }
      case 'clear':
        affected = bucket.length;
        bucket.clear();
      case 'remove':
        final key = _identifier(args['key'], 128);
        affected = bucket.remove(key) == null ? 0 : 1;
      case 'put':
      case 'insert':
        final key = _identifier(args['key'], 128);
        if (op == 'insert' && bucket.containsKey(key)) _invalid('duplicate');
        final value = args['value'];
        _checkValue(value);
        bucket[key] = {'data': value};
        affected = 1;
      default:
        _invalid('operation');
    }
    if (bucket.isEmpty) {
      collections.remove(name);
    } else {
      collections[name] = bucket;
    }
    _dirty.add(name);
    if (_count > luaStorageLimits['records']! ||
        _names.length > luaStorageLimits['collections']! ||
        indexes.values.cast<Map>().fold<int>(0, (n, m) => n + m.length) >
            luaStorageLimits['indexes']!) {
      _invalid('quota');
    }
    return affected;
  }

  _Mutation apply(String op, LuaRow args, int quota) {
    final name = _identifier(args['collection'] ?? 'main', 64);
    if (op == 'get') {
      final bucket = _bucket(name);
      final key = _identifier(args['key'], 128);
      return (
        {
          'found': bucket.containsKey(key),
          if (bucket.containsKey(key)) 'value': bucket[key]['data'],
        },
        null,
      );
    }
    if (op == 'query') return (_query(name, args), null);
    if (op == 'collections') {
      return (
        {
          'revision': revision,
          'collections': [
            for (final n in _names)
              {
                'collection': n,
                'count': _bucket(n).length,
                'indexes': [
                  for (final e in _meta(n).entries)
                    {'field': e.key, 'unique': e.value['unique']},
                ],
              },
          ],
        },
        null,
      );
    }
    final changes = <int>[];
    if (op == 'transaction') {
      final expected = args['revision'];
      if (expected != null && (expected is! int || expected != revision)) {
        _invalid('stale revision');
      }
      final steps = args['steps'];
      if (steps is! List ||
          steps.isEmpty ||
          steps.length > luaStorageLimits['transactionSteps']!) {
        _invalid('steps');
      }
      for (final step in steps) {
        if (step is! Map) _invalid('step');
        final body = Map<String, Object?>.from(step);
        final next = _identifier(body.remove('op'), 32);
        changes.add(_change(next, body));
      }
    } else {
      changes.add(_change(op, args));
    }
    var indexBytes = 0;
    for (final n in _dirty) {
      _rebuild(n);
      indexBytes += _size(_meta(n));
      if (indexBytes > quota) _invalid('index quota');
    }
    final payload = utf8.encode(
      jsonEncode({
        '_format': 2,
        'revision': revision + 1,
        'collections': collections,
        'indexes': indexes,
      }),
    );
    if (payload.length > quota) _invalid('byte quota');
    return (
      {
        'revision': revision + 1,
        'count': _count,
        'bytes': payload.length,
        'affected': changes.fold<int>(0, (a, b) => a + b),
        if (op == 'transaction') 'changes': changes,
      },
      payload,
    );
  }
}
