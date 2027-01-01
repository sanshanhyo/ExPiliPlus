part of 'cli.dart';

void _budget(Object? value, String name) {
  if (utf8.encode(jsonEncode(value)).length > luaKernelLimits[name]!) {
    fail('超出 $name');
  }
}

Future<Object?> replay(
  String src,
  LuaManifest m,
  String hook,
  Map<String, Object?> ctx,
  Map<String, Object?> mocks, {
  Future<Object?> Function(String, String, Map<String, Object?>) invoke =
      LuaRuntime.run,
}) async {
  var result = await invoke(src, hook, ctx);
  final origin = hook == 'result' ? ctx['origin'] as String : hook;
  final input = hook == 'result'
      ? object(ctx['input'], 'input')
      : {
          for (final e in ctx.entries)
            if (!luaFields['LuaContext']!.containsKey(e.key)) e.key: e.value,
        };
  var count = hook == 'result' ? (ctx['responses'] as List).length : 0;
  var round = hook == 'result' ? ctx['round'] as int : 0;
  var gesture = luaInteractiveHooks.contains(origin);
  while (result is Map && result.containsKey('requests')) {
    if (++round > luaKernelLimits['requestRounds']!) fail('请求轮数超限');
    final reqs = validateLuaRequests(result['requests'], methods: m.methods);
    count += reqs.length;
    if (count > luaKernelLimits['requestMax']!) fail('请求总数超过 8');
    final carry = result['carry'];
    if (carry != null && carry is! List && carry is! Map) fail('carry 应为表');
    _budget(carry, 'sessionBytes');
    final responses = <Map<String, Object?>>[];
    var bytes = 0;
    for (final req in reqs) {
      final method = req.method;
      final op = luaOperations[method]!;
      final id = req.id;
      final mock = mocks['$round.$id'] ?? mocks[id];
      Object? value;
      String? error;
      if (op.interactive && !gesture) {
        error = 'gesture_required';
      } else if (luaReadOnlyHooks.contains(origin) &&
          !(luaMediaOperations.containsKey(method) ||
              method.startsWith('host.') ||
              method == 'data.analyze')) {
        error = 'readonly';
      } else if (method == 'host.capabilities') {
        value = {
          ...versions,
          'platform': 'macos',
          'methods': luaOperations.keys.toList(),
          'events': luaEvents.keys.toList(),
          'hooks': yuriLuaPolicy.hookPermissions.keys.toList(),
          'objects': luaObjectTypes,
          'nodes': luaUiNodes.keys.toList(),
          'canvas': luaCanvasOps.keys.toList(),
          'permissions': m.permissions,
          'declaredMethods': m.methods,
          'subscriptions': m.events,
          'limits': {
            ...luaRuntimeLimits,
            ...yuriLuaPolicy.additionalLimits,
            ...luaKernelLimits,
          },
        };
      } else if (method == 'object.types') {
        final name = req.args['name'];
        value = name == null
            ? luaObjectTypes
            : describeLuaObject(name.toString());
        if (value == null) error = 'invalid_args';
      } else if (method == 'host.inspect') {
        value = inspectLuaCapability(req.args['name']?.toString() ?? '');
        if (value == null) error = 'invalid_args';
      } else {
        if (op.interactive) gesture = false;
        if (mock == null) {
          error = 'unavailable';
        } else {
          final fixture = object(mock, '_mock.$id');
          value = fixture['value'];
          error = fixture['error'] as String?;
          if (fixture.containsKey('value') && error != null) {
            fail('模拟响应不能同时包含 value 和 error');
          }
        }
      }
      final size = utf8.encode(jsonEncode(value)).length;
      if (error == null) {
        if (size > luaKernelLimits['responseBytes']! ||
            bytes + size > luaKernelLimits['responsesBytes']!) {
          error = 'oversize';
        } else {
          bytes += size;
        }
      }
      responses.add({
        'id': id,
        'method': method,
        'ok': error == null,
        if (error != null) 'error': error else 'value': ?value,
      });
    }
    final next = <String, Object?>{
      for (final k in luaFields['LuaContext']!.keys)
        if (ctx.containsKey(k)) k: ctx[k],
      'input': input,
      'origin': origin,
      'round': round,
      'responses': responses,
      'carry': ?carry,
    };
    result = await invoke(src, 'result', next);
  }
  Validator(m, origin).output(result, input);
  return result;
}

Map<String, Object?> fakeEvent(LuaManifest m) {
  final name = m.events.first;
  return {
    'event': name,
    'payload': <String, Object?>{
      if (name == 'message.received') 'topic': m.messageTopics.first,
      for (final e in luaEvents[name]!.args.entries)
        if (!e.value.endsWith('?'))
          e.key: switch (e.value) {
            'boolean' => false,
            'number' || 'integer' => 1,
            'string' => 'offline',
            _ => {},
          },
    },
  };
}
