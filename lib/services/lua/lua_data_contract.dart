import 'package:yuri/services/lua/lua_operation.dart';

const luaDataPermissionLabels = <String, String>{
  'data.search': '向哔哩哔哩提交你确认的搜索词',
  'profile.read': '按公开 UID 读取用户昵称、等级和头像引用',
  'data.read': '主动查询已授权来源的数据',
  'storage.write': '读写当前账号下此脚本的独立数据库与缓存',
  'file.choose': '读取你选择的文本文件',
  'file.export': '导出文本到你选择的位置',
};

/// Each query requires data.read AND the source-specific grant.
const luaDataSources = <String, String>{
  'popular': 'video.read',
  'space': 'video.read',
  'profile': 'profile.read',
  'video': 'video.read',
  'rank': 'video.read',
  'history': 'history.read',
  'following': 'following.read',
  'favorites': 'favorites.read',
  'favoriteVideos': 'favorites.read',
  'watchLater': 'watchLater.read',
};
const luaDataLimits = <String, int>{
  'pageSize': 20,
  'maxPages': 50,
  'batchQueries': 3,
  'networkPerMinute': 20,
  'rows': 256,
  'criteria': 8,
  'fileBytes': 65536,
  'storageBytes': 1048576,
  'cacheBytes': 262144,
  'recordBytes': 16384,
  'records': 2048,
  'collections': 64,
  'indexes': 16,
  'indexedBytes': 512,
  'transactionSteps': 32,
  'mutationRows': 256,
  'maxTtlSeconds': 604800,
};
const _pageArgs = {
  'source': 'popular|rank|video|profile|space|history|following|favorites|favoriteVideos|watchLater',
  'mid': 'string? required for space/profile, positive decimal ID',
  'bvid': 'string? required for video, BV + 10 alphanumeric',
  'page': 'integer? 1..50; history must follow previous page',
  'folder': 'integer? 1-based folder index returned by favorites',
  'fields':
      'string[]? LuaContentItem fields; folder rows have folder,title,count',
};
const _transformArgs = {
  'where': 'array? {field,op:eq|ne|gt|gte|lt|lte|contains|in|exists|prefix,value}[] AND',
  'any': 'array? OR predicates, ANDed with where',
  'having': 'array? AND predicates after groupBy or metrics',
  'sort': 'string|string[]? ordered paths, prefix - for descending (max 8)',
  'offset': 'integer? zero-based',
  'limit': 'integer? 1..256',
  'select': 'string[]? dot paths',
  'groupBy': 'string? dot path',
  'metrics': 'array? {name,op:count|sum|avg|min|max,field?}[]',
};
const _collectionArgs = {'collection': 'string? default=main'};
const _keyArgs = {..._collectionArgs, 'key': 'string'};
const _changeArgs = {
  ..._collectionArgs,
  'where': 'array? at least one AND or OR predicate required',
  'any': 'array? OR predicates, ANDed with where',
  'expect': 'integer? matched count guard, mismatch rolls back',
};
const _storePermissions = ['storage.write'];
const luaDataOperations = <String, LuaOperation>{
  'object.types': LuaOperation(
    '枚举公开对象名称；按名称读取属性、关联、方法、事件和权限',
    args: {'name': 'string? public type name'},
    result: 'string[] | LuaObjectDescriptor',
  ),
  'object.resolve': LuaOperation(
    '按公开对象引用解析对象或关系，仍逐项检查目标来源权限',
    permissions: ['data.read'],
    args: {
      'ref': 'LuaObjectRef {type:Video|User|Folder,id:string}; BV / public UID / decimal index issued by favorites',
      'relation': 'string? Video: author/owner/stats/cover; User: videos/avatar; Folder: videos only',
      'page': 'integer? only videos relation 1..50',
      'fields': 'string[]? constrain returned content fields',
    },
    result: '{type,items,nextPage?}',
  ),
  'data.search': LuaOperation(
    '用户确认后搜索视频',
    permissions: ['data.read', 'video.read', 'data.search'],
    interactive: true,
    args: {
      'keyword': 'string 1..80',
      'page': 'integer? 1..50',
      'fields': 'string[]? LuaContentItem fields',
    },
    result: '{cancelled?,source?,page?,items?,nextPage?}',
  ),
  'data.query': LuaOperation(
    '按来源权限查询一页（20 项）',
    permissions: ['data.read'],
    args: _pageArgs,
    result: '{source,page,items,nextPage?}',
  ),
  'data.batch': LuaOperation(
    '一次查询最多三个已授权来源',
    permissions: ['data.read'],
    args: {'queries': 'data.query.args[]'},
    result: 'data.query.result[]',
  ),
  'data.analyze': LuaOperation(
    '内存左关联、筛选、分组统计、稳定排序与分页',
    args: {
      'items': 'table[] max 256',
      'join': '{items,left,right,as?}? first match',
      ..._transformArgs,
    },
    result: '{total,items,nextOffset?}',
  ),
  'storage.get': LuaOperation(
    '读取记录',
    permissions: _storePermissions,
    args: _keyArgs,
    result: '{found,value?}',
  ),
  'storage.put': LuaOperation(
    '写入独立数据库',
    permissions: _storePermissions,
    args: {..._keyArgs, 'value': 'json'},
    result: '{revision,count,bytes,affected}',
  ),
  'storage.remove': LuaOperation(
    '删除记录',
    permissions: _storePermissions,
    args: _keyArgs,
    result: '{revision,count,bytes,affected}',
  ),
  'storage.clear': LuaOperation(
    '清空指定集合',
    permissions: _storePermissions,
    args: _collectionArgs,
    result: '{revision,count,bytes,affected}',
  ),
  'storage.query': LuaOperation(
    '在记录 {key,value} 上查询或统计',
    permissions: _storePermissions,
    args: {
      ..._collectionArgs,
      ..._transformArgs,
      'join': '{collection,left,right,as?}? hash left join, first match',
      'explain': 'boolean? include chosen index and candidate count',
    },
    result: '{total,items,nextOffset?,plan?}',
  ),
  'storage.collections': LuaOperation(
    '列出非空或已建索引的集合和版本，不含数据',
    permissions: _storePermissions,
    result:
        '{revision,collections:[{collection,count,indexes:[{field,unique}]}]}',
  ),
  'storage.index': LuaOperation(
    '建立相等查询索引，缺失值跳过，非标量或超长值被拒绝；唯一索引拒绝重复',
    permissions: _storePermissions,
    args: {
      ..._collectionArgs,
      'field': 'string value.* dot path',
      'unique': 'boolean? default false',
    },
    result: '{revision,count,bytes,affected}',
  ),
  'storage.dropIndex': LuaOperation(
    '删除索引，保留记录',
    permissions: _storePermissions,
    args: {..._collectionArgs, 'field': 'string value.* dot path'},
    result: '{revision,count,bytes,affected}',
  ),
  'storage.insert': LuaOperation(
    '仅新建记录，键已存在时不写入',
    permissions: _storePermissions,
    args: {..._keyArgs, 'value': 'json'},
    result: '{revision,count,bytes,affected}',
  ),
  'storage.update': LuaOperation(
    '按条件浅合并对象字段，单次最多 256 个匹配项，不允许无条件修改',
    permissions: _storePermissions,
    args: {
      ..._changeArgs,
      'patch': 'table nonempty fields to merge into value',
    },
    result: '{revision,count,bytes,affected}',
  ),
  'storage.delete': LuaOperation(
    '按条件删除，单次最多 256 个匹配项，不允许无条件删除',
    permissions: _storePermissions,
    args: _changeArgs,
    result: '{revision,count,bytes,affected}',
  ),
  'storage.transaction': LuaOperation(
    '单个脚本数据库原子事务，检查失败或超额时全部回滚；提交时校验唯一索引',
    permissions: _storePermissions,
    args: {
      'revision': 'integer? require current database revision',
      'steps': 'array 1..32 of {op, ...args}; op=put|insert|remove|clear|index|dropIndex|update|delete|assert; assert requires expect and optional where/any, no mutations',
    },
    result: '{revision,count,bytes,affected,changes:integer[]}',
  ),
  'cache.get': LuaOperation(
    '读取未过期缓存',
    permissions: _storePermissions,
    args: _keyArgs,
    result: '{found,value?}',
  ),
  'cache.put': LuaOperation(
    '写入带有效期缓存',
    permissions: _storePermissions,
    args: {
      ..._keyArgs,
      'value': 'json',
      'ttl': 'integer? seconds 1..604800 default=3600',
    },
    result: '{count,bytes}',
  ),
  'cache.remove': LuaOperation(
    '删除缓存',
    permissions: _storePermissions,
    args: _keyArgs,
    result: '{count,bytes}',
  ),
  'cache.clear': LuaOperation(
    '清空指定缓存集合',
    permissions: _storePermissions,
    args: _collectionArgs,
    result: '{count,bytes}',
  ),
  'file.open': LuaOperation(
    '用户选择 UTF-8 文本，最多 64 KiB',
    permissions: ['file.choose'],
    interactive: true,
    result: '{cancelled,text?}',
  ),
  'file.save': LuaOperation(
    '用户选择 UTF-8 文本保存位置，最多 64 KiB',
    permissions: ['file.export'],
    interactive: true,
    args: {'text': 'string', 'format': 'txt|json|md|csv? default txt'},
    result: '{cancelled}',
  ),
};
