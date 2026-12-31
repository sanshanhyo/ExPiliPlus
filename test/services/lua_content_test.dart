import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_runtime.dart';
import 'package:yuri/services/lua/lua_service.dart';

typedef _Data = Map<String, Object?>;
_Data _manifest(
  String id, {
  String source = 'recommend',
  List<String>? fields,
  List<String>? types,
}) => {
  'api': 1,
  'id': id,
  'name': id,
  'hooks': ['content'],
  'contentSources': [source],
  'permissions': ['content.read', luaContentSources[source]],
  'contentTypes': ?types,
  'contentFields': ?fields,
};

void main() {
  late Directory dir;
  late LuaService host;
  final manifests = <String, _Data>{};
  late FutureOr<Object?> Function(String, _Data) onCall;

  setUp(() async {
    manifests.clear();
    dir = await Directory.systemTemp.createTemp('yuri-content-');
    host = LuaService.forTesting(
      (s, h, d) async => h.isEmpty ? manifests[s] : await onCall(s, d),
    );
    await host.init(dir.path);
    host.bindLibrary(
      scope: 'A',
      read: (_) async => throw StateError('No library fetch'),
    );
    onCall = (_, _) => throw StateError('Unsubscribed call');
  });
  tearDown(() async {
    await host.flush();
    host.dispose();
    await dir.delete(recursive: true);
  });
  Future<void> enable(
    String id, {
    String source = 'recommend',
    List<String>? fields,
    List<String>? types,
  }) async {
    manifests[id] = _manifest(id, source: source, fields: fields, types: types);
    await host.save(id);
    await host.setEnabled(id, true, approved: true);
  }

  Future<List<_Data>> run(
    List<_Data> items, {
    String source = 'recommend',
    Duration timeout = const Duration(seconds: 1),
    void Function()? fail,
  }) => LuaContent.process(
    items,
    source: source,
    describe: (v) => v,
    service: host,
    timeout: timeout,
    onFailure: fail,
  );
  List<_Data> rows(int n) => List.generate(
    n,
    (i) => {'type': 'video', 'id': i.toString(), 'title': 'T$i'},
  );

  test('catalogues, scopes and field declarations agree for every source', () {
    for (final source in luaContentSources.keys) {
      final m = _manifest('scope', source: source);
      expect(validateLuaManifest(m).contentSources, [source]);
      expect(luaContentActions[source], contains('keep'));
      expect(luaContentSourceLabels[source], isNotEmpty);
      for (final edit in [
        {'contentSources': []},
        {
          'contentSources': ['other'],
        },
        {
          'permissions': ['content.read'],
        },
        {
          'permissions': [luaContentSources[source]],
        },
        {
          'contentTypes': ['other'],
        },
        {
          'contentFields': ['token'],
        },
      ]) {
        expect(
          () => validateLuaManifest({...m, ...edit}),
          throwsFormatException,
        );
      }
    }
    expect(
      validateLuaManifest({
        ..._manifest('all'),
        'contentSources': luaContentSources.keys.toList(),
        'permissions': {'content.read', ...luaContentSources.values}.toList(),
      }).contentSources.length,
      luaContentSources.length,
    );
  });

  test('unsubscribed and disabled hooks do not even describe rows', () async {
    final page = rows(3);
    var mapped = 0;
    manifests['probe'] = _manifest('probe');
    await host.save('probe');
    expect(LuaContent.has('recommend', service: host), false);
    await expectLater(host.setEnabled('probe', true), throwsStateError);
    for (final source in ['search', 'recommend']) {
      expect(
        await LuaContent.process(
          page,
          service: host,
          source: source,
          describe: (r) {
            mapped++;
            return r;
          },
        ),
        same(page),
      );
    }
    expect(mapped, 0);
  });

  test(
    'nested projection, missing times, private fields and spoofed source',
    () async {
      await enable('content');
      _Data? captured;
      onCall = (_, data) {
        captured = (data['items'] as List).single;
        return [true];
      };
      final page = <_Data>[
        {
          'source': 'history',
          'type': 'video',
          'owner': {'id': 123, 'cookie': 'redacted'},
          'parent': {
            'type': 'video',
            'id': 'x',
            'author': {'id': '567', 'name': 'n', 'headers': 'redacted'},
            'token': 'redacted',
          },
          'tags': [
            'one',
            {'secret': 'redacted'},
          ],
          'url': 'redacted',
          'progress': 2,
          'viewedAt': 50,
          'createdAt': 0,
          'stats': {'likes': 14, 'likesByMe': 42},
        },
      ];
      expect(await run(page), same(page));
      expect(captured, {
        'source': 'recommend',
        'type': 'video',
        'owner': {'id': '123'},
        'parent': {
          'type': 'video',
          'id': 'x',
          'author': {'id': '567', 'name': 'n'},
        },
        'tags': ['one'],
        'stats': {'likes': 14},
      });
      expect(
        await host.call('content', 'content', {
          'source': 'history',
          'items': page,
          'total': 1,
          'offset': 0,
        }),
        isNull,
      );
      expect(captured?['source'], 'recommend');
    },
  );

  test(
    'filter and stable rank across batches preserve unmatched positions',
    () async {
      await enable('score', source: 'search', fields: ['id'], types: ['video']);
      final batchOffsets = <int>[];
      var selectedFields = true;
      onCall = (_, data) {
        batchOffsets.add(data['offset']! as int);
        return [
          for (final row in data['items'] as List)
            (() {
              if (row.length != 3 || row['title'] != null) {
                selectedFields = false;
              }
              final v = int.parse(row['id']);
              return {'keep': v != 5, 'score': v % 3, 'badge': 'B$v'};
            })(),
        ];
      };
      final page = rows(66)..insert(2, {'type': 'uploader', 'id': 'u'});
      final filtered = await run(page, source: 'search');
      expect(batchOffsets, [0, 32, 64]);
      expect(selectedFields, true);
      expect(filtered.length, 66);
      expect(filtered[2], same(page[2]));
      expect(filtered.map((m) => m['id']).take(5), ['2', '8', 'u', '11', '14']);
      expect(filtered.last['id'], '63');
      expect(LuaContent.badge(filtered.first, service: host), 'B2');
      await host.setEnabled('score', false);
      expect(LuaContent.badge(filtered.first, service: host), isNull);
    },
  );
  test(
    'later malformed response rolls back early masks and unpublished badges',
    () async {
      await enable('first');
      await enable('second');
      final page = rows(70);
      final calls = <String>[];
      onCall = (s, data) {
        calls.add(s);
        if (s == 'second' && data['offset'] == 32) return [true];
        return [
          for (final row in data['items'] as List)
            {'keep': row['id'] != '0', 'badge': 'first'},
        ];
      };
      var failed = false;
      expect(await run(page, fail: () => failed = true), same(page));
      expect(failed, true);
      expect(calls, ['first', 'first', 'first', 'second', 'second']);
      expect(LuaContent.badge(page[1], service: host), isNull);
    },
  );

  test(
    'unknown output, unsupported actions, excessive or invalid scores rejected',
    () {
      for (final result in [
        false,
        [],
        [
          {'rank': 1},
        ],
        [
          {'score': double.nan},
        ],
        [
          {'score': 1000001},
        ],
        [
          {'badge': 'a' * 25},
        ],
        [
          {'badge': 'x\ny'},
        ],
        [
          {'keep': 0},
        ],
      ]) {
        expect(
          () => validateLuaContentOutput(
            result,
            count: 1,
            canSort: true,
            canBadge: true,
          ),
          throwsFormatException,
        );
      }
      expect(
        () => validateLuaContentOutput(
          [
            {'score': 0},
          ],
          count: 1,
          canSort: false,
          canBadge: true,
        ),
        throwsFormatException,
      );
      expect(
        () => validateLuaContentOutput(
          [
            {'badge': 'hidden'},
          ],
          count: 1,
          canSort: false,
          canBadge: false,
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'source-specific private grants are invalidated during account changes',
    () async {
      for (final source in [
        'history',
        'favorites',
        'dynamics',
        'following',
        'watchLater',
      ]) {
        await enable(source, source: source);
        final page = <_Data>[
          {'type': luaContentTypes[source]!.first},
        ];
        final gate = Completer<void>();
        onCall = (_, _) async {
          await gate.future;
          return [false];
        };
        final pending = run(page, source: source);
        host.bindLibrary(scope: source, read: (_) async => {});
        gate.complete();
        expect(await pending, same(page));
        expect(LuaContent.has(source, service: host), isFalse);
      }
    },
  );

  test(
    'deadline and runner backpressure preserve rows without disabling plugin',
    () async {
      await enable('budget');
      final page = rows(5);
      final gate = Completer<void>();
      onCall = (_, _) async {
        await gate.future;
        return List.filled(5, false);
      };
      expect(
        await run(page, timeout: const Duration(milliseconds: 30)),
        same(page),
      );
      gate.complete();
      onCall = (_, _) => throw const LuaRuntimeException('脚本队列已满');
      expect(await run(page), same(page));
      expect(LuaContent.has('recommend', service: host), isTrue);
    },
  );

  test(
    'long UTF-8 and escaped text split on byte limit without losing rows',
    () async {
      await enable('budget', source: 'danmaku');
      final page = List<_Data>.generate(
        96,
        (i) => {'type': 'danmaku', 'text': '\u0001' * 1024},
      );
      final sizes = <int>[];
      onCall = (_, data) {
        sizes.add((data['items'] as List).length);
        return List.filled(sizes.last, false);
      };
      expect(await run(page, source: 'danmaku'), isEmpty);
      expect(sizes.length, greaterThan(1));
      expect(sizes.reduce((a, b) => a + b), 96);
    },
  );

  test(
    'effects remain bounded to the first page and a still-current model',
    () async {
      await enable('limit');
      final page = rows(260);
      onCall = (_, data) => List.filled((data['items'] as List).length, false);
      expect(await run(page), page.skip(256).toList());
      onCall = (_, data) {
        page[0] = {'type': 'video'};
        return List.filled((data['items'] as List).length, false);
      };
      expect(await run(page), same(page));
    },
  );
}
