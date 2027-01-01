part of 'lua_contract.dart';

/// Public schemas only. No Dart reflection, unfiltered transport model, or
/// references to controllers ever reach the script. The SDK reads this table.
const luaObjectFields = <String, Map<String, String>>{
  'LuaObjectRef': {'type': 'string', 'id': 'string'},
  'LuaObjectDescriptor': {
    'name': 'string',
    'kind': 'string',
    'schema': 'string',
    'resolve': 'table?',
    'fields': 'table',
    'relations': 'table',
    'methods': 'string[]',
    'events': 'string[]',
    'permissions': 'string[]',
    'grants': 'table',
    'sources': 'table',
  },
  'LuaFolder': {'folder': 'integer', 'title': 'string', 'count': 'integer'},
  'LuaRecord': {'key': 'string', 'value': 'any'},
  'LuaApplication': {
    'api': 'integer',
    'platform': 'string',
    'version': 'integer',
    'runtimeVersion': 'string',
    'sdkVersion': 'string',
    'nativeAbi': 'integer',
    'luaVersion': 'string',
  },
  'LuaPage': {'page': 'string'},
};

/// Each relation is an explicit public object reference or a field already
/// present in a projected value. resolve never accepts a generic URI or path.
const luaObjectResolvers = <String, Map<String, String>>{
  'Video': {
    'self': 'video',
    'author': 'video',
    'owner': 'video',
    'stats': 'video',
    'cover': 'video',
  },
  'User': {'self': 'profile', 'avatar': 'profile', 'videos': 'space'},
  'Folder': {'videos': 'favoriteVideos'},
};

typedef _PublicType = ({
  String schema,
  List<String> sources,
  List<String> methods,
  List<String> events,
});
const _content = <String>['data.analyze'];
const _objectSpecs = <String, _PublicType>{
  'Application': (
    schema: 'LuaApplication',
    sources: [],
    methods: ['host.', 'object.types', 'task.'],
    events: ['app.', 'account.', 'task.'],
  ),
  'Window': (
    schema: 'window.snapshot',
    sources: [],
    methods: ['window.'],
    events: ['window.'],
  ),
  'Theme': (
    schema: 'theme.snapshot',
    sources: [],
    methods: ['theme.'],
    events: ['theme.'],
  ),
  'Page': (schema: 'LuaPage', sources: [], methods: ['ui.'], events: ['page.']),
  'Player': (
    schema: 'player.snapshot',
    sources: [],
    methods: ['player.'],
    events: ['player.'],
  ),
  'Image': (
    schema: 'LuaImageRef',
    sources: [],
    methods: ['media.'],
    events: [],
  ),
  'Video': (
    schema: 'LuaContentItem',
    sources: ['video'],
    methods: [
      'object.resolve',
      'data.query',
      'data.batch',
      'data.search',
      'data.analyze',
    ],
    events: ['player.'],
  ),
  'User': (
    schema: 'LuaContentAuthor',
    sources: ['profile', 'space'],
    methods: ['object.resolve', 'data.query', 'data.batch'],
    events: [],
  ),
  'Folder': (
    schema: 'LuaFolder',
    sources: ['favorites', 'favoriteVideos'],
    methods: ['object.resolve', 'data.query', 'data.batch'],
    events: [],
  ),
  'Record': (
    schema: 'LuaRecord',
    sources: [],
    methods: ['storage.', 'cache.'],
    events: [],
  ),
  'Comment': (
    schema: 'LuaContentItem',
    sources: [],
    methods: _content,
    events: [],
  ),
  'Danmaku': (
    schema: 'LuaContentItem',
    sources: [],
    methods: _content,
    events: [],
  ),
  'Subtitle': (
    schema: 'LuaContentItem',
    sources: [],
    methods: _content,
    events: [],
  ),
  'Dynamic': (
    schema: 'LuaContentItem',
    sources: [],
    methods: _content,
    events: [],
  ),
  'Live': (
    schema: 'LuaContentItem',
    sources: [],
    methods: _content,
    events: [],
  ),
  'Article': (
    schema: 'LuaContentItem',
    sources: [],
    methods: _content,
    events: [],
  ),
};
const _typeAliases = {
  'LuaContentAuthor': 'User',
  'LuaImageRef': 'Image',
  'LuaContentStats': 'LuaContentStats',
  'LuaContentReference': 'LuaContentReference',
};
const _refKeys = {'Video': 'bvid', 'User': 'id', 'Folder': 'folder'};

List<String> get luaObjectTypes => [..._objectSpecs.keys, ...luaFields.keys];

Map<String, Object?> get luaObjectCatalog => {
  for (final key in luaObjectTypes) key: describeLuaObject(key),
};

Map<String, Object?>? describeLuaObject(String name) {
  final spec = _objectSpecs[name];
  final schema = spec?.schema ?? name;
  final fields =
      luaFields[schema] ??
      (spec == null ? null : luaOperations[schema]?.resultFields);
  if (fields == null) return null;
  bool matches(String k, List<String> patterns) =>
      patterns.any((p) => p.endsWith('.') ? k.startsWith(p) : p == k);
  final methods = [
    for (final k in luaOperations.keys)
      if (spec != null && matches(k, spec.methods)) k,
  ];
  final events = [
    for (final k in luaEvents.keys)
      if (spec != null && matches(k, spec.events)) k,
  ];
  final content = <String, String>{
    for (final e in luaContentTypes.entries)
      if (e.value.contains(name.toLowerCase()) ||
          name == 'User' && e.value.contains('uploader'))
        e.key: luaContentSources[e.key]!,
  };
  final grants = {
    for (final k in methods) k: luaOperations[k]!.permissions,
    for (final k in events) 'event.$k': luaEvents[k]!.permissions,
    for (final k in spec?.sources ?? const <String>[])
      'data.$k': ['data.read', luaDataSources[k]!],
    for (final e in content.entries)
      'content.${e.key}': ['content.read', e.value],
    if (name == 'Video')
      'resolve.cover': ['data.read', 'video.read', 'media.read'],
    if (name == 'User')
      'resolve.avatar': ['data.read', 'profile.read', 'media.read'],
  };
  return {
    'kind': 'object',
    'name': name,
    'schema': schema,
    'fields': fields,
    'relations': {
      for (final e in fields.entries)
        if (_typeAliases[e.value.replaceAll('?', '').replaceAll('[]', '')]
            case final String target)
          e.key: {'type': target, 'many': e.value.contains('[]')},
      if (name == 'User' || name == 'Folder')
        'videos': {'type': 'Video', 'many': true},
    },
    'methods': methods,
    'events': events,
    'permissions': grants.values.expand((v) => v).toSet().toList()..sort(),
    'grants': grants,
    'sources': content,
    if (luaObjectResolvers.containsKey(name))
      'resolve': {
        'idField': _refKeys[name],
        'relations': luaObjectResolvers[name],
      },
  };
}
