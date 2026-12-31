import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_examples.dart';
import 'package:yuri/services/lua/lua_runtime.dart';
import 'package:yuri/services/lua/lua_service.dart';

void main() {
  late Directory temp;
  late LuaService host;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('yuri-lua-host-');
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });
  Future<void> start(LuaRunner run) async {
    host = LuaService.forTesting(run);
    await host.init(temp.path);
  }

  test('resident mode is transient and bound to script and account', () async {
    await start(LuaRuntime.run);
    addTearDown(host.dispose);
    const id = 'warm';
    const source = '''
      local n=0
      return {api=1,id='warm',name='warm',resident=true,hooks={'page'},
              page=function() n=n+1; return n end}
    ''';
    Future<Object?> read() => host.call(id, 'page', {});
    await host.save(source);
    await host.setEnabled(id, true);
    expect(await read(), 1);
    expect(await read(), 2);
    host
      ..setBackgrounded(true)
      ..setBackgrounded(false);
    expect(await read(), 1);
    expect(await read(), 2);
    host.bindLibrary(scope: 'another', read: (_) async => {});
    expect(await read(), 1);
    await host.setEnabled(id, false);
    expect(await read(), isNull);
    await host.setEnabled(id, true);
    expect(await read(), 1);
    await host.save(source, replaceId: id);
    expect(await read(), isNull);
    await host.setEnabled(id, true);
    expect(await read(), 1);
    await host.clearState(id);
    expect(await read(), 1);
    await host.shutdown();
    expect(await read(), isNull);
  }, skip: !LuaRuntime.supported);

  test(
    'startup does not execute Lua; only offline widgets are on by default',
    () async {
      await start((s, h, d) async => fail('startup executed a script'));
      expect(host.active('page').map((s) => s.id), [
        'yuri.dice',
        'yuri.cinema',
      ]);
      for (final s in host.scripts) {
        expect(s.enabled, s.permissions.isEmpty);
      }
      expect(await host.call('yuri.replay', 'button', {}), isNull);
      await expectLater(host.setEnabled('yuri.replay', true), throwsStateError);
      await expectLater(host.remove('yuri.dice'), throwsStateError);
    },
  );

  test(
    'allowed inputs are explicitly projected for the declared hook',
    () async {
      await start((s, h, d) async => d);
      await host.setEnabled('yuri.time', true, approved: true);
      final response = await host.call('yuri.time', 'card', {
        'account': 'ignored',
        'videos': [
          {
            'title': 'test',
            'views': 1,
            'url': 'ignored',
            'coins': {'secret': true},
          },
        ],
      }) as Map;
      expect(response['videos'], [
        {'title': 'test', 'views': 1},
      ]);
      expect(response.containsKey('account'), false);
      expect(await host.call('yuri.time', 'player', {}), isNull);
      expect(await host.call('yuri.replay', 'player', {}), isNull);
    },
  );

  test('unknown hooks, extra privileges, invalid ranges and mismatched grants fail validation', () async {
    final m = Map<String, Object>.of(luaExamples.first.manifest);
    await start((s, h, d) async => m);
    for (final edit in [
      {'resident': 'true'},
      {
        'hooks': ['system'],
      },
      {
        'hooks': ['card'],
      },
      {
        'hooks': ['button'],
        'permissions': ['video.read'],
      },
      {
        'permissions': ['network'],
      },
      {
        'options': [
          {'label': 'x', 'key': 'x', 'type': 'number', 'value': 2, 'step': 0},
        ],
      },
    ]) {
      m
        ..clear()
        ..addAll(luaExamples.first.manifest)
        ..addAll(edit);
      await expectLater(host.inspect('metadata'), throwsFormatException);
    }
    await expectLater(host.inspect('好' * 22000), throwsFormatException);
  });

  test('imports start disabled, revisions revoke approval, persisted values survive restart', () async {
    Future<Object?> run(String s, String h, Map<String, Object?> d) async => {
      ...luaExamples.last.manifest,
      'id': 'local',
    };
    await start(run);
    await host.save('version 1');
    expect(host.scripts.last.enabled, isFalse);
    await host.setEnabled('local', true, approved: true);
    await host.setOption('local', 'speed', 2);
    await start(run);
    expect(host.active('player').single.values['speed'], 2);
    await host.save('version 2', replaceId: 'local');
    expect(host.scripts.last.enabled, isFalse);
    await expectLater(host.save('version 3'), throwsStateError);
    await host.remove('local');
    await start(run);
    expect(host.scripts.where((s) => s.id == 'local'), isEmpty);
  });

  test('disabled plugin cannot commit stale in-flight state', () async {
    final pending = Completer<Object?>();
    await start((s, h, d) => pending.future);
    final result = host.call('yuri.dice', 'action', {'action': 'roll'});
    await host.setEnabled('yuri.dice', false);
    pending.complete({
      'state': {'score': 1},
    });
    expect(await result, isNull);
    await start((s, h, d) async => d['state']);
    await host.setEnabled('yuri.dice', true);
    expect(await host.call('yuri.dice', 'page', {}), isEmpty);
  });

  test('script state persists separately and can be cleared; invalid output stops only its owner', () async {
    await start(
      (s, h, d) async => {
        'state': {'count': 1},
      },
    );
    await host.call('yuri.dice', 'action', {'action': 'roll'});
    await start((s, h, d) async => d['state']);
    expect(await host.call('yuri.dice', 'page', {}), {'count': 1});
    expect(await host.call('yuri.cinema', 'page', {}), isEmpty);
    await host.clearState('yuri.dice');
    expect(await host.call('yuri.dice', 'page', {}), isEmpty);
    await start(
      (s, h, d) async => {
        'state': {'v': 'x' * 8200},
      },
    );
    expect(await host.call('yuri.dice', 'action', {'action': 'roll'}), isNull);
    expect(host.active('page').single.id, 'yuri.cinema');
    expect(host.logs.first, contains('8 KiB'));
  });

  test(
    'real Lua sources accept their manifests and run every bundled hook',
    () async {
      await start(LuaRuntime.run);
      for (final script in host.scripts) {
        final meta = await host.inspect(script.source);
        expect(meta.id, script.id);
        expect(meta.hooks, script.hooks);
        expect(meta.permissions, script.permissions);
        expect(meta.values, script.values);
        await host.setEnabled(script.id, true, approved: true);
        for (final hook in script.hooks) {
          final result = await host.call(script.id, hook, {
            'videos': [
              {'duration': 360},
              {'duration': 3600},
            ],
            'position': 40,
            'title': '滑雪教程',
            'action': 'roll',
            'event': 'open',
          });
          expect(
            result,
            isNotNull,
            reason: '${script.id} $hook ${script.error}',
          );
          switch (hook) {
            case 'filter':
              expect(result, [false, true]);
            case 'card':
              expect(result, ['1.5× 约4分钟', '1.5× 约40分钟']);
            case 'player':
              expect((result as Map)['speed'], 1.5);
            case 'button':
              expect((result as Map)['seek'], 25);
            case 'action':
              expect((result as Map)['state'], isNotEmpty);
          }
        }
      }
      await host.save(luaTemplate);
      await host.setEnabled('my_widget', true);
      await host.call('my_widget', 'action', {'action': 'add'});
      expect(
        (await host.call('my_widget', 'page', {})
            as Map)['children'][1]['text'],
        '1',
      );
    },
    skip: LuaRuntime.supported ? false : 'macOS Lua helper is required',
  );
}
