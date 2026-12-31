import 'package:yuri/services/lua/lua_operation.dart';

const luaExternalPermissionLabels = {
  'service.read': '读取你确认的公开 HTTPS JSON',
  'service.bind': '在当前会话中绑定指定资源，手动刷新',
  'message.send': '向你当次选择的脚本转交数据',
  'message.receive': '接收你从其他脚本手动转交的数据',
};

const luaExternalFields = {
  'LuaExternalService': {
    'key': 'string',
    'purpose': 'string',
  },
  'LuaExternalBinding': {
    'key': 'string',
    'secondsLeft': 'integer',
    'readsLeft': 'integer',
  },
};

const luaBoundMethods = {
  'service.bind',
  'service.bindings',
  'service.readBound',
  'service.revoke',
};
const _boundPermissions = ['service.read', 'service.bind'];
const _boundKey = {'key': 'string'};

const luaExternalOperations = <String, LuaOperation>{
  'service.readJson': LuaOperation(
    '手动输入公开 HTTPS 地址，GET 443，无查询参数、凭据或跳转。仅 JSON 对象或数组，32 KiB，5 秒。地址不会传给脚本。',
    permissions: ['service.read'],
    interactive: true,
    resultFields: {'cancelled': 'boolean', 'data': 'table?'},
  ),
  'service.bind': LuaOperation(
    '按 services 声明的 key 和 purpose 绑定用户指定的单个 HTTPS JSON 资源，不立即下载。仅限本会话 15 或 60 分钟，最多 12 次读取。再次绑定需重新确认。',
    permissions: _boundPermissions,
    interactive: true,
    args: _boundKey,
    resultFields: {'cancelled': 'boolean', 'binding': 'LuaExternalBinding?'},
  ),
  'service.bindings': LuaOperation(
    '列出当前脚本的有效授权及剩余预算，不包含地址。停用、修改脚本、切换账号或重启后失效。',
    permissions: _boundPermissions,
    result: 'LuaExternalBinding[]',
  ),
  'service.readBound': LuaOperation(
    '手动刷新已绑定的公开 JSON，仅 GET 原始路径，最多 32 KiB；授权失效或用尽时返回 bound=false。每次尝试占用一次读取。',
    permissions: _boundPermissions,
    interactive: true,
    args: _boundKey,
    resultFields: {'bound': 'boolean', 'data': 'table?'},
  ),
  'service.revoke': LuaOperation(
    '解除当前脚本指定资源的授权，丢弃在途结果。',
    permissions: _boundPermissions,
    interactive: true,
    args: _boundKey,
    resultFields: {'revoked': 'boolean'},
  ),
  'message.share': LuaOperation(
    '按 messageTopics 中双方共同声明的主题转交，未声明时仅使用 default。用户预览并选择单个接收者，最多 4 KiB。sent 仅表示已入队。',
    permissions: ['message.send'],
    interactive: true,
    args: {'payload': 'table', 'topic': 'string?'},
    resultFields: {'sent': 'boolean'},
  ),
};

const luaExternalEvents = <String, LuaOperation>{
  'message.received': LuaOperation(
    '来自用户手动转交的消息。sender 为发送脚本 ID，topic 为消息主题，data 为嵌套数据。',
    permissions: ['message.receive'],
    args: {'sender': 'string', 'topic': 'string?', 'data': 'table'},
  ),
};

const luaExternalLimits = {
  'jsonBytes': 32768,
  'messageBytes': 4096,
  'perMinute': 6,
  'scriptPerMinute': 4,
  'depth': 12,
  'nodes': 2048,
  'timeoutSeconds': 5,
  'serviceSlots': 4,
  'topicCount': 8,
  'grantReads': 12,
  'grantMaxMinutes': 60,
  'auditEntries': 24,
};

const luaExternalExclusive = {
  'file.choose',
  'media.pick',
  'media.frame',
  'media.audio',
  'media.local',
};
