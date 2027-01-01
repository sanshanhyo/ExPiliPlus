part of '../contract.dart';

const luaCapabilityVersion = 1;
const luaKernelOperations = <String, LuaOperation>{
  'host.capabilities': LuaOperation('宿主能力与权限'),
  'host.inspect': LuaOperation('查询对象、操作或事件', args: {'name': 'string'}),
  'task.after': LuaOperation(
    '延迟任务',
    permissions: ['timer.run'],
    args: {'key': 'string', 'seconds': 'integer', 'payload': 'table?'},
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
List<LuaRequest> parseLuaRequests(
  Object? raw, {
  required List<String> methods,
  required Map<String, LuaOperation> operations,
}) {
  final ids = <String>{};
  final entries = _array(raw, 'requests', luaKernelLimits['requestMax']!);
  if (entries.isEmpty) throw const FormatException('requests 不能为空');
  return [
    for (final entry in entries)
      _request(_map(entry), ids, methods, operations),
  ];
}

LuaRequest _request(
  Map<String, Object?> raw,
  Set<String> ids,
  List<String> methods,
  Map<String, LuaOperation> operations,
) {
  final id = _text(raw['id'], 64, 'id', identifier: true);
  final method = _text(raw['method'], 64, 'method', identifier: true);
  final op = operations[method];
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

/// Host dispatch preflights against the same limits as the wire codecs.
/// Bound counting to the physical wire limit, including runtime state.
bool luaInputFits(String source, String handler, Map<String, Object?> ctx) {
  int left = 8192;
  bool fits(Object? v, int depth) {
    if (--left < 0 || depth > 20) return false;
    if (v is List) {
      for (final val in v) {
        if (!fits(val, depth + 1)) return false;
      }
    }
    if (v is Map) {
      for (final val in v.values) {
        if (!fits(val, depth + 1)) return false;
      }
    }
    return true;
  }

  return fits(ctx, 0) &&
      utf8
              .encode(
                jsonEncode({
                  'source': source,
                  'handler': handler,
                  'input': ctx,
                }),
              )
              .length <=
          luaRuntimeLimits['inputBytes']!;
}
