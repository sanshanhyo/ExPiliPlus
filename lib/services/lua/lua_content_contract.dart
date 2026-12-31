part of 'lua_contract.dart';

/// No arbitrary nested values, links, session credentials, viewer marks,
/// or serialized server models. The allowed fields are the SDK schema.
Map<String, Object?> _projectObject(
  Map input,
  Map<String, String> schema, [
  List<String> selection = const [],
  bool media = false,
]) {
  final result = <String, Object?>{};
  for (final field in schema.keys) {
    if (field == 'source' ||
        selection.isNotEmpty && field != 'type' && !selection.contains(field)) {
      continue;
    }
    final value = input[field];
    if (value == null) continue;
    switch (schema[field]) {
      case 'string?' || 'string':
        if (field == 'id' ||
            field.endsWith('Id') ||
            field == 'cid' ||
            field == 'bvid') {
          if (value is int && value > 0) result[field] = value.toString();
          if (value is String &&
              value.isNotEmpty &&
              value.length <= 96 &&
              !_control.hasMatch(value)) {
            result[field] = value;
          }
        } else if (value is String && value.isNotEmpty) {
          final max = switch (field) {
            'text' => 1024,
            'title' => 240,
            _ => 80,
          };
          result[field] = value.takeTextBounded(max);
        }
      case 'integer?':
        if (value is int && (field.endsWith('At') ? value > 0 : value >= 0)) {
          result[field] = value;
        }
      case 'boolean?':
        if (value is bool) result[field] = value;
      case 'string[]?':
        if (value is List) {
          final tags = [
            for (final tag in value.take(16))
              if (tag is String && tag.trim().isNotEmpty)
                tag.takeTextBounded(64),
          ];
          if (tags.isNotEmpty) result[field] = tags;
        }
      case 'LuaImageRef?':
        if (media) {
          if (_imageRef(value) case final image?) result[field] = image;
        }
      case 'LuaImageRef[]?':
        if (media && value is List) {
          final refs = [
            for (final item in value.take(luaMediaLimits['maxContentImages']!))
              ?_imageRef(item),
          ];
          if (refs.isNotEmpty) result[field] = refs;
        }
      case 'LuaContentAuthor?' || 'LuaContentReference?' || 'LuaContentStats?':
        if (value is Map) {
          final nested = _projectObject(
            value,
            luaFields[schema[field]!.replaceFirst('?', '')]!,
            const [],
            media,
          );
          if (nested.isNotEmpty) result[field] = nested;
        }
    }
  }
  return result;
}

final _imageHandle = RegExp(r'^[a-f0-9]{32}$');
Map<String, Object?>? _imageRef(Object? value) {
  if (value is! Map) return null;
  final id = value['id'], kind = value['kind'];
  if (id is! String ||
      !_imageHandle.hasMatch(id) ||
      !const {'avatar', 'cover', 'image'}.contains(kind)) {
    return null;
  }
  return {'id': id, 'kind': kind};
}

extension on String {
  String takeTextBounded(int max) =>
      length <= max ? this : String.fromCharCodes(runes.take(max));
}

Map<String, Object?> projectLuaContentItem(
  Map data,
  String source,
  List<String> fields, {
  Iterable<String> permissions = const [],
}) {
  final row = _projectObject(
    data,
    luaContentItemFields,
    fields,
    permissions.contains('media.read'),
  )..['source'] = source;
  // Do not allow a future adapter to mix viewing or collection data into
  // public video subscriptions, even if it reuses a history model.
  if (source != 'history') row.remove('viewedAt');
  if (source != 'history' && source != 'watchLater') row.remove('progress');
  if (source != 'favorites') row.remove('favoritedAt');
  return row;
}

/// The only content projection entry point for a script invocation.
/// Guard the source again even when an adapter has preselected subscribers.
bool projectLuaContent(
  Map<String, Object?> ctx,
  Map<String, Object?> data, {
  required List<String> sources,
  required List<String> types,
  required List<String> fields,
  required List<String> permissions,
}) {
  final source = data['source'];
  final raw = data['items'];
  final offset = data['offset'];
  final total = data['total'];
  if (source is! String ||
      !sources.contains(source) ||
      !permissions.contains('content.read') ||
      !permissions.contains(luaContentSources[source]) ||
      raw is! List ||
      raw.isEmpty ||
      raw.length > luaContentBatchSize(source) ||
      offset is! int ||
      total is! int ||
      offset < 0 ||
      total > luaLimits['contentPage']! ||
      offset + raw.length > total) {
    return false;
  }
  final output = <Map<String, Object?>>[];
  for (final item in raw) {
    if (item is! Map ||
        !luaContentTypes[source]!.contains(item['type']) ||
        types.isNotEmpty && !types.contains(item['type'])) {
      return false;
    }
    output.add(
      projectLuaContentItem(item, source, fields, permissions: permissions),
    );
  }
  final actions = luaContentActions[source]!;
  ctx.addAll({
    'version': luaContentVersion,
    'items': output,
    'source': source,
    'offset': offset,
    'total': total,
    'canSort': actions.contains('score') && data['canSort'] == true,
    'canBadge': actions.contains('badge') && data['canBadge'] == true,
  });
  return true;
}

int luaContentBatchSize(String source) =>
    luaLimits[source == 'danmaku' || source == 'subtitle'
        ? 'contentMediaBatch'
        : 'contentBatch']!;

/// Host dispatch preflights against the same limits as the wire codecs.
/// Bound counting to the physical wire limit, including runtime state.
bool luaContentFits(String source, Map<String, Object?> ctx) {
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
                  'handler': 'content',
                  'input': ctx,
                }),
              )
              .length <=
          luaLimits['inputBytes']!;
}

typedef LuaContentDecision = ({bool keep, num score, String? badge});

/// Shared with the offline inspector. Never misalign a malformed mask with
/// another row. An invalid decision rejects the batch as one unit.
List<LuaContentDecision> validateLuaContentOutput(
  Object? result, {
  required int count,
  required bool canSort,
  required bool canBadge,
}) {
  if (result is! List || result.length != count) {
    throw const FormatException('content 必须逐项返回等长列表');
  }
  return [
    for (final item in result) _contentDecision(item, canSort, canBadge),
  ];
}

LuaContentDecision _contentDecision(Object? item, bool canSort, bool canBadge) {
  if (item is bool) return (keep: item, score: 0, badge: null);
  // Both native implementations can return an empty Lua table as [].
  if (item is List && item.isEmpty) return (keep: true, score: 0, badge: null);
  if (item is! Map ||
      item.keys.any((k) => !luaFields['LuaContentDecision']!.containsKey(k))) {
    throw const FormatException('content 只能返回布尔值或 keep/score/badge 表');
  }
  final keep = item.containsKey('keep') ? item['keep'] : true;
  final score = item.containsKey('score') ? item['score'] : 0;
  final badge = item['badge'];
  if (keep is! bool ||
      score is! num ||
      !score.isFinite ||
      score.abs() > luaLimits['contentMaxScore']! ||
      !canSort && item.containsKey('score') ||
      item.containsKey('badge') &&
          (!canBadge ||
              badge is! String ||
              _control.hasMatch(badge) ||
              badge.runes.length > luaLimits['contentBadgeRunes']!)) {
    throw const FormatException('content 返回值越界或当前来源不支持该动作');
  }
  return (keep: keep, score: score, badge: (badge as String?)?.trim());
}
