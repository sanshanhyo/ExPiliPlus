part of 'lua_contract.dart';

const luaCapabilityVersion = 1;
const luaKernelOperations = <String, LuaOperation>{
  'host.capabilities': LuaOperation('宿主能力与权限'),
  'host.inspect': LuaOperation('查询对象、操作或事件', args: {'name': 'string'}),
  'task.after': LuaOperation(
    '延迟任务',
    permissions: ['timer.run'],
    args: {
      'key': 'string',
      'seconds': 'integer',
      'payload': 'table?',
    },
  ),
  'task.cancel': LuaOperation(
    '取消任务',
    permissions: ['timer.run'],
    args: {'key': 'string'},
  ),
  'task.list': LuaOperation(
    '活动任务',
    permissions: ['timer.run'],
    result: 'string[]',
  ),
};
const luaOperations = <String, LuaOperation>{
  ...luaKernelOperations,
  ...luaDataOperations,
  ...luaMediaOperations,
  ...luaCommandOperations,
  ...luaExternalOperations,
};
const luaEvents = <String, LuaOperation>{
  ...luaHostEvents,
  ...luaExternalEvents,
  'task.due': LuaOperation(
    '延迟任务到期',
    permissions: ['timer.run'],
    args: {
      'key': 'string',
      'payload': 'table?',
    },
  ),
};
const luaReadOnlyHooks = {
  'content',
  'filter',
  'card',
  'comments',
  'danmaku',
  'subtitle',
};
const luaUiHooks = {'widget', 'page'};
const luaInteractiveHooks = {
  'action',
  'button',
  'playerMenu',
  'videoMenu',
  'commentMenu',
};
const luaKernelLimits = {
  'requestMax': 8,
  'requestRounds': 3,
  'responseBytes': 96 * 1024,
  'responsesBytes': 192 * 1024,
  'sessionBytes': 32 * 1024,
  'taskPayloadBytes': 4096,
  'taskCount': 8,
  'taskTotal': 64,
  'eventsPerSecond': 16,
};
typedef LuaRequest = ({String id, String method, Map<String, Object?> args});

/// Validate the entire envelope before dispatching the first operation.
List<LuaRequest> validateLuaRequests(
  Object? raw, {
  required List<String> methods,
}) {
  final ids = <String>{};
  final entries = _array(raw, 'requests', luaKernelLimits['requestMax']!);
  if (entries.isEmpty) throw const FormatException('requests 不能为空');
  return [
    for (final entry in entries) _request(_map(entry), ids, methods),
  ];
}

LuaRequest _request(
  Map<String, Object?> raw,
  Set<String> ids,
  List<String> methods,
) {
  final id = _text(raw['id'], 64, 'id', identifier: true);
  final method = _text(raw['method'], 64, 'method', identifier: true);
  final op = luaOperations[method];
  if (!ids.add(id) || op == null || !methods.contains(method)) {
    throw const FormatException('请求 ID 重复或方法未声明');
  }
  final args = raw['args'];
  final map = args == null || args is List && args.isEmpty
      ? <String, Object?>{}
      : _map(args);
  if (map.keys.any((name) => !op.args.containsKey(name))) {
    throw FormatException('$method 包含未定义的参数');
  }
  return (id: id, method: method, args: map);
}

Map<String, Object?>? inspectLuaCapability(String name) {
  if (name.startsWith('event.')) {
    final k = name.substring(6);
    final op = luaEvents[k];
    return op == null ? null : {'kind': 'event', 'name': k, ...op.toJson()};
  }
  if (name.startsWith('node.') || name.startsWith('canvas.')) {
    final parts = name.split('.');
    final fields = parts.first == 'node'
        ? luaUiNodes[parts.last]
        : luaCanvasOps[parts.last];
    return fields == null
        ? null
        : {'kind': parts.first, 'name': parts.last, 'fields': fields};
  }
  final method = luaOperations[name];
  if (method != null) {
    return {'kind': 'method', 'name': name, ...method.toJson()};
  }
  final event = luaEvents[name];
  if (event != null) return {'kind': 'event', 'name': name, ...event.toJson()};
  final object = describeLuaObject(name);
  if (object != null) return object;
  final inputs = luaInputs[name];
  if (inputs != null) {
    return {
      'kind': 'hook',
      'name': name,
      'fields': inputs,
      'permissions': luaHookPermissions[name],
      'result': luaOutputs[name],
    };
  }
  return null;
}
