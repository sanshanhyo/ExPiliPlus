// Integration checks use only pre-existing, bundled scripts. No user data.
import 'dart:convert';
import 'dart:io';

import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_examples.dart';
import 'package:yuri/services/lua/lua_ui_contract.dart';

import 'cli.dart' show Validator, synthetic;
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
  final sample = validateLuaManifest(luaExamples.first.manifest);
  for (final hook in luaHookPermissions.keys) {
    final m = validateLuaManifest({
      ...luaExamples.first.manifest,
      'hooks': {'page', hook}.toList(),
      'permissions': luaHookPermissions[hook],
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
  final bin = '${args.single}/bin/yuri-lua';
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
