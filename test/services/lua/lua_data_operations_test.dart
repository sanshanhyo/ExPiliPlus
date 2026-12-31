import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_data.dart';
import 'package:yuri/services/lua/lua_data_analysis.dart';
import 'package:yuri/services/lua/lua_data_contract.dart';
import 'package:yuri/services/lua/lua_data_store.dart';
import 'package:yuri/services/lua/lua_invocation.dart';

void main() {
  late Directory temp;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('yuri-query-');
  });
  tearDown(() {
    temp.deleteSync(recursive: true);
  });
  LuaInvocation request(
    String method,
    LuaRow args, {
    String scope = 'one',
    bool active = true,
    bool interactive = false,
    Set<String> permissions = const {'storage.write'},
  }) => LuaInvocation(
    method: method,
    args: args,
    permissions: permissions,
    scriptId: 'local',
    scope: scope,
    interactive: interactive,
    directory: Directory('${temp.path}/$scope'),
    library: (_) async => {},
    isActive: () => active,
  );
  test('deletion waits for writes and reinstall starts empty', () async {
    final set = request('storage.put', {'key': 'a', 'value': 42});
    final writing = runLuaData(set);
    final deleting = clearLuaDataDirectory(set.directory);
    await Future.wait([writing, deleting]);
    expect(await runLuaData(request('storage.get', {'key': 'a'})), {
      'found': false,
    });
  });
  test('contract exposes only declared source and method permissions', () {
    for (final permission in luaDataSources.values) {
      expect(luaPermissionLabels, contains(permission));
    }
    for (final entry in luaDataOperations.entries) {
      expect(luaOperations[entry.key], same(entry.value));
      for (final permission in entry.value.permissions) {
        expect(luaPermissionLabels, contains(permission));
      }
    }
  });
  test('typed left join, nested groups and counts use the matched rows', () {
    final rows = analyzeLuaRows({
      'items': [
        {'id': 1, 'score': 2},
        {'id': 2, 'score': 8},
        {'id': 3, 'score': 3},
        {'id': 3, 'score': 5},
      ],
      'join': {
        'items': [
          {'uid': 2, 'role': 'a'},
          {'uid': 3, 'role': 'b'},
        ],
        'left': 'id',
        'right': 'uid',
      },
      'where': [
        {'op': 'gte', 'field': 'score', 'value': 3},
      ],
      'groupBy': 'joined.role',
      'metrics': [
        {'name': 'count', 'op': 'count'},
        {'name': 'avg', 'op': 'avg', 'field': 'score'},
        {'name': 'top', 'op': 'max', 'field': 'score'},
      ],
      'sort': '-count',
      'limit': 1,
    });
    expect(rows, {
      'items': [
        {'group': 'b', 'count': 2, 'avg': 4, 'top': 5},
      ],
      'total': 2,
      'nextOffset': 1,
    });
  });
  test('equal ranks keep original order and fields can be projected', () {
    expect(
      analyzeLuaRows({
        'items': [
          {'n': 1, 'id': 'a'},
          {'n': 1, 'id': 'b'},
          {'n': 4, 'id': 'c'},
        ],
        'sort': '-n',
        'offset': 1,
        'select': ['id'],
      })['items'],
      [
        {'id': 'a'},
        {'id': 'b'},
      ],
    );
    expect(
      () => analyzeLuaRows({'items': List.filled(257, {})}),
      throwsFormatException,
    );
  });
  test(
    'all query permissions and shape are checked before the first request',
    () async {
      await expectLater(
        runLuaData(
          request(
            'data.batch',
            {
              'queries': [
                {'source': 'popular'},
                {'source': 'history'},
              ],
            },
            permissions: {'data.read', 'video.read'},
          ),
        ),
        throwsStateError,
      );
      for (final q in [
        {'source': 'space', 'mid': '-1'},
        {'source': 'video', 'bvid': 'http://invalid'},
        {'source': 'popular', 'url': 'http://invalid'},
        {'source': 'popular', 'page': 51},
        {
          'source': 'popular',
          'fields': ['unknown'],
        },
        {'source': 'favoriteVideos', 'folder': 0},
        {'source': 'search', 'keyword': 'text'},
      ]) {
        await expectLater(
          runLuaData(
            request(
              'data.query',
              q,
              permissions: {'data.read', 'video.read', 'favorites.read'},
            ),
          ),
          throwsA(anyOf(isA<FormatException>(), isA<StateError>())),
        );
      }
      for (final method in ['file.open', 'file.save', 'data.search']) {
        await expectLater(
          runLuaData(
            request(
              method,
              {},
              permissions: luaDataOperations[method]!.permissions.toSet(),
            ),
          ),
          throwsStateError,
        );
      }
    },
  );
  test(
    'script database remains scoped, serial and persistent; export omits cache',
    () async {
      await Future.wait([
        for (var n = 0; n < 5; n++)
          runLuaData(
            request('storage.put', {
              'key': '$n',
              'value': {'rank': n, 'text': 'x' * 9000},
            }),
          ),
      ]);
      expect(
        await runLuaData(
          request('storage.query', {
            'sort': '-value.rank',
            'limit': 1,
            'select': ['key', 'value.rank'],
          }),
        ),
        {
          'total': 5,
          'items': [
            {'key': '4', 'value.rank': 4},
          ],
          'nextOffset': 1,
        },
      );
      expect(
        await runLuaData(request('storage.get', {'key': '1'}, scope: 'two')),
        {'found': false},
      );
      await runLuaData(
        request('cache.put', {'key': 's', 'value': 'ephemeral'}),
      );
      final dump = await exportLuaDatabase(Directory('${temp.path}/one'));
      expect(utf8.decode(dump), isNot(contains('ephemeral')));
      await runLuaData(request('storage.clear', {}));
      expect(await runLuaData(request('storage.get', {'key': '1'})), {
        'found': false,
      });
      expect(await runLuaData(request('cache.get', {'key': 's'})), {
        'found': true,
        'value': 'ephemeral',
      });
    },
  );
  test(
    'quota, cancellation and invalid TTL do not mutate prior records',
    () async {
      await runLuaData(
        request('storage.put', {'key': 'one', 'value': 'original'}),
      );
      await expectLater(
        runLuaData(
          request('storage.put', {'key': 'one', 'value': 'w' * 16384}),
        ),
        throwsFormatException,
      );
      await expectLater(
        runLuaData(request('cache.put', {'key': 'one', 'value': 1, 'ttl': 0})),
        throwsFormatException,
      );
      await expectLater(
        runLuaData(request('storage.clear', {}, active: false)),
        throwsStateError,
      );
      expect(await runLuaData(request('storage.get', {'key': 'one'})), {
        'found': true,
        'value': 'original',
      });
    },
  );
}
