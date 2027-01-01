part of 'lua_contract.dart';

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
List<LuaRequest> validateLuaRequests(
  Object? raw, {
  required List<String> methods,
}) => parseLuaRequests(raw, methods: methods, operations: luaOperations);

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
