// Integration checks use only pre-existing, bundled scripts. No user data.
import 'dart:convert';
import 'dart:io';

import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_examples.dart';
import 'package:yuri/services/lua/lua_ui_contract.dart';

import 'cli.dart' show Validator, synthetic, replay;
import 'generate.dart' show annotations, cap, contract, reference;

void expect(bool ok, String message) {
  if (!ok) throw StateError(message);
}

void reject(void Function() action) {
  try {
    action();
  } on FormatException {
    return;
  }
  throw StateError('应拒绝错误格式');
}

Future<void> main(List<String> args) async {
  final data = contract();
  final lsp = annotations();
  final docs = reference();
  for (final h in luaHookPermissions.keys) {
    expect(
      (data['hooks'] as Map).containsKey(h) &&
          docs.contains('### $h ·') &&
          lsp.contains('---@field $h? fun(ctx: Yuri${cap(h)}Context)'),
      h,
    );
  }
  for (final type in luaUiNodes.keys) {
    expect(
      lsp.contains('---@class LuaNode${cap(type)}\n') &&
          docs.contains('### $type\n'),
      type,
    );
  }
  for (final op in luaCanvasOps.keys) {
    expect(
      lsp.contains('---@class LuaCanvasOp${cap(op)}\n') &&
          docs.contains('### $op\n'),
      op,
    );
  }
  for (final ops in [luaOperations, luaEvents]) {
    final kind = identical(ops, luaOperations) ? 'methods' : 'events';
    final section = (data['kernel'] as Map)[kind] as Map;
    for (final e in ops.entries) {
      expect(
        jsonEncode(section[e.key]) == jsonEncode(e.value.toJson()) &&
            lsp.contains('"${e.key}"') &&
            docs.contains('#### ${e.key}\n'),
        e.key,
      );
    }
  }
  for (final name in luaObjectTypes) {
    final descriptor = describeLuaObject(name)!;
    expect(
      jsonEncode((data['objects'] as Map)[name]) == jsonEncode(descriptor) &&
          lsp.contains('"$name"') &&
          docs.contains(name),
      name,
    );
    for (final k in descriptor['methods'] as List) {
      expect(luaOperations.containsKey(k), k);
    }
    for (final k in descriptor['events'] as List) {
      expect(luaEvents.containsKey(k), k);
    }
  }
  final sample = validateLuaManifest(luaExamples.first.manifest);
  for (final hook in luaHookPermissions.keys) {
    final m = validateLuaManifest({
      ...luaExamples.first.manifest,
      'hooks': {'page', hook}.toList(),
      'permissions': hook == 'content'
          ? ['content.read', 'video.read']
          : luaHookPermissions[hook],
      if (hook == 'content') 'contentSources': ['recommend'],
      if (hook == 'event') 'events': ['app.ready'],
      if (hook == 'result') 'methods': ['host.capabilities'],
      if (hook == 'timer') 'interval': 1,
    });
    Validator(m, hook).input(synthetic(m, hook));
  }
  reject(() => Validator(sample, 'page').output({'type': 'unknown'}, {}));
  reject(
    () =>
        Validator(sample, 'widget').output({'type': 'button', 'text': 't'}, {}),
  );
  reject(
    () => Validator(sample, 'action').output({
      'state': [1],
    }, {}),
  );
  reject(
    () => Validator(
      sample,
      'action',
    ).input({'input': 'shortcut', 'action': 'undeclared'}),
  );
  reject(() => Validator(sample, 'filter').output([true], {'videos': []}));
  reject(
    () => Validator(sample, 'page').input({
      'library': {'history': []},
    }),
  );
  final sources = ((data['hooks'] as Map)['content'] as Map)['sources'] as Map;
  for (final source in luaContentSources.keys) {
    expect(sources.containsKey(source) && docs.contains('|$source ·'), source);
    for (final key in sources[source]['optionalFields'] as List) {
      expect(
        luaContentItemFields.containsKey((key as String).split('.').first),
        key,
      );
    }
    final m = validateLuaManifest({
      ...luaExamples.first.manifest,
      'hooks': ['content'],
      'permissions': ['content.read', luaContentSources[source]],
      'contentSources': [source],
      'contentFields': ['title'],
    });
    final v = Validator(m, 'content');
    final ctx = v.input(synthetic(m, 'content'));
    expect(!(ctx['items'] as List).first.containsKey('id'), '未订阅字段');
    v.output([true], ctx);
    reject(() => v.output([], ctx));
    reject(
      () => v.output([
        {'bad': 3},
      ], ctx),
    );
    reject(
      () => v.output(
        [
          {'score': 0},
        ],
        {...ctx, 'canSort': false},
      ),
    );
    reject(
      () => v.output(
        [
          {'badge': 'x'},
        ],
        {...ctx, 'canBadge': false},
      ),
    );
    reject(() => v.input({...synthetic(m, 'content'), 'offset': -1}));
  }
  final sampleMethods = validateLuaManifest({
    ...luaExamples.first.manifest,
    'hooks': ['page', 'result'],
    'methods': ['host.capabilities'],
  });
  Future<void> exercise(int rounds, int count) async {
    var passes = 0;
    await replay(
      '',
      sampleMethods,
      'page',
      Validator(sampleMethods, 'page').input({}),
      {},
      invoke: (src, h, c) async {
        if (h == 'result') {
          expect(c['origin'] == 'page' && c['round'] == passes, 'origin');
          final response = (c['responses'] as List).first as Map;
          expect(
            response['ok'] == true && response['value']['api'] == 1,
            'capabilities',
          );
        }
        if (passes++ == rounds) return <String, Object?>{'type': 'divider'};
        return {
          'requests': [
            for (var i = 0; i < count; i++)
              {'id': 'n$i', 'method': 'host.capabilities'},
          ],
        };
      },
    );
  }

  await exercise(3, 2);
  for (final e in [(4, 1), (3, 3)]) {
    try {
      await exercise(e.$1, e.$2);
      throw StateError('budget');
    } on FormatException {
      continue;
    }
  }
  final progress =
      Validator(
          validateLuaManifest({
            ...luaExamples.first.manifest,
            'hooks': ['progress', 'event'],
            'events': ['app.ready'],
            'permissions': ['video.read'],
          }),
          'progress',
        )
        ..output({
          'memory': {'n': 1},
        }, {})
        ..output({'state': {}, 'memory': {}}, {});
  reject(() => progress.output({'memory': {}, 'play': true}, {}));
  reject(() => progress.output({'speed': 1.5}, {}));
  final bin = '${args.single}/bin/yuri-lua';
  // Metadata-only assertion for the callback limit of the compiled helper.
  final names = luaHookPermissions.keys;
  final probe = await Process.start(bin, ['check', '-']);
  final output = probe.stdout.transform(utf8.decoder).join();
  final errors = probe.stderr.transform(utf8.decoder).join();
  probe.stdin.write(
    'return {api=1,id="sdk.assert",name="probe",'
    'hooks={${names.map(jsonEncode).join(",")}},'
    'permissions={${luaHookPermissions.values.expand((e) => e).toSet().map(jsonEncode).join(",")}},'
    'contentSources={"recommend"},interval=1,events={"app.ready"},methods={"host.capabilities"},'
    '${names.map((h) => "$h=type").join(",")}}',
  );
  await probe.stdin.close();
  expect(await probe.exitCode == 0, 'all hooks: ${await errors}');
  expect(
    (jsonDecode(await output)['hooks'] as List).length == names.length,
    'all hooks mismatch',
  );
  for (final script in luaExamples) {
    for (final command in ['check', 'inspect', 'verify']) {
      final p = await Process.start(bin, [command, '-']);
      final out = p.stdout.transform(utf8.decoder).join();
      final err = p.stderr.transform(utf8.decoder).join();
      p.stdin.write(script.source);
      await p.stdin.close();
      expect(await p.exitCode == 0, '${script.id} $command ${await err}');
      final result = jsonDecode(await out) as Map;
      expect(
        command == 'verify'
            ? script.hooks.every(result.containsKey)
            : result['id'] == script.id,
        command,
      );
    }
  }
  stderr.writeln(
    'SDK checks passed · ${luaHookPermissions.length} hooks, ${luaUiNodes.length} nodes, ${luaExamples.length} bundled plugins',
  );
  stdout.write(File(Platform.resolvedExecutable).parent.parent.path);
}
