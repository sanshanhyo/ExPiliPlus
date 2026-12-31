import 'dart:convert';

import 'package:yuri/services/lua/lua_command_contract.dart';
import 'package:yuri/services/lua/lua_data_contract.dart';
import 'package:yuri/services/lua/lua_external_contract.dart';
import 'package:yuri/services/lua/lua_media_contract.dart';
import 'package:yuri/services/lua/lua_operation.dart';
import 'package:yuri/services/lua/lua_resident_limits.dart';
import 'package:yuri/services/lua/lua_ui_contract.dart';

export 'lua_operation.dart';

part 'lua_content_contract.dart';
part 'lua_kernel_contract.dart';
part 'lua_object_contract.dart';

/// Shared by the app and the offline SDK. Keep this file free of Flutter imports.
/// A closed subscription catalogue; adding a source never broadens a previous approval.
const luaContentVersion = 1;
const luaContentSources = {
  'recommend': 'video.read',
  'search': 'video.read',
  'popular': 'video.read',
  'rank': 'video.read',
  'zone': 'video.read',
  'space': 'video.read',
  'related': 'video.read',
  'comments': 'comment.read',
  'replies': 'comment.read',
  'danmaku': 'danmaku.read',
  'subtitle': 'subtitle.read',
  'dynamics': 'dynamics.read',
  'live': 'live.read',
  'history': 'history.read',
  'favorites': 'favorites.read',
  'watchLater': 'watchLater.read',
  'following': 'following.read',
};
const luaContentSourceLabels = {
  'recommend': '首页推荐',
  'search': '搜索结果',
  'popular': '热门',
  'rank': '排行榜',
  'zone': '分区',
  'space': '用户空间',
  'related': '相关推荐',
  'comments': '评论',
  'replies': '楼中楼',
  'danmaku': '弹幕',
  'subtitle': '字幕',
  'dynamics': '动态',
  'live': '直播',
  'history': '观看历史',
  'favorites': '收藏夹',
  'watchLater': '稍后再看',
  'following': '关注列表',
};
const luaContentTypes = {
  'recommend': ['video'],
  'search': ['video', 'uploader'],
  'popular': ['video'],
  'rank': ['video'],
  'zone': ['video'],
  'space': ['video'],
  'related': ['video'],
  'comments': ['comment'],
  'replies': ['comment'],
  'danmaku': ['danmaku'],
  'subtitle': ['subtitle'],
  'dynamics': ['dynamic'],
  'live': ['live'],
  'history': ['video', 'article', 'live'],
  'favorites': ['video'],
  'watchLater': ['video'],
  'following': ['user', 'live'],
};
const luaContentActions = {
  'recommend': ['keep', 'score', 'badge'],
  'search': ['keep', 'score', 'badge'],
  'popular': ['keep', 'score', 'badge'],
  'rank': ['keep', 'score', 'badge'],
  'zone': ['keep', 'score', 'badge'],
  'space': ['keep', 'score', 'badge'],
  'related': ['keep', 'score', 'badge'],
  'comments': ['keep', 'score', 'badge'],
  'replies': ['keep', 'score', 'badge'],
  'danmaku': ['keep'],
  'subtitle': ['keep'],
  'dynamics': ['keep', 'score', 'badge'],
  'live': ['keep', 'score', 'badge'],
  'history': ['keep', 'score', 'badge'],
  'favorites': ['keep', 'score', 'badge'],
  'watchLater': ['keep', 'score', 'badge'],
  'following': ['keep', 'score'],
};
const luaContentPrivatePermissions = {
  'dynamics.read',
  'history.read',
  'favorites.read',
  'watchLater.read',
  'following.read',
};
const _baseContentFields = {
  'id': 'string?',
  'title': 'string?',
  'author': 'LuaContentAuthor?',
  'cover': 'LuaImageRef?',
  'images': 'LuaImageRef[]?',
  'owner': 'LuaContentAuthor?',
  'createdAt': 'integer?',
  'publishedAt': 'integer?',
  'bvid': 'string?',
  'cid': 'string?',
};
const luaContentReferenceFields = {..._baseContentFields, 'type': 'string?'};
const luaContentItemFields = {
  ..._baseContentFields,
  'type': 'string',
  'source': 'string',
  'text': 'string?',
  'category': 'string?',
  'tags': 'string[]?',
  'stats': 'LuaContentStats?',
  'updatedAt': 'integer?',
  'viewedAt': 'integer?',
  'favoritedAt': 'integer?',
  'rank': 'integer?',
  'duration': 'integer?',
  'progress': 'integer?',
  'progressMs': 'integer?',
  'startMs': 'integer?',
  'endMs': 'integer?',
  'mode': 'integer?',
  'color': 'integer?',
  'language': 'string?',
  'parent': 'LuaContentReference?',
  'resource': 'LuaContentReference?',
  'parentId': 'string?',
  'rootId': 'string?',
  'resourceId': 'string?',
  'resourceType': 'string?',
  'isPinned': 'boolean?',
};

const luaPermissionLabels = <String, String>{
  ...luaCommandPermissionLabels,
  ...luaDataPermissionLabels,
  ...luaMediaPermissionLabels,
  ...luaExternalPermissionLabels,
  'content.read': '读取所选来源的内容、作者及时间信息',
  'live.read': '读取公开直播列表',
  'dynamics.read': '读取当前账号的动态列表',
  'watchLater.read': '读取当前账号的稍后再看',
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
  'event': [],
  'result': [],
  'content': ['content.read'],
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
  'event': '事件',
  'result': '宿主响应',
  'content': '内容处理',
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
  'residentVMs': luaResidentLimit,
  'residentIdleSeconds': luaResidentIdleSeconds,
  'contentPage': 256,
  'contentBatch': 32,
  'contentMediaBatch': 96,
  'contentBatchBytes': 96 * 1024,
  'contentBadgeRunes': 24,
  'contentMaxScore': 1000000,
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
  ...luaMediaFields,
  ...luaExternalFields,
  ...luaObjectFields,
  'LuaContentAuthor': {
    'id': 'string?',
    'name': 'string?',
    'level': 'integer?',
    'avatar': 'LuaImageRef?',
  },
  'LuaContentStats': {
    'views': 'integer?',
    'likes': 'integer?',
    'coins': 'integer?',
    'danmaku': 'integer?',
    'favorites': 'integer?',
    'shares': 'integer?',
    'replies': 'integer?',
    'comments': 'integer?',
    'followers': 'integer?',
    'videos': 'integer?',
  },
  'LuaContentReference': luaContentReferenceFields,
  'LuaContentItem': luaContentItemFields,
  'LuaContentDecision': {
    'keep': 'boolean?',
    'score': 'number?',
    'badge': 'string?',
  },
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
  'LuaContext': {
    'time': 'integer',
    'state': 'table',
    'options': 'table',
    'memory': 'table?',
  },
  'LuaRequest': {'id': 'string', 'method': 'string', 'args': 'table?'},
  'LuaResponse': {
    'id': 'string',
    'method': 'string',
    'ok': 'boolean',
    'value': 'any?',
    'error': 'string?',
  },
  'LuaRequestBatch': {'requests': 'LuaRequest[]', 'carry': 'table?'},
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
    'memory': 'table?',
    'speed': 'number?',
    'seek': 'number?',
    'play': 'boolean?',
    'loop': 'LuaLoop|false|nil',
    'toast': 'string?',
    'state': 'table?',
  },
  'LuaMenuResult': {
    'message': 'string?',
    'state': 'table?',
    'memory': 'table?',
  },
  'LuaUpdate': {'state': 'table?', 'memory': 'table?'},
};

const luaInputs = <String, Map<String, String>>{
  'event': {'event': 'string', 'payload': 'table'},
  'result': {
    'origin': 'string',
    'input': 'table',
    'responses': 'LuaResponse[]',
    'round': 'integer',
    'carry': 'table?',
  },
  'content': {
    'version': 'integer',
    'source': 'string',
    'items': 'LuaContentItem[]',
    'offset': 'integer',
    'total': 'integer',
    'canSort': 'boolean',
    'canBadge': 'boolean',
  },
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
  'event': 'LuaUpdate',
  'result': 'any',
  'content': '(boolean|LuaContentDecision)[]',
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

LuaManifest validateLuaManifest(Map<String, Object?> metadata) =>
    LuaManifest._(metadata);

class LuaManifest {
  LuaManifest._(Map<String, Object?> m) {
    if (m['resident'] != null && m['resident'] is! bool) {
      throw const FormatException('resident 需要布尔值');
    }
    resident = m['resident'] == true;
    if (m['api'] != 1) throw const FormatException('仅支持 API 1');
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

    hooks = names('hooks', luaHookPermissions.keys.toSet());
    permissions = names('permissions', luaPermissionLabels.keys.toSet());

    if (permissions.any(luaExternalPermissionLabels.containsKey) &&
        permissions.any(
          (p) =>
              luaContentPrivatePermissions.contains(p) ||
              luaExternalExclusive.contains(p),
        )) {
      throw const FormatException('外部服务和脚本消息不可与私人内容或本地文件读取同时授权');
    }
    methods = names('methods', luaOperations.keys.toSet());
    events = names('events', luaEvents.keys.toSet());
    final slots = <String, String>{};
    for (final row in _array(
      m['services'],
      'services',
      luaExternalLimits['serviceSlots']!,
    )) {
      final item = _map(row);
      final key = _text(item['key'], 48, 'services.key', identifier: true);
      if (item.length != 2 || slots.containsKey(key)) {
        throw const FormatException('服务仅允许唯一 key 与 purpose');
      }
      slots[key] = _text(item['purpose'], 64, 'services.purpose');
    }
    if (methods.any(luaBoundMethods.contains) != slots.isNotEmpty ||
        slots.isNotEmpty && !methods.contains('service.bind')) {
      throw const FormatException('临时服务需要 services 和 service.bind');
    }
    services = Map.unmodifiable(slots);
    final topics = _array(
      m['messageTopics'],
      'messageTopics',
      luaExternalLimits['topicCount']!,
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
      ...methods.map((k) => luaOperations[k]!),
      ...events.map((k) => luaEvents[k]!),
    ]) {
      if (!entry.permissions.every(permissions.contains)) {
        throw FormatException('权限不足：${entry.label}');
      }
    }
    if (methods.contains('task.after') && !events.contains('task.due')) {
      throw const FormatException('延迟任务需要 task.due 订阅');
    }
    contentSources = names('contentSources', luaContentSources.keys.toSet());
    contentTypes = names(
      'contentTypes',
      contentSources.expand((s) => luaContentTypes[s]!).toSet(),
    );
    contentFields = names('contentFields', luaContentItemFields.keys.toSet());
    if (hooks.contains('content')) {
      if (contentSources.isEmpty) {
        throw const FormatException('content 需要指定 contentSources');
      }
      for (final source in contentSources) {
        final permission = luaContentSources[source]!;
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
    for (final permission in const [
      'dynamics.read',
      'watchLater.read',
      'live.read',
    ]) {
      if (permissions.contains(permission) &&
          !(permission == 'watchLater.read' &&
              methods.any(const {'data.query', 'data.batch'}.contains)) &&
          !contentSources.any(
            (source) => luaContentSources[source] == permission,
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
      for (final permission in luaHookPermissions[hook]!) {
        if (!permissions.contains(permission)) {
          throw FormatException('$hook 缺少 $permission 权限');
        }
      }
    }
    if (permissions.any(
          (p) =>
              luaLibraryPermissions.containsKey(p) &&
              !contentSources.any((s) => luaContentSources[s] == p),
        ) &&
        !hooks.any(const {'page', 'widget', 'action'}.contains) &&
        !methods.any(const {'data.query', 'data.batch'}.contains)) {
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
