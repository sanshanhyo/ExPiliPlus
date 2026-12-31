// Bundled sources are text, so a user can inspect, export or fork each one.
// The manifest is shared with the host to avoid running Lua at app startup.
import 'dart:convert';

const String luaTemplate = r"""
return {
  id = 'my_widget',
  name = '我的组件',
  api = 1,
  version = '1.0',
  permissions = {},
  hooks = {'widget', 'page', 'action'},
  options = {
    { key = 'greeting', type = 'text', label = '标题', value = '你好，Yuri' }
  },

  widget = function(ctx)
    return { type = 'row', children = {
      { type = 'title', text = ctx.options.greeting },
      { type = 'button', text = '打开', action = 'open' }
    }}
  end,

  page = function(ctx)
    return { type = 'column', children = {
      { type = 'title', text = ctx.options.greeting },
      { type = 'metric', text = tostring(ctx.state.n or 0) },
      { type = 'button', text = '+1', action = 'add' }
    }}
  end,

  action = function(ctx)
    return { state = { n = (ctx.state.n or 0) + 1 } }
  end
}
""";

class LuaExample {
  const LuaExample(
    this.id,
    this.name,
    this.description,
    this.hooks,
    this.body, {
    this.options = const [],
    this.permissions = const [],
  });
  final String id;
  final String name;
  final String description;
  final List<String> hooks;
  final List<Map<String, Object>> options;
  final List<String> permissions;
  final String body;

  Map<String, Object> get manifest => {
    'id': id,
    'name': name,
    'api': 1,
    'version': '1.0',
    'description': description,
    'permissions': permissions,
    'hooks': hooks,
    'options': options,
  };

  static String _literal(Object value) => switch (value) {
    List items => "{${items.cast<Object>().map(_literal).join(', ')}}",
    Map<String, Object> map =>
      "{ ${map.entries.map((e) => '${e.key} = ${_literal(e.value)}').join(', ')} }",
    _ => jsonEncode(value),
  };

  String get source =>
      '''
return {
  id = '$id',
  name = '$name',
  api = 1,
  version = '1.0',
  description = ${_literal(description)},
  permissions = ${_literal(permissions)},
  hooks = ${_literal(hooks)},
  options = ${_literal(options)},
$body}
''';
}

const luaExamples = [
  LuaExample(
    'yuri.dice',
    '双骰探险',
    '掷出一对骰子，见好就收。',
    ['page', 'widget', 'action'],
    r'''  widget = function(ctx)
    local s = ctx.state
    return {type = 'row', children = {
      {type = 'title', text = '双骰探险'},
      {type = 'badge', text = '最佳 ' .. (s.best or 0)},
      {type = 'button', text = '出发', action = 'open'}
    }}
  end,
  page = function(ctx)
    local s = ctx.state
    local score = s.score or 0
    return {type = 'column', children = {
      {type = 'badge', text = '第 ' .. ((s.round or 0) + 1) .. ' 局      最佳 ' .. (s.best or 0)},
      {type = 'dice', left = s.a or 2, right = s.b or 5},
      {type = 'metric', text = score .. ' 分'},
      {type = 'text', text = s.note or '双数相同得双倍，单个 1 会让本局归零。'},
      {type = 'row', children = {
        {type = 'button', text = '掷双骰', action = 'roll'},
        {type = 'button', text = '收下分数', action = 'bank'}
      }},
      {type = 'text', text = '累计 ' .. (s.total or 0) .. ' 分'},
      {type = 'link', text = '重新开始', action = 'reset'}
    }}
  end,
  action = function(ctx)
    local s = ctx.state
    local score = s.score or 0
    if ctx.action == 'reset' then return {state = {}} end
    if ctx.action == 'bank' then
      if score == 0 then return {state = s} end
      s.best = math.max(s.best or 0, score)
      s.total = (s.total or 0) + score
      s.score, s.round = 0, (s.round or 0) + 1
      s.note = '收下了 ' .. score .. ' 分！'
    elseif ctx.action == 'roll' then
      local a, b = math.random(6), math.random(6)
      s.a, s.b = a, b
      if a == b then
        s.score, s.note = score + 2 * (a+b), '双倍奖励！'
      elseif a == 1 or b == 1 then
        s.score, s.round = 0, (s.round or 0) + 1
        s.note = '踩到了 1，重整行囊再出发。'
      else
        s.score, s.note = score + a+b, '再来一次，还是见好就收？'
      end
    end
    return {state = s}
  end
''',
  ),
  LuaExample(
    'yuri.cinema',
    '今晚看什么',
    '从六种放映主题里抽一张电影票。',
    ['widget', 'page', 'action'],
    r'''  widget = function(ctx)
    return {type = 'row', children = {
      {type = 'title', text = '今晚看什么'},
      {type = 'badge', text = ctx.state.pick or '待开票'},
      {type = 'button', text = '取票', action = 'open'}
    }}
  end,
  page = function(ctx)
    local s = ctx.state
    return {type = 'column', children = {
      {type = 'badge', text = ctx.options.theatre},
      {type = 'metric', text = s.pick or '今晚看什么'},
      {type = 'text', text = s.idea or '一场给自己的小型放映会'},
      {type = 'divider'},
      {type = 'title', text = s.seat or '自由入座'},
      {type = 'button', text = s.pick and '再抽一张' or '抽一张票', action = 'pick'}
    }}
  end,
  action = function(ctx)
    local choices = {
      {'去看海', '找一段没有旁白的海岛旅行。'},
      {'午夜厨房', '找一家打烊后还在做饭的小店。'},
      {'星际来信', '看看探测器拍下的另一颗星球。'},
      {'黑胶之夜', '听一场从来没听过的现场演出。'},
      {'城市漫游', '搭上异国清晨的第一班电车。'},
      {'幕后放映', '看看喜欢的动画是怎样画出来的。'}
    }
    local n = math.random(#choices)
    if n == ctx.state.last then n = n % #choices + 1 end
    local seat = string.format('%02d 排    %02d 座', math.random(12), math.random(18))
    return {state = {pick = choices[n][1], idea = choices[n][2], seat = seat, last = n}}
  end
''',
    options: [
      {'key': 'theatre', 'label': '影院名称', 'type': 'text', 'value': 'Yuri 私人影院'},
    ],
  ),
  LuaExample(
    'yuri.time',
    '倍速小算盘',
    '在视频卡片上显示倍速观看所需时间。',
    ['card'],
    r'''  card = function(ctx)
    local badges = {}
    for i,v in ipairs(ctx.videos) do
      local minutes = math.ceil(v.duration / ctx.options.speed / 60)
      badges[i] = minutes > 0 and (ctx.options.speed .. '× 约' .. minutes .. '分钟') or ''
    end
    return badges
  end
''',
    options: [
      {
        'key': 'speed',
        'type': 'number',
        'label': '计算倍速',
        'value': 1.5,
        'min': 1,
        'max': 3,
        'step': 0.25,
      },
    ],
    permissions: ['video.read'],
  ),
  LuaExample(
    'yuri.longread',
    '长片放映室',
    '推荐页只保留达到指定时长的视频。',
    ['filter'],
    r'''  filter = function(ctx)
    local keep = {}
    for i,v in ipairs(ctx.videos) do
      keep[i] = v.duration <= 0 or v.duration >= ctx.options.minutes * 60
    end
    return keep
  end
''',
    options: [
      {
        'key': 'minutes',
        'type': 'number',
        'label': '最短分钟数',
        'value': 10,
        'min': 1,
        'max': 60,
        'step': 1,
      },
    ],
    permissions: ['video.read'],
  ),
  LuaExample(
    'yuri.replay',
    '刚才说啥',
    '用一个播放器按钮回到刚才那句话。',
    ['button'],
    r'''  button = function(ctx)
    local seconds = ctx.options.seconds
    return {seek = math.max(ctx.position - seconds, 0),
            toast = '回看 ' .. seconds .. ' 秒'}
  end
''',
    options: [
      {
        'key': 'seconds',
        'type': 'number',
        'label': '回看秒数',
        'value': 15,
        'min': 5,
        'max': 90,
        'step': 5,
      },
    ],
    permissions: ['video.read', 'player.control'],
  ),
  LuaExample(
    'yuri.study',
    '上课铃',
    '标题包含指定关键词时自动切换到学习倍速。',
    ['player'],
    r'''  player = function(ctx)
    if ctx.event ~= 'open' then return {} end
    local keyword = ctx.options.keyword
    if #keyword > 0 and string.find(ctx.title, keyword, 1, true) then
      return {speed = ctx.options.speed, toast = '学习模式 ' .. ctx.options.speed .. '×'}
    end
    return {}
  end
''',
    options: [
      {'key': 'keyword', 'type': 'text', 'label': '标题关键词', 'value': '教程'},
      {
        'key': 'speed',
        'type': 'number',
        'label': '学习倍速',
        'value': 1.5,
        'min': 1,
        'max': 3,
        'step': 0.25,
      },
    ],
    permissions: ['video.read', 'player.control'],
  ),
];
