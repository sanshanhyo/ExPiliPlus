# Yuri Lua API 1 参考

由宿主契约生成。完整语义和调试方法见 [开发指南](GUIDE.md)。问号表示可选。所有入口均为插件返回表上的同名函数，只接收一个 ctx 参数。

### 插件声明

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

每秒最多一次，event 为 progress。未授权 player.control 时只处理状态。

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

## 数据类型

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

- `speed`  `number?`
- `seek`  `number?`
- `play`  `boolean?`
- `loop`  `LuaLoop|false|nil`
- `toast`  `string?`
- `state`  `table?`

### LuaMenuResult

- `message`  `string?`
- `state`  `table?`

### LuaUpdate

- `state`  `table?`

## UI 节点

必填 type 使用下列名称之一。图标名可选 play、pause、favorite、star、home、clock、chart、check、add、remove、refresh、bookmark、info、settings。

交互 input 可取 tap、doubleTap、secondaryTap、longPress、swipeLeft、swipeRight、swipeUp、swipeDown、shortcut、submit、change。

### text

- `text`  `string`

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

### list

- `children`  `LuaNode[]`

### row

- `children`  `LuaNode[]`

### card

- `children`  `LuaNode[]`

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
