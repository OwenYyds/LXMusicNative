# LX Music Native

一个原生 iOS 音乐 App：**SwiftUI + JavaScriptCore 音源宿主 + 多平台搜索/排行榜 + AVPlayer 播放**。

- 不依赖 React Native / Electron
- 面向 iOS 27+
- 个人自签使用，不面向 App Store（原因见 `docs/FEASIBILITY.md`）
- 工程不内置任何音源、key 或音源链接

## 已实现

### 音源（设置 → 音源）

- 导入 LX 自定义音源：
  - 本地 `.js` 文件
  - http(s) 链接导入
- 更换音源、移除音源
- 解析音源 `inited`，显示支持的平台和音质
- JavaScriptCore 沙箱：网络、MD5/AES/RSA、定时器桥
- 同一时间使用一个当前音源，导入新音源会替换旧的
- 音源信息只保存在 App 运行时容器，不写入工程
- **自动更新音源**（仅链接导入可用）：
  - 设置里打开「自动更新音源」
  - 每次打开 App 都会用原链接重新下载脚本
  - 内容有变化才替换并重新加载；没有变化不做任何事
  - 本地文件导入的音源不支持自动更新

### 搜索

- 一次搜索全部平台：酷我、酷狗、QQ音乐、网易云、咪咕
- 类型只有三个：单曲、歌单、歌手
- 结果合并去重后排序：
  1. 音质（Hi-Res > FLAC > 320k > 128k）
  2. 相关性（歌名/歌手命中程度）
  3. 平台优先级（同音质同相关性时：网易云 > QQ音乐 > 酷狗 > 酷我 > 咪咕）
- 分页加载
- 搜索结果采用 Apple Music 行样式：封面 + 歌名 + 歌手·专辑 + 右侧「⋯」菜单
- 点整行播放/暂停；「⋯」菜单里可播放、下载、添加到歌单，并显示来源/时长/音质
- 分割线内缩到文字起始位置

各类型支持的平台：

| 类型 | 支持平台 |
|---|---|
| 单曲 | 酷我、酷狗、QQ音乐、网易云、咪咕 |
| 歌单 | 酷我、酷狗、QQ音乐、网易云 |
| 歌手 | 酷我、酷狗、网易云 |

### 排行榜

- 入口：搜索页右上角图表按钮
- 支持酷我、酷狗、QQ音乐、网易云
- 榜单歌曲支持播放、下载、加入歌单

### 播放

- AVPlayer 在线播放
- 后台音频
- 全屏播放页
- 迷你播放条
- 播放/暂停、上一首/下一首、拖动进度
- 随机播放（开关）
- 循环播放：关闭 / 列表循环 / 单曲循环（repeat.1）
- 播放音质设置（128k / 320k / FLAC / Hi-Res）
- 所选音质不可用时自动使用最高可用音质
- 歌曲播完立即进入结束状态
- 播完自动播放队列下一首（顺序/随机）
- 最后一首播完停止，不循环
- 结束后再次播放会从头重播
- 全屏播放页可下拉收起
- 歌词显示：点击封面或右上角歌词按钮切换封面/歌词；当前行高亮、自动滚动、点击歌词跳转进度

### 歌词

- 获取顺序：
  1. 当前 LX 音源的 `lyric` action（最准确，含逐字歌词）
  2. 同平台公开接口：酷我 `songinfoandlrc`、酷狗 `krcs + lyrics/download`
  3. 网易云搜索同曲后取歌词（跨平台兜底）
- 支持 LRC 解析：
  - 一行多个时间标签
  - `[mm:ss.xx]` / `[mm:ss:xx]` / `[hh:mm:ss.xx]`
  - LX 逐字歌词 `lxlyric` 自动转普通歌词
- 原文 + 翻译（`tlyric`）对齐显示
- 播放页点封面或右上角按钮切换歌词页
- 当前行高亮、自动居中滚动
- 点击任意歌词行跳转到对应时间
- 用户手动滚动时暂停自动跟随，2 秒后恢复
- 歌词按“音源 + 平台 + songmid”缓存，设置页可清除

### 跨音源自动回退

当前渠道无法播放时，自动尝试其他渠道：

```text
KG → KW → TX → WY → MG
```

- 自动跳过当前音源不支持的平台
- 按歌名、歌手、时长匹配同曲
- 切换时显示短提示：
  - “正在尝试酷狗音源…”
  - “已切换到酷狗播放”
- 所有渠道都失败才提示“歌曲当前无法播放”
- 只替换当前播放队列项，不修改用户保存的歌单

### 下载与本地优先

- 独立下载音质设置
- 下载列表、离线播放、删除下载
- 本地封面
- 下载数据保存在 App 容器
- 同一 Bundle ID 重新自签/安装不会丢失
- 删除 App 才会清空
- 歌单/队列中的歌曲若已有下载文件，优先播放本地文件
- 本地文件匹配：歌曲 ID，或平台 + songmid

### 媒体库

按 Apple Music 逻辑，把歌单和下载合并成一个「媒体库」：

- 媒体库首页：播放列表 / 歌手 / 专辑 / 歌曲 / 已下载，右侧显示数量
- 歌曲：来自所有歌单 + 所有下载，自动去重；已下载的歌曲右侧显示红色下载图标
- 歌手：按歌手分组，点进去看该歌手的歌曲
- 专辑：按专辑分组，点进去看该专辑的歌曲
- 播放列表：原来的自定义歌单（新建/删除/详情）
- 已下载：原来的下载列表（离线播放/左滑删除）
- 搜索结果里已下载的歌曲也会显示下载图标

### 自定义歌单

- 新建歌单、删除歌单
- 歌单详情
- 添加歌曲：
  - 搜索结果长按
  - 播放页“收藏”
  - 榜单/歌单页面添加
- 移除歌曲
- 播放全部
- 按歌单队列播放
- 歌单持久化保存在 App 容器

### LX 数据同步

- 设置页配置 LX 同步服务器地址和密码
- 从服务器拉取歌单
- 上传本机歌单
- 使用 LX Sync Server v4 协议：
  - AES/RSA 认证
  - WebSocket
  - message2call
  - gzip
- 兼容 LX `MusicInfo` 的 `meta.songId` / `meta.hash` / `meta.picUrl` / `meta.qualitys` 结构
- 只同步“自定义歌单”
- 服务器默认列表/我喜欢的列表保留服务器数据
- 拉取会替换本机自定义歌单
- 上传会覆盖服务器自定义歌单，界面有确认提示

### 系统媒体控制

- 锁屏/控制中心使用系统 Now Playing
- 封面写入 `MPMediaItemPropertyArtwork`
- 灵动岛复用系统 Now Playing 封面
- 不使用额外 Live Activity 小组件
- 支持播放/暂停、上一曲、下一曲、拖动进度
- Now Playing 写入队列位置信息
- 后台播放

### 缓存

- 当前 App 运行期间缓存“歌曲 + 音质”的播放地址
- 同一歌曲 + 同一音质不重复请求音源
- 设置页可清除：
  - 播放地址缓存
  - 封面缓存
  - 网络缓存
- 重启 App 后播放地址缓存清空

### 界面

- 参照 Apple Music 逐步调整外观（见 `docs/UI-PLAN.md`，只改布局与外观，不改功能）
- 三个 Tab：搜索、媒体库、设置（歌单/下载合并进媒体库，音源合并进设置）
- 全局主题色使用 Apple Music 红
- Apple Music 风格迷你播放器：全宽、上方细分割线、封面 + 歌名 + 播放/暂停，底部保留进度细线
- Apple Music 风格播放页：
  - 顶部小封面 + 歌名/歌手 + 收藏（☆）+ 更多（⋯）
  - 中间区域默认显示歌词；没有歌词时显示大封面（点封面/歌词按钮可切换）
  - 歌曲进度条（左已播 / 右剩余）+ 播放控制 + 系统音量条
  - 底部三个按钮：歌词、AirPlay、播放列表；无歌词时歌词按钮置灰不可点
- 点底部「列表」按钮，播放页中间区域直接切换为待播清单（不弹新页面）：
  - 顶部两个开关：随机播放、循环播放（关闭 → 列表循环 → 单曲循环 repeat.1）
  - 下面是「待播清单」，点任意一首直接播放
  - 当前激活的底部按钮显示为白色实心圆
- 全屏播放页 + 迷你播放条
- App 桌面图标已自定义

## 运行与自签

1. 用 Xcode 27+ 打开 `LXMusicNative.xcodeproj`
2. 选择开发者 Team，按需修改 Bundle Identifier
3. 选择 iOS 27 模拟器或真机运行

真机自签：

- 免费 Apple ID：7 天有效
- 付费开发者账号：1 年有效
- 到期重签即可

## 使用流程

1. 打开「设置 → 音源」：
   - 点“导入 LX 音源 (.js)”从文件 App 选择；或
   - 在“通过链接导入”里粘贴音源链接
2. 等待状态显示“已加载”，确认支持的平台
3. 回到「搜索」页：
   - 选择平台
   - 切换「单曲 / 歌单 / 歌手」
   - 输入关键词搜索
4. 搜索页右上角图表按钮打开排行榜
5. 点击歌曲播放；播放页可切换顺序/随机、查看队列
6. 播放页点“收藏”或搜索结果长按，添加到自己歌单
7. 「歌单」页管理歌单、播放全部
8. 「下载」页管理下载和离线播放
9. 「设置」页调整音质、清缓存、配置 LX 数据同步

> 音源文件包含你的 key，工程里没有内置任何音源；请勿把音源提交到公开仓库。

## 数据与缓存位置

- 音源脚本：App 容器 `Application Support/LXMusicSources`
- 下载文件：App 容器 `Application Support/LXMusicDownloads`
- 自定义歌单：App 容器 `Application Support/LXMusicPlaylists`
- 播放地址缓存：内存，App 重启后清空
- 歌词缓存：内存，App 重启后清空
- 同步服务器地址：UserDefaults
- 同步密码不持久化，每次同步需要重新输入

## 架构

```text
SwiftUI Views
  SearchView / ChartsView / PlaylistsView / DownloadsView
  SourcesView / SettingsView / PlayerView / MiniPlayerBar
        │
        ├── SearchService
        │     ├── 五平台单曲搜索
        │     ├── 歌单/歌手搜索
        │     └── ChartService（酷我/酷狗/QQ/网易云榜单）
        │
        ├── PlaylistStore（自定义歌单持久化）
        ├── LXSyncManager / LXSyncClient（LX 同步服务器）
        │
        ├── PlaybackCoordinator
        │     ├── 队列、顺序/随机、自动下一首
        │     ├── 跨音源回退
        │     └── 本地文件优先
        │
        ├── SourceManager（持久化、加载、musicUrl 调用）
        │      └── LXSourceRuntime
        │             ├── JavaScriptCore + 官方 user-api-preload.js
        │             ├── __lx_native_call__：网络 / init / response
        │             ├── crypto：MD5 / AES / RSA
        │             └── setTimeout
        │
        └── PlayerEngine
               ├── AVPlayer + AVAudioSession
               ├── Now Playing / 封面 / 队列信息
               └── MPRemoteCommandCenter（播放/暂停/上一曲/下一曲/进度）
```

## 调试开关（仅 DEBUG）

通过 `SIMCTL_CHILD_` 环境变量可在模拟器自动测试：

```bash
SIMCTL_CHILD_LX_AUTO_SEARCH='周杰伦' \
SIMCTL_CHILD_LX_AUTO_PLAY=1 \
SIMCTL_CHILD_LX_AUTO_PLATFORM=kw \
xcrun simctl launch --terminate-running-process booted com.owen.LXMusicNative
```

常用变量：

- `LX_AUTO_SEARCH`：启动后自动搜索
- `LX_AUTO_PLAY=1`：自动播放第一条结果
- `LX_AUTO_PLATFORM=kw|kg|tx|wy|mg`
- `LX_AUTO_SCOPE=songs|playlists|artists`
- `LX_AUTO_QUALITY=128k|320k|flac|flac24bit`
- `LX_AUTO_OPEN_CHARTS=1`：打开排行榜
- `LX_AUTO_OPEN_PLAYER=1`：自动打开全屏播放页
- `LX_AUTO_OPEN_QUEUE=1`：打开播放列表
- `LX_AUTO_SYNC_URL` / `LX_AUTO_SYNC_PASSWORD`：自动测试 LX 同步

调试日志写入 App 的 `Documents/lx-debug.log`。

## 已知限制

- 只支持一个当前音源，导入新音源会替换
- 咪咕只支持单曲搜索；不支持排行榜、歌单/歌手搜索
- QQ音乐暂不支持歌手搜索
- 排行榜目前覆盖酷我、酷狗、QQ音乐、网易云
- 没有评论、MV、每日推荐
- 歌词不含逐字卡拉 OK 高亮动画（逐字歌词会被转成整行歌词）
- 下载没有百分比进度和断点续传
- 没有单曲循环/列表循环模式；自动播完最后一首停止，手动下一首会循环
- 没有 CarPlay、淡入淡出、均衡器
- 没有 URL 请求头代理；音源返回地址需要 Referer/Cookie 时可能无法播放
- 音频格式依赖 AVPlayer；常见 mp3/flac 可用，ape 等未验证
- 跨音源回退按歌名/歌手/时长匹配，极少数同名版本可能匹配错误
- 网易云部分搜索结果没有封面，会显示占位图
- 第三方搜索/榜单接口可能失效或限流，需要后续更新
- `Info.plist` 放开了 ATS（允许 HTTP），仅适合个人自签
- 没有内置音源/key；key 失效时需要自行更新音源
- 灵动岛显示依赖系统 Now Playing 和设备支持，模拟器不一定可见

## 相关文档

- [可行性分析](docs/FEASIBILITY.md)
- [验证报告](docs/VERIFICATION.md)
- [Apple Music 风格重构计划](docs/UI-PLAN.md)
