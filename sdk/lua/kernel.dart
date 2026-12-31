import 'dart:convert';

import 'package:yuri/services/lua/lua_command_contract.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_data_contract.dart';
import 'package:yuri/services/lua/lua_media_contract.dart';
import 'package:yuri/services/lua/lua_ui_contract.dart';
import 'package:yuri/services/lua/lua_external_contract.dart';

Map<String, Object> kernelContract() => {
  'version': luaCapabilityVersion,
  'objects': luaObjectTypes,
  'resolvers': luaObjectResolvers,
  'dataMethods': luaDataOperations.keys.toList(),
  'methods': luaOperations.map((k, v) => MapEntry(k, v.toJson())),
  'events': luaEvents.map((k, v) => MapEntry(k, v.toJson())),
  'readOnlyHooks': luaReadOnlyHooks.toList(),
  'interactiveHooks': luaInteractiveHooks.toList(),
  'destinations': luaDestinations.keys.toList(),
  'dataSources': luaDataSources,
  'limits': luaKernelLimits,
  'dataLimits': luaDataLimits,
  'mediaLimits': luaMediaLimits,
  'externalLimits': luaExternalLimits,
  'externalExclusive': [
    ...luaContentPrivatePermissions,
    ...luaExternalExclusive,
  ],
};

String kernelDoc() {
  final b = StringBuffer(
    '\n## 宿主方法和事件\n\n方法需要声明 methods 和 result。事件须订阅 events 和 event。事件字段位于 payload。参数末尾的问号表示可选，详细约束以各字段文字为准。\n',
  );
  void describe(String label, Map<String, LuaOperation> ops) {
    b.writeln('\n### $label');
    for (final e in ops.entries) {
      final op = e.value;
      b
        ..writeln('\n#### ${e.key}\n\n${op.label}\n')
        ..writeln(
          '- 权限　${op.permissions.isEmpty ? "无" : op.permissions.join(" + ")}',
        );
      if (op.interactive) b.writeln('- 需要可用的用户交互');
      op.args.forEach((k, v) => b.writeln('- `$k`　`$v`'));
      if (ops == luaOperations) b.writeln('- 成功值　`${op.result}`');
      op.resultFields.forEach((k, v) => b.writeln('- `value.$k`　`$v`'));
    }
  }

  b.writeln(
    '\n### 领域对象\n\n对象关系说明已投影的字段，只有 resolve 列出的关系可主动解析。权限按具体请求逐项取用，毋须申请全部。字段见同名 schema 或快照返回值。',
  );
  for (final name in luaObjectTypes.where((s) => !luaFields.containsKey(s))) {
    final obj = describeLuaObject(name)!;
    b.writeln('\n#### $name\n');
    for (final key in [
      'schema',
      'methods',
      'events',
      'sources',
      'relations',
      'resolve',
      'grants',
    ]) {
      final v = obj[key];
      if (v == null || v is Map && v.isEmpty || v is List && v.isEmpty) {
        continue;
      }
      b.writeln('- $key　`${jsonEncode(v)}`');
    }
  }
  describe('宿主方法', luaOperations);
  describe('事件', luaEvents);
  b
    ..writeln('\n### 页面目标\n\n${luaDestinations.keys.join("、")}')
    ..writeln('\n### 主动查询的附加权限\n');
  luaDataSources.forEach((k, v) => b.writeln('- $k　$v'));
  for (final group in [
    luaKernelLimits,
    luaDataLimits,
    luaMediaLimits,
    luaExternalLimits,
  ]) {
    b.writeln(
      '\n### ${group == luaKernelLimits
          ? "请求"
          : group == luaDataLimits
          ? "数据"
          : "媒体"}限额\n',
    );
    group.forEach((k, v) => b.writeln('- $k　$v'));
  }
  b.writeln('\n### 界面控件说明\n');
  luaUiNotes.forEach((k, v) => b.writeln('- $k　$v'));
  return b.toString();
}

String _name(String key) =>
    key.split('.').map((e) => e[0].toUpperCase() + e.substring(1)).join();
String _type(String raw) {
  if (raw == 'string[] | LuaObjectDescriptor') {
    return 'string[]|LuaObjectDescriptor';
  }
  if (raw.startsWith('string|string[]')) return 'string|string[]';
  final token = raw.split(' ').first.replaceAll('?', '');
  final t = switch (token) {
    'array' || 'data.query.args[]' => 'table[]',
    'json' => 'any',
    _ when token.startsWith('{') => 'table',
    _ when token.contains('|') => token.split('|').map((s) => '"$s"').join('|'),
    _
        when RegExp(
          r'^(string|boolean|integer|number|table|any|Lua\w+)(\[\])*$',
        ).hasMatch(token) =>
      token,
    _ => 'any',
  };
  return t;
}

String kernelTypes() {
  final b = StringBuffer()
    ..writeln(
      '---@alias YuriObjectName ${luaObjectTypes.map((s) => '"$s"').join("|")}',
    )
    ..writeln(
      '---@alias YuriResolvable ${luaObjectResolvers.keys.map((s) => '"$s"').join("|")}',
    );
  void typedefs(String label, Map<String, LuaOperation> ops) {
    b.writeln('---@alias Yuri$label ${ops.keys.map((k) => '"$k"').join("|")}');
    for (final entry in ops.entries) {
      final op = entry.value;
      final name = 'Yuri$label${_name(entry.key)}';
      b
        ..writeln('---${op.label}')
        ..writeln('---@class $name');
      void add(String k, String v) {
        b.writeln(
          '---@field $k${v.split(" ").first.endsWith("?") ? "?" : ""} ${_type(v)} # $v',
        );
      }

      op.args.forEach(add);
      if (label == 'Method') {
        if (op.resultFields.isEmpty) {
          b.writeln(
            '---@alias ${name}Result ${_type(op.result)}${op.result.endsWith("?") ? "|nil" : ""}',
          );
        } else {
          b.writeln('---@class ${name}Result');
          op.resultFields.forEach(add);
        }
      }
      b.writeln();
    }
  }

  typedefs('Method', luaOperations);
  typedefs('Event', luaEvents);
  return b.toString();
}
