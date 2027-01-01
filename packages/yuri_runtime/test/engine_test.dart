import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:yuri_runtime/lua_data_store.dart';
import 'package:yuri_runtime/yuri_runtime.dart';

typedef _Row = Map<String, Object?>;

final class _Grants implements LuaSessionAccess {
  bool cleared = false;
  @override
  bool accepts(String topic) => false;
  @override
  void clear() => cleared = true;
  @override
  void record(String label) {}
}

final class _Bindings implements LuaBindings<_Grants> {
  final calls = <LuaInvocation>[];
  final forgotten = <String>[];
  Completer<void>? block;

  @override
  _Grants createAccess() => _Grants();
  @override
  Future<void> clearData(Directory directory) =>
      deleteLuaStoreDirectory(directory);
  @override
  void forget(String scope) => forgotten.add(scope);

  @override
  Future<Object?> invoke(
    LuaInvocation call, {
    required _Grants access,
    required Map<String, String> services,
    required Map<String, LuaRecipient> recipients,
  }) async {
    calls.add(call);
    if (call.method == 'record') {
      await block?.future;
      return call.active ? 'done' : null;
    }
    return runLuaStore(call);
  }
}

// Deliberately uses a host vocabulary independent of Yuri or its UI.
const _policy = LuaPolicy(
  hookPermissions: {'inspect': [], 'edit': [], 'event': [], 'result': []},
  permissionLabels: {
    'record.write': 'Record',
    'storage.write': 'Store',
    'timer.run': 'Timer',
  },
  operations: {
    ...luaKernelOperations,
    ...luaStorageOperations,
    'record': LuaOperation(
      'Record',
      permissions: ['record.write'],
      interactive: true,
    ),
  },
  events: {
    'app.ready': LuaOperation('Ready'),
    'task.due': LuaOperation('Due', permissions: ['timer.run']),
  },
  stateHooks: {'edit', 'event'},
  interactiveHooks: {'edit'},
  readOnlyHooks: {'inspect'},
  privatePermissions: {'record.write'},
);

void main() {
  late Directory dir;
  late _Bindings bindings;
  late LuaEngine<_Grants> engine;
  late _Row manifest;
  late Future<Object?> Function(String, _Row) handler;
  Future<void> start() async {
    engine = LuaEngine(
      policy: _policy,
      bindings: bindings,
      runner: (source, hook, ctx) async =>
          hook.isEmpty ? manifest : await handler(hook, ctx),
      project: (ctx, hook, data, script) {
        if (data.containsKey('label')) ctx['label'] = data['label'];
        return true;
      },
    );
    await engine.init(dir.path);
    engine.bindLibrary(scope: 'a', read: (_) async => {});
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('yuri-engine-');
    manifest = {
      'id': 'test',
      'name': 'Test',
      'api': 1,
      'hooks': ['edit', 'inspect'],
    };
    bindings = _Bindings();
    handler = (hook, ctx) async => ctx;
    await start();
  });

  tearDown(() async {
    await engine.shutdown();
    engine.disposeEngine();
    await dir.delete(recursive: true);
  });

  Future<void> install({
    List<String> methods = const [],
    List<String> permissions = const [],
    List<String> events = const [],
  }) async {
    manifest.addAll({
      'hooks': [
        'edit',
        'inspect',
        if (methods.isNotEmpty) 'result',
        if (events.isNotEmpty) 'event',
      ],
      'methods': methods,
      'permissions': permissions,
      'events': events,
    });
    await engine.save('metadata');
    expect(engine.scripts.single.methods, methods);
    await engine.setEnabled('test', true, approved: true);
  }

  _Row request(String method, [_Row args = const {}]) => {
    'id': 'op',
    'method': method,
    'args': args,
  };
  Future<Object?> invoke(
    String method, {
    String hook = 'edit',
    bool interactive = true,
    _Row args = const {},
  }) async {
    handler = (name, ctx) async => name == 'result'
        ? (ctx['responses'] as List).single
        : {
            'requests': [request(method, args)],
          };
    return engine.call('test', hook, {}, interactive: interactive);
  }

  test(
    'headless catalog rejects unknown signatures and missing grants',
    () async {
      expect(
        () => LuaManifest.parse({
          ...manifest,
          'hooks': ['unknown'],
        }, _policy),
        throwsFormatException,
      );
      await expectLater(install(methods: ['record']), throwsFormatException);
      expect(engine.scripts, isEmpty);
      expect(bindings.calls, isEmpty);
    },
  );
  test('callbacks receive only projected fields and active lookup follows revocation', () async {
    await install();
    expect(engine.activeScript('test', 'inspect'), isNotNull);
    final ctx = await engine.call('test', 'inspect', {
      'label': 'hello',
      'unrelated': 'ignored',
    }) as Map;
    expect(ctx['label'], 'hello');
    expect(ctx.containsKey('unrelated'), isFalse);
    await engine.setEnabled('test', false);
    expect(engine.activeScript('test', 'inspect'), isNull);
    expect(await engine.call('test', 'inspect', {}), isNull);
  });
  test('only an approved interactive operation reaches a provider', () async {
    await install(methods: ['record'], permissions: ['record.write']);
    await engine.setEnabled('test', false);
    await expectLater(engine.setEnabled('test', true), throwsStateError);
    await engine.setEnabled('test', true, approved: true);
    expect(
      await invoke('record', interactive: false),
      containsPair('error', 'gesture_required'),
    );
    expect(
      await invoke('record', hook: 'inspect'),
      containsPair('error', 'gesture_required'),
    );
    expect(bindings.calls, isEmpty);
    expect(await invoke('record'), containsPair('value', 'done'));
    expect(bindings.calls.single.active, isFalse);
  });
  test(
    'switching accounts invalidates in-flight work and revokes session state',
    () async {
      await install(methods: ['record'], permissions: ['record.write']);
      final access = engine.scripts.single.external;
      bindings.block = Completer<void>();
      final pending = invoke('record');
      await Future<void>.delayed(Duration.zero);
      expect(bindings.calls.single.active, isTrue);
      engine.bindLibrary(scope: 'b', read: (_) async => {});
      expect(bindings.calls.single.active, isFalse);
      expect(access.cleared, isTrue);
      expect(engine.activeScript('test', 'edit'), isNull);
      bindings.block!.complete();
      expect(await pending, isNull);
    },
  );
  test(
    'capabilities use package versions, no provider and no app model',
    () async {
      await install(methods: ['host.capabilities']);
      final answer = await invoke('host.capabilities') as Map;
      expect(
        answer['value'],
        containsPair('runtimeVersion', yuriRuntimeVersion),
      );
      expect(answer['value'], containsPair('sdkVersion', yuriSdkVersion));
      expect(
        (answer['value'] as Map)['hooks'],
        _policy.hookPermissions.keys.toList(),
      );
      expect(bindings.calls, isEmpty);
    },
  );
  test(
    'daily lifecycle cancels delayed tasks instead of replaying on resume',
    () async {
      await install(
        methods: ['task.after', 'task.list'],
        permissions: ['timer.run'],
        events: ['task.due'],
      );
      await invoke('task.after', args: {'key': 'job', 'seconds': 10});
      expect((await invoke('task.list') as Map)['value'], ['job']);
      engine
        ..setBackgrounded(true)
        ..setBackgrounded(false);
      expect((await invoke('task.list') as Map)['value'], isEmpty);
    },
  );
  test('stored state survives restart while transient memory and revoked stores do not', () async {
    await install(
      methods: ['storage.put', 'storage.get'],
      permissions: ['storage.write'],
    );
    handler = (hook, ctx) async => {
      'state': {'n': 5},
      'memory': {'n': 9},
    };
    await engine.call('test', 'edit', {});
    final saved = await invoke('storage.put', args: {'key': 'k', 'value': 9});
    expect(saved, containsPair('ok', true));
    final first = engine.dataDirectory('test')!;
    expect(first.existsSync(), isTrue);
    await engine.shutdown();
    engine.disposeEngine();
    await start();
    handler = (hook, ctx) async => ctx;
    final ctx = await engine.call('test', 'inspect', {}) as Map;
    expect(ctx['state'], {'n': 5});
    expect(ctx['memory'], isEmpty);
    expect(
      (await invoke('storage.get', args: {'key': 'k'}) as Map)['value'],
      containsPair('value', 9),
    );
    await engine.remove('test');
    expect(first.existsSync(), isFalse);
    final data = jsonDecode(
      await File('${dir.path}/lua/v1.json').readAsString(),
    );
    expect(data, isEmpty);
  });
}
