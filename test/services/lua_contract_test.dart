import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_service.dart';

// Dart fixtures only. No installable or bundled scripts.
void main() {
  final base = <String, Object?>{
    'api': 1,
    'id': 'local.tests',
    'name': 'test',
  };
  late Directory dir;
  late LuaService host;
  late Map<String, Object?> manifest;
  late Future<Object?> Function(String, Map<String, Object?>) dispatch;
  Future<void> start() async {
    host = LuaService.forTesting(
      (source, hook, data) async =>
          hook.isEmpty ? manifest : await dispatch(hook, data),
    );
    await host.init(dir.path);
  }

  setUp(() async {
    manifest = {
      ...base,
      'hooks': ['page'],
    };
    dispatch = (hook, data) async => data;
    dir = await Directory.systemTemp.createTemp('yuri-host-contract-');
    await start();
  });
  tearDown(() async {
    await host.flush();
    host.dispose();
    await dir.delete(recursive: true);
  });

  test('legacy pins transfer only after layout persistence succeeds', () async {
    manifest['hooks'] = ['page', 'widget'];
    await host.save('fixture');
    await host.setEnabled('local.tests', true);
    final id = host.active('widget').first.id;
    await host.flush();
    host.dispose();
    final file = File('${dir.path}/lua/v1.json');
    final data = jsonDecode(await file.readAsString()) as Map;
    data[id]['pinned'] = true;
    await file.writeAsString(jsonEncode(data));
    await start();
    await host.setEnabled(id, false);
    await host.migrateHomePins((ids) async => throw StateError('write failed'));
    await host.flush();
    host.dispose();
    await start();
    final added = <String>[];
    await host.migrateHomePins((ids) async => added.addAll(ids));
    expect(added, [id]);
    expect(host.active('widget').any((s) => s.id == id), isFalse);
    host.dispose();
    await start();
    await host.migrateHomePins((ids) async => added.addAll(ids));
    expect(added, [id]);
    expect(jsonDecode(await file.readAsString())[id]['pinned'], isNull);
  });

  test(
    'mobile timer pause, resume and shutdown preserve delayed state',
    () async {
      manifest.addAll({
        'permissions': ['timer.run'],
        'hooks': ['timer', 'page'],
        'interval': 1,
      });
      var count = 0;
      dispatch = (hook, data) async => hook == 'timer'
          ? {
              'state': {'ticks': ++count},
            }
          : data['state'];
      await host.save('timer');
      host.setBackgrounded(true);
      await host.setEnabled('local.tests', true, approved: true);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(count, 0);
      final changed = Completer<void>();
      host
        ..addListener(() {
          if (count > 0 && !changed.isCompleted) changed.complete();
        })
        ..setBackgrounded(false);
      await changed.future.timeout(const Duration(seconds: 5));
      expect(host.logs.first, isNot(contains('失败')));
      expect(await host.call('local.tests', 'page', {}), {'ticks': 1});
      expect(count, 1);
      await host.shutdown();
      host.dispose();
      await start();
      host.setBackgrounded(true);
      expect(await host.call('local.tests', 'page', {}), {'ticks': 1});
    },
  );

  test('all contract entries agree with the validator', () {
    expect(luaHookPermissions.keys.toSet(), luaHookLabels.keys.toSet());
    expect(luaInputs.keys.toSet(), luaOutputs.keys.toSet());
    expect(luaInputs.keys.toSet(), luaHookPermissions.keys.toSet());
    for (final e in luaHookPermissions.entries) {
      final data = {
        ...base,
        'hooks': [e.key, if (e.key == 'action' || e.key == 'result') 'page'],
        if (e.key == 'event') 'events': ['app.ready'],
        if (e.key == 'result') 'methods': ['host.capabilities'],
        if (e.key == 'timer') 'interval': 1,
        if (e.key == 'content') 'contentSources': ['recommend'],
        'permissions': [...e.value, if (e.key == 'content') 'video.read'],
      };
      expect(validateLuaManifest(data).hooks.first, e.key);
      if (e.value.isNotEmpty) {
        expect(
          () => validateLuaManifest({...data, 'permissions': []}),
          throwsFormatException,
        );
      }
    }
    for (final e in [
      {'storageKiB': 65},
      {'interval': 0},
      {
        'hooks': ['timer'],
        'interval': 0,
        'permissions': ['timer.run'],
      },
      {
        'hooks': ['timer'],
        'interval': 86401,
        'permissions': ['timer.run'],
      },
      {
        'permissions': ['api.raw'],
      },
      {
        'shortcuts': [
          {'id': 'unhandled', 'label': 'test'},
        ],
      },
    ]) {
      expect(
        () => validateLuaManifest({...manifest, ...e}),
        throwsFormatException,
      );
    }
  });

  test(
    'private grants and state are isolated across account switches',
    () async {
      manifest.addAll({
        'permissions': ['history.read'],
        'hooks': ['page', 'action'],
      });
      final gate = Completer<void>();
      var wait = false;
      Future<Map<String, Object?>> read(List<String> grants) async {
        expect(grants, ['history.read']);
        if (wait) await gate.future;
        return {
          'history': [
            {'title': 'ok', 'cookie': 'hidden'},
          ],
          'following': [{}],
        };
      }

      host.bindLibrary(scope: 'one', read: read);
      await host.save('fixture');
      await host.setEnabled('local.tests', true, approved: true);
      final page = await host.call('local.tests', 'page', {}) as Map;
      expect(page['library'], {
        'history': [
          {'title': 'ok'},
        ],
      });
      dispatch = (hook, data) async => hook == 'action'
          ? {
              'state': {'count': 1},
            }
          : data;
      await host.call('local.tests', 'action', {'action': 'test'});
      wait = true;
      final pending = host.call('local.tests', 'page', {});
      host.bindLibrary(scope: 'two', read: read);
      gate.complete();
      expect(await pending, isNull);
      expect(host.scripts.last.enabled, isFalse);
      await host.setEnabled('local.tests', true, approved: true);
      expect(
        (await host.call('local.tests', 'page', {}) as Map)['state'],
        isEmpty,
      );
      host.bindLibrary(scope: 'one', read: read);
      await host.setEnabled('local.tests', true, approved: true);
      expect((await host.call('local.tests', 'page', {}) as Map)['state'], {
        'count': 1,
      });
      manifest['permissions'] = <String>[];
      await host.save('edited', replaceId: 'local.tests');
      await host.setEnabled('local.tests', true);
      final afterEdit = await host.call('local.tests', 'page', {}) as Map;
      expect(afterEdit['state'], isEmpty);
      expect(afterEdit.containsKey('library'), isFalse);
    },
  );

  test(
    'progress bounds, source lifetime and larger per-script storage',
    () async {
      manifest.addAll({
        'permissions': ['video.read'],
        'hooks': ['progress', 'page'],
        'storageKiB': 64,
      });
      await host.save('fixture');
      await host.setEnabled('local.tests', true, approved: true);
      final gate = Completer<void>();
      var active = true;
      dispatch = (hook, data) async {
        if (hook != 'progress') return data;
        expect(data['positionMs'], 1000);
        expect(data.containsKey('account'), isFalse);
        await gate.future;
        return {
          'state': {'key': 'x' * 60000},
        };
      };
      final old = host.call('local.tests', 'progress', {
        'positionMs': 1000,
        'account': 123,
      }, stillCurrent: () => active);
      active = false;
      gate.complete();
      expect(await old, isNull);
      expect(
        (await host.call('local.tests', 'page', {}) as Map)['state'],
        isEmpty,
      );
      await host.call('local.tests', 'progress', {'positionMs': 1000});
      await host.flush();
      host.dispose();
      await start();
      expect(
        ((await host.call('local.tests', 'page', {}) as Map)['state']
            as Map)['key'],
        'x' * 60000,
      );
    },
  );

  test('only registered actions can be dispatched as shortcut input', () async {
    manifest.addAll({
      'hooks': ['action'],
      'shortcuts': [
        {'id': 'choose', 'label': 'Pick'},
      ],
    });
    await host.save('fixture');
    await host.setEnabled('local.tests', true);
    expect(host.scripts.last.shortcuts, {'choose': 'Pick'});
    expect(
      await host.call('local.tests', 'action', {
        'input': 'shortcut',
        'action': 'absent',
      }),
      isNull,
    );
    final data = await host.call('local.tests', 'action', {
      'input': 'shortcut',
      'action': 'choose',
      'x': -1,
      'value': 42,
    }) as Map;
    expect(data['value'], 42);
    expect(data.containsKey('x'), isFalse);
  });

  test('clock runs only under an approved and live registration', () async {
    manifest.addAll({
      'hooks': ['timer'],
      'interval': 1,
      'permissions': ['timer.run'],
    });
    final tick = Completer<void>();
    dispatch = (hook, data) async {
      expect(data['interval'], 1);
      if (!tick.isCompleted) tick.complete();
      return {};
    };
    await host.save('fixture');
    await expectLater(host.setEnabled('local.tests', true), throwsStateError);
    expect(host.hasHook('timer'), isFalse);
    await host.setEnabled('local.tests', true, approved: true);
    await tick.future.timeout(const Duration(seconds: 5));
    await host.setEnabled('local.tests', false);
    expect(host.hasHook('timer'), isFalse);
    expect(await host.call('local.tests', 'timer', {}), isNull);
  });
}
