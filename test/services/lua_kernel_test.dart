import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_service.dart';

void main() {
  const id = 'test.host';
  const base = <String, Object?>{'api': 1, 'id': id, 'name': 'test'};
  late Directory root;
  late Map<String, Object?> declaration;
  late LuaService host;
  late Future<Object?> Function(String, Map<String, Object?>) handler;
  Future<void> start() async {
    host = LuaService.forTesting(
      (src, hook, input) async =>
          hook.isEmpty ? declaration : await handler(hook, input),
    );
    await host.init(root.path);
  }

  setUp(() async {
    declaration = {
      ...base,
      'hooks': ['page', 'action', 'result'],
      'methods': ['host.capabilities', 'host.inspect'],
    };
    root = await Directory.systemTemp.createTemp('yuri-contract-');
    await start();
  });
  tearDown(() async {
    await host.shutdown();
    host.dispose();
    await root.delete(recursive: true);
  });
  Future<void> enable() async {
    await host.save('fixture');
    await host.setEnabled(id, true, approved: true);
  }

  Map<String, Object?> ask(
    String method, [
    Map<String, Object?> args = const {},
  ]) => {
    'requests': [
      {'id': 'q', 'method': method, 'args': args},
    ],
    'carry': {'key': 'value'},
  };
  Map response(Map ctx) => (ctx['responses'] as List).single as Map;
  test('registry references valid grants and rejects partial and duplicate envelopes', () {
    for (final op in [...luaOperations.values, ...luaEvents.values]) {
      expect(op.permissions.every(luaPermissionLabels.containsKey), isTrue);
    }
    for (final change in [
      {
        'methods': ['storage.get'],
      },
      {
        'methods': ['missing'],
      },
      {
        'events': ['app.ready'],
      },
      {
        'hooks': ['event'],
        'events': ['player.play'],
        'methods': [],
      },
      {
        'hooks': ['result'],
      },
      {
        'hooks': ['page'],
        'methods': ['host.inspect'],
      },
    ]) {
      expect(
        () => validateLuaManifest({...declaration, ...change}),
        throwsFormatException,
      );
    }
    expect(inspectLuaCapability('event.player.play')?['kind'], 'event');
    expect(inspectLuaCapability('player.play')?['kind'], 'method');
    expect(inspectLuaCapability('LuaContentItem')?['kind'], 'object');
    expect(inspectLuaCapability('node.text')?['kind'], 'node');
    expect(inspectLuaCapability('canvas.rect')?['kind'], 'canvas');
    final req = {
      'id': 'q',
      'method': 'host.inspect',
      'args': {'name': 'LuaContext'},
    };
    for (final requests in [
      [req, req],
      [
        {...req, 'method': 'storage.put'},
      ],
      [
        {
          ...req,
          'args': {'bad': true},
        },
      ],
    ]) {
      expect(
        () => validateLuaRequests(requests, methods: ['host.inspect']),
        throwsFormatException,
      );
    }
  });
  test(
    'three-round continuations keep original input and isolated carry',
    () async {
      await enable();
      handler = (hook, c) async {
        if (hook != 'result') return ask('host.capabilities');
        expect(c['input'], {'action': 'start'});
        expect(c['origin'], 'action');
        expect(c['carry'], {'key': 'value'});
        final value = response(c)['value'];
        if (c['round'] == 1) {
          expect(value['methods'], contains('task.list'));
          expect(value['declaredMethods'], declaration['methods']);
          return ask('host.inspect', {'name': 'LuaContentItem'});
        }
        expect(value['kind'], 'object');
        return {
          'memory': {'cached': true},
        };
      };
      await host.call(id, 'action', {
        'action': 'start',
        'extra': 'not projected',
      });
      handler = (_, c) async => c['memory'];
      expect(await host.call(id, 'page', {}), {'cached': true});
      await host.setEnabled(id, false);
      await host.setEnabled(id, true);
      expect(await host.call(id, 'page', {}), isEmpty);
    },
  );
  test('excessive continuation loops stop one registration', () async {
    await enable();
    var count = 0;
    handler = (_, c) async {
      count++;
      return ask('host.capabilities');
    };
    expect(await host.call(id, 'page', {}), isNull);
    expect(count, 4);
    expect(host.scripts.last.enabled, isFalse);
  });
  test(
    'gesture is required for user operations even when authorized',
    () async {
      declaration.addAll({
        'methods': ['ui.open'],
        'permissions': ['ui.navigate'],
      });
      await enable();
      handler = (h, c) async =>
          h == 'result' ? response(c) : ask('ui.open', {'page': 'history'});
      expect(
        (await host.call(id, 'page', {}, interactive: true) as Map)['error'],
        'gesture_required',
      );
      expect(
        (await host.call(id, 'action', {'action': 'x'}) as Map)['error'],
        'gesture_required',
      );
      expect(
        (await host.call(id, 'action', {'action': 'x'}, interactive: true)
            as Map)['ok'],
        true,
      );
    },
  );
  test(
    'event bus strips undeclared input and cuts off stale completions',
    () async {
      declaration.addAll({
        'hooks': ['page', 'event'],
        'events': ['player.play'],
        'permissions': ['video.read'],
        'methods': [],
      });
      final input = Completer<Map>();
      final pending = Completer<void>();
      await enable();
      handler = (h, c) async {
        if (h == 'page') return c['memory'];
        input.complete(c);
        await pending.future;
        return {
          'memory': {'stale': true},
        };
      };
      host
        ..emit('app.resume')
        ..emit('player.play', {'playing': true, 'extra': 123});
      expect(
        (await input.future.timeout(const Duration(seconds: 2)))['payload'],
        {'playing': true},
      );
      await host.setEnabled(id, false);
      await host.setEnabled(id, true, approved: true);
      pending.complete();
      await Future<void>.delayed(Duration.zero);
      expect(await host.call(id, 'page', {}), isEmpty);
    },
  );
  test(
    'task completion is scoped and background clears pending jobs',
    () async {
      declaration.addAll({
        'hooks': ['page', 'action', 'result', 'event'],
        'events': ['task.due'],
        'permissions': ['timer.run'],
        'methods': ['task.after', 'task.list'],
      });
      await enable();
      final done = Completer<Object?>();
      handler = (h, c) async {
        if (h == 'event') {
          done.complete(c['payload']);
          return {};
        }
        if (h == 'result') return response(c)['value'];
        return h == 'action'
            ? ask('task.after', {
                'key': 'job',
                'seconds': 1,
                'payload': {'num': 2},
              })
            : ask('task.list');
      };
      await host.call(id, 'action', {'action': 'schedule'});
      expect(await host.call(id, 'page', {}), ['job']);
      host
        ..setBackgrounded(true)
        ..setBackgrounded(false);
      expect(await host.call(id, 'page', {}), isEmpty);
      await host.call(id, 'action', {'action': 'schedule'});
      expect(await done.future.timeout(const Duration(seconds: 3)), {
        'key': 'job',
        'payload': {'num': 2},
      });
    },
  );
  test('clear and uninstall erase current storage, reset clears scripts and bindings', () async {
    declaration.addAll({
      'permissions': ['storage.write'],
      'methods': ['storage.put'],
    });
    await enable();
    final path = host.dataDirectory(id)!;
    await path.create(recursive: true);
    await host.clearState(id);
    expect(path.existsSync(), false);
    await path.create(recursive: true);
    await host.remove(id);
    expect(path.existsSync(), false);
    await enable();
    final shortcut = File('${root.path}/lua/shortcuts.json');
    await shortcut.writeAsString('{}');
    await host.clearAll();
    expect(shortcut.existsSync(), false);
    expect(host.scripts.any((s) => s.id == id), false);
  });
  test('damaged configuration can survive a second recovery launch', () async {
    final file = File('${root.path}/lua/v1.json');
    await file.parent.create(recursive: true);
    await file.writeAsString('broken');
    host.dispose();
    await start();
    await enable();
    host.dispose();
    await start();
    expect(host.scripts.last.id, id);
    expect(await file.readAsString(), 'broken');
  });
}
