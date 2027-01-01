part of '../contract.dart';

const luaRuntimeLimits = {
  'residentVMs': luaResidentLimit,
  'residentIdleSeconds': luaResidentIdleSeconds,
  'sourceBytes': 65536,
  'maxScripts': 48,
  'maxOptions': 16,
  'maxShortcuts': 16,
  'defaultStorageKiB': 8,
  'maxStorageKiB': 64,
  'minInterval': 1,
  'maxInterval': 86400,
  'maxTimers': 8,
  'inputBytes': 524288,
  'outputBytes': 131072,
  'heapBytes': 4194304,
  'instructions': 1000000,
  'wallTimeMs': 250,
};

const luaManifestFields = {
  'resident': 'boolean?',
  'services': 'LuaExternalService[]?',
  'messageTopics': 'string[]?',
  'methods': 'string[]?',
  'events': 'string[]?',
  'contentSources': 'string[]?',
  'contentTypes': 'string[]?',
  'contentFields': 'string[]?',
  'api': 'integer',
  'id': 'string',
  'name': 'string',
  'version': 'string?',
  'description': 'string?',
  'hooks': 'string[]',
  'permissions': 'string[]?',
  'options': 'LuaOption[]?',
  'shortcuts': 'LuaShortcut[]?',
  'interval': 'integer?',
  'storageKiB': 'integer?',
};

final _identifier = RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$');
final _control = RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]');

String _text(Object? value, int max, String field, {bool identifier = false}) {
  if (value is! String ||
      value.trim().isEmpty ||
      value.length > max ||
      _control.hasMatch(value) ||
      (identifier && !_identifier.hasMatch(value))) {
    throw FormatException('无效的 $field');
  }
  return value.trim();
}

List _array(Object? value, String field, [int max = 16]) {
  if (value == null || (value is Map && value.isEmpty)) return const [];
  if (value is! List || value.length > max) throw FormatException('无效的 $field');
  return value;
}

Map<String, Object?> _map(Object? value) {
  if (value is! Map) throw const FormatException('需要 Lua 表');
  return Map<String, Object?>.from(value);
}

class LuaOption {
  LuaOption._(
    this.key,
    this.label,
    this.type,
    this.value,
    this.min,
    this.max,
    this.step,
  );
  final String key, label, type;
  final Object value;
  final double min, max, step;

  bool accepts(Object? v) => switch (type) {
    'number' => v is num && v.isFinite && v >= min && v <= max,
    'text' => v is String && v.length <= 160 && !_control.hasMatch(v),
    'bool' => v is bool,
    _ => false,
  };

  factory LuaOption.parse(Map<String, Object?> m) {
    final key = _text(m['key'], 64, 'key', identifier: true);
    final label = _text(m['label'], 48, 'label');
    final type = _text(m['type'], 10, 'type');
    double number(String field, int fallback) {
      final v = m[field] ?? fallback;
      if (v is! num || !v.isFinite || v.abs() > 1000000) {
        throw FormatException('无效的 $field');
      }
      return v.toDouble();
    }

    final opt = LuaOption._(
      key,
      label,
      type,
      m['value'] ?? Object(),
      number('min', 0),
      number('max', 100),
      number('step', 1),
    );
    if (!opt.accepts(opt.value) ||
        opt.min >= opt.max ||
        opt.step <= 0 ||
        opt.step > opt.max - opt.min ||
        (opt.max - opt.min) / opt.step > 10000) {
      throw FormatException('无效的设置 $key');
    }
    return opt;
  }
}

class LuaManifest {
  LuaManifest.parse(Map<String, Object?> m, LuaPolicy policy) {
    if (m['resident'] != null && m['resident'] is! bool) {
      throw const FormatException('resident 需要布尔值');
    }
    resident = m['resident'] == true;
    if (m['api'] != luaApiVersion) throw const FormatException('仅支持 API 1');
    id = _text(m['id'], 64, 'id', identifier: true);
    name = _text(m['name'], 48, 'name');
    description = m['description'] == null || m['description'] == ''
        ? ''
        : _text(m['description'], 256, 'description');
    version = _text(m['version'] ?? '1.0', 24, 'version');
    List<String> names(String field, Set<String> allowed) {
      final list = _array(m[field], field, allowed.length);
      if (list.any((v) => !allowed.contains(v)) ||
          list.toSet().length != list.length) {
        throw FormatException('未知或重复的 $field');
      }
      return List<String>.unmodifiable(list);
    }

    hooks = names('hooks', policy.hookPermissions.keys.toSet());
    permissions = names('permissions', policy.permissionLabels.keys.toSet());

    if (permissions.any(policy.externalPermissions.containsKey) &&
        permissions.any(
          (p) =>
              policy.privatePermissions.contains(p) ||
              policy.externalExclusive.contains(p),
        )) {
      throw const FormatException('外部服务和脚本消息不可与私人内容或本地文件读取同时授权');
    }
    methods = names('methods', policy.operations.keys.toSet());
    events = names('events', policy.events.keys.toSet());
    final slots = <String, String>{};
    for (final row in _array(m['services'], 'services', policy.serviceSlots)) {
      final item = _map(row);
      final key = _text(item['key'], 48, 'services.key', identifier: true);
      if (item.length != 2 || slots.containsKey(key)) {
        throw const FormatException('服务仅允许唯一 key 与 purpose');
      }
      slots[key] = _text(item['purpose'], 64, 'services.purpose');
    }
    if (methods.any(policy.boundMethods.contains) != slots.isNotEmpty ||
        slots.isNotEmpty && !methods.contains('service.bind')) {
      throw const FormatException('临时服务需要 services 和 service.bind');
    }
    services = Map.unmodifiable(slots);
    final topics = _array(
      m['messageTopics'],
      'messageTopics',
      policy.topicCount,
    ).map((v) => _text(v, 48, 'messageTopics', identifier: true)).toList();
    final usesMessages =
        methods.contains('message.share') ||
        events.contains('message.received');
    if (topics.toSet().length != topics.length ||
        topics.isNotEmpty && !usesMessages) {
      throw const FormatException('消息主题重复或未声明消息收发');
    }
    messageTopics = List.unmodifiable(
      usesMessages && topics.isEmpty ? const ['default'] : topics,
    );
    if (events.isNotEmpty != hooks.contains('event')) {
      throw const FormatException('事件订阅与 event 入口须同时声明');
    }
    if (methods.isNotEmpty != hooks.contains('result') ||
        hooks.length == 1 && hooks.single == 'result') {
      throw const FormatException('宿主调用需要 methods、result 和触发入口');
    }
    for (final entry in [
      ...methods.map((k) => policy.operations[k]!),
      ...events.map((k) => policy.events[k]!),
    ]) {
      if (!entry.permissions.every(permissions.contains)) {
        throw FormatException('权限不足：${entry.label}');
      }
    }
    if (methods.contains('task.after') && !events.contains('task.due')) {
      throw const FormatException('延迟任务需要 task.due 订阅');
    }
    contentSources = names(
      'contentSources',
      policy.contentSources.keys.toSet(),
    );
    contentTypes = names(
      'contentTypes',
      contentSources.expand((s) => policy.contentTypes[s]!).toSet(),
    );
    contentFields = names('contentFields', policy.contentFields.keys.toSet());
    if (hooks.contains('content')) {
      if (contentSources.isEmpty) {
        throw const FormatException('content 需要指定 contentSources');
      }
      for (final source in contentSources) {
        final permission = policy.contentSources[source]!;
        if (!permissions.contains(permission)) {
          throw FormatException('$source 缺少 $permission 权限');
        }
      }
    } else if (permissions.contains('content.read') ||
        const {
          'contentSources',
          'contentTypes',
          'contentFields',
        }.any(m.containsKey)) {
      throw const FormatException('内容订阅需要 content 入口');
    }
    for (final permission in policy.requireSubscription.keys) {
      if (permissions.contains(permission) &&
          !methods.any(policy.requireSubscription[permission]!.contains) &&
          !contentSources.any(
            (source) => policy.contentSources[source] == permission,
          )) {
        throw FormatException('$permission 缺少对应的内容来源');
      }
    }

    final keys = <String, String>{};
    for (final entry in _array(m['shortcuts'], 'shortcuts')) {
      final key = _map(entry);
      final id = _text(key['id'], 64, 'shortcuts.id', identifier: true);
      if (keys.containsKey(id)) throw const FormatException('快捷操作重复');
      keys[id] = _text(key['label'], 48, 'shortcuts.label');
    }
    shortcuts = Map.unmodifiable(keys);
    if (hooks.isEmpty ||
        (hooks.contains('action') &&
            shortcuts.isEmpty &&
            !hooks.any(const {'page', 'widget'}.contains))) {
      throw const FormatException('缺少可用的入口');
    }
    if (shortcuts.isNotEmpty && !hooks.contains('action')) {
      throw const FormatException('快捷操作缺少 action 入口');
    }
    for (final hook in hooks) {
      for (final permission in policy.hookPermissions[hook]!) {
        if (!permissions.contains(permission)) {
          throw FormatException('$hook 缺少 $permission 权限');
        }
      }
    }
    if (permissions.any(
          (p) =>
              policy.libraryPermissions.containsKey(p) &&
              !contentSources.any((s) => policy.contentSources[s] == p),
        ) &&
        !hooks.any(const {'page', 'widget', 'action'}.contains) &&
        !methods.any(const {'data.query', 'data.batch'}.contains)) {
      throw const FormatException('个人数据仅限页面、组件和操作使用');
    }
    final seconds = m['interval'];
    if (hooks.contains('timer')) {
      if (seconds is! int ||
          seconds < luaRuntimeLimits['minInterval']! ||
          seconds > luaRuntimeLimits['maxInterval']!) {
        throw const FormatException('定时间隔应为 1 至 86400 秒的整数');
      }
      interval = seconds;
    } else {
      if (seconds != null) throw const FormatException('interval 需要 timer 入口');
      interval = 0;
    }
    final quota = m['storageKiB'] ?? luaRuntimeLimits['defaultStorageKiB']!;
    if (quota is! int ||
        quota < 8 ||
        quota > luaRuntimeLimits['maxStorageKiB']!) {
      throw const FormatException('storageKiB 应为 8 至 64 的整数');
    }
    storageKiB = quota;
    options = List.unmodifiable(
      _array(m['options'], 'options').map((v) => LuaOption.parse(_map(v))),
    );
    if (options.map((o) => o.key).toSet().length != options.length) {
      throw const FormatException('设置键重复');
    }
  }
  late final String id, name, description, version;
  late final List<String> methods,
      events,
      permissions,
      hooks,
      contentSources,
      contentTypes,
      contentFields;
  late final List<String> messageTopics;
  late final Map<String, String> services;
  late final List<LuaOption> options;
  late final Map<String, String> shortcuts;
  late final bool resident;
  late final int interval, storageKiB;
}
