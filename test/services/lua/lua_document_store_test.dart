import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_data.dart';
import 'package:yuri/services/lua/lua_data_analysis.dart';
import 'package:yuri/services/lua/lua_data_store.dart';
import 'package:yuri/services/lua/lua_invocation.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('yuri-documents-'));
  tearDown(() => temp.deleteSync(recursive: true));

  Future<Object?> request(
    String method,
    LuaRow args, {
    String scope = 'first',
    bool active = true,
    Set<String> permissions = const {'storage.write'},
  }) => runLuaData(
    LuaInvocation(
      method: method,
      args: args,
      permissions: permissions,
      scriptId: 'test.store',
      scope: scope,
      interactive: false,
      directory: Directory('${temp.path}/$scope'),
      library: (_) async => {},
      isActive: () => active,
    ),
  );
  Future<LuaRow> store(String op, [LuaRow args = const {}]) async =>
      await request('storage.$op', args) as LuaRow;
  LuaRow add(String key, int n, String team) => {
    'op': 'insert',
    'key': key,
    'value': {'number': n, 'team': team},
  };
  LuaRow where(String field, Object value) => {
    'field': field,
    'op': 'eq',
    'value': value,
  };

  test(
    'SDK object descriptors are complete and do not expose raw internals',
    () async {
      final catalog = luaObjectCatalog;
      expect(
        catalog.keys,
        containsAll([
          'Video',
          'User',
          'Image',
          'Comment',
          'Player',
          'Folder',
          'Window',
          'Record',
        ]),
      );
      expect(
        await request('object.types', {}, permissions: {}),
        luaObjectTypes,
      );
      for (final name in luaObjectTypes) {
        final description = await request('object.types', {
          'name': name,
        }, permissions: {}) as LuaRow;
        expect(description, inspectLuaCapability(name));
        expect(description, catalog[name]);
        final schema = luaObjectFields['LuaObjectDescriptor']!;
        expect(
          description.keys.toSet().difference(schema.keys.toSet()),
          isEmpty,
        );
        for (final field in schema.entries) {
          if (!field.value.endsWith('?')) {
            expect(description, contains(field.key));
          }
        }
        for (final grant in (description['permissions'] as List)) {
          expect(luaPermissionLabels, contains(grant));
        }
        for (final relation in (description['relations'] as Map).values) {
          expect(catalog, contains(relation['type']));
        }
      }
      expect((catalog['Player'] as Map)['methods'], contains('player.seek'));
      expect((catalog['Player'] as Map)['events'], contains('player.play'));
      expect((catalog['User'] as Map)['fields'], isNot(contains('token')));
      expect(inspectLuaCapability('LuaService'), isNull);
    },
  );
  test(
    'references cannot bypass source, resource or field permissions',
    () async {
      for (final args in [
        {
          'ref': {'type': 'Video', 'id': 'BV1234567890'},
        },
        {
          'ref': {'type': 'User', 'id': '1234'},
          'relation': 'videos',
        },
        {
          'ref': {'type': 'Folder', 'id': '1'},
          'relation': 'videos',
        },
      ]) {
        await expectLater(
          request('object.resolve', args, permissions: {'data.read'}),
          throwsStateError,
        );
      }
      await expectLater(
        request(
          'object.resolve',
          {
            'ref': {'type': 'User', 'id': '123'},
            'relation': 'avatar',
          },
          permissions: {'data.read', 'video.read', 'profile.read'},
        ),
        throwsStateError,
      );
      for (final args in [
        {
          'ref': {'type': 'User', 'id': '-5'},
        },
        {
          'ref': {'type': 'Video', 'id': 'BV1234567890'},
          'fields': ['secret'],
        },
        {
          'ref': {'type': 'User', 'id': '123'},
          'relation': 'raw',
        },
        {
          'ref': {'type': 'Controller', 'id': '123'},
        },
      ]) {
        await expectLater(
          request(
            'object.resolve',
            args,
            permissions: {'data.read', 'video.read', 'profile.read'},
          ),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'indexes survive reopen, support stable order and respect scalar type',
    () async {
      await store('transaction', {
        'steps': [
          add('a', 2, 'blue'),
          add('b', 1, 'blue'),
          add('c', 3, 'red'),
          {'op': 'index', 'field': 'value.team'},
          {'op': 'index', 'field': 'value.number', 'unique': true},
        ],
      });
      final query = await store('query', {
        'where': [where('value.team', 'blue')],
        'sort': ['value.team', '-value.number'],
        'explain': true,
        'select': ['key'],
      });
      expect(query['items'], [
        {'key': 'a'},
        {'key': 'b'},
      ]);
      expect(query['plan'], {
        'index': 'value.team',
        'candidates': 2,
        'revision': 1,
      });
      expect(
        (await store('query', {
          'where': [where('value.number', 2.0)],
        }))['total'],
        1,
      );
      expect(
        (await store('query', {
          'where': [where('value.number', '2')],
        }))['total'],
        0,
      );
      expect((await store('collections'))['revision'], 1);
      await store('dropIndex', {'field': 'value.team'});
      expect(
        ((await store('query', {
              'where': [where('value.team', 'blue')],
              'explain': true,
            }))['plan']
            as Map)['candidates'],
        3,
      );
    },
  );
  test('transaction checks conditions and unique values at commit, no partial writes', () async {
    await store('transaction', {
      'steps': [
        add('a', 1, 'x'),
        add('b', 2, 'y'),
        {'op': 'index', 'field': 'value.number', 'unique': true},
      ],
    });
    final dir = Directory('${temp.path}/first');
    final before = await exportLuaDatabase(dir);
    for (final steps in [
      [add('c', 1, 'x')],
      [
        add('c', 3, 'x'),
        {'op': 'assert', 'expect': 2},
      ],
      [
        {'op': 'clear'},
        add('a', 1, 'x'),
        add('a', 2, 'z'),
      ],
      [
        {'op': 'clear'},
        {
          'op': 'update',
          'patch': {'a': 3},
        },
      ],
      [
        {'op': 'clear'},
        {'op': 'put', 'key': 'a', 'value': 'z' * 16384},
      ],
      [
        {'op': 'clear'},
        {'op': 'file.open'},
      ],
    ]) {
      await expectLater(
        store('transaction', {'steps': steps}),
        throwsFormatException,
      );
      expect(await exportLuaDatabase(dir), orderedEquals(before));
      expect((await store('collections'))['revision'], 1);
    }
    expect(
      (await store('transaction', {
        'steps': [
          {'op': 'assert', 'expect': 2},
          {
            'op': 'update',
            'where': [where('key', 'a')],
            'patch': {'number': 2},
            'expect': 1,
          },
          {
            'op': 'update',
            'where': [where('key', 'b')],
            'patch': {'number': 1},
            'expect': 1,
          },
        ],
      }))['changes'],
      [0, 1, 1],
    );
    final result = await store('query', {
      'where': [where('value.number', 1)],
      'select': ['key'],
    });
    expect(result['items'], [
      {'key': 'b'},
    ]);
    await expectLater(
      store('transaction', {
        'revision': 1,
        'steps': [
          {'op': 'clear'},
        ],
      }),
      throwsFormatException,
    );
    expect((await store('collections'))['revision'], 2);
  });
  test(
    'collection joins, grouping, metrics, having and guarded deletion',
    () async {
      await store('transaction', {
        'steps': [
          add('a', 1, 'red'),
          add('b', 2, 'red'),
          add('c', 4, 'blue'),
          {
            'op': 'put',
            'collection': 'teams',
            'key': 'red',
            'value': {'label': 'R'},
          },
          {
            'op': 'put',
            'collection': 'teams',
            'key': 'blue',
            'value': {'label': 'B'},
          },
        ],
      });
      final page = await store('query', {
        'join': {
          'collection': 'teams',
          'left': 'value.team',
          'right': 'key',
          'as': 'team',
        },
        'any': [where('value.team', 'red'), where('value.team', 'blue')],
        'groupBy': 'team.value.label',
        'metrics': [
          {'name': 'sum', 'op': 'sum', 'field': 'value.number'},
        ],
        'having': [
          {'field': 'sum', 'op': 'gte', 'value': 4},
        ],
      });
      expect(page['items'], [
        {'group': 'B', 'sum': 4},
      ]);
      await expectLater(store('delete', {}), throwsFormatException);
      await expectLater(
        store('delete', {
          'expect': 3,
          'where': [where('value.team', 'red')],
        }),
        throwsFormatException,
      );
      expect(
        (await store('delete', {
          'expect': 2,
          'where': [where('value.team', 'red')],
        }))['affected'],
        2,
      );
      expect((await store('query'))['total'], 1);
      expect(
        (await request('storage.collections', {}, scope: 'other')
            as LuaRow)['collections'],
        isEmpty,
      );
    },
  );
  test('serialized competing writers and expired requests preserve the winning revision', () async {
    final results = await Future.wait([
      for (final key in ['a', 'b'])
        store('transaction', {
          'revision': 0,
          'steps': [add(key, 1, 'green')],
        }).then((_) => true, onError: (_) => false),
    ]);
    expect(results, [true, false]);
    await expectLater(
      request('storage.transaction', {
        'steps': [
          {'op': 'clear'},
        ],
      }, active: false),
      throwsStateError,
    );
    expect((await store('collections'))['revision'], 1);
  });
  test(
    'export after interrupted replace recovers the last committed database',
    () async {
      final dir = Directory('${temp.path}/first');
      final file = File('${dir.path}/data/store.json');
      await store('put', {'key': 'saved', 'value': 5});
      final before = await exportLuaDatabase(dir);
      await file.rename('${file.path}.bak');
      await File('${file.path}.tmp').writeAsString('incomplete');
      expect(await exportLuaDatabase(dir), orderedEquals(before));
      expect((await store('get', {'key': 'saved'}))['value'], 5);
      expect((await store('collections'))['revision'], 1);
    },
  );
  test('old data read, one-file schema transition, quota and schema privacy on export', () async {
    final dir = Directory('${temp.path}/first');
    final file = File('${dir.path}/data/store.json');
    await file.create(recursive: true);
    await file.writeAsString('{"main":{"a":{"data":{"id":1}}}}');
    await store('index', {'field': 'value.id'});
    final exported = jsonDecode(utf8.decode(await exportLuaDatabase(dir)));
    expect(exported, {
      'main': {
        'a': {
          'data': {'id': 1},
        },
      },
    });
    final raw = await file.readAsString();
    await expectLater(
      store('transaction', {
        'steps': [
          for (var i = 0; i < 17; i++) {'op': 'index', 'field': 'value.k$i'},
        ],
      }),
      throwsFormatException,
    );
    expect(await file.readAsString(), raw);
  });
}
