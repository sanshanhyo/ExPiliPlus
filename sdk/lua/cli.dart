import 'package:yuri_runtime_native/yuri_runtime_native.dart'
    show LuaRuntime, LuaResident;
import 'package:yuri/extensions/yuri_contract.dart';

import 'dart:convert';
import 'dart:io';

import 'generate.dart' show contract, versions;
part 'replay.dart';

const usage =
    '''Yuri Lua SDK $yuriSdkVersion · Runtime $yuriRuntimeVersion · API $luaApiVersion
  yuri-lua check   FILE.lua                 解析脚本并校验声明和入口
  yuri-lua inspect FILE.lua                 输出 JSON 声明
  yuri-lua run     FILE.lua HOOK [CTX.json] 校验参数并执行一次，- 读取标准输入
  yuri-lua api     [NAME]                   查询入口、方法、对象、事件或完整契约
  yuri-lua verify  FILE.lua                 使用离线合成数据试跑全部已声明入口
不使用真实账号、播放器、文件存储或网络。成功时标准输出为 JSON。''';

void emit(Object? value) =>
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(value));
Never fail(String message) => throw FormatException(message);

Future<String> read(String path, int max) async {
  if (path != '-' && await File(path).length() > max) fail('文件大小超过 $max 字节');
  final stream = path == '-' ? stdin : File(path).openRead();
  final bytes = <int>[];
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > max) fail('输入超过 $max 字节');
    bytes.addAll(chunk);
  }
  return utf8.decode(bytes);
}

Map<String, Object?> object(Object? v, String path) {
  if (v is! Map<String, Object?>) fail('$path 应为 JSON 对象');
  return v;
}

bool matches(Object? v, String t) => switch (t) {
  'any' => true,
  'string' => v is String,
  'number' => v is num && v.isFinite,
  'integer' => v is int,
  'boolean' => v is bool,
  'false' => v == false,
  'nil' => v == null,
  _ => t.endsWith('[]') ? v is List : v is Map,
};

class Validator {
  Validator(this.manifest, this.hook);
  final LuaManifest manifest;
  final String hook;
  var nodes = 0, draws = 0, images = 0;
  void fields(
    Map<String, Object?> v,
    Map<String, String> defs,
    String path, [
    int depth = 0,
  ]) {
    for (final k in v.keys) {
      if (!defs.containsKey(k)) {
        fail('$path.$k 未定义。可选字段为 ${defs.keys.join(", ")}');
      }
    }
    for (final e in defs.entries) {
      if (!v.containsKey(e.key) &&
          (e.value.endsWith('?') || e.value.endsWith('|nil'))) {
        continue;
      }
      check(v[e.key], e.value, '$path.${e.key}', depth);
    }
  }

  void check(Object? v, String spec, String path, [int depth = 0]) {
    final type = spec
        .replaceFirst(RegExp(r'\?$'), '')
        .split('|')
        .where((t) => matches(v, t))
        .firstOrNull;
    if (type == null) fail('$path 应为 $spec，实际为 ${v.runtimeType}');
    if (type.endsWith('[]')) {
      final values = v as List;
      for (var i = 0; i < values.length; i++) {
        check(
          values[i],
          type.substring(0, type.length - 2),
          '$path[${i + 1}]',
          depth,
        );
      }
    } else if (type == 'LuaNode' || type == 'LuaCanvasOp') {
      final node = object(v, path);
      final isNode = type == 'LuaNode';
      final key = isNode ? 'type' : 'op';
      final name = node[key];
      final defs = (isNode ? luaUiNodes : luaCanvasOps)[name];
      if (defs == null) fail('$path.$key 未知类型 $name');
      if (isNode &&
          (++nodes > luaUiLimits['maxNodes']! ||
              depth > luaUiLimits['maxDepth']!)) {
        fail('$path UI 数量或层级超限');
      }
      fields(node, {key: 'string', ...defs}, path, depth + 1);
      if (!isNode) return;
      if ((node['children'] as List?) != null &&
          (node['children'] as List).length > luaUiLimits['maxChildren']!) {
        fail('$path 子节点过多');
      }
      if (name == 'icon' && !luaUiIcons.contains(node['name'])) {
        fail('$path.name 未注册图标');
      }
      if (name == 'image' && ++images > luaUiLimits['maxImages']!) {
        fail('$path 图片过多');
      }
      if (name == 'chart' || name == 'canvas') {
        final n =
            (node[name == 'chart' ? 'values' : 'commands'] as List).length;
        draws += n;
        if (n == 0 ||
            n > luaUiLimits['maxGraphicsEntries']! ||
            draws > luaUiLimits['maxTotalGraphicsEntries']!) {
          fail('$path 绘制条数无效');
        }
      }
      for (final key in [
        'action',
        if (name == 'gesture') ...defs.keys.where((k) => k != 'child'),
      ]) {
        final id = node[key];
        if (id is! String) continue;
        if (id.trim().isEmpty || id.length > luaUiLimits['maxAction']!) {
          fail('$path.$key 无效操作名');
        }
        final target = hook == 'widget' && id == 'open' ? 'page' : 'action';
        if (!manifest.hooks.contains(target)) fail('$path.$key 需要 $target 入口');
      }
    } else if (luaFields.containsKey(type)) {
      fields(object(v, path), luaFields[type]!, path, depth);
    }
  }

  Map<String, Object?> input(Map<String, Object?> supplied) {
    final context = <String, Object?>{
      'time': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'state': <String, Object?>{},
      if (manifest.methods.isNotEmpty || manifest.events.isNotEmpty)
        'memory': <String, Object?>{},
      if (hook == 'timer') 'interval': manifest.interval,
      if (!manifest.permissions.contains('data.read') &&
          luaInputs[hook]!.containsKey('library') &&
          manifest.permissions.any(luaLibraryPermissions.containsKey))
        'library': <String, Object?>{
          for (final p in manifest.permissions.where(
            luaLibraryPermissions.containsKey,
          ))
            luaLibraryPermissions[p]!: [],
        },
      ...supplied,
      'options': <String, Object?>{
        for (final o in manifest.options) o.key: o.value,
        if (supplied.containsKey('options'))
          ...object(supplied['options'], 'ctx.options'),
      },
    };
    if (hook == 'content') {
      final source = context['source'];
      final items = context['items'];
      if (source is! String || items is! List) {
        fail('content 需要 source 和 items');
      }
      context
        ..putIfAbsent('offset', () => 0)
        ..putIfAbsent('total', () => items.length);
      if (context.containsKey('version') &&
          context['version'] != luaContentVersion) {
        fail('content 版本错误');
      }
      if (!projectLuaContent(
        context,
        Map.of(context),
        sources: manifest.contentSources,
        types: manifest.contentTypes,
        fields: manifest.contentFields,
        permissions: manifest.permissions,
      )) {
        fail('content 来源、type、批次大小、offset 或 total 不符合订阅');
      }
      for (final key in ['canBadge', 'canSort']) {
        if (supplied.containsKey(key) && context[key] != supplied[key]) {
          fail('当前来源不支持 $key 或值不是布尔类型');
        }
      }
    }
    fields(context, {...luaFields['LuaContext']!, ...luaInputs[hook]!}, 'ctx');
    final options = object(context['options'], 'ctx.options');
    for (final e in options.entries) {
      if (!manifest.options.any((o) => o.key == e.key && o.accepts(e.value))) {
        fail('ctx.options.${e.key} 未声明或取值无效');
      }
    }
    if (context['library'] case final Map library) {
      for (final k in library.keys) {
        if (!manifest.permissions.contains('$k.read')) {
          fail('ctx.library.$k 未授权');
        }
      }
    }
    if (hook == 'timer' && context['interval'] != manifest.interval) {
      fail('ctx.interval 与声明不符');
    }
    if (hook == 'event') {
      final event = context['event'];
      if (!manifest.events.contains(event)) fail('未订阅事件 $event');
      if (event == 'message.received' &&
          !manifest.messageTopics.contains(
            object(context['payload'], 'payload')['topic'] ?? 'default',
          )) {
        fail('未订阅消息主题');
      }
      fields(
        object(context['payload'], 'payload'),
        luaEvents[event]!.args,
        'payload',
      );
    }
    if (hook == 'result') {
      if (!manifest.hooks.contains(context['origin']) ||
          context['origin'] == 'result') {
        fail('无效 origin');
      }
      final n = context['round'] as int;
      if (n < 1 || n > luaKernelLimits['requestRounds']!) fail('无效 round');
      final rs = context['responses'] as List;
      if (rs.isEmpty ||
          rs.length > luaKernelLimits['requestMax']! ||
          rs.any((r) => !manifest.methods.contains(r['method']))) {
        fail('无效 responses');
      }
    }
    if (hook == 'action' &&
        context['input'] != null &&
        !luaInputKinds.contains(context['input'])) {
      fail('ctx.input 未知');
    }
    if (context['input'] == 'shortcut' &&
        !manifest.shortcuts.containsKey(context['action'])) {
      fail('ctx.action 未声明此快捷操作');
    }
    for (final key in ['videos', 'items', 'comments']) {
      if (context[key] case final List list) {
        if (list.isEmpty || list.length > 96) fail('ctx.$key 批量大小应在 1 到 96 之间');
      }
    }
    quota(context, 'ctx');
    return context;
  }

  void quota(Map map, String path) {
    if (map.containsKey('memory')) _budget(map['memory'], 'sessionBytes');
    if (map.containsKey('state') &&
        utf8.encode(jsonEncode(map['state'])).length >
            manifest.storageKiB * 1024) {
      fail('$path.state 超过 ${manifest.storageKiB} KiB');
    }
  }

  void output(Object? result, Map<String, Object?> ctx) {
    if (hook == 'content') {
      validateLuaContentOutput(
        result,
        count: (ctx['items'] as List).length,
        canSort: ctx['canSort'] == true,
        canBadge: ctx['canBadge'] == true,
      );
      return;
    }
    check(result, luaOutputs[hook]!, 'result');
    if (result is List) {
      final batch = (ctx['videos'] ?? ctx['items'] ?? ctx['comments']) as List;
      if (result.length != batch.length) {
        fail('result 返回 ${result.length} 项，输入为 ${batch.length} 项');
      }
    } else if (result is Map) {
      quota(result, 'result');
      if (hook == 'progress' &&
          !manifest.permissions.contains('player.control') &&
          result.keys.any((k) => k != 'state' && k != 'memory')) {
        fail('progress 播放控制需要 player.control');
      }
      if (result['speed'] case final num speed) {
        if (speed < .25 || speed > 4) fail('result.speed 范围 0.25 到 4');
      }
      if (result['loop'] case final Map loop) {
        final a = loop['startMs'] as int, b = loop['endMs'] as int;
        if (a < 0 || b - a < 1000 || b > (ctx['durationMs'] as int)) {
          fail('result.loop 应位于视频内且至少 1000 毫秒');
        }
      }
    }
  }
}

Map<String, Object?> synthetic(LuaManifest m, String hook) {
  if (hook == 'event') return fakeEvent(m);
  if (hook == 'result') {
    return {
      'origin': 'page',
      'round': 1,
      'input': <String, Object?>{},
      'responses': [
        {'id': 'sdk', 'method': 'host.capabilities', 'ok': true, 'value': {}},
      ],
    };
  }
  if (hook == 'content') {
    final source = m.contentSources.firstWhere(
      (s) =>
          m.contentTypes.isEmpty ||
          luaContentTypes[s]!.any(m.contentTypes.contains),
    );
    final kind = luaContentTypes[source]!.firstWhere(
      (t) => m.contentTypes.isEmpty || m.contentTypes.contains(t),
    );
    return {
      'source': source,
      'items': [
        {'type': kind, 'id': '1'},
      ],
      'canSort': luaContentActions[source]!.contains('score'),
      'canBadge': luaContentActions[source]!.contains('badge'),
    };
  }
  final video = {'title': 'SDK', 'views': 0, 'coins': 0, 'duration': 90};
  final comment = {'text': 'SDK', 'author': 'offline', 'level': 0, 'likes': 0};
  return switch (hook) {
    'card' || 'filter' => {
      'videos': [video],
    },
    'videoMenu' => {'video': video},
    'comments' => {
      'comments': [comment],
    },
    'commentMenu' => {'comment': comment},
    'danmaku' => {
      'items': [
        {'text': 'SDK', 'time': 0, 'type': 1, 'color': 16777215},
      ],
    },
    'subtitle' => {
      'items': [
        {'text': 'SDK', 'start': 0, 'end': 1000},
      ],
    },
    'player' || 'button' || 'progress' || 'playerMenu' => {
      'title': 'SDK',
      'duration': 90,
      'durationMs': 90000,
      'position': 30,
      'positionMs': 30000,
      'playing': true,
      'speed': 1,
      'session': 'offline',
      'event': switch (hook) {
        'player' => 'open',
        'button' => 'click',
        'playerMenu' => 'menu',
        _ => hook,
      },
    },
    'action' =>
      m.shortcuts.isEmpty
          ? {'action': 'sdk', 'input': 'tap'}
          : {'action': m.shortcuts.keys.first, 'input': 'shortcut'},
    _ => {},
  };
}

Future<void> main(List<String> args) async {
  try {
    if (args.isEmpty || args.first == '--help') {
      stdout.writeln(usage);
      return;
    }
    final cmd = args.first;
    if (cmd == '--version' || cmd == 'version') {
      emit(versions);
      return;
    }
    if (cmd == 'api' && args.length <= 2) {
      final api = contract();
      emit(
        args.length == 1
            ? api
            : (api['hooks'] as Map)[args.last] ??
                  api[args.last] ??
                  inspectLuaCapability(args.last) ??
                  fail('未知能力'),
      );
      return;
    }
    if (!const ['check', 'inspect', 'verify', 'run'].contains(cmd) ||
        (cmd == 'run'
            ? args.length < 3 || args.length > 4
            : args.length != 2)) {
      stderr.writeln(usage);
      exitCode = 64;
      return;
    }
    final src = await read(args[1], luaLimits['sourceBytes']!);
    final meta = object(await LuaRuntime.run(src, '', {}), 'manifest')
      ..removeWhere((key, _) => !luaManifestFields.containsKey(key));
    final m = validateLuaManifest(meta);
    if (cmd == 'inspect') {
      emit(meta);
      return;
    }
    if (cmd == 'check') {
      emit({
        'id': m.id,
        'hooks': m.hooks,
        'permissions': m.permissions,
        'methods': m.methods,
        'events': m.events,
        'resident': m.resident,
        'services': m.services.keys.toList(),
        'messageTopics': m.messageTopics,
        'valid': true,
      });
      return;
    }
    final results = <String, Object?>{};
    final resident = m.resident ? LuaResident(src) : null;
    try {
      for (final hook in cmd == 'verify' ? m.hooks : [args[2]]) {
        if (!m.hooks.contains(hook)) fail('未声明入口 $hook');
        if (cmd == 'verify' && hook == 'result') continue;
        final test = Validator(m, hook);
        final supplied = cmd == 'verify'
            ? synthetic(m, hook)
            : args.length == 4
            ? object(
                jsonDecode(await read(args.last, luaLimits['inputBytes']!)),
                'ctx',
              )
            : <String, Object?>{};
        final mocks = object(
          supplied.remove('_mock') ?? <String, Object?>{},
          '_mock',
        );
        final ctx = test.input(supplied);
        if (hook == 'content' && !luaContentFits(src, ctx)) {
          fail('content 输入超过执行预算');
        }
        results[hook] = await replay(
          src,
          m,
          hook,
          ctx,
          mocks,
          invoke: resident == null
              ? LuaRuntime.run
              : (_, h, input) => resident.run(h, input),
        );
      }
    } finally {
      resident?.dispose();
    }
    emit(cmd == 'verify' ? results : results.values.single);
  } catch (e) {
    stderr.writeln(e.toString().replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' '));
    exitCode = 1;
  }
}
