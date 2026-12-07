# LX Music Native（iOS 27 骨架）

一个最小可用的原生 iOS 音乐 App 骨架：**SwiftUI + JavaScriptCore 音源宿主 + 多平台搜索/排行榜 + AVPlayer 播放**。

- 不依赖 React Native / Electron
- 只支持 iOS 27+
- 面向个人自签使用，不面向 App Store（原因见 `docs/FEASIBILITY.md`）

## 已实现

- 导入 LX 自定义音源：本地 `.js` 文件，或 http(s) 链接；可更换、可移除
- JavaScriptCore 沙箱：网络、MD5/AES/RSA、定时器桥
- 解析音源 `inited`，显示支持的平台/音质
- KW（酷我）/ KG（酷狗）搜索、分页；切换平台会自动用当前关键词重新搜索
- 搜索结果、播放页、下载页显示歌曲封面；点击封面/歌曲行即可播放
- 播放列表：搜索/下载自动形成队列，支持顺序播放、随机播放、上一首/下一首、队列页
- 当前 App 运行期间缓存“歌曲 + 音质”的播放地址，避免重复请求音源；设置页可清除
- 点击歌曲 → 向音源请求 `musicUrl` → AVPlayer 播放
- 单独的音质设置（128k / 320k / FLAC / Hi-Res）；优先使用所选音质，当前歌曲没有时自动用最高可用音质
- 单独的下载音质设置 + 下载页 + 离线播放 + 删除下载
- 下载保存在 App 容器，同一 Bundle ID 重新自签不会丢失
- 后台音频、锁屏/控制中心基础控制、Now Playing 封面
- 锁屏/控制中心使用系统 Now Playing（Apple 官方播放器样式）显示封面；封面写入 `MPMediaItemPropertyArtwork`，灵动岛复用系统 Now Playing 封面，不额外添加 Live Activity 小组件
- 系统 Now Playing 支持播放/暂停、上一曲、下一曲和拖动进度
- 自定义歌单：新建/删除、添加歌曲、歌单详情、按歌单队列播放
- LX 数据同步：连接 LX 同步服务器（协议 v4），拉取/上传自定义歌单；兼容 LX MusicInfo 的 `meta.songId`/`meta.hash`/`meta.picUrl` 结构
- 歌单歌曲若已有下载文件，播放时优先使用本地文件
- 歌曲播完立即切换为结束状态；自动播放列表下一首（顺序/随机，最后一首停止）
- 当前渠道不可播放时自动尝试其他音源（KG/KW/TX/WY/MG），切换过程中显示短提示
- 全屏播放页（下拉/按钮收起）+ 迷你播放条 + 播放列表/播放模式

## 运行

1. 用 Xcode 27+ 打开 `LXMusicNative.xcodeproj`
2. 选择你的开发者 Team，按需修改 Bundle Identifier
3. 选择 iOS 27 模拟器或真机运行

真机自签：免费 Apple ID 7 天有效；付费开发者账号 1 年。到期重签即可。

## 使用

1. 打开「音源」页：
   - 点 **导入 LX 音源 (.js)** 从文件 App 选择；或
   - 在 **通过链接导入** 里粘贴音源链接，点“从链接导入/更换音源”
2. 等待状态显示“已加载”，确认支持平台包含 KW / KG
3. 回到「搜索」页，选择酷我/酷狗，输入关键词，点歌播放
4. 点歌曲右侧下载按钮；「下载」页可以离线播放，左滑删除
5. 播放页可以切换顺序/随机、打开播放列表、切换上一首/下一首
6. 「设置」页分别调整播放音质、下载音质、清除缓存，或配置 LX 数据同步
7. 「歌单」页新建歌单；搜索页长按歌曲或播放页点“收藏”添加歌曲
8. 搜索页右上角图表按钮打开音乐排行榜，选择平台和榜单
9. 搜索框下方切换「单曲 / 歌单 / 歌手」；歌单结果点开即可查看歌曲

> 音源文件包含你的 key，工程里没有内置任何音源；请勿把音源提交到公开仓库。

## 调试开关（仅 DEBUG）

通过 `SIMCTL_CHILD_` 环境变量可在模拟器自动测试：

```bash
SIMCTL_CHILD_LX_AUTO_SEARCH='周杰伦' \
SIMCTL_CHILD_LX_AUTO_PLAY=1 \
SIMCTL_CHILD_LX_AUTO_PLATFORM=kw \
xcrun simctl launch --terminate-running-process booted com.owen.LXMusicNative
```

- `LX_AUTO_SEARCH`：启动后自动搜索
- `LX_AUTO_PLAY=1`：自动播放第一条结果
- `LX_AUTO_PLATFORM=kw|kg`
- `LX_AUTO_QUALITY=128k|320k|flac|flac24bit`（写入音质偏好）

调试日志写入 App 的 `Documents/lx-debug.log`。


## 架构

```text
SwiftUI Views
  SearchView  SourcesView  PlayerView / MiniPlayerBar
        │
        ├── SearchService（KW / KG HTTP + JSON 解析）
        │
        ├── SourceManager（持久化、加载、musicUrl 调用）
        │      └── LXSourceRuntime（JavaScriptCore + 官方 user-api-preload.js）
        │             ├── __lx_native_call__：网络 / init / response
        │             ├── crypto：MD5 / AES / RSA
        │             └── setTimeout
        │
        └── PlayerEngine（AVPlayer + AVAudioSession + Now Playing）
```

## 已知限制

- 只做了 KW/KG 搜索；没有歌单、歌词、评论、自动换源
- 只支持一个当前音源（导入新音源会替换）
- 音质匹配基于搜索结果声明的音质；极少数字段缺失时会退回 128k
- 没有做 URL 请求头代理；如果音源返回的地址需要 Referer/Cookie，需要后续加本地代理
- 音频格式依赖 AVPlayer；常见 mp3/flac 可用，ape 等未验证
- `Info.plist` 放开了 ATS（任意 HTTP），仅适合个人自签
- 没有内置音源/key；key 失效时需要自行更新音源

## 相关文档

- [可行性分析](docs/FEASIBILITY.md)
- [M0 验证报告](docs/VERIFICATION.md)
