# Yuri Lua SDK 开发指南

适用于 macOS 上支持本契约的 Yuri Dev，API 1，Lua 5.5.1。这个离线包包含本机架构的命令行工具和独立运行器。请保留目录结构。使用预编译包无需安装 Flutter、Dart 或系统 Lua。

## 从写作到验收

1. 查 [API 参考](API.md) 的入口表，确定所需权限。交给 AI 时同时提供本指南和 [api.json](api.json)。只使用清单中实际列出的字段和节点。
2. 在「设置 → 脚本管理」新建或复制内置脚本。也可以在外部编辑 UTF-8 的单个 .lua 文件。使用 LuaLS 时，把本包的 types 文件夹加入工作区的 Lua.workspace.library。对插件表使用 `---@type YuriPlugin`，对单个回调使用对应的 `---@param ctx YuriPageContext` 等注解。[类型库](types/yuri.lua) 仅用于编辑器提示，无需导入、执行或打包。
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

插件文件顶层返回一张表。必填 api 为整数 1，另有稳定唯一的 id、显示名称 name、入口名称数组 hooks。每个入口必须在同一张表上提供同名函数，接收一个 ctx 参数，返回一份可转换成 JSON 的值。声明和回调分别在全新的进程中求值。顶层声明必须稳定，不能靠随机数生成 id、权限或入口。

- id、选项 key、快捷操作 id 必须以英文字母开头，后续允许英文字母、数字、下划线、点和短横线，总长不超过 64。名称最多 48，description 最多 256，version 为最多 24 字符的字符串，省略时为 1.0。
- permissions 是去重的权限名数组。逐项查看 [入口最低权限](API.md#入口)，只声明需要的权限。保存修改后脚本停用，用户重新启用时授权。编辑已有脚本不能修改 id，内置脚本需先复制。分发时只分享源码。
- options 最多 16 项，必须有唯一 key、label、type、默认 value。type 取 text、bool、number。文本无控制字符，最长 160。数字默认 min 为 0、max 为 100、step 为 1，需 min 小于 max、步长为正且不超过范围，总段数不超过 10000。读取 ctx.options 对应字段时使用真实值类型。
- 只有 action 入口时需要声明快捷操作。否则 action 至少搭配一个 page 或 widget。shortcuts 最多 16 个，每项包含唯一 id 和 label，必须声明 action。具体按键由用户录制，源码更新后需要检查绑定。不能替换系统或应用已有快捷键。
- interval 只随 timer 入口声明，单位秒，范围 1 至 86400，需 timer.run。最多同时启用 8 个定时脚本。计时器由宿主调度，不会保持 Lua 进程。忙时或休眠时可能漏掉 tick，倒计时应根据 ctx.time 计算。
- 没有全局 yuri、ui 或可导入模块。基础函数限 assert、error、ipairs、next、pairs、select、tonumber、tostring、type 和 _VERSION。可用 math、table、utf8、string，移除了 string.dump、pack、unpack、packsize。无 io、os、package、require、debug、动态加载、网络或系统命令。调试请使用 CLI 返回值或 error，避免在日志中写入个人数据。

## 参数与状态

ctx.time 是 Unix 时间戳，单位秒。ctx.state 和 ctx.options 总是表。Lua 接收到的是数据副本，不能直接操作 Flutter 对象。跨调用不保留全局变量。

状态由 action、timer、player、progress、button、playerMenu、videoMenu、commentMenu 返回的 state 字段更新。该字段是**完整替换**，必须是字符串键对象。需要保留旧字段时基于 ctx.state 修改再返回。省略 state 则保持不变。page、widget 和批量处理入口不能用来写状态。状态变化会刷新对应插件的显示。并发写入时旧快照可能被丢弃，避免用并发回调做精确记账。

storageKiB 接受 8 至 64 的整数，默认 8，按 JSON 编码后的 UTF-8 字节计算。timer 和 progress 的状态合并延迟写盘。状态和授权不随普通设置备份导出。插件总数上限 48，含内置脚本。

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
- seek 是绝对秒数，speed 在 0.25 到 4 之间，play 为布尔值，toast 最多显示 80 个字符。progress 只有 video.read 时只能更新状态，另授 player.control 才能控制播放。loop 为毫秒整数 startMs、endMs，需位于媒体范围内，跨度至少 1000 毫秒。返回 false 解除本脚本拥有的循环。换源或脚本变更后不要假设原区间仍有效。

## 界面和输入

page 与 widget 返回一个带 type 的根节点。节点和绘图字段见 [API 参考](API.md#ui-节点)。按钮、链接、滑杆、开关和输入框的 action 是本插件的动作 ID。链接不打开外部 URL。widget 中的 open 保留给同脚本的 page。用户交互时检查 ctx.action 和 ctx.input，滑杆松开及开关使用 change，输入框回车使用 submit，读取 ctx.value。手势仅在自己的 child 区域生效，ctx.x 和 ctx.y 为 0 到 1 的相对坐标。快捷操作的 input 为 shortcut。

- column 与 list 纵向排列，row 超宽换行，stack 居中叠放，grid 支持 1 至 6 列，窄窗可能减少列数。根深度为 0，最多深入 7 层，整棵树最多 64 个节点，每个容器最多 20 个直接子节点。
- text 最多 512 个字符，操作名最多 64，输入框最多 160。progress.value 为 0 到 1。图标使用清单内的 name。颜色写成 #RRGGBB。
- image.data 为纯 Base64 编码的静态、非交错 PNG，不能传文件路径、网址或 data URL。每张最多 48 KiB、512×512，全树最多 4 张。fit 可选 contain、cover。Base64 文本仍计入总源码和返回值上限。
- chart.kind 取 line 或 bar，values 为有限数字数组。canvas.commands 由 rect、circle、line 组成，op 指定种类，坐标与宽高归一到 0 至 1，圆半径以短边为准，stroke 按逻辑像素。单个图形最多 128 项，全部图形合计 256 项，绘制范围裁切在自身区域内。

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

仓库根目录执行 `dart sdk/lua/generate.dart` 重新生成 API、类型提示和 JSON。执行 `dart sdk/lua/generate.dart --check` 检查漂移。Mac 开发机已配置本仓依赖时，用 `sdk/lua/build.sh "/absolute/new/directory"` 编译离线包。构建会复用宿主声明校验器、运行器源码与现有插件做验证，拒绝覆盖已有目录。命令行运行器使用与应用相同的受限 Lua 环境，独立命令行没有应用父进程的沙盒继承。
