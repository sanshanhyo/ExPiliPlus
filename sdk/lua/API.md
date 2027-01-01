# Yuri Lua API 1 参考

SDK 1.0.0 · Runtime 1.0.0 · API 1 · 能力协议 1 · Native ABI 1 · Lua 5.5.1

由宿主契约生成。完整语义和调试方法见 [开发指南](GUIDE.md)。问号表示可选。所有入口均为插件返回表上的同名函数，只接收一个 ctx 参数。

### 插件声明

- `resident`  `boolean?`
- `services`  `LuaExternalService[]?`
- `messageTopics`  `string[]?`
- `methods`  `string[]?`
- `events`  `string[]?`
- `contentSources`  `string[]?`
- `contentTypes`  `string[]?`
- `contentFields`  `string[]?`
- `api`  `integer`
- `id`  `string`
- `name`  `string`
- `version`  `string?`
- `description`  `string?`
- `hooks`  `string[]`
- `permissions`  `string[]?`
- `options`  `LuaOption[]?`
- `shortcuts`  `LuaShortcut[]?`
- `interval`  `integer?`
- `storageKiB`  `integer?`

### 权限

- `ui.navigate`  `通过点击打开指定的 Yuri 页面`
- `ui.notify`  `显示署名的应用内通知`
- `page.observe`  `观察页面类型变化，不含页面参数`
- `data.search`  `向哔哩哔哩提交你确认的搜索词`
- `profile.read`  `按公开 UID 读取用户昵称、等级和头像引用`
- `data.read`  `主动查询已授权来源的数据`
- `storage.write`  `读写当前账号下此脚本的独立数据库与缓存`
- `file.choose`  `读取你选择的文本文件`
- `file.export`  `导出文本到你选择的位置`
- `media.frame`  `点击后分析当前普通视频的单帧缩略图`
- `media.audio`  `点击后提取当前视频的本地音轨或所选 WAV 的波形、音量和频谱`
- `media.local`  `读取当前普通视频的本地下载副本及播放参数，不含文件路径`
- `media.read`  `读取已授权内容中的头像、封面与配图标识`
- `media.analyze`  `分析已有缓存图片的颜色、指纹和低分辨率像素`
- `media.fetch`  `仅按已有内容标识加载哔哩哔哩公开图片缩略图`
- `media.pick`  `通过系统选择器读取你选定的参考图片`
- `service.read`  `读取你确认的公开 HTTPS JSON`
- `service.bind`  `在当前会话中绑定指定资源，手动刷新`
- `message.send`  `向你当次选择的脚本转交数据`
- `message.receive`  `接收你从其他脚本手动转交的数据`
- `content.read`  `读取所选来源的内容、作者及时间信息`
- `live.read`  `读取公开直播列表`
- `dynamics.read`  `读取当前账号的动态列表`
- `watchLater.read`  `读取当前账号的稍后再看`
- `video.read`  `读取视频信息`
- `player.control`  `控制播放器`
- `danmaku.read`  `读取弹幕`
- `subtitle.read`  `读取字幕`
- `comment.read`  `读取评论`
- `history.read`  `读取当前账号的观看历史`
- `favorites.read`  `读取当前账号的收藏夹`
- `following.read`  `读取当前账号的关注列表`
- `timer.run`  `定时运行`

## 入口

每项都继承 LuaContext 的 time、state、options。下列权限是最低要求，读取个人资料须额外授权。

### event · 事件

已订阅的事件。检查 event 和 payload，允许同名事件合并。

- 权限　无
- 参数类型　`YuriEventContext`
- `ctx.event`  `string`
- `ctx.payload`  `table`
- 返回　`LuaUpdate`

### result · 宿主响应

宿主请求的响应。读取 origin、input、round、responses、carry，最终返回原入口需要的值。

- 权限　无
- 参数类型　`YuriResultContext`
- `ctx.origin`  `string`
- `ctx.input`  `table`
- `ctx.responses`  `LuaResponse[]`
- `ctx.round`  `integer`
- `ctx.carry`  `table?`
- 返回　`any`

### content · 内容处理

按来源订阅已加载的内容。除 content.read 外必须声明每个来源对应权限，详见内容来源矩阵。

- 权限　content.read
- 参数类型　`YuriContentContext`
- `ctx.version`  `integer`
- `ctx.source`  `string`
- `ctx.items`  `LuaContentItem[]`
- `ctx.offset`  `integer`
- `ctx.total`  `integer`
- `ctx.canSort`  `boolean`
- `ctx.canBadge`  `boolean`
- 返回　`(boolean|LuaContentDecision)[]`

### card · 视频卡片

每批最多 32 条公开视频。每个位置返回一条文字徽章，最多显示 60 个字符。

- 权限　video.read
- 参数类型　`YuriCardContext`
- `ctx.videos`  `LuaVideo[]`
- 返回　`string[]`

### filter · 推荐过滤

每批最多 32 条推荐视频。true 保留，false 隐藏，不改变顺序。

- 权限　video.read
- 参数类型　`YuriFilterContext`
- `ctx.videos`  `LuaVideo[]`
- 返回　`boolean[]`

### player · 播放事件

点播打开或结束时触发，event 取 open 或 end。

- 权限　video.read + player.control
- 参数类型　`YuriPlayerContext`
- `ctx.event`  `string`
- `ctx.title`  `string`
- `ctx.position`  `number`
- `ctx.duration`  `integer`
- `ctx.positionMs`  `integer`
- `ctx.durationMs`  `integer`
- `ctx.session`  `string`
- `ctx.playing`  `boolean`
- `ctx.speed`  `number`
- `ctx.loopStartMs`  `integer?`
- `ctx.loopEndMs`  `integer?`
- 返回　`LuaCommand`

### button · 播放器按钮

播放控件或其快捷键触发，event 为 click。

- 权限　video.read + player.control
- 参数类型　`YuriButtonContext`
- `ctx.event`  `string`
- `ctx.title`  `string`
- `ctx.position`  `number`
- `ctx.duration`  `integer`
- `ctx.positionMs`  `integer`
- `ctx.durationMs`  `integer`
- `ctx.session`  `string`
- `ctx.playing`  `boolean`
- `ctx.speed`  `number`
- `ctx.loopStartMs`  `integer?`
- `ctx.loopEndMs`  `integer?`
- 返回　`LuaCommand`

### widget · 首页组件

首页组件。组件的 open 动作保留给当前插件的 page。

- 权限　无
- 参数类型　`YuriWidgetContext`
- `ctx.library`  `LuaLibrary?`
- 返回　`LuaNode`

### page · 独立页面

独立页面和侧栏入口。返回一棵 UI 树，状态变化时重新构建。

- 权限　无
- 参数类型　`YuriPageContext`
- `ctx.library`  `LuaLibrary?`
- 返回　`LuaNode`

### action · 操作

组件交互或快捷操作。返回完整 state 即可刷新自己的页面与组件。

- 权限　无
- 参数类型　`YuriActionContext`
- `ctx.action`  `string`
- `ctx.input`  `string?`
- `ctx.value`  `string|number|boolean|nil`
- `ctx.x`  `number?`
- `ctx.y`  `number?`
- `ctx.library`  `LuaLibrary?`
- 返回　`LuaUpdate`

### progress · 播放进度

每秒最多一次，event 为 progress。未授权 player.control 时仍可更新 state 和已开通的 memory。

- 权限　video.read
- 参数类型　`YuriProgressContext`
- `ctx.event`  `string`
- `ctx.title`  `string`
- `ctx.position`  `number`
- `ctx.duration`  `integer`
- `ctx.positionMs`  `integer`
- `ctx.durationMs`  `integer`
- `ctx.session`  `string`
- `ctx.playing`  `boolean`
- `ctx.speed`  `number`
- `ctx.loopStartMs`  `integer?`
- `ctx.loopEndMs`  `integer?`
- 返回　`LuaCommand`

### playerMenu · 播放器菜单

播放器菜单触发，event 为 menu。

- 权限　video.read + player.control
- 参数类型　`YuriPlayerMenuContext`
- `ctx.event`  `string`
- `ctx.title`  `string`
- `ctx.position`  `number`
- `ctx.duration`  `integer`
- `ctx.positionMs`  `integer`
- `ctx.durationMs`  `integer`
- `ctx.session`  `string`
- `ctx.playing`  `boolean`
- `ctx.speed`  `number`
- `ctx.loopStartMs`  `integer?`
- `ctx.loopEndMs`  `integer?`
- 返回　`LuaCommand`

### videoMenu · 视频菜单

用户主动选择视频菜单项。message 最多显示 160 个字符。

- 权限　video.read
- 参数类型　`YuriVideoMenuContext`
- `ctx.video`  `LuaVideo`
- 返回　`LuaMenuResult`

### commentMenu · 评论菜单

用户主动选择评论菜单项。message 最多显示 160 个字符。

- 权限　comment.read
- 参数类型　`YuriCommentMenuContext`
- `ctx.comment`  `LuaComment`
- 返回　`LuaMenuResult`

### comments · 评论过滤

主评与楼中楼。每批最多 24 条，单页最多 256 条。true 保留，false 隐藏。

- 权限　comment.read
- 参数类型　`YuriCommentsContext`
- `ctx.comments`  `LuaComment[]`
- 返回　`boolean[]`

### danmaku · 弹幕过滤

在线点播新载入的普通弹幕分段，每批最多 96 条。true 保留，false 隐藏。

- 权限　danmaku.read
- 参数类型　`YuriDanmakuContext`
- `ctx.items`  `LuaDanmaku[]`
- 返回　`boolean[]`

### subtitle · 字幕处理

在线点播新载入的字幕轨道，每批最多 96 条。返回纯文本，空串隐藏，时间不变。

- 权限　subtitle.read
- 参数类型　`YuriSubtitleContext`
- `ctx.items`  `LuaSubtitle[]`
- 返回　`string[]`

### timer · 定时器

仅应用运行时按 interval 秒调度，忙时跳过，不补发。返回完整 state。

- 权限　timer.run
- 参数类型　`YuriTimerContext`
- `ctx.interval`  `integer`
- 返回　`LuaUpdate`

## 宿主方法和事件

方法需要声明 methods 和 result。事件须订阅 events 和 event。事件字段位于 payload。参数末尾的问号表示可选，详细约束以各字段文字为准。

### 领域对象

对象关系说明已投影的字段，只有 resolve 列出的关系可主动解析。权限按具体请求逐项取用，毋须申请全部。字段见同名 schema 或快照返回值。

#### Application

- schema　`"LuaApplication"`
- methods　`["host.capabilities","host.inspect","task.after","task.cancel","task.list","object.types"]`
- events　`["app.ready","app.pause","app.resume","account.changed","task.due"]`
- grants　`{"host.capabilities":[],"host.inspect":[],"task.after":["timer.run"],"task.cancel":["timer.run"],"task.list":["timer.run"],"object.types":[],"event.app.ready":[],"event.app.pause":[],"event.app.resume":[],"event.account.changed":[],"event.task.due":["timer.run"]}`

#### Window

- schema　`"window.snapshot"`
- methods　`["window.snapshot"]`
- events　`["window.changed"]`
- grants　`{"window.snapshot":[],"event.window.changed":[]}`

#### Theme

- schema　`"theme.snapshot"`
- methods　`["theme.snapshot"]`
- events　`["theme.changed"]`
- grants　`{"theme.snapshot":[],"event.theme.changed":[]}`

#### Page

- schema　`"LuaPage"`
- methods　`["ui.open","ui.notify"]`
- events　`["page.open","page.close"]`
- grants　`{"ui.open":["ui.navigate"],"ui.notify":["ui.notify"],"event.page.open":["page.observe"],"event.page.close":["page.observe"]}`

#### Player

- schema　`"player.snapshot"`
- methods　`["player.snapshot","player.media","player.frame","player.audio","player.play","player.pause","player.speed","player.seek","player.loop"]`
- events　`["player.open","player.play","player.pause","player.completed","player.seek","player.speedChanged","player.fullscreenChanged"]`
- grants　`{"player.snapshot":["video.read"],"player.media":["video.read"],"player.frame":["video.read","media.frame","media.read","media.analyze"],"player.audio":["video.read","media.audio","media.local"],"player.play":["video.read","player.control"],"player.pause":["video.read","player.control"],"player.speed":["video.read","player.control"],"player.seek":["video.read","player.control"],"player.loop":["video.read","player.control"],"event.player.open":["video.read"],"event.player.play":["video.read"],"event.player.pause":["video.read"],"event.player.completed":["video.read"],"event.player.seek":["video.read"],"event.player.speedChanged":["video.read"],"event.player.fullscreenChanged":["video.read"]}`

#### Image

- schema　`"LuaImageRef"`
- methods　`["media.waveform","media.analyze","media.fetch","media.pick","media.pixels","media.similarity"]`
- grants　`{"media.waveform":["media.audio","media.pick"],"media.analyze":["media.read","media.analyze"],"media.fetch":["media.read","media.analyze","media.fetch"],"media.pick":["media.pick","media.analyze"],"media.pixels":["media.read","media.analyze"],"media.similarity":[]}`

#### Video

- schema　`"LuaContentItem"`
- methods　`["object.resolve","data.search","data.query","data.batch","data.analyze"]`
- events　`["player.open","player.play","player.pause","player.completed","player.seek","player.speedChanged","player.fullscreenChanged"]`
- sources　`{"recommend":"video.read","search":"video.read","popular":"video.read","rank":"video.read","zone":"video.read","space":"video.read","related":"video.read","history":"history.read","favorites":"favorites.read","watchLater":"watchLater.read"}`
- relations　`{"author":{"type":"User","many":false},"cover":{"type":"Image","many":false},"images":{"type":"Image","many":true},"owner":{"type":"User","many":false},"stats":{"type":"LuaContentStats","many":false},"parent":{"type":"LuaContentReference","many":false},"resource":{"type":"LuaContentReference","many":false}}`
- resolve　`{"idField":"bvid","relations":{"self":"video","author":"video","owner":"video","stats":"video","cover":"video"}}`
- grants　`{"object.resolve":["data.read"],"data.search":["data.read","video.read","data.search"],"data.query":["data.read"],"data.batch":["data.read"],"data.analyze":[],"event.player.open":["video.read"],"event.player.play":["video.read"],"event.player.pause":["video.read"],"event.player.completed":["video.read"],"event.player.seek":["video.read"],"event.player.speedChanged":["video.read"],"event.player.fullscreenChanged":["video.read"],"data.video":["data.read","video.read"],"content.recommend":["content.read","video.read"],"content.search":["content.read","video.read"],"content.popular":["content.read","video.read"],"content.rank":["content.read","video.read"],"content.zone":["content.read","video.read"],"content.space":["content.read","video.read"],"content.related":["content.read","video.read"],"content.history":["content.read","history.read"],"content.favorites":["content.read","favorites.read"],"content.watchLater":["content.read","watchLater.read"],"resolve.cover":["data.read","video.read","media.read"]}`

#### User

- schema　`"LuaContentAuthor"`
- methods　`["object.resolve","data.query","data.batch"]`
- sources　`{"search":"video.read","following":"following.read"}`
- relations　`{"avatar":{"type":"Image","many":false},"videos":{"type":"Video","many":true}}`
- resolve　`{"idField":"id","relations":{"self":"profile","avatar":"profile","videos":"space"}}`
- grants　`{"object.resolve":["data.read"],"data.query":["data.read"],"data.batch":["data.read"],"data.profile":["data.read","profile.read"],"data.space":["data.read","video.read"],"content.search":["content.read","video.read"],"content.following":["content.read","following.read"],"resolve.avatar":["data.read","profile.read","media.read"]}`

#### Folder

- schema　`"LuaFolder"`
- methods　`["object.resolve","data.query","data.batch"]`
- relations　`{"videos":{"type":"Video","many":true}}`
- resolve　`{"idField":"folder","relations":{"videos":"favoriteVideos"}}`
- grants　`{"object.resolve":["data.read"],"data.query":["data.read"],"data.batch":["data.read"],"data.favorites":["data.read","favorites.read"],"data.favoriteVideos":["data.read","favorites.read"]}`

#### Record

- schema　`"LuaRecord"`
- methods　`["storage.get","storage.put","storage.remove","storage.clear","storage.query","storage.collections","storage.index","storage.dropIndex","storage.insert","storage.update","storage.delete","storage.transaction","cache.get","cache.put","cache.remove","cache.clear"]`
- grants　`{"storage.get":["storage.write"],"storage.put":["storage.write"],"storage.remove":["storage.write"],"storage.clear":["storage.write"],"storage.query":["storage.write"],"storage.collections":["storage.write"],"storage.index":["storage.write"],"storage.dropIndex":["storage.write"],"storage.insert":["storage.write"],"storage.update":["storage.write"],"storage.delete":["storage.write"],"storage.transaction":["storage.write"],"cache.get":["storage.write"],"cache.put":["storage.write"],"cache.remove":["storage.write"],"cache.clear":["storage.write"]}`

#### Comment

- schema　`"LuaContentItem"`
- methods　`["data.analyze"]`
- sources　`{"comments":"comment.read","replies":"comment.read"}`
- relations　`{"author":{"type":"User","many":false},"cover":{"type":"Image","many":false},"images":{"type":"Image","many":true},"owner":{"type":"User","many":false},"stats":{"type":"LuaContentStats","many":false},"parent":{"type":"LuaContentReference","many":false},"resource":{"type":"LuaContentReference","many":false}}`
- grants　`{"data.analyze":[],"content.comments":["content.read","comment.read"],"content.replies":["content.read","comment.read"]}`

#### Danmaku

- schema　`"LuaContentItem"`
- methods　`["data.analyze"]`
- sources　`{"danmaku":"danmaku.read"}`
- relations　`{"author":{"type":"User","many":false},"cover":{"type":"Image","many":false},"images":{"type":"Image","many":true},"owner":{"type":"User","many":false},"stats":{"type":"LuaContentStats","many":false},"parent":{"type":"LuaContentReference","many":false},"resource":{"type":"LuaContentReference","many":false}}`
- grants　`{"data.analyze":[],"content.danmaku":["content.read","danmaku.read"]}`

#### Subtitle

- schema　`"LuaContentItem"`
- methods　`["data.analyze"]`
- sources　`{"subtitle":"subtitle.read"}`
- relations　`{"author":{"type":"User","many":false},"cover":{"type":"Image","many":false},"images":{"type":"Image","many":true},"owner":{"type":"User","many":false},"stats":{"type":"LuaContentStats","many":false},"parent":{"type":"LuaContentReference","many":false},"resource":{"type":"LuaContentReference","many":false}}`
- grants　`{"data.analyze":[],"content.subtitle":["content.read","subtitle.read"]}`

#### Dynamic

- schema　`"LuaContentItem"`
- methods　`["data.analyze"]`
- sources　`{"dynamics":"dynamics.read"}`
- relations　`{"author":{"type":"User","many":false},"cover":{"type":"Image","many":false},"images":{"type":"Image","many":true},"owner":{"type":"User","many":false},"stats":{"type":"LuaContentStats","many":false},"parent":{"type":"LuaContentReference","many":false},"resource":{"type":"LuaContentReference","many":false}}`
- grants　`{"data.analyze":[],"content.dynamics":["content.read","dynamics.read"]}`

#### Live

- schema　`"LuaContentItem"`
- methods　`["data.analyze"]`
- sources　`{"live":"live.read","history":"history.read","following":"following.read"}`
- relations　`{"author":{"type":"User","many":false},"cover":{"type":"Image","many":false},"images":{"type":"Image","many":true},"owner":{"type":"User","many":false},"stats":{"type":"LuaContentStats","many":false},"parent":{"type":"LuaContentReference","many":false},"resource":{"type":"LuaContentReference","many":false}}`
- grants　`{"data.analyze":[],"content.live":["content.read","live.read"],"content.history":["content.read","history.read"],"content.following":["content.read","following.read"]}`

#### Article

- schema　`"LuaContentItem"`
- methods　`["data.analyze"]`
- sources　`{"history":"history.read"}`
- relations　`{"author":{"type":"User","many":false},"cover":{"type":"Image","many":false},"images":{"type":"Image","many":true},"owner":{"type":"User","many":false},"stats":{"type":"LuaContentStats","many":false},"parent":{"type":"LuaContentReference","many":false},"resource":{"type":"LuaContentReference","many":false}}`
- grants　`{"data.analyze":[],"content.history":["content.read","history.read"]}`

### 宿主方法

#### host.capabilities

宿主能力与权限

- 权限　无
- 成功值　`table`

#### host.inspect

查询对象、操作或事件

- 权限　无
- `name`　`string`
- 成功值　`table`

#### task.after

延迟任务

- 权限　timer.run
- `key`　`string`
- `seconds`　`integer`
- `payload`　`table?`
- 成功值　`table`

#### task.cancel

取消任务

- 权限　timer.run
- `key`　`string`
- 成功值　`table`

#### task.list

活动任务

- 权限　timer.run
- 成功值　`string[]`

#### object.types

枚举公开对象名称；按名称读取属性、关联、方法、事件和权限

- 权限　无
- `name`　`string? public type name`
- 成功值　`string[] | LuaObjectDescriptor`

#### object.resolve

按公开对象引用解析对象或关系，仍逐项检查目标来源权限

- 权限　data.read
- `ref`　`LuaObjectRef {type:Video|User|Folder,id:string}; BV / public UID / decimal index issued by favorites`
- `relation`　`string? Video: author/owner/stats/cover; User: videos/avatar; Folder: videos only`
- `page`　`integer? only videos relation 1..50`
- `fields`　`string[]? constrain returned content fields`
- 成功值　`{type,items,nextPage?}`

#### data.search

用户确认后搜索视频

- 权限　data.read + video.read + data.search
- 需要可用的用户交互
- `keyword`　`string 1..80`
- `page`　`integer? 1..50`
- `fields`　`string[]? LuaContentItem fields`
- 成功值　`{cancelled?,source?,page?,items?,nextPage?}`

#### data.query

按来源权限查询一页（20 项）

- 权限　data.read
- `source`　`popular|rank|video|profile|space|history|following|favorites|favoriteVideos|watchLater`
- `mid`　`string? required for space/profile, positive decimal ID`
- `bvid`　`string? required for video, BV + 10 alphanumeric`
- `page`　`integer? 1..50; history must follow previous page`
- `folder`　`integer? 1-based folder index returned by favorites`
- `fields`　`string[]? LuaContentItem fields; folder rows have folder,title,count`
- 成功值　`{source,page,items,nextPage?}`

#### data.batch

一次查询最多三个已授权来源

- 权限　data.read
- `queries`　`data.query.args[]`
- 成功值　`data.query.result[]`

#### data.analyze

内存左关联、筛选、分组统计、稳定排序与分页

- 权限　无
- `items`　`table[] max 256`
- `join`　`{items,left,right,as?}? first match`
- `where`　`array? {field,op:eq|ne|gt|gte|lt|lte|contains|in|exists|prefix,value}[] AND`
- `any`　`array? OR predicates, ANDed with where`
- `having`　`array? AND predicates after groupBy or metrics`
- `sort`　`string|string[]? ordered paths, prefix - for descending (max 8)`
- `offset`　`integer? zero-based`
- `limit`　`integer? 1..256`
- `select`　`string[]? dot paths`
- `groupBy`　`string? dot path`
- `metrics`　`array? {name,op:count|sum|avg|min|max,field?}[]`
- 成功值　`{total,items,nextOffset?}`

#### storage.get

读取记录

- 权限　storage.write
- `collection`　`string? default=main`
- `key`　`string`
- 成功值　`{found,value?}`

#### storage.put

写入独立数据库

- 权限　storage.write
- `collection`　`string? default=main`
- `key`　`string`
- `value`　`json`
- 成功值　`{revision,count,bytes,affected}`

#### storage.remove

删除记录

- 权限　storage.write
- `collection`　`string? default=main`
- `key`　`string`
- 成功值　`{revision,count,bytes,affected}`

#### storage.clear

清空指定集合

- 权限　storage.write
- `collection`　`string? default=main`
- 成功值　`{revision,count,bytes,affected}`

#### storage.query

在记录 {key,value} 上查询或统计

- 权限　storage.write
- `collection`　`string? default=main`
- `where`　`array? {field,op:eq|ne|gt|gte|lt|lte|contains|in|exists|prefix,value}[] AND`
- `any`　`array? OR predicates, ANDed with where`
- `having`　`array? AND predicates after groupBy or metrics`
- `sort`　`string|string[]? ordered paths, prefix - for descending (max 8)`
- `offset`　`integer? zero-based`
- `limit`　`integer? 1..256`
- `select`　`string[]? dot paths`
- `groupBy`　`string? dot path`
- `metrics`　`array? {name,op:count|sum|avg|min|max,field?}[]`
- `join`　`{collection,left,right,as?}? hash left join, first match`
- `explain`　`boolean? include chosen index and candidate count`
- 成功值　`{total,items,nextOffset?,plan?}`

#### storage.collections

列出非空或已建索引的集合和版本，不含数据

- 权限　storage.write
- 成功值　`{revision,collections:[{collection,count,indexes:[{field,unique}]}]}`

#### storage.index

建立相等查询索引，缺失值跳过，非标量或超长值被拒绝；唯一索引拒绝重复

- 权限　storage.write
- `collection`　`string? default=main`
- `field`　`string value.* dot path`
- `unique`　`boolean? default false`
- 成功值　`{revision,count,bytes,affected}`

#### storage.dropIndex

删除索引，保留记录

- 权限　storage.write
- `collection`　`string? default=main`
- `field`　`string value.* dot path`
- 成功值　`{revision,count,bytes,affected}`

#### storage.insert

仅新建记录，键已存在时不写入

- 权限　storage.write
- `collection`　`string? default=main`
- `key`　`string`
- `value`　`json`
- 成功值　`{revision,count,bytes,affected}`

#### storage.update

按条件浅合并对象字段，单次最多 256 个匹配项，不允许无条件修改

- 权限　storage.write
- `collection`　`string? default=main`
- `where`　`array? at least one AND or OR predicate required`
- `any`　`array? OR predicates, ANDed with where`
- `expect`　`integer? matched count guard, mismatch rolls back`
- `patch`　`table nonempty fields to merge into value`
- 成功值　`{revision,count,bytes,affected}`

#### storage.delete

按条件删除，单次最多 256 个匹配项，不允许无条件删除

- 权限　storage.write
- `collection`　`string? default=main`
- `where`　`array? at least one AND or OR predicate required`
- `any`　`array? OR predicates, ANDed with where`
- `expect`　`integer? matched count guard, mismatch rolls back`
- 成功值　`{revision,count,bytes,affected}`

#### storage.transaction

单个脚本数据库原子事务，检查失败或超额时全部回滚；提交时校验唯一索引

- 权限　storage.write
- `revision`　`integer? require current database revision`
- `steps`　`array 1..32 of {op, ...args}; op=put|insert|remove|clear|index|dropIndex|update|delete|assert; assert requires expect and optional where/any, no mutations`
- 成功值　`{revision,count,bytes,affected,changes:integer[]}`

#### cache.get

读取未过期缓存

- 权限　storage.write
- `collection`　`string? default=main`
- `key`　`string`
- 成功值　`{found,value?}`

#### cache.put

写入带有效期缓存

- 权限　storage.write
- `collection`　`string? default=main`
- `key`　`string`
- `value`　`json`
- `ttl`　`integer? seconds 1..604800 default=3600`
- 成功值　`{count,bytes}`

#### cache.remove

删除缓存

- 权限　storage.write
- `collection`　`string? default=main`
- `key`　`string`
- 成功值　`{count,bytes}`

#### cache.clear

清空指定缓存集合

- 权限　storage.write
- `collection`　`string? default=main`
- 成功值　`{count,bytes}`

#### file.open

用户选择 UTF-8 文本，最多 64 KiB

- 权限　file.choose
- 需要可用的用户交互
- 成功值　`{cancelled,text?}`

#### file.save

用户选择 UTF-8 文本保存位置，最多 64 KiB

- 权限　file.export
- 需要可用的用户交互
- `text`　`string`
- `format`　`txt|json|md|csv? default txt`
- 成功值　`{cancelled}`

#### media.waveform

点击选择 ≤8 MiB 的 PCM WAV（8/16/24/32 位整数或浮点 32 位，最多 8 声道），从 offsetMs 分析至多 500ms。绝对峰值波形 64 桶；最响点附近的 Hann 频谱为 32/64 个从 0 Hz 开始的等宽频带，非原始采样。静音阈值 −50dBFS，区间至少 50ms。取消或不支持时 available=false。

- 权限　media.audio + media.pick
- 需要可用的用户交互
- `offsetMs`　`integer?`
- 成功值　`LuaAudioAnalysis`

#### media.analyze

批量分析缓存图像。id 来自当前脚本已获准内容，未缓存时 available=false；hash 为 32×32 样本指纹，dHash 为 64 位感知指纹

- 权限　media.read + media.analyze
- `ids`　`string[]`
- 成功值　`LuaImageAnalysis[]`

#### media.fetch

优先缓存，缺失时用原资源标识请求受限 B 站缩略图。只接受已投影的 id，最多每批 8 次补载。失败原因 expired、miss、budget

- 权限　media.read + media.analyze + media.fetch
- `ids`　`string[]`
- 成功值　`LuaImageAnalysis[]`

#### media.pick

由用户选择参考图，返回首帧摘要及临时资源标识，取消时为 null。无路径、无原图

- 权限　media.pick + media.analyze
- 需要可用的用户交互
- 成功值　`LuaImageAnalysis?`

#### media.pixels

读取图片首帧缩略图，crop 为归一化 [左,上,宽,高]，width/height 默认 16、上限 32。rgba 为逐行 RGBA8 Base64

- 权限　media.read + media.analyze
- `id`　`string`
- `crop`　`number[]?`
- `width`　`integer?`
- `height`　`integer?`
- 成功值　`LuaPixels?`

#### media.similarity

两个 dHash 的相似度 0–1（1 表示指纹相同，不保证图片相同）

- 权限　无
- `left`　`string`
- `right`　`string`
- 成功值　`number`

#### compute.stats

有限数列的计数、和、范围、均值、中位数、总体方差、标准差与分位数，最多 1024 项

- 权限　无
- `values`　`number[]`
- `percentile`　`number? 0..1 default .95`
- 成功值　`table`
- `value.count`　`integer`
- `value.sum`　`number`
- `value.min`　`number`
- `value.max`　`number`
- `value.mean`　`number`
- `value.median`　`number`
- `value.variance`　`number`
- `value.stddev`　`number`
- `value.quantile`　`number`

#### compute.text

Unicode 码点数、用户可见字符数、大小写、去首尾空白、空白合并与字面量查找

- 权限　无
- `text`　`string`
- `find`　`string?`
- 成功值　`table`
- `value.codepoints`　`integer`
- `value.characters`　`integer`
- `value.upper`　`string`
- `value.lower`　`string`
- `value.trim`　`string`
- `value.compact`　`string`
- `value.contains`　`boolean?`

#### compute.similarity

Unicode 码点编辑距离相似度 0–1，每串最多 256 个码点

- 权限　无
- `left`　`string`
- `right`　`string`
- 成功值　`number`

#### compute.time

Unix 秒或带时区 ISO 8601 字符串转 UTC 日期、星期与日历字段；可指定偏移分钟

- 权限　无
- `timestamp`　`integer?`
- `iso`　`string?`
- `offsetMinutes`　`integer?`
- 成功值　`table`
- `value.timestamp`　`integer`
- `value.iso`　`string`
- `value.year`　`integer`
- `value.month`　`integer`
- `value.day`　`integer`
- `value.weekday`　`integer`
- `value.hour`　`integer`
- `value.minute`　`integer`
- `value.second`　`integer`
- `value.offsetMinutes`　`integer`

#### compute.color

#RRGGBB 转 RGB、HSL 和相对亮度

- 权限　无
- `hex`　`string`
- 成功值　`table`
- `value.r`　`integer`
- `value.g`　`integer`
- `value.b`　`integer`
- `value.h`　`number`
- `value.s`　`number`
- `value.l`　`number`
- `value.luminance`　`number`

#### compute.codec

受限 UTF-8 文本转换：base64.encode、base64.decode、json.encode、json.decode、csv.decode、csv.encode

- 权限　无
- `format`　`string`
- `value`　`any`
- 成功值　`any`

#### compute.matrix

矩形矩阵转置或与另一矩阵相乘，每维最多 16

- 权限　无
- `left`　`number[][]`
- `right`　`number[][]?`
- 成功值　`number[][]`

#### theme.snapshot

当前主题颜色 #RRGGBB

- 权限　无
- 成功值　`table`
- `value.dark`　`boolean`
- `value.primary`　`string`
- `value.surface`　`string`
- `value.onSurface`　`string`
- `value.secondary`　`string`

#### window.snapshot

窗口逻辑像素和减少动态偏好

- 权限　无
- 成功值　`table`
- `value.width`　`integer`
- `value.height`　`integer`
- `value.landscape`　`boolean`
- `value.reduceMotion`　`boolean`

#### ui.open

打开 search/popular/favorites/history/watchLater/downloads/subscriptions/settings/dynamics，不接受地址或参数

- 权限　ui.navigate
- 需要可用的用户交互
- `page`　`string`
- 成功值　`boolean`

#### ui.notify

显示带插件名的短消息，至多 120 字符

- 权限　ui.notify
- 需要可用的用户交互
- `text`　`string`
- 成功值　`boolean`

#### player.snapshot

当前在线点播快照。换源后原 session 失效

- 权限　video.read
- 成功值　`table`
- `value.session`　`string`
- `value.positionMs`　`integer`
- `value.durationMs`　`integer`
- `value.playing`　`boolean`
- `value.speed`　`number`
- `value.fullscreen`　`boolean`
- `value.title`　`string`
- `value.width`　`integer?`
- `value.height`　`integer?`
- `value.bufferedMs`　`integer`
- `value.buffering`　`boolean`
- `value.loopStartMs`　`integer?`
- `value.loopEndMs`　`integer?`

#### player.media

当前点播技术参数，session 可省略。仅经 media.local 授权才能查询正在播放的本地 UGC。volume 是输出增益设置，不是信号电平。frameCandidate / audioCandidate 表示来源及权限允许尝试，解码仍取决于设备。

- 权限　video.read
- `session`　`string?`
- 成功值　`table`
- `value.session`　`string`
- `value.positionMs`　`integer`
- `value.durationMs`　`integer`
- `value.width`　`integer?`
- `value.height`　`integer?`
- `value.rotation`　`integer?`
- `value.fps`　`number?`
- `value.videoCodec`　`string?`
- `value.audioCodec`　`string?`
- `value.videoBitrate`　`integer?`
- `value.audioBitrate`　`integer?`
- `value.pixelFormat`　`string?`
- `value.primaries`　`string?`
- `value.transfer`　`string?`
- `value.sampleRate`　`integer?`
- `value.channels`　`integer?`
- `value.audioFormat`　`string?`
- `value.volume`　`number?`
- `value.muted`　`boolean?`
- `value.audioTracks`　`integer`
- `value.videoTracks`　`integer`
- `value.subtitleTracks`　`integer`
- `value.frameCandidate`　`boolean`
- `value.audioCandidate`　`boolean`

#### player.frame

点击提取当前普通 UGC 的 32×32 视频帧，不截界面。返回可用于 media.pixels 的临时图片摘要，失败或正在切换时不可用。每秒至多一次。本地视频另需 media.local。

- 权限　video.read + media.frame + media.read + media.analyze
- 需要可用的用户交互
- `session`　`string`
- 成功值　`LuaImageAnalysis`

#### player.audio

点击分析当前普通 UGC 播放位置起本机已下载的约 500ms 音轨（16kHz 单声道），不接触麦克风、不中断主播放、不额外联网。无下载副本或不支持 PCM 时 available=false。仅返回 media.waveform 同格式特征，每 2 秒至多一次。

- 权限　video.read + media.audio + media.local
- 需要可用的用户交互
- `session`　`string`
- 成功值　`LuaAudioAnalysis`

#### player.play

继续播放

- 权限　video.read + player.control
- 需要可用的用户交互
- `session`　`string`
- 成功值　`boolean`

#### player.pause

暂停播放

- 权限　video.read + player.control
- 需要可用的用户交互
- `session`　`string`
- 成功值　`boolean`

#### player.speed

切换倍速 0.25–4

- 权限　video.read + player.control
- 需要可用的用户交互
- `session`　`string`
- `speed`　`number`
- 成功值　`boolean`

#### player.seek

跳到指定毫秒位置

- 权限　video.read + player.control
- 需要可用的用户交互
- `session`　`string`
- `positionMs`　`integer`
- 成功值　`boolean`

#### player.loop

设定区间，最短 1000 毫秒。省略起止可清除本插件的循环

- 权限　video.read + player.control
- 需要可用的用户交互
- `session`　`string`
- `startMs`　`integer?`
- `endMs`　`integer?`
- 成功值　`boolean`

#### service.readJson

手动输入公开 HTTPS 地址，GET 443，无查询参数、凭据或跳转。仅 JSON 对象或数组，32 KiB，5 秒。地址不会传给脚本。

- 权限　service.read
- 需要可用的用户交互
- 成功值　`table`
- `value.cancelled`　`boolean`
- `value.data`　`table?`

#### service.bind

按 services 声明的 key 和 purpose 绑定用户指定的单个 HTTPS JSON 资源，不立即下载。仅限本会话 15 或 60 分钟，最多 12 次读取。再次绑定需重新确认。

- 权限　service.read + service.bind
- 需要可用的用户交互
- `key`　`string`
- 成功值　`table`
- `value.cancelled`　`boolean`
- `value.binding`　`LuaExternalBinding?`

#### service.bindings

列出当前脚本的有效授权及剩余预算，不包含地址。停用、修改脚本、切换账号或重启后失效。

- 权限　service.read + service.bind
- 成功值　`LuaExternalBinding[]`

#### service.readBound

手动刷新已绑定的公开 JSON，仅 GET 原始路径，最多 32 KiB；授权失效或用尽时返回 bound=false。每次尝试占用一次读取。

- 权限　service.read + service.bind
- 需要可用的用户交互
- `key`　`string`
- 成功值　`table`
- `value.bound`　`boolean`
- `value.data`　`table?`

#### service.revoke

解除当前脚本指定资源的授权，丢弃在途结果。

- 权限　service.read + service.bind
- 需要可用的用户交互
- `key`　`string`
- 成功值　`table`
- `value.revoked`　`boolean`

#### message.share

按 messageTopics 中双方共同声明的主题转交，未声明时仅使用 default。用户预览并选择单个接收者，最多 4 KiB。sent 仅表示已入队。

- 权限　message.send
- 需要可用的用户交互
- `payload`　`table`
- `topic`　`string?`
- 成功值　`table`
- `value.sent`　`boolean`

### 事件

#### app.ready

应用就绪

- 权限　无

#### app.pause

应用进入后台

- 权限　无

#### app.resume

应用回到前台

- 权限　无

#### account.changed

账号切换，不含账号身份

- 权限　无

#### theme.changed

主题颜色变化

- 权限　无
- `dark`　`boolean`
- `primary`　`string`
- `surface`　`string`
- `onSurface`　`string`
- `secondary`　`string`

#### window.changed

窗口尺寸或动态偏好变化

- 权限　无
- `width`　`integer`
- `height`　`integer`
- `landscape`　`boolean`
- `reduceMotion`　`boolean`

#### page.open

打开公开页面类型

- 权限　page.observe
- `page`　`string`

#### page.close

关闭公开页面类型

- 权限　page.observe
- `page`　`string`

#### player.open

在线点播打开

- 权限　video.read
- `session`　`string`
- `positionMs`　`integer`
- `durationMs`　`integer`
- `playing`　`boolean`
- `speed`　`number`
- `fullscreen`　`boolean`

#### player.play

继续播放

- 权限　video.read
- `session`　`string`
- `positionMs`　`integer`
- `durationMs`　`integer`
- `playing`　`boolean`
- `speed`　`number`
- `fullscreen`　`boolean`

#### player.pause

暂停播放

- 权限　video.read
- `session`　`string`
- `positionMs`　`integer`
- `durationMs`　`integer`
- `playing`　`boolean`
- `speed`　`number`
- `fullscreen`　`boolean`

#### player.completed

播放完成

- 权限　video.read
- `session`　`string`
- `positionMs`　`integer`
- `durationMs`　`integer`
- `playing`　`boolean`
- `speed`　`number`
- `fullscreen`　`boolean`

#### player.seek

跳转完成

- 权限　video.read
- `session`　`string`
- `positionMs`　`integer`
- `durationMs`　`integer`
- `playing`　`boolean`
- `speed`　`number`
- `fullscreen`　`boolean`

#### player.speedChanged

稳定倍速变化

- 权限　video.read
- `session`　`string`
- `positionMs`　`integer`
- `durationMs`　`integer`
- `playing`　`boolean`
- `speed`　`number`
- `fullscreen`　`boolean`

#### player.fullscreenChanged

全屏状态变化

- 权限　video.read
- `session`　`string`
- `positionMs`　`integer`
- `durationMs`　`integer`
- `playing`　`boolean`
- `speed`　`number`
- `fullscreen`　`boolean`

#### message.received

来自用户手动转交的消息。sender 为发送脚本 ID，topic 为消息主题，data 为嵌套数据。

- 权限　message.receive
- `sender`　`string`
- `topic`　`string?`
- `data`　`table`

#### task.due

延迟任务到期

- 权限　timer.run
- `key`　`string`
- `payload`　`table?`

### 页面目标

search、popular、favorites、history、watchLater、downloads、subscriptions、settings、dynamics

### 主动查询的附加权限

- popular　video.read
- space　video.read
- profile　profile.read
- video　video.read
- rank　video.read
- history　history.read
- following　following.read
- favorites　favorites.read
- favoriteVideos　favorites.read
- watchLater　watchLater.read

### 请求限额

- requestMax　8
- requestRounds　3
- responseBytes　98304
- responsesBytes　196608
- sessionBytes　32768
- taskPayloadBytes　4096
- taskCount　8
- taskTotal　64
- eventsPerSecond　16

### 数据限额

- pageSize　20
- maxPages　50
- batchQueries　3
- networkPerMinute　20
- fileBytes　65536
- rows　256
- criteria　8
- storageBytes　1048576
- cacheBytes　262144
- recordBytes　16384
- records　2048
- collections　64
- indexes　16
- indexedBytes　512
- transactionSteps　32
- mutationRows　256
- maxTtlSeconds　604800

### 媒体限额

- wavBytes　8388608
- audioWindowMs　500
- waveformBuckets　64
- maxSpectrumBands　64
- maxTextBytes　16384
- minFrameIntervalMs　1000
- minAudioIntervalMs　2000
- maxImageBytes　4194304
- maxImageArea　16777216
- maxImageSide　8192
- maxContentImages　4
- maxAnalysisBatch　32
- maxPixelSide　32
- cdnBytes　65536
- cdnPerMinute　48
- cdnPerBatch　8
- cdnTimeoutMs　320
- maxResourceHandles　512
- maxDescriptors　96

### 媒体限额

- jsonBytes　32768
- messageBytes　4096
- perMinute　6
- scriptPerMinute　4
- depth　12
- nodes　2048
- timeoutSeconds　5
- serviceSlots　4
- topicCount　8
- grantReads　12
- grantMaxMinutes　60
- auditEntries　24

### 界面控件说明

- text　size 10–48，lines 1–12，align 为 start/center/end，color 使用 #RRGGBB。
- box　裁切圆角容器。width 32–1024，padding 0–48，radius 0–64。color 与 gradient 组合为左上至右下渐变。durationMs 只用于属性更新。
- transform　中心缩放 scale 0.1–2，turns 按圈，opacity 0–1。裁切在原区域内。动画最长 1200ms，跟随减少动态设置。
- wrap　按空间自动换行。gap 是子节点间距，范围 0–48 逻辑像素。
- align　x/y 取 -1 至 1，中心为 0。纵向滚动区域内高度按内容收缩。
- space　宽高各 0–96 逻辑像素。
- scroll　垂直滚动区域，height 为最大高度 48–600，默认 240。
- tabs　labels 与 children 按相同位置配对，index 从 1 开始。切换后若有 action，则 input=change，value 为新序号。
- details　点标题在本地展开或收起，expanded 指定初始状态。
- choices　选中序号 index 从 1 开始。input=change，value 为序号，最多 12 个选项。
- select　选中序号 index 从 1 开始。input=change，value 为序号，最多 12 个选项。
- checkbox　input=change，value 为布尔值。
- tile　带可选图标和副标题的行。提供 action 时点击发送 input=tap。
- reorder　拖放后发送 input=change，value 字符串为“原位置:最终位置”，均从 1 开始。脚本负责更新 items。最多 20 项。
- table　rows 为字符串二维数组。可横向滚动，header=true 时首行加亮。最多 20 行、6 列，同一界面共 120 格。
- pixels　使用 media.pixels 的 width/height 和 RGBA8 Base64，最长边 32 个采样点。size 控制画面长边，和 image 共用图片配额。
- dialog　点击 text 按钮后打开带宿主关闭按钮的弹窗，显示 child。最多 3 层。
- sheet　点击 text 按钮后打开带宿主关闭按钮的底部面板，显示 child。最多 3 层。
- canvas　坐标与尺寸归一化至 0–1。arc 的 start 和 sweep 按圈。path.points 为 x,y 交替的数值数组，2–32 点，默认描边。label 最长 64 字符。每棵 UI 树最多 512 个路径点及 16 个绘制标签。

## 内容来源矩阵

content 协议版本 1。所有来源都需要 content.read，表中仅列附加权限。每条都有 source 与 type。可选列是当前适配器可能提供的字段合集，缺值须按 nil 处理。订阅统计时在 contentFields 中填 stats，读取时再访问子字段。动作是上限，实际以 canSort 和 canBadge 为准。

|来源|附加权限|类型|动作|可选字段|
|---|---|---|---|---||recommend · 首页推荐|video.read|video|keep, score, badge|id, bvid, cid, title, author, owner, cover, author.avatar, publishedAt, duration, stats.views, stats.likes, stats.danmaku|
|search · 搜索结果|video.read|video, uploader|keep, score, badge|id, bvid, cid, title, author, owner, cover, author.avatar, publishedAt, duration, stats.views, stats.likes, stats.danmaku, tags, stats.favorites, stats.replies, stats.followers, stats.videos|
|popular · 热门|video.read|video|keep, score, badge|id, bvid, cid, title, author, owner, cover, author.avatar, publishedAt, duration, stats.views, stats.likes, stats.danmaku, category, rank, createdAt, stats.favorites, stats.coins, stats.shares, stats.replies|
|rank · 排行榜|video.read|video|keep, score, badge|id, bvid, cid, title, author, owner, cover, author.avatar, publishedAt, duration, stats.views, stats.likes, stats.danmaku, category, rank, createdAt, stats.favorites, stats.coins, stats.shares, stats.replies|
|zone · 分区|video.read|video|keep, score, badge|id, bvid, cid, title, author, owner, cover, author.avatar, publishedAt, duration, stats.views, stats.likes, stats.danmaku, category, rank, createdAt, stats.favorites, stats.coins, stats.shares, stats.replies|
|space · 用户空间|video.read|video|keep, score, badge|id, bvid, cid, title, author, owner, cover, author.avatar, publishedAt, duration, stats.views, stats.likes, stats.danmaku, category, rank, createdAt, stats.favorites, stats.coins, stats.shares, stats.replies, tags|
|related · 相关推荐|video.read|video|keep, score, badge|id, bvid, cid, title, author, owner, cover, author.avatar, publishedAt, duration, stats.views, stats.likes, stats.danmaku, parent|
|comments · 评论|comment.read|comment|keep, score, badge|owner, resourceId, resourceType, cid, bvid, resource, id, author, author.avatar, images, text, createdAt, publishedAt, stats.likes, stats.replies, isPinned, rootId, parentId, parent|
|replies · 楼中楼|comment.read|comment|keep, score, badge|owner, resourceId, resourceType, cid, bvid, resource, id, author, author.avatar, images, text, createdAt, publishedAt, stats.likes, stats.replies, isPinned, rootId, parentId, parent|
|danmaku · 弹幕|danmaku.read|danmaku|keep|owner, resourceId, resourceType, cid, bvid, resource, id, text, createdAt, progressMs, mode, color, stats.likes|
|subtitle · 字幕|subtitle.read|subtitle|keep|owner, resourceId, resourceType, cid, bvid, resource, text, startMs, endMs, language|
|dynamics · 动态|dynamics.read|dynamic|keep, score, badge|id, author, owner, title, cover, images, author.avatar, text, category, publishedAt, isPinned, resource, parent, stats.likes, stats.shares, stats.comments|
|live · 直播|live.read|live|keep, score, badge|id, author, owner, title, cover, author.avatar, category|
|history · 观看历史|history.read|video, article, live|keep, score, badge|id, author, owner, title, cover, images, duration, progress, bvid, cid, viewedAt, category|
|favorites · 收藏夹|favorites.read|video|keep, score, badge|id, author, owner, title, cover, author.avatar, duration, bvid, cid, favoritedAt, publishedAt, stats.views, stats.danmaku|
|watchLater · 稍后再看|watchLater.read|video|keep, score, badge|id, author, owner, title, cover, author.avatar, duration, progress, publishedAt, bvid, cid, stats.views, stats.danmaku|
|following · 关注列表|following.read|user, live|keep, score|id, author, owner, title, cover, author.avatar, category|

- search　uploader 仅有 id、title、author、owner 与粉丝数和投稿数。视频不含搜索词。
- space　普通投稿和合集的字段不同，部分 Arc 返回 tags 和创建时间。
- related　parent.id 可能是上级视频 BV 号。
- comments　author 是评论者，owner 是对象作者。parent 依赖当前批次已有的上级评论。
- replies　不保证补齐父评论。排序受当前线程限制。
- danmaku　不传发送者身份。owner 是视频作者。普通弹幕的 time 在此入口名为 progressMs。
- subtitle　无独立作者信息。只做保留判断，改写文本请用 subtitle 回调。
- dynamics　转发的 parent 为原动态。置顶或折叠存在时关闭排序。
- history　支持视频、文章和直播，只有部分记录有进度。
- favorites　仅投递收藏详情中的有效视频。
- following　用户项通常只有 id、author、owner。live 仅指授权的关注直播，可有标题和分区。


## 数据类型

### LuaAudioAnalysis

- `available`  `boolean`
- `reason`  `string?`
- `startMs`  `integer?`
- `durationMs`  `integer?`
- `sampleRate`  `integer?`
- `channels`  `integer?`
- `peak`  `number?`
- `rms`  `number?`
- `dbfs`  `number?`
- `silent`  `boolean?`
- `silence`  `LuaSilentSpan[]?`
- `waveform`  `number[]?`
- `spectrum`  `number[]?`
- `bandWidthHz`  `number?`
- `dominantHz`  `number?`

### LuaSilentSpan

- `startMs`  `integer`
- `endMs`  `integer`

### LuaImageRef

- `id`  `string`
- `kind`  `string`

### LuaImageAnalysis

- `id`  `string?`
- `available`  `boolean`
- `reason`  `string?`
- `width`  `integer?`
- `height`  `integer?`
- `aspectRatio`  `number?`
- `animated`  `boolean?`
- `hash`  `string?`
- `dHash`  `string?`
- `brightness`  `number?`
- `dominant`  `string?`
- `palette`  `string[]?`

### LuaPixels

- `width`  `integer`
- `height`  `integer`
- `rgba`  `string`

### LuaExternalService

- `key`  `string`
- `purpose`  `string`

### LuaExternalBinding

- `key`  `string`
- `secondsLeft`  `integer`
- `readsLeft`  `integer`

### LuaObjectRef

- `type`  `string`
- `id`  `string`

### LuaObjectDescriptor

- `name`  `string`
- `kind`  `string`
- `schema`  `string`
- `resolve`  `table?`
- `fields`  `table`
- `relations`  `table`
- `methods`  `string[]`
- `events`  `string[]`
- `permissions`  `string[]`
- `grants`  `table`
- `sources`  `table`

### LuaFolder

- `folder`  `integer`
- `title`  `string`
- `count`  `integer`

### LuaRecord

- `key`  `string`
- `value`  `any`

### LuaApplication

- `api`  `integer`
- `platform`  `string`
- `version`  `integer`
- `runtimeVersion`  `string`
- `sdkVersion`  `string`
- `nativeAbi`  `integer`
- `luaVersion`  `string`

### LuaPage

- `page`  `string`

### LuaContentAuthor

- `id`  `string?`
- `name`  `string?`
- `level`  `integer?`
- `avatar`  `LuaImageRef?`

### LuaContentStats

- `views`  `integer?`
- `likes`  `integer?`
- `coins`  `integer?`
- `danmaku`  `integer?`
- `favorites`  `integer?`
- `shares`  `integer?`
- `replies`  `integer?`
- `comments`  `integer?`
- `followers`  `integer?`
- `videos`  `integer?`

### LuaContentReference

- `id`  `string?`
- `title`  `string?`
- `author`  `LuaContentAuthor?`
- `cover`  `LuaImageRef?`
- `images`  `LuaImageRef[]?`
- `owner`  `LuaContentAuthor?`
- `createdAt`  `integer?`
- `publishedAt`  `integer?`
- `bvid`  `string?`
- `cid`  `string?`
- `type`  `string?`

### LuaContentItem

- `id`  `string?`
- `title`  `string?`
- `author`  `LuaContentAuthor?`
- `cover`  `LuaImageRef?`
- `images`  `LuaImageRef[]?`
- `owner`  `LuaContentAuthor?`
- `createdAt`  `integer?`
- `publishedAt`  `integer?`
- `bvid`  `string?`
- `cid`  `string?`
- `type`  `string`
- `source`  `string`
- `text`  `string?`
- `category`  `string?`
- `tags`  `string[]?`
- `stats`  `LuaContentStats?`
- `updatedAt`  `integer?`
- `viewedAt`  `integer?`
- `favoritedAt`  `integer?`
- `rank`  `integer?`
- `duration`  `integer?`
- `progress`  `integer?`
- `progressMs`  `integer?`
- `startMs`  `integer?`
- `endMs`  `integer?`
- `mode`  `integer?`
- `color`  `integer?`
- `language`  `string?`
- `parent`  `LuaContentReference?`
- `resource`  `LuaContentReference?`
- `parentId`  `string?`
- `rootId`  `string?`
- `resourceId`  `string?`
- `resourceType`  `string?`
- `isPinned`  `boolean?`

### LuaContentDecision

- `keep`  `boolean?`
- `score`  `number?`
- `badge`  `string?`

### LuaOption

- `key`  `string`
- `label`  `string`
- `type`  `string`
- `value`  `string|boolean|number`
- `min`  `number?`
- `max`  `number?`
- `step`  `number?`

### LuaShortcut

- `id`  `string`
- `label`  `string`

### LuaContext

- `time`  `integer`
- `state`  `table`
- `options`  `table`
- `memory`  `table?`

### LuaRequest

- `id`  `string`
- `method`  `string`
- `args`  `table?`

### LuaResponse

- `id`  `string`
- `method`  `string`
- `ok`  `boolean`
- `value`  `any?`
- `error`  `string?`

### LuaRequestBatch

- `requests`  `LuaRequest[]`
- `carry`  `table?`

### LuaVideo

- `title`  `string`
- `duration`  `integer`
- `views`  `integer`
- `coins`  `integer`

### LuaComment

- `text`  `string`
- `author`  `string`
- `level`  `integer`
- `likes`  `integer`

### LuaDanmaku

- `text`  `string`
- `time`  `integer`
- `type`  `integer`
- `color`  `integer`

### LuaSubtitle

- `text`  `string`
- `start`  `integer`
- `end`  `integer`

### LuaHistory

- `title`  `string`
- `author`  `string`
- `duration`  `integer`
- `progress`  `integer`
- `viewAt`  `integer`

### LuaFavorite

- `title`  `string`
- `count`  `integer`
- `videos`  `LuaFavoriteVideo[]?`

### LuaFavoriteVideo

- `title`  `string`
- `author`  `string`
- `duration`  `integer`

### LuaFollowing

- `name`  `string`

### LuaLibrary

- `history`  `LuaHistory[]?`
- `favorites`  `LuaFavorite[]?`
- `following`  `LuaFollowing[]?`

### LuaPlayer

- `event`  `string`
- `title`  `string`
- `position`  `number`
- `duration`  `integer`
- `positionMs`  `integer`
- `durationMs`  `integer`
- `session`  `string`
- `playing`  `boolean`
- `speed`  `number`
- `loopStartMs`  `integer?`
- `loopEndMs`  `integer?`

### LuaLoop

- `startMs`  `integer`
- `endMs`  `integer`

### LuaCommand

- `memory`  `table?`
- `speed`  `number?`
- `seek`  `number?`
- `play`  `boolean?`
- `loop`  `LuaLoop|false|nil`
- `toast`  `string?`
- `state`  `table?`

### LuaMenuResult

- `message`  `string?`
- `state`  `table?`
- `memory`  `table?`

### LuaUpdate

- `state`  `table?`
- `memory`  `table?`

## UI 节点

必填 type 使用下列名称之一。图标名可选 play、pause、favorite、star、home、clock、chart、check、add、remove、refresh、bookmark、info、settings。

交互 input 可取 tap、doubleTap、secondaryTap、longPress、swipeLeft、swipeRight、swipeUp、swipeDown、shortcut、submit、change。

### text

- `text`  `string`
- `color`  `string?`
- `size`  `number?`
- `bold`  `boolean?`
- `align`  `string?`
- `lines`  `integer?`

### title

- `text`  `string`

### metric

- `text`  `string`

### badge

- `text`  `string`

### button

- `text`  `string`
- `action`  `string`

### link

- `text`  `string`
- `action`  `string`

### column

- `children`  `LuaNode[]`
- `gap`  `number?`

### list

- `children`  `LuaNode[]`
- `gap`  `number?`

### wrap

- `children`  `LuaNode[]`
- `gap`  `number?`

### space

- `width`  `number?`
- `height`  `number?`

### scroll

- `children`  `LuaNode[]`
- `gap`  `number?`
- `height`  `number?`

### box

- `child`  `LuaNode`
- `width`  `number?`
- `padding`  `number?`
- `radius`  `number?`
- `color`  `string?`
- `gradient`  `string?`
- `border`  `string?`
- `durationMs`  `integer?`

### align

- `child`  `LuaNode`
- `x`  `number?`
- `y`  `number?`

### transform

- `child`  `LuaNode`
- `turns`  `number?`
- `scale`  `number?`
- `opacity`  `number?`
- `durationMs`  `integer?`

### tabs

- `children`  `LuaNode[]`
- `gap`  `number?`
- `labels`  `string[]`
- `index`  `integer?`
- `action`  `string?`

### details

- `children`  `LuaNode[]`
- `gap`  `number?`
- `text`  `string`
- `expanded`  `boolean?`

### table

- `rows`  `string[][]`
- `header`  `boolean?`

### dialog

- `child`  `LuaNode`
- `text`  `string`

### sheet

- `child`  `LuaNode`
- `text`  `string`

### checkbox

- `text`  `string?`
- `action`  `string`
- `value`  `boolean`

### select

- `text`  `string?`
- `action`  `string`
- `options`  `string[]`
- `index`  `integer?`

### choices

- `text`  `string?`
- `action`  `string`
- `options`  `string[]`
- `index`  `integer?`

### reorder

- `text`  `string?`
- `action`  `string`
- `items`  `string[]`
- `height`  `number?`

### tile

- `text`  `string`
- `subtitle`  `string?`
- `icon`  `string?`
- `action`  `string?`

### pixels

- `rgba`  `string`
- `width`  `integer`
- `height`  `integer`
- `size`  `number?`

### row

- `children`  `LuaNode[]`
- `gap`  `number?`

### card

- `children`  `LuaNode[]`
- `gap`  `number?`

### grid

- `children`  `LuaNode[]`
- `columns`  `integer?`

### stack

- `children`  `LuaNode[]`

### divider

无附加字段。

### progress

- `value`  `number`

### dice

- `left`  `integer`
- `right`  `integer`

### icon

- `name`  `string`
- `size`  `number?`
- `color`  `string?`
- `text`  `string?`

### image

- `data`  `string`
- `width`  `number?`
- `height`  `number?`
- `radius`  `number?`
- `fit`  `string?`

### chart

- `values`  `number[]`
- `color`  `string?`
- `kind`  `string?`
- `width`  `number?`
- `height`  `number?`

### canvas

- `commands`  `LuaCanvasOp[]`
- `color`  `string?`
- `width`  `number?`
- `height`  `number?`

### gesture

- `child`  `LuaNode`
- `tap`  `string?`
- `doubleTap`  `string?`
- `secondaryTap`  `string?`
- `longPress`  `string?`
- `swipeLeft`  `string?`
- `swipeRight`  `string?`
- `swipeUp`  `string?`
- `swipeDown`  `string?`

### slider

- `text`  `string?`
- `action`  `string`
- `value`  `number`
- `min`  `number?`
- `max`  `number?`
- `divisions`  `integer?`

### switch

- `text`  `string?`
- `action`  `string`
- `value`  `boolean`

### input

- `text`  `string?`
- `action`  `string`
- `value`  `string?`

## Canvas 指令

必填 op 使用下列名称之一。

### rect

- `x`  `number`
- `y`  `number`
- `width`  `number`
- `height`  `number`
- `fill`  `boolean?`
- `color`  `string?`
- `stroke`  `number?`

### ellipse

- `x`  `number`
- `y`  `number`
- `width`  `number`
- `height`  `number`
- `fill`  `boolean?`
- `color`  `string?`
- `stroke`  `number?`

### rounded

- `x`  `number`
- `y`  `number`
- `width`  `number`
- `height`  `number`
- `radius`  `number?`
- `fill`  `boolean?`
- `color`  `string?`
- `stroke`  `number?`

### arc

- `x`  `number`
- `y`  `number`
- `width`  `number`
- `height`  `number`
- `start`  `number`
- `sweep`  `number`
- `fill`  `boolean?`
- `color`  `string?`
- `stroke`  `number?`

### path

- `points`  `number[]`
- `closed`  `boolean?`
- `fill`  `boolean?`
- `color`  `string?`
- `stroke`  `number?`

### label

- `x`  `number`
- `y`  `number`
- `text`  `string`
- `size`  `number?`
- `color`  `string?`

### circle

- `x`  `number`
- `y`  `number`
- `radius`  `number`
- `fill`  `boolean?`
- `color`  `string?`
- `stroke`  `number?`

### line

- `x`  `number`
- `y`  `number`
- `x2`  `number`
- `y2`  `number`
- `color`  `string?`
- `stroke`  `number?`

## 资源上限

### 运行时

- `residentVMs`  `3`
- `residentIdleSeconds`  `45`
- `sourceBytes`  `65536`
- `maxScripts`  `48`
- `maxOptions`  `16`
- `maxShortcuts`  `16`
- `defaultStorageKiB`  `8`
- `maxStorageKiB`  `64`
- `minInterval`  `1`
- `maxInterval`  `86400`
- `maxTimers`  `8`
- `inputBytes`  `524288`
- `outputBytes`  `131072`
- `heapBytes`  `4194304`
- `instructions`  `1000000`
- `wallTimeMs`  `250`
- `contentPage`  `256`
- `contentBatch`  `32`
- `contentMediaBatch`  `96`
- `contentBatchBytes`  `98304`
- `contentBadgeRunes`  `24`
- `contentMaxScore`  `1000000`

### 界面

- `maxNodes`  `64`
- `maxDepth`  `7`
- `maxChildren`  `20`
- `maxText`  `512`
- `maxAction`  `64`
- `maxInput`  `160`
- `maxImages`  `4`
- `maxPngBytes`  `49152`
- `maxImageSide`  `512`
- `maxGraphicsEntries`  `128`
- `maxTotalGraphicsEntries`  `256`
- `maxCanvasWidth`  `1024`
- `maxCanvasHeight`  `512`
- `maxColumns`  `6`
- `maxRows`  `20`
- `maxOptions`  `12`
- `maxMotionMs`  `1200`
- `maxScrollHeight`  `600`
- `maxPathPoints`  `32`
- `maxTotalPathPoints`  `512`
- `maxCanvasLabels`  `16`
- `maxTotalCells`  `120`
- `maxOverlays`  `3`
