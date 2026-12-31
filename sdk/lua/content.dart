import 'package:yuri/services/lua/lua_contract.dart';

const _video =
    'id bvid cid title author owner cover author.avatar publishedAt duration stats.views stats.likes stats.danmaku';
const _hot =
    '$_video category rank createdAt stats.favorites stats.coins stats.shares stats.replies';
const _subject = 'owner resourceId resourceType cid bvid resource';
const _reply =
    '$_subject id author author.avatar images text createdAt publishedAt stats.likes stats.replies isPinned rootId parentId parent';
const _entry = 'id author owner title';
const _fields = {
  'recommend': _video,
  'search':
      '$_video tags stats.favorites stats.replies stats.followers stats.videos',
  'popular': _hot,
  'rank': _hot,
  'zone': _hot,
  'space': '$_hot tags',
  'related': '$_video parent',
  'comments': _reply,
  'replies': _reply,
  'danmaku': '$_subject id text createdAt progressMs mode color stats.likes',
  'subtitle': '$_subject text startMs endMs language',
  'dynamics':
      '$_entry cover images author.avatar text category publishedAt isPinned resource parent stats.likes stats.shares stats.comments',
  'live': '$_entry cover author.avatar category',
  'history':
      '$_entry cover images duration progress bvid cid viewedAt category',
  'favorites':
      '$_entry cover author.avatar duration bvid cid favoritedAt publishedAt stats.views stats.danmaku',
  'watchLater':
      '$_entry cover author.avatar duration progress publishedAt bvid cid stats.views stats.danmaku',
  'following': '$_entry cover author.avatar category',
};
const _notes = {
  'search': 'uploader 仅有 id、title、author、owner 与粉丝数和投稿数。视频不含搜索词。',
  'space': '普通投稿和合集的字段不同，部分 Arc 返回 tags 和创建时间。',
  'related': 'parent.id 可能是上级视频 BV 号。',
  'comments': 'author 是评论者，owner 是对象作者。parent 依赖当前批次已有的上级评论。',
  'replies': '不保证补齐父评论。排序受当前线程限制。',
  'danmaku': '不传发送者身份。owner 是视频作者。普通弹幕的 time 在此入口名为 progressMs。',
  'subtitle': '无独立作者信息。只做保留判断，改写文本请用 subtitle 回调。',
  'dynamics': '转发的 parent 为原动态。置顶或折叠存在时关闭排序。',
  'history': '支持视频、文章和直播，只有部分记录有进度。',
  'favorites': '仅投递收藏详情中的有效视频。',
  'following': '用户项通常只有 id、author、owner。live 仅指授权的关注直播，可有标题和分区。',
};
const units = {
  'createdAt': 'unix_s',
  'publishedAt': 'unix_s',
  'updatedAt': 'unix_s',
  'viewedAt': 'unix_s',
  'favoritedAt': 'unix_s',
  'duration': 's',
  'progress': 's',
  'progressMs': 'ms',
  'startMs': 'ms',
  'endMs': 'ms',
};
Map<String, Object> sourceMatrix() => {
  for (final s in luaContentSources.keys)
    s: {
      'label': luaContentSourceLabels[s]!,
      'permissions': ['content.read', luaContentSources[s]!],
      'accountScoped': luaContentPrivatePermissions.contains(
        luaContentSources[s],
      ),
      'types': luaContentTypes[s]!,
      'actions': luaContentActions[s]!,
      'batch': luaContentBatchSize(s),
      'optionalFields': _fields[s]!.split(' '),
      if (_notes.containsKey(s)) 'notes': _notes[s],
    },
};
String matrixDoc() {
  final b = StringBuffer('''
## 内容来源矩阵

content 协议版本 $luaContentVersion。所有来源都需要 content.read，表中仅列附加权限。每条都有 source 与 type。可选列是当前适配器可能提供的字段合集，缺值须按 nil 处理。订阅统计时在 contentFields 中填 stats，读取时再访问子字段。动作是上限，实际以 canSort 和 canBadge 为准。

|来源|附加权限|类型|动作|可选字段|
|---|---|---|---|---|''');
  for (final s in luaContentSources.keys) {
    b.writeln(
      '|$s · ${luaContentSourceLabels[s]}|${luaContentSources[s]}|${luaContentTypes[s]!.join(", ")}|${luaContentActions[s]!.join(", ")}|${_fields[s]!.replaceAll(" ", ", ")}|',
    );
  }
  b.writeln();
  for (final e in _notes.entries) {
    b.writeln('- ${e.key}　${e.value}');
  }
  return b.toString();
}
