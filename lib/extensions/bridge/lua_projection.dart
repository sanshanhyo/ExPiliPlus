import 'package:yuri/extensions/bridge/lua_contract.dart';

final _control = RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]');

abstract final class YuriProjection {
  static Map<String, Object?> libraryView(
    Map<String, Object?> library,
    List<String> grants,
  ) {
    final result = <String, Object?>{};
    for (final grant in grants) {
      final name = luaLibraryPermissions[grant]!;
      final rows = library[name];
      final type = switch (name) {
        'history' => 'LuaHistory',
        'favorites' => 'LuaFavorite',
        'following' => 'LuaFollowing',
        _ => throw const FormatException('未知的资料授权'),
      };
      result[name] = [
        if (rows is List)
          for (final row in rows.whereType<Map>().take(20))
            {
              ..._select(
                row,
                luaFields[type]!.keys.where((k) => k != 'videos'),
              ),
              if (name == 'favorites' && row['videos'] is List)
                'videos': [
                  for (final video
                      in (row['videos'] as List).whereType<Map>().take(20))
                    _select(video, luaFields['LuaFavoriteVideo']!.keys),
                ],
            },
      ];
    }
    return result;
  }

  static bool project(
    Map<String, Object?> ctx,
    String hook,
    Map<String, Object?> data,
    LuaManifest script,
  ) {
    switch (hook) {
      case 'content':
        return projectLuaContent(
          ctx,
          data,
          sources: script.contentSources,
          types: script.contentTypes,
          fields: script.contentFields,
          permissions: script.permissions,
        );
      case 'player' || 'button' || 'progress' || 'playerMenu':
        ctx.addAll(_select(data, luaPlayerFields.keys));
      case 'filter' || 'card' || 'danmaku' || 'subtitle' || 'comments':
        final (key, type) = switch (hook) {
          'danmaku' => ('items', 'LuaDanmaku'),
          'subtitle' => ('items', 'LuaSubtitle'),
          'comments' => ('comments', 'LuaComment'),
          _ => ('videos', 'LuaVideo'),
        };
        final rows = data[key];
        if (rows is! List || rows.length > 96 || rows.any((e) => e is! Map)) {
          return false;
        }
        ctx[key] = [
          for (final row in rows.cast<Map>())
            _select(row, luaFields[type]!.keys),
        ];
      case 'commentMenu' || 'videoMenu':
        final (key, type) = hook == 'commentMenu'
            ? ('comment', 'LuaComment')
            : ('video', 'LuaVideo');
        final item = data[key];
        if (item is! Map) return false;
        ctx[key] = _select(item, luaFields[type]!.keys);
      case 'action':
        final action = data['action'];
        if (action is! String ||
            action.trim().isEmpty ||
            action.length > 64 ||
            _control.hasMatch(action)) {
          return false;
        }
        ctx['action'] = action.trim();
        final input = data['input'];
        if (input != null) {
          if (!luaInputKinds.contains(input)) return false;
          if (input == 'shortcut' && !script.shortcuts.containsKey(action)) {
            return false;
          }
          ctx['input'] = input;
        }
        final value = data['value'];
        if (value is bool ||
            (value is num && value.isFinite) ||
            (value is String && value.length <= 160)) {
          ctx['value'] = value;
        }
        for (final key in const ['x', 'y']) {
          final coordinate = data[key];
          if (coordinate is num &&
              coordinate.isFinite &&
              coordinate >= 0 &&
              coordinate <= 1) {
            ctx[key] = coordinate;
          }
        }
      case 'page' || 'widget':
        break;
      default:
        return false;
    }
    return true;
  }

  static Map<String, Object?> _select(Map raw, Iterable<String> keys) => {
    for (final k in keys)
      if ((raw[k] is num && (raw[k] as num).isFinite) ||
          raw[k] is bool ||
          raw[k] is String)
        k: raw[k] is String ? (raw[k] as String).takeText(512) : raw[k],
  };
}

extension on String {
  String takeText(int max) =>
      length > max ? String.fromCharCodes(runes.take(max)) : this;
}
