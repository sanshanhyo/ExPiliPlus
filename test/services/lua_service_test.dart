import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

  const base = <String, Object>{
    'api': 1,
    'id': 'local',
    'name': 'Fixture',
    'hooks': ['page', 'action'],
  };

  test('new installations contain no scripts and never invoke Lua', () async {
    await start((s, h, d) async => fail('unexpected execution'));
    expect(host.scripts, isEmpty);
    await host.clearAll();
    expect(host.scripts, isEmpty);
    expect(await host.call('missing', 'button', {}), isNull);
  });

  Future<void> fixture(LuaRunner run) async {
    await start(
      (s, h, d) async => h.isEmpty ? {...base, 'id': s} : await run(s, h, d),
    );
    for (final id in ['first', 'other']) {
      await host.save(id);
      await host.setEnabled(id, true);
    }
  }

  test(
    'allowed inputs are explicitly projected for the declared hook',
    () async {
      await start(
        (s, h, d) async => h.isEmpty
            ? {
                ...base,
                'id': 'card',
                'hooks': ['card'],
                'permissions': ['video.read'],
              }
            : d,
      );
      await host.save('fixture');
      await host.setEnabled('card', true, approved: true);
      final response = await host.call('card', 'card', {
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
      expect(await host.call('card', 'player', {}), isNull);
      expect(await host.call('missing', 'player', {}), isNull);
    },
  );

  test('unknown hooks, extra privileges, invalid ranges and mismatched grants fail validation', () async {
    final m = Map<String, Object>.of(base);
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
        ..addAll(base)
        ..addAll(edit);
      await expectLater(host.inspect('metadata'), throwsFormatException);
    }
    await expectLater(host.inspect('好' * 22000), throwsFormatException);
  });

  test('imports start disabled, revisions revoke approval, persisted values survive restart', () async {
    Future<Object?> run(String s, String h, Map<String, Object?> d) async => {
      ...base,
      'hooks': ['player'],
      'permissions': ['video.read', 'player.control'],
      'options': [
        {
          'key': 'speed',
          'label': 'Speed',
          'min': 1,
          'max': 4,
          'step': 0.25,
          'type': 'number',
          'value': 1.5,
        },
      ],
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
    await fixture((s, h, d) => pending.future);
    final result = host.call('first', 'action', {'action': 'roll'});
    await host.setEnabled('first', false);
    pending.complete({
      'state': {'score': 1},
    });
    expect(await result, isNull);
    await start((s, h, d) async => d['state']);
    await host.setEnabled('first', true);
    expect(await host.call('first', 'page', {}), isEmpty);
  });

  test('script state persists separately and can be cleared; invalid output stops only its owner', () async {
    await fixture(
      (s, h, d) async => {
        'state': {'count': 1},
      },
    );
    await host.call('first', 'action', {'action': 'roll'});
    await start((s, h, d) async => d['state']);
    expect(await host.call('first', 'page', {}), {'count': 1});
    expect(await host.call('other', 'page', {}), isEmpty);
    await host.clearState('first');
    expect(await host.call('first', 'page', {}), isEmpty);
    await start(
      (s, h, d) async => {
        'state': {'v': 'x' * 8200},
      },
    );
    expect(await host.call('first', 'action', {'action': 'roll'}), isNull);
    expect(host.active('page').single.id, 'other');
    expect(host.logs.first, contains('8 KiB'));
  });

  test('real runtime starts empty and accepts metadata probes', () async {
    await start(LuaRuntime.run);
    expect(host.scripts, isEmpty);
    final metadata = await host.inspect(
      'return {api=1,id="fixture",name="fixture",hooks={"page"},page=type}',
    );
    expect(metadata.id, 'fixture');
    expect(metadata.enabled, isFalse);
    expect(host.scripts, isEmpty);
  }, skip: !LuaRuntime.supported);
}
