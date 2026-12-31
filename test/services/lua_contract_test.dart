import 'dart:async';
import 'dart:io';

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
          hook.isEmpty ? manifest : dispatch(hook, data),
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

  test('all contract entries agree with the validator', () {
    expect(luaHookPermissions.keys.toSet(), luaHookLabels.keys.toSet());
    expect(luaInputs.keys.toSet(), luaOutputs.keys.toSet());
    expect(luaInputs.keys.toSet(), luaHookPermissions.keys.toSet());
    for (final e in luaHookPermissions.entries) {
      final data = {
        ...base,
        'hooks': [e.key, if (e.key == 'action') 'page'],
        if (e.key == 'timer') 'interval': 1,
        'permissions': e.value,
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
