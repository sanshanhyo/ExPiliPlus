import 'package:yuri/services/lua/lua_operation.dart';

/// Stable public identifiers. The values never cross the script boundary.
const luaDestinations = {
  'search': '/search',
  'popular': '/hot',
  'favorites': '/fav',
  'history': '/history',
  'watchLater': '/later',
  'downloads': '/download',
  'subscriptions': '/subscription',
  'settings': '/setting',
  'dynamics': '/dynamics',
};

const luaCommandPermissionLabels = {
  'ui.navigate': '通过点击打开指定的 Yuri 页面',
  'ui.notify': '显示署名的应用内通知',
  'page.observe': '观察页面类型变化，不含页面参数',
};

const _theme = {
  'dark': 'boolean',
  'primary': 'string',
  'surface': 'string',
  'onSurface': 'string',
  'secondary': 'string',
};
const _window = {
  'width': 'integer',
  'height': 'integer',
  'landscape': 'boolean',
  'reduceMotion': 'boolean',
};
const _session = {'session': 'string'};
const _position = {
  ..._session,
  'positionMs': 'integer',
  'durationMs': 'integer',
  'playing': 'boolean',
  'speed': 'number',
  'fullscreen': 'boolean',
};
const _video = ['video.read'];
const _player = ['video.read', 'player.control'];
const _page = ['page.observe'];
const _route = {'page': 'string'};

const luaCommandOperations = <String, LuaOperation>{
  'theme.snapshot': LuaOperation('当前主题颜色 #RRGGBB', resultFields: _theme),
  'window.snapshot': LuaOperation('窗口逻辑像素和减少动态偏好', resultFields: _window),
  'ui.open': LuaOperation(
    '打开 search/popular/favorites/history/watchLater/downloads/subscriptions/settings/dynamics，不接受地址或参数',
    permissions: ['ui.navigate'],
    args: {'page': 'string'},
    result: 'boolean',
    interactive: true,
  ),
  'ui.notify': LuaOperation(
    '显示带插件名的短消息，至多 120 字符',
    permissions: ['ui.notify'],
    args: {'text': 'string'},
    result: 'boolean',
    interactive: true,
  ),
  'player.snapshot': LuaOperation(
    '当前在线点播快照。换源后原 session 失效',
    permissions: _video,
    resultFields: {
      ..._position,
      'title': 'string',
      'width': 'integer?',
      'height': 'integer?',
      'bufferedMs': 'integer',
      'buffering': 'boolean',
      'loopStartMs': 'integer?',
      'loopEndMs': 'integer?',
    },
  ),
  'player.media': LuaOperation(
    '当前点播技术参数，session 可省略。仅经 media.local 授权才能查询正在播放的本地 UGC。volume 是输出增益设置，不是信号电平。frameCandidate / audioCandidate 表示来源及权限允许尝试，解码仍取决于设备。',
    permissions: _video,
    args: {'session': 'string?'},
    resultFields: {
      ..._session,
      'positionMs': 'integer',
      'durationMs': 'integer',
      'width': 'integer?',
      'height': 'integer?',
      'rotation': 'integer?',
      'fps': 'number?',
      'videoCodec': 'string?',
      'audioCodec': 'string?',
      'videoBitrate': 'integer?',
      'audioBitrate': 'integer?',
      'pixelFormat': 'string?',
      'primaries': 'string?',
      'transfer': 'string?',
      'sampleRate': 'integer?',
      'channels': 'integer?',
      'audioFormat': 'string?',
      'volume': 'number?',
      'muted': 'boolean?',
      'audioTracks': 'integer',
      'videoTracks': 'integer',
      'subtitleTracks': 'integer',
      'frameCandidate': 'boolean',
      'audioCandidate': 'boolean',
    },
  ),
  'player.frame': LuaOperation(
    '点击提取当前普通 UGC 的 32×32 视频帧，不截界面。返回可用于 media.pixels 的临时图片摘要，失败或正在切换时不可用。每秒至多一次。本地视频另需 media.local。',
    permissions: ['video.read', 'media.frame', 'media.read', 'media.analyze'],
    interactive: true,
    args: _session,
    result: 'LuaImageAnalysis',
  ),
  'player.audio': LuaOperation(
    '点击分析当前普通 UGC 播放位置起本机已下载的约 500ms 音轨（16kHz 单声道），不接触麦克风、不中断主播放、不额外联网。无下载副本或不支持 PCM 时 available=false。仅返回 media.waveform 同格式特征，每 2 秒至多一次。',
    permissions: ['video.read', 'media.audio', 'media.local'],
    interactive: true,
    args: _session,
    result: 'LuaAudioAnalysis',
  ),
  'player.play': LuaOperation(
    '继续播放',
    permissions: _player,
    args: _session,
    result: 'boolean',
    interactive: true,
  ),
  'player.pause': LuaOperation(
    '暂停播放',
    permissions: _player,
    args: _session,
    result: 'boolean',
    interactive: true,
  ),
  'player.speed': LuaOperation(
    '切换倍速 0.25–4',
    permissions: _player,
    args: {..._session, 'speed': 'number'},
    result: 'boolean',
    interactive: true,
  ),
  'player.seek': LuaOperation(
    '跳到指定毫秒位置',
    permissions: _player,
    args: {..._session, 'positionMs': 'integer'},
    result: 'boolean',
    interactive: true,
  ),
  'player.loop': LuaOperation(
    '设定区间，最短 1000 毫秒。省略起止可清除本插件的循环',
    permissions: _player,
    args: {..._session, 'startMs': 'integer?', 'endMs': 'integer?'},
    result: 'boolean',
    interactive: true,
  ),
};

const luaHostEvents = <String, LuaOperation>{
  'app.ready': LuaOperation('应用就绪'),
  'app.pause': LuaOperation('应用进入后台'),
  'app.resume': LuaOperation('应用回到前台'),
  'account.changed': LuaOperation('账号切换，不含账号身份'),
  'theme.changed': LuaOperation('主题颜色变化', args: _theme),
  'window.changed': LuaOperation('窗口尺寸或动态偏好变化', args: _window),
  'page.open': LuaOperation('打开公开页面类型', args: _route, permissions: _page),
  'page.close': LuaOperation('关闭公开页面类型', args: _route, permissions: _page),
  'player.open': LuaOperation('在线点播打开', args: _position, permissions: _video),
  'player.play': LuaOperation('继续播放', args: _position, permissions: _video),
  'player.pause': LuaOperation('暂停播放', args: _position, permissions: _video),
  'player.completed': LuaOperation(
    '播放完成',
    args: _position,
    permissions: _video,
  ),
  'player.seek': LuaOperation('跳转完成', args: _position, permissions: _video),
  'player.speedChanged': LuaOperation(
    '稳定倍速变化',
    args: _position,
    permissions: _video,
  ),
  'player.fullscreenChanged': LuaOperation(
    '全屏状态变化',
    args: _position,
    permissions: _video,
  ),
};
