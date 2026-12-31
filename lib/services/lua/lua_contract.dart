/// Shared by the app and the offline SDK. Keep this file free of Flutter imports.
const luaPermissionLabels = <String, String>{
  'video.read': '读取视频信息',
  'player.control': '控制播放器',
  'danmaku.read': '读取弹幕',
  'subtitle.read': '读取字幕',
  'comment.read': '读取评论',
  'history.read': '读取当前账号的观看历史',
  'favorites.read': '读取当前账号的收藏夹',
  'following.read': '读取当前账号的关注列表',
  'timer.run': '定时运行',
};

const luaLibraryPermissions = {
  'history.read': 'history',
  'favorites.read': 'favorites',
  'following.read': 'following',
};

const luaHookPermissions = <String, List<String>>{
  'card': ['video.read'],
  'filter': ['video.read'],
  'player': ['video.read', 'player.control'],
  'button': ['video.read', 'player.control'],
  'widget': [],
  'page': [],
  'action': [],
  'progress': ['video.read'],
  'playerMenu': ['video.read', 'player.control'],
  'videoMenu': ['video.read'],
  'commentMenu': ['comment.read'],
  'comments': ['comment.read'],
  'danmaku': ['danmaku.read'],
  'subtitle': ['subtitle.read'],
  'timer': ['timer.run'],
};

const luaHookLabels = {
  'card': '视频卡片',
  'filter': '推荐过滤',
  'player': '播放事件',
  'button': '播放器按钮',
  'widget': '首页组件',
  'page': '独立页面',
  'action': '操作',
  'progress': '播放进度',
  'playerMenu': '播放器菜单',
  'videoMenu': '视频菜单',
  'commentMenu': '评论菜单',
  'comments': '评论过滤',
  'danmaku': '弹幕过滤',
  'subtitle': '字幕处理',
  'timer': '定时器',
};

const luaLimits = {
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

const luaInputKinds = {
  'tap',
  'doubleTap',
  'secondaryTap',
  'longPress',
  'swipeLeft',
  'swipeRight',
  'swipeUp',
  'swipeDown',
  'shortcut',
  'submit',
  'change',
};

const luaPlayerFields = {
  'event': 'string',
  'title': 'string',
  'position': 'number',
  'duration': 'integer',
  'positionMs': 'integer',
  'durationMs': 'integer',
  'session': 'string',
  'playing': 'boolean',
  'speed': 'number',
  'loopStartMs': 'integer?',
  'loopEndMs': 'integer?',
};

const luaFields = <String, Map<String, String>>{
  'LuaOption': {
    'key': 'string',
    'label': 'string',
    'type': 'string',
    'value': 'string|boolean|number',
    'min': 'number?',
    'max': 'number?',
    'step': 'number?',
  },
  'LuaShortcut': {'id': 'string', 'label': 'string'},
  'LuaContext': {'time': 'integer', 'state': 'table', 'options': 'table'},
  'LuaVideo': {
    'title': 'string',
    'duration': 'integer',
    'views': 'integer',
    'coins': 'integer',
  },
  'LuaComment': {
    'text': 'string',
    'author': 'string',
    'level': 'integer',
    'likes': 'integer',
  },
  'LuaDanmaku': {
    'text': 'string',
    'time': 'integer',
    'type': 'integer',
    'color': 'integer',
  },
  'LuaSubtitle': {'text': 'string', 'start': 'integer', 'end': 'integer'},
  'LuaHistory': {
    'title': 'string',
    'author': 'string',
    'duration': 'integer',
    'progress': 'integer',
    'viewAt': 'integer',
  },
  'LuaFavorite': {
    'title': 'string',
    'count': 'integer',
    'videos': 'LuaFavoriteVideo[]?',
  },
  'LuaFavoriteVideo': {
    'title': 'string',
    'author': 'string',
    'duration': 'integer',
  },
  'LuaFollowing': {'name': 'string'},
  'LuaLibrary': {
    'history': 'LuaHistory[]?',
    'favorites': 'LuaFavorite[]?',
    'following': 'LuaFollowing[]?',
  },
  'LuaPlayer': luaPlayerFields,
  'LuaLoop': {'startMs': 'integer', 'endMs': 'integer'},
  'LuaCommand': {
    'speed': 'number?',
    'seek': 'number?',
    'play': 'boolean?',
    'loop': 'LuaLoop|false|nil',
    'toast': 'string?',
    'state': 'table?',
  },
  'LuaMenuResult': {'message': 'string?', 'state': 'table?'},
  'LuaUpdate': {'state': 'table?'},
};

const luaInputs = <String, Map<String, String>>{
  'card': {'videos': 'LuaVideo[]'},
  'filter': {'videos': 'LuaVideo[]'},
  'widget': {'library': 'LuaLibrary?'},
  'page': {'library': 'LuaLibrary?'},
  'action': {
    'action': 'string',
    'input': 'string?',
    'value': 'string|number|boolean|nil',
    'x': 'number?',
    'y': 'number?',
    'library': 'LuaLibrary?',
  },
  'player': luaPlayerFields,
  'button': luaPlayerFields,
  'progress': luaPlayerFields,
  'playerMenu': luaPlayerFields,
  'videoMenu': {'video': 'LuaVideo'},
  'commentMenu': {'comment': 'LuaComment'},
  'comments': {'comments': 'LuaComment[]'},
  'danmaku': {'items': 'LuaDanmaku[]'},
  'subtitle': {'items': 'LuaSubtitle[]'},
  'timer': {'interval': 'integer'},
};

const luaOutputs = {
  'card': 'string[]',
  'filter': 'boolean[]',
  'player': 'LuaCommand',
  'button': 'LuaCommand',
  'widget': 'LuaNode',
  'page': 'LuaNode',
  'action': 'LuaUpdate',
  'progress': 'LuaCommand',
  'playerMenu': 'LuaCommand',
  'videoMenu': 'LuaMenuResult',
  'commentMenu': 'LuaMenuResult',
  'comments': 'boolean[]',
  'danmaku': 'boolean[]',
  'subtitle': 'string[]',
  'timer': 'LuaUpdate',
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

List _array(Object? value, String field) {
  if (value == null || (value is Map && value.isEmpty)) return const [];
  if (value is! List || value.length > 16) throw FormatException('无效的 $field');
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

LuaManifest validateLuaManifest(Map<String, Object?> metadata) =>
    LuaManifest._(metadata);

class LuaManifest {
  LuaManifest._(Map<String, Object?> m) {
    if (m['api'] != 1) throw const FormatException('仅支持 API 1');
    id = _text(m['id'], 64, 'id', identifier: true);
    name = _text(m['name'], 48, 'name');
    description = m['description'] == null || m['description'] == ''
        ? ''
        : _text(m['description'], 256, 'description');
    version = _text(m['version'] ?? '1.0', 24, 'version');
    List<String> names(String field, Set<String> allowed) {
      final list = _array(m[field], field);
      if (list.any((v) => !allowed.contains(v)) ||
          list.toSet().length != list.length) {
        throw FormatException('未知或重复的 $field');
      }
      return List<String>.unmodifiable(list);
    }

    hooks = names('hooks', luaHookPermissions.keys.toSet());
    permissions = names('permissions', luaPermissionLabels.keys.toSet());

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
      for (final permission in luaHookPermissions[hook]!) {
        if (!permissions.contains(permission)) {
          throw FormatException('$hook 缺少 $permission 权限');
        }
      }
    }
    if (permissions.any(luaLibraryPermissions.containsKey) &&
        !hooks.any(const {'page', 'widget', 'action'}.contains)) {
      throw const FormatException('个人数据仅限页面、组件和操作使用');
    }
    final seconds = m['interval'];
    if (hooks.contains('timer')) {
      if (seconds is! int ||
          seconds < luaLimits['minInterval']! ||
          seconds > luaLimits['maxInterval']!) {
        throw const FormatException('定时间隔应为 1 至 86400 秒的整数');
      }
      interval = seconds;
    } else {
      if (seconds != null) throw const FormatException('interval 需要 timer 入口');
      interval = 0;
    }
    final quota = m['storageKiB'] ?? luaLimits['defaultStorageKiB']!;
    if (quota is! int || quota < 8 || quota > luaLimits['maxStorageKiB']!) {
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
  late final List<String> permissions, hooks;
  late final List<LuaOption> options;
  late final Map<String, String> shortcuts;
  late final int interval, storageKiB;
}
