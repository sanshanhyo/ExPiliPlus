import 'package:yuri_runtime/lua_storage_contract.dart';
import 'package:yuri_runtime/lua_operation.dart';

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
  'fileBytes': 65536,
  ...luaStorageLimits,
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
  ...luaStorageOperations,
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
