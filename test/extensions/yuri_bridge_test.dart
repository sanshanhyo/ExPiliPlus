import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/extensions/bridge/lua_commands.dart';
import 'package:yuri/extensions/yuri_bridge.dart';
import 'package:yuri/extensions/yuri_contract.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri_runtime/yuri_runtime.dart' show LuaInvocation;

void main() {
  const bridge = YuriBridge();

  test('every registered operation has exactly one owner', () {
    final tables = [
      luaKernelOperations,
      luaDataOperations,
      luaMediaOperations,
      luaCommandOperations,
      luaExternalOperations,
    ];
    final owner = <String>{};
    for (final table in tables) {
      for (final entry in table.entries) {
        expect(owner.add(entry.key), isTrue, reason: entry.key);
        expect(luaOperations[entry.key], same(entry.value));
        expect(
          entry.value.permissions.every(luaPermissionLabels.containsKey),
          isTrue,
        );
      }
    }
    expect(owner, luaOperations.keys.toSet());
    expect(luaDataOperations.keys, containsAll(luaStorageOperations.keys));
    expect(luaUiNodes, isNotEmpty);
    expect(luaCanvasOps, isNotEmpty);
  });

  test('all four providers resolve through the application bridge', () async {
    final access = bridge.createAccess();
    addTearDown(access.dispose);
    final root = await Directory.systemTemp.createTemp('yuri-bridge-');
    addTearDown(() => root.delete(recursive: true));
    Future<Object?> request(
      String name, {
      bool active = true,
      Set<String> permissions = const {},
      Map<String, Object?> args = const {},
    }) => Future.sync(
      () => bridge.invoke(
        LuaInvocation(
          method: name,
          args: args,
          permissions: permissions,
          scriptId: 'fixture',
          scope: 'session',
          interactive: false,
          directory: root,
          library: (_) async => const {},
          isActive: () => active,
        ),
        access: access,
        services: const {},
        recipients: const {},
      ),
    );

    final previous = LuaCommandBridge.window;
    addTearDown(() => LuaCommandBridge.window = previous);
    LuaCommandBridge.window = const {'width': 960, 'height': 540};
    expect(await request('window.snapshot'), same(LuaCommandBridge.window));
    expect(await request('object.types'), luaObjectTypes);
    expect(
      await request(
        'media.similarity',
        args: const {'left': 'ffffffffffffffff', 'right': 'ffffffffffffffff'},
        permissions: luaOperations['media.similarity']!.permissions.toSet(),
      ),
      1,
    );
    expect(
      await request(
        'service.bindings',
        permissions: const {'service.bind', 'service.read'},
      ),
      isEmpty,
    );
    await expectLater(request('service.bindings'), throwsStateError);
    await expectLater(
      request('window.snapshot', active: false),
      throwsStateError,
    );
    await expectLater(
      request(
        'player.pause',
        permissions: const {'video.read', 'player.control'},
        args: const {'session': 'stale'},
      ),
      throwsStateError,
    );
    await expectLater(request('unregistered'), throwsFormatException);
    expect(root.listSync(), isEmpty);
  });

  test(
    'runtime capability versions match the public SDK and installed native ABI',
    () async {
      const id = 'test.versions';
      final root = await Directory.systemTemp.createTemp('yuri-version-');
      final host = LuaService.forTesting((_, hook, input) async {
        if (hook.isEmpty) {
          return {
            'api': luaApiVersion,
            'id': id,
            'name': 'fixture',
            'methods': ['host.capabilities'],
            'hooks': ['page', 'result'],
          };
        }
        if (hook == 'result') {
          return (input['responses'] as List).single['value'];
        }
        return {
          'requests': [
            {'id': 'one', 'method': 'host.capabilities'},
          ],
        };
      });
      addTearDown(() async {
        await host.shutdown();
        host.dispose();
        await root.delete(recursive: true);
      });
      await host.init(root.path);
      await host.save('fixture');
      await host.setEnabled(id, true, approved: true);
      final info = await host.call(id, 'page', const {}) as Map;
      expect(info['api'], luaApiVersion);
      expect(info['runtimeVersion'], yuriRuntimeVersion);
      expect(info['sdkVersion'], yuriSdkVersion);
      expect(info['nativeAbi'], luaNativeAbi);
      expect(info['luaVersion'], luaInterpreterVersion);
      expect((info['methods'] as List).toSet(), luaOperations.keys.toSet());
      expect((info['hooks'] as List).toSet(), luaInputs.keys.toSet());
      expect((info['objects'] as List).toSet(), luaObjectTypes.toSet());
      expect((info['events'] as List).toSet(), luaEvents.keys.toSet());
    },
  );
  test(
    'pre-split v1 records retain approvals, options, state and home pins',
    () async {
      final root = await Directory.systemTemp.createTemp('yuri-v1-');
      final record = File('${root.path}/lua/v1.json');
      addTearDown(() => root.delete(recursive: true));
      await record.parent.create();
      // This is a frozen pre-package record. Keep the historical stamp literal
      // so a future change to the approval format cannot mask a migration bug.
      await record.writeAsString(
        jsonEncode({
          'existing.local': {
            'source': 'v1 source',
            'manifest': {
              'api': 1,
              'id': 'existing.local',
              'name': 'fixture',
              'hooks': ['page', 'widget'],
              'options': [
                {'key': 'rows', 'label': 'Rows', 'type': 'number', 'value': 2},
              ],
            },
            'approval': 'df92771bda3624b8d30679eda007f49e4e7a90b4147bd386ad24a6af2850ec9d',
            'pinned': true,
            'values': {'rows': 4},
            'state': {'visits': 7},
          },
        }),
      );
      for (var launch = 0; launch < 2; launch++) {
        final service = LuaService.forTesting((_, hook, ctx) async {
          expect(hook, 'page');
          return ctx['state'];
        });
        try {
          await service.init(root.path);
          final script = service.activeScript('existing.local', 'page')!;
          expect(script.values['rows'], 4);
          expect(await service.call(script.id, 'page', const {}), {
            'visits': 7,
          });
          final migrated = <String>[];
          await service.migrateHomePins((ids) async {
            migrated.addAll(ids);
          });
          expect(migrated, launch == 0 ? ['existing.local'] : isEmpty);
        } finally {
          await service.shutdown();
          service.dispose();
        }
      }
      expect(record.existsSync(), isTrue);
      expect(File('${root.path}/lua/recovery.json').existsSync(), isFalse);
    },
  );
}
