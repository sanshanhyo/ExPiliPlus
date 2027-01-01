# Yuri Lua SDK 开发指南

SDK 1.0.0 · Runtime 1.0.0 · API 1 · 能力协议 1 · Native ABI 1 · Lua 5.5.1

适用于支持本契约的 Yuri 客户端。这个离线包包含本机架构的命令行工具和独立运行器。请保留目录结构。使用预编译包无需安装 Flutter、Dart 或系统 Lua。

## 版本匹配

在本机 macOS 离线包运行 `./bin/yuri-lua --version`。结果与 [versions.json](versions.json) 和 [api.json](api.json) 的 versions 一致。SDK、Runtime 和应用各自独立发版。线上通过 host.capabilities 的 runtimeVersion、sdkVersion、nativeAbi、luaVersion、api、version 比对运行环境。脚本顶层 api 是整数接口级别。顶层 version 是作者的脚本版本字符串，与 host.capabilities.version 表示的能力协议版本无关。nativeAbi 描述宿主和原生 Lua 后端的接口，不表示所有设备都提供相同媒体能力。应用支持的方法、事件和权限应以目标宿主返回值为准。

## 从写作到验收

1. 查 [API 参考](API.md) 的入口表，确定所需权限。交给 AI 时同时提供本指南和 [api.json](api.json)。只使用清单中实际列出的字段和节点。
2. 在「设置 → 脚本管理」新建脚本。也可以在外部编辑 UTF-8 的单个 .lua 文件。使用 LuaLS 时，把本包的 types 文件夹加入工作区的 Lua.workspace.library。对插件表使用 `---@type YuriPlugin`，对单个回调使用对应的 `---@param ctx YuriPageContext` 等注解。[类型库](types/yuri.lua) 仅用于编辑器提示，无需导入、执行或打包。
3. 在终端进入本 SDK 文件夹。把下面的文件路径换成自己的实际路径。先校验声明，再试跑全部入口，最后用自己的 JSON 测试关键分支。
4. 从脚本管理导入源码，检查权限后启用。布局型入口需在「自定义布局」把对应积木拖入画布并保存。页面或播放器按钮可以录制快捷键。启用脚本后仍需在真实界面验证交互、深色模式、窄窗口和播放状态。

```sh
./bin/yuri-lua api progress
./bin/yuri-lua check "/path/to/plugin.lua"
./bin/yuri-lua inspect "/path/to/plugin.lua"
./bin/yuri-lua verify "/path/to/plugin.lua"
./bin/yuri-lua run "/path/to/plugin.lua" page
./bin/yuri-lua run "/path/to/plugin.lua" action "/path/to/ctx.json"
```

### 如何看结果

- `api` 输出完整 JSON 契约，加入口名可只查一项。每个入口的 input 已合并公共字段，output 指向返回类型。
- `check` 在独立进程执行顶层声明，核对同名函数、参数设置、权限和入口组合，不调用回调。顶层代码也受资源限制。部分声明错误会在这里直接得到 Lua 行号或字段名。
- `inspect` 输出宿主识别的声明。未识别的顶层字段会被忽略，检查输出可以发现拼写错误。
- `verify` 用离线合成输入各调用一次已声明的入口，检查常见字段类型、UI 节点、过滤数组长度、状态配额和播放范围。默认空状态、空资料列表、单条媒体数据，action 尝试第一个快捷操作或名为 sdk 的 tap。依赖指定动作、会话或特殊状态的脚本请改用 run。通过试跑不代表所有分支都已覆盖。
- `run` 使用自备的 JSON 对象作为 ctx，省略文件时使用空对象，路径为 `-` 时读取标准输入。自动填入默认设置、时间、空状态、定时间隔和已声明的空资料列表。需要的业务字段见 api 命令。可把上一次返回的 state 作为下一次 ctx.state，回放连续交互。工具只输出结果，不会写入 Yuri、联网、触发实际播放或自动保存状态。
- 输出路径中的数组序号从 1 开始。成功时标准输出为 JSON，错误写入标准错误。退出码 0 表示成功，1 表示检查或执行失败，64 表示命令参数有误。CLI 对未知字段、类型、无效动作和无效指令的检查比应用界面回退显示更严格。它不模拟完整的 UI 绘制、账户授权、计时器调度、网络或并发顺序。

## 插件模型

插件文件顶层返回一张表。必填 api 为整数 1，另有稳定唯一的 id、显示名称 name、入口名称数组 hooks。每个入口必须在同一张表上提供同名函数，接收一个 ctx 参数，返回一份可转换成 JSON 的值。声明检查单独执行，默认每次回调使用新的 Lua 环境。顶层声明必须稳定，不能靠随机数生成 id、权限或入口。

- id、选项 key、快捷操作 id 必须以英文字母开头，后续允许英文字母、数字、下划线、点和短横线，总长不超过 64。名称最多 48，description 最多 256，version 为最多 24 字符的字符串，省略时为 1.0。
- permissions 是去重的权限名数组。逐项查看 [入口最低权限](API.md#入口)，只声明需要的权限。保存修改后脚本停用，用户重新启用时授权。编辑已有脚本不能修改 id，工坊脚本需另存为新 ID。分发时只分享源码。
- options 最多 16 项，必须有唯一 key、label、type、默认 value。type 取 text、bool、number。文本无控制字符，最长 160。数字默认 min 为 0、max 为 100、step 为 1，需 min 小于 max、步长为正且不超过范围，总段数不超过 10000。读取 ctx.options 对应字段时使用真实值类型。
- 只有 action 入口时需要声明快捷操作。否则 action 至少搭配一个 page 或 widget。shortcuts 最多 16 个，每项包含唯一 id 和 label，必须声明 action。具体按键由用户录制，源码更新后需要检查绑定。不能替换系统或应用已有快捷键。
- interval 只随 timer 入口声明，单位秒，范围 1 至 86400，需 timer.run。最多同时启用 8 个定时脚本。计时器由宿主调度，不保证解释器常驻。忙时或休眠时可能漏掉 tick，倒计时应根据 ctx.time 计算。
- 没有全局 yuri、ui 或可导入模块。基础函数限 assert、error、ipairs、next、pairs、select、tonumber、tostring、type 和 _VERSION。可用 math、table、utf8、string，移除了 string.dump、pack、unpack、packsize。无 io、os、package、require、debug、动态加载、直接网络访问或系统命令。调试请使用 CLI 返回值或 error，避免在日志中写入个人数据。

## 参数与状态

ctx.time 是 Unix 时间戳，单位秒。ctx.state 和 ctx.options 总是表。Lua 接收到的是数据副本，不能直接操作 Flutter 对象。默认跨调用不保留全局变量。

状态由 action、event、timer、player、progress、button、playerMenu、videoMenu、commentMenu 返回的 state 字段更新。该字段是**完整替换**，必须是字符串键对象。需要保留旧字段时基于 ctx.state 修改再返回。省略 state 则保持不变。page、widget 和批量处理入口不能用来写状态。状态变化会刷新对应插件的显示。并发写入时旧快照可能被丢弃，避免用并发回调做精确记账。

storageKiB 接受 8 至 64 的整数，默认 8，按 JSON 编码后的 UTF-8 字节计算。timer 和 progress 的状态合并延迟写盘。状态和授权不随普通设置备份导出。插件总数上限 48，包括从创意工坊安装的脚本。

表转 JSON 时数组必须从 1 开始连续，不能同时混入字符串键。空表按空对象处理。不要返回循环引用、非有限数、函数或二进制文本。函数只作为插件顶层入口存在。输入 JSON 中的 null 对应 nil，数组中避免 null。

## 资料授权

个人资料只可在 page、widget、action 的 ctx.library 读取。以下权限分别声明，未授权的字段缺省。资料是只读快照，每类最多首屏 20 条，缓存约 60 秒。账号切换会清除缓存并丢弃过期请求。匿名、未登录、接口失败或超时时要处理空数组。

| 权限 | 可读字段 | 语义 |
|---|---|---|
| history.read | history | 观看记录账号的视频和番剧，时长与进度按秒，viewAt 为服务时间戳。匿名记录账号不回退主账号 |
| favorites.read | favorites | 主账号的收藏夹，只有首个非空文件夹附有限视频预览 |
| following.read | following | 主账号的关注列表，仅显示名称 |

资料插件根据账号组合隔离持久状态，切换后检查授权。授权不会提供 Cookie、访问令牌、账号标识、任意 URL 或数据写入接口。请勿把资料复制进公开日志或调试文件。

## 媒体处理

- 卡片、推荐、评论、弹幕、字幕均为批量入口。返回数组要与输入等长且顺序一致。布尔值 true 保留，false 隐藏。card 返回文字，不显示时用空字符串。LuaVideo 的 duration 单位秒，未知数值可能为 0。coins 目前仅部分热门统计模型有数据，不能把 0 直接视为确实无人投币。
- comments 接收 ctx.comments。评论文本最多截取 512 个字符。处理失败或超出整页预算时可能保留原评论。评论及视频菜单在用户选择后才调用，返回 message 可显示短提示。
- danmaku 与 subtitle 读取 ctx.items，适用于新载入的在线点播内容。原始文本超过 512 的条目跳过，特殊弹幕不处理。弹幕 time 和字幕 start、end 均为毫秒。end 是 Lua 保留字，请用 `item["end"]` 访问。弹幕 color 为 RGB 整数。字幕替换仅支持纯文本，两行内、最长 512，禁尖括号、花括号、反斜线和控制字符。空文本隐藏该句，不能修改时间。
- 播放器操作仅适用于在线点播。position 为浮点秒，duration 为整数秒，positionMs、durationMs 为毫秒。session 标识本次播放。换源后丢弃旧定位信息。进度事件不保证每秒都到达，暂停、跳转、长按和繁忙状态会影响派发。
- seek 是绝对秒数，speed 在 0.25 到 4 之间，play 为布尔值，toast 最多显示 80 个字符。progress 只有 video.read 时仍可更新 state 和已开通的 memory，另授 player.control 才能控制播放。loop 为毫秒整数 startMs、endMs，需位于媒体范围内，跨度至少 1000 毫秒。返回 false 解除本脚本拥有的循环。换源或脚本变更后不要假设原区间仍有效。

## 界面和输入

page 与 widget 返回一个带 type 的根节点。节点和绘图字段见 [API 参考](API.md#ui-节点)。按钮、链接、滑杆、开关和输入框的 action 是本插件的动作 ID。链接不打开外部 URL。widget 中的 open 保留给同脚本的 page。用户交互时检查 ctx.action 和 ctx.input，滑杆松开及开关使用 change，输入框回车使用 submit，读取 ctx.value。手势仅在自己的 child 区域生效，ctx.x 和 ctx.y 为 0 到 1 的相对坐标。快捷操作的 input 为 shortcut。

- column 与 list 纵向排列，row 超宽换行，stack 居中叠放，grid 支持 1 至 6 列，窄窗可能减少列数。根深度为 0，最多深入 7 层，整棵树最多 64 个节点，每个容器最多 20 个直接子节点。
- text 最多 512 个字符，操作名最多 64，输入框最多 160。progress.value 为 0 到 1。图标使用清单内的 name。颜色写成 #RRGGBB。
- image.data 为纯 Base64 编码的静态、非交错 PNG，不能传文件路径、网址或 data URL。每张最多 48 KiB、512×512，全树最多 4 张。fit 可选 contain、cover。Base64 文本仍计入总源码和返回值上限。
- chart.kind 取 line 或 bar，values 为有限数字数组。canvas.commands 支持 rect、circle、line、ellipse、rounded、arc、path、label，op 指定种类，坐标与宽高归一到 0 至 1，圆半径以短边为准，stroke 按逻辑像素。单个图形最多 128 项，全部图形合计 256 项，绘制范围裁切在自身区域内。

## 故障定位

| 现象 | 处理 |
|---|---|
| 未定义入口函数 | 对照 hooks 核对插件顶层同名函数的大小写 |
| 缺少可用的入口 | 检查 hooks 非空，action 是否有页面、组件或快捷操作 |
| 缺少权限 | 用 api 查询对应入口，修改源码后重新授权 |
| 页面为空或没有组件 | 核对节点 type、children、启用状态以及布局画布中是否已添加 |
| 点击后未变化 | 检查 action 名、input 和返回的完整 state，确认没有误用保留的 open |
| 过滤结果无变化 | 检查返回长度、元素类型以及是否针对新加载的内容 |
| 脚本超时或超限 | 每次最多 100 万条指令、4 MiB Lua 堆、250 ms 执行预算。减少循环和单次输出，勿用忙等待 |
| 进程不可用 | 保留 bin 和 Helpers 的相对位置，确认当前机器与 SDK 二进制架构一致 |

单脚本源码限 64 KiB，含源码的请求上限 512 KiB，返回 JSON 上限 128 KiB。执行失败可能只停用对应脚本，可从脚本管理查看日志。资料脚本的日志会隐藏部分细节。先在离线工具复现，再导入应用。

## 维护 SDK

仓库根目录先运行 `flutter pub get`，让 .dart_tool/package_config.json 解析本地 Runtime 包。SDK 的唯一契约入口是 lib/extensions/yuri_contract.dart，依赖 packages/yuri_runtime 的通用契约与宿主桥接描述，命令行执行器来自 packages/yuri_runtime_native。执行 `dart sdk/lua/generate.dart` 重新生成 API、类型提示和 JSON。执行 `dart sdk/lua/generate.dart --check` 检查漂移。Mac 开发机已配置本仓依赖时，用 `sdk/lua/build.sh "/absolute/new/directory"` 编译离线包。构建会复用宿主声明校验器、运行器源码与现有插件做验证，拒绝覆盖已有目录。命令行运行器使用与应用相同的受限 Lua 环境，独立命令行没有应用父进程的沙盒继承。

## 内容订阅和离线验收

先读 [来源与字段矩阵](API.md#内容来源矩阵)。在机器契约中查 `hooks.content.sources`、`hooks.content.units`、`fields.LuaContentItem` 和 `limits`。LuaLS 入口参数为 YuriContentContext，订阅项可用 YuriContentSource、YuriContentType、YuriContentField 补全。此处的 content 版本 1 与顶层 api 版本分别校验。

### 为每个插件决定最小订阅

1. hooks 加入 content，contentSources 至少包含一个来源。permissions 需要 content.read 和**所有已选来源**各自的读取权限。例如推荐要求 content.read 和 video.read。仅有 video.read 不会订阅内容。
2. contentTypes 可省略，或选取订阅来源的类型并集中的子集。类型不匹配的条目不进入本回调。contentFields 只支持顶层字段，不接受点路径。选择 stats 后在返回数据中按需读取 stats.likes 等子字段。省略或空数组表示该适配器支持的全部字段。即使只订阅 title，source 和 type 也始终存在。
3. 点击加载列表时，宿主按来源提供已有内容，不会替插件发起额外的搜索、翻页或详情请求。content 中的 history、favorites、following 处理当前界面数据，与 page、widget、action 的 ctx.library 首屏快照不同。不得假定 content 可用 ctx.library 或返回 state。
4. dynamics、watchLater、favorites、following 仅处理已登录账号数据。history 需当次观看记录账号已登录且请求身份匹配。live 是公开直播间，关注直播属于 following 的 live 类型，须获 following.read。推荐与主账号分离时不暴露首页关注横条。专用「自己的弹幕」列表、特殊指令及超长弹幕不在此范围。

### 设计时按缺失值处理

- 除 source 和 type 外，来源表里的字段都可能缺失。nil 不能等同于零、空字符串或 false。读取嵌套的 author、owner、parent、resource、stats 前先判空。id、cid、bvid 和各类 Id 按字符串处理，不用作浮点数，也不保证跨来源同值。
- createdAt、publishedAt、updatedAt、viewedAt、favoritedAt 是 Unix 秒，duration 和 progress 是秒，progressMs、startMs、endMs 是毫秒。缺少发布时间时不要拿观看时间代替。updatedAt 为可选契约字段，不能假定当前适配器会提供。观看时间仅属于 history，收藏时间仅属于 favorites，progress 仅在 history 或 watchLater 出现。
- author 表示当前内容作者，owner 可表示所属资源的作者。评论、弹幕、字幕所属视频的信息可能尚未加载。弹幕不暴露发送者标识。仅订阅 resource 也可获得它已具备的嵌套字段。正文最多 1024 个字符，标题最多 240，标签最多 16 个，每个最多 64 个字符。

### 返回决策

每次按 items 原顺序逐项返回等长数组。布尔值直接表示保留或隐藏。决策对象仅允许 keep、score、badge，默认保留、分数为零、不追加徽章。分数为有限数字，绝对值不超过 1000000。徽章最多 24 个 Unicode 码点，不允许控制字符。当前 canSort 或 canBadge 为 false 时必须省略对应字段，连零分和空徽章也不可显式返回。动态页存在折叠或置顶时不排序，关注列表不支持徽章，弹幕和字幕仅允许保留判断。字幕替换仍需使用独立的 subtitle 入口。

offset 从 0 开始，是脚本当前匹配集中的偏移，total 是这次处理的匹配条数，均不代表全站排名或跨页总量。单次处理最多 256 条，普通批次最多 32，弹幕和字幕批次最多 96，条目数据量和节点预算会使实际批次更小。不要假定只回调一次。宿主汇总匹配批次后按分数降序，平分保持相对顺序。结果长度错误、意外字段、超出动作范围或处理超时都可能让宿主保留原列表。

### 从最小输入开始

```sh
./bin/yuri-lua api content
./bin/yuri-lua verify "/path/to/plugin.lua"
printf '%s' '{"source":"recommend","items":[{"type":"video"}]}' | ./bin/yuri-lua run "/path/to/plugin.lua" content -
./bin/yuri-lua run "/path/to/plugin.lua" content "/path/to/ctx.json"
```

verify 选择首个兼容的来源和类型，模拟单条稀疏内容。run 从自备 JSON 读取 source 和非空 items，自动补 version、offset 0、total 数组长度，默认关闭排序和徽章。传入非零 offset 时须提供覆盖这批数据的 total。工具和应用共用内容投影与决策校验器，未订阅的字段会被裁去。调试时用合成数据分别检查字段缺失、完整数据、混合类型、排序禁用、徽章禁用和跨批偏移。切勿使用真实账号资料作为共享测试输入。离线工具只检查单批回调，不模拟页面渲染、权限弹窗、跨批排序或网络。

## D 版宿主能力

顶层 api 仍为 1。另查 [方法和事件](API.md#宿主方法和事件) 或 api.json 的 kernel。最低要求以本次生成清单为准，不能仅凭 api 数字推断旧客户端支持某个方法。LuaLS 中以 YuriMethod 和 YuriEvent 为名字联合类型，YuriMethodPlayerSeek 表示参数，YuriMethodPlayerSeekResult 表示成功值，YuriEventPlayerSeek 表示事件载荷。描述中带范围和枚举的字段还需按文字约束校验。

### 调用和事件

1. 插件在 methods 里声明所需方法，hooks 同时包含 result 和至少一个触发入口。声明 events 时必须同时提供 event 回调，反之亦然。permissions 要包含全部方法和事件的权限并集。task.after 还必须订阅 task.due。
2. 触发入口直接返回最终值，或返回包含 requests 数组及可选 carry 的对象。每个请求含本轮唯一 id、已声明的 method 和可选 args 对象。请求按顺序执行，单次触发最多三轮，合计最多八个。不要假设多个操作具有事务性。
3. result 收到 origin、input、round、responses 及可选 carry。origin 是原入口名，input 仅含原业务参数。time、options、state、memory 位于 ctx 顶层。round 从 1 开始。按 id 匹配响应，先判断 ok 再读取 value 或 error，成功也可能没有 value。可继续请求或返回原入口要求的最终值。中间结果需要显式通过 carry 传递。
4. event 收到 ctx.event 和 ctx.payload，字段见事件清单。同名事件可合并，task.due 每个任务 key 分开。任务仅在当前会话有效，重复 key 替换旧任务。每个脚本最多八个延迟任务，所有脚本合计 64 个，payload 最多 4096 字节，seconds 从 1 到 86400。事件限每秒 16 个，不保证逐条交付。
5. 声明 methods 或 events 才有 ctx.memory。可写入口在最终对象返回 memory 以替换临时会话数据，最多 32 KiB，切换账号、停用或重启时不要依赖其保留。carry 单独限制 32 KiB。state 是持久状态。单次宿主响应最多 96 KiB，每轮总计最多 192 KiB，完整请求仍受运行器上限约束。

content、filter、card、comments、danmaku、subtitle 只允许 host.*、媒体与计算类操作和 data.analyze，且仍受交互和权限限制。interactive 方法必须由真实的 action、button、playerMenu、videoMenu 或 commentMenu 操作触发。单次前台动作最多消费一次交互，五秒后失效。错误码有 permission、gesture_required、readonly、busy、oversize、timeout、invalid_args 和 unavailable。不要对需要用户确认的请求自动重试。

### 数据与外部服务

- data.query 与 data.batch 要求 data.read 和 kernel.dataSources 对应的具体权限。data.search 另需 video.read、data.search 及用户确认。声明 data.read 后不再自动注入旧版 ctx.library。favorites 的 folder 只在宿主当前窗口可用，先获取它再查询 favoriteVideos。历史按 nextPage 顺序请求，不自行拼接游标。每页上限 20，最多 50 页，每批最多三条查询。
- storage.* 与 cache.* 由宿主管理，按脚本及账号隔离。data.analyze 支持内存联接和分组，字段路径与筛选操作见 API 清单。file.open 和 file.save 仅通过用户选择器处理文本，不传本机路径。
- media.read 允许看到已获授权来源可提供的临时图片引用，如 cover、images 或 author.avatar。使用其中的 id，不能传任意 URL。media.analyze 读取已有缓存，media.fetch 另需授权，无法读取时按 available 和 reason 降级。media.pixels 返回缩略的 RGBA8，可配合 pixels 节点显示。图像指纹或相似度不能证明两个文件完全相同。
- ui.open 只接受 kernel.destinations 的页面名。player.* 写操作使用当前 session，player.seek.positionMs 的单位是毫秒，与旧入口 seek 的秒不同。主动查询、跳转、文件、消息与播放器命令可能取消或失败。
- service.readJson 仅由用户当次填写公开 HTTPS 地址并确认，不能脚本指定网址。message.share 由用户预览并选择接收脚本，sent 仅表示已入队。接收方要订阅 message.received。外部服务和消息权限均不能与 kernel.externalExclusive 中任意权限组合。

### 离线调试

```sh
./bin/yuri-lua api kernel
./bin/yuri-lua api player.seek
./bin/yuri-lua api event.player.seek
./bin/yuri-lua api node.tabs
./bin/yuri-lua api canvas.path
./bin/yuri-lua run "/path/to/plugin.lua" event "/path/to/event.json"
./bin/yuri-lua run "/path/to/plugin.lua" result "/path/to/result.json"
```

run 和 verify 支持请求链。verify 用首个已声明事件合成一次输入，result 只在触发入口返回 requests 时自动调用。单独调试 result 时提供原入口、input、round 和 responses。工具不会访问用户数据库、网络、文件选择器、播放器或服务。只有 host.capabilities、host.inspect 和 object.types 通过本地契约直接响应。其他操作默认返回 unavailable。可在输入 JSON 顶层增加 _mock 对象，按请求 id 设置模拟响应，例如 `{"_mock":{"1.window":{"value":{"width":960,"height":640,"landscape":true,"reduceMotion":false}},"next":{"error":"busy"}}}`。轮号和点号前缀可选，带前缀的值优先。_mock 不传入 Lua，宿主不会识别此调试字段。

离线工具校验方法声明、请求键、交互与只读边界、轮数及总请求量，也检查最终返回值。它不执行真实提供方的参数校验或副作用，无法证明权限弹窗、缓存、账号切换、网络时序和实际手势有效。调试时先用空数据和失败响应，再用人工构造的成功结果，最后回到客户端检查真实交互。

## 对象导航、数据事务与常驻执行

### 离线发现

```sh
./bin/yuri-lua api objects
./bin/yuri-lua api Video
./bin/yuri-lua api User
./bin/yuri-lua api object.resolve
./bin/yuri-lua api storage.transaction
./bin/yuri-lua api player.audio
```

[对象目录](API.md#领域对象)和 api.json.objects 由运行时的同一份描述生成。kernel.objects 列出全部名称，含 16 个领域对象和传输类型。object.types 不传 name 返回名称，传入 name 返回描述。LuaLS 类型 YuriObjectName 表示可发现名称，YuriResolvable 只含可解析对象。描述中的 permissions 是能力全集。按 grants 核对具体方法、事件、来源和关系权限，不能把全集当作安装时的最低要求。relations 可能只是已经存在的嵌套数据，只有 resolve.relations 允许主动请求。

object.resolve 需要 data.read 和目标来源的授权。ref.id 是字符串，Video 用 BV 号，User 用十进制公开 UID，Folder 用本次 favorites 返回的数字索引转字符串。Video 可取自身、作者、资源所有者、统计和封面。User 可取公开资料、头像及投稿。Folder 只能查询 videos。只有 videos 关系可以传 page，fields 使用目标类型字段。解析 cover、avatar 还要 media.read。不要把内容条目的任意 id 当作有效的跨页引用。

kernel.dataMethods 列出数据层方法。kernel.dataSources 给出主动查询的附加权限。profile 需要 profile.read 和十进制 mid，仅读取第一页。收藏夹的 folder 索引和历史的 nextPage 由宿主维护，过期后重新从第一页获取。data.analyze 与 storage.query 支持 where 条件全部满足、any 条件至少一个满足，两个集合之间取交集。having 用于聚合后过滤。sort 接受单一路径或最多 8 个优先级路径，负号代表降序。join 取首个匹配项。

### 索引和事务

- storage.collections 返回版本和集合元数据。storage.index 对 value 下的点路径建立等值索引。缺失字段跳过，非标量或超过预算的键会被拒绝。unique 限制重复值。storage.dropIndex 只删除索引。storage.query 的 explain 用于查看选用索引及候选数。
- storage.insert 只新增，storage.put 可覆盖。storage.update 对命中对象进行浅合并，storage.delete 删除匹配记录。两者必须提供筛选条件，可加 expect 限制命中数量。
- storage.transaction 可带 revision 防止覆盖并发修改。steps 含 1 至 32 步，每一步 op 取 put、insert、remove、clear、index、dropIndex、update、delete 或 assert，操作参数与 op 同级。assert 指定 expect 和可选条件。检查、配额或唯一性失败时全部回滚。多条普通 requests 互相独立，不能代替事务。数据库、缓存、临时内存与脚本 state 各有单独上限，详见 kernel.dataLimits 和 limits。

### 外部服务与消息

services 最多 4 项，每项仅允许唯一 key 和非空 purpose，分别限 48 和 64 字符。使用绑定方法须在 methods 中声明 service.bind，在 permissions 中声明 service.read 和 service.bind。用户输入具体资源并确认，脚本只持有 key。授权有效期为当前会话内 15 或 60 分钟，最多 12 次尝试，service.readBound 只能通过真实交互手动刷新。service.bindings 可查剩余预算，service.revoke 释放对应授权。停用、换账号、改源码或重启后须重新授权。

messageTopics 最多 8 个唯一标识，每个最长 48。仅在声明 message.share 或订阅 message.received 时使用。默认主题为 default，双方必须有共同主题，用户预览并选择接收者。payload 为手动分享的数据，接收端查看 ctx.payload.sender、topic 和 data。外部权限与私人内容、文件读取、图像选取、本地媒体、视频帧及音频访问互斥。

### 媒体能力

player.media 的音量是输出增益，不能当作音频信号。frameCandidate 和 audioCandidate 表示可以尝试，设备仍可能返回不可用。player.frame 仅在用户操作时提取普通 UGC 的 32×32 视频缩略帧，至少间隔 1 秒。它不截取界面。播放本地视频须另授 media.local。

player.audio 仅分析当前普通 UGC 的同源本机下载副本，从播放位置取约 500 毫秒，至少间隔 2 秒。没有下载副本或不支持解码时处理 available=false。media.waveform 由用户手动选择最多 8 MiB 的 PCM WAV，可用 offsetMs 指定开始位置。两者只提供音频特征，不提供原始采样、不联网提取音轨、不录制麦克风。先检查 available，再按需读取 peak、rms、dbfs、silence、waveform、spectrum 等可选字段。

### 常驻提示

resident 为可选布尔值，默认关闭。启用后同一脚本的回调可复用解释器，最多同时保留 3 个，空闲 45 秒后可回收。高负载、暂停、账号变化、错误或停用都可能使缓存失效。不要以全局变量判断授权或保存重要数据。每次回调仍有执行预算，应用重启后需要保留的内容使用 state 或独立数据库。

离线 check 与 inspect 单独解析声明。verify 在同一次命令中复用已申请常驻的解释器，run 在一次调用的各轮 result 间复用。进程退出即清理。object.types 使用本地目录，object.resolve、文件、数据查询、音频帧和外部服务均需用 _mock 模拟，不会访问真实数据。
