# LX Music Native（iOS 27 骨架）

一个最小可用的原生 iOS 音乐 App 骨架：**SwiftUI + JavaScriptCore 音源宿主 + KW/KG 搜索 + AVPlayer 播放**。

- 不依赖 React Native / Electron
- 只支持 iOS 27+
- 面向个人自签使用，不面向 App Store（原因见 `docs/FEASIBILITY.md`）

## 已实现

- 导入 LX 自定义音源 `.js`（User API v2，官方 preload 协议）
- JavaScriptCore 沙箱：网络、MD5/AES/RSA、定时器桥
- 解析音源 `inited`，显示支持的平台/音质
- KW（酷我）/ KG（酷狗）搜索、分页；切换平台会自动用当前关键词重新搜索
- 点击歌曲 → 向音源请求 `musicUrl` → AVPlayer 播放
- 单独的音质设置（128k / 320k / FLAC / Hi-Res）；优先使用所选音质，当前歌曲没有时自动用最高可用音质
- 后台音频、锁屏/控制中心基础控制、Now Playing
- 全屏播放页（下拉/按钮收起）+ 迷你播放条

## 运行

1. 用 Xcode 27+ 打开 `LXMusicNative.xcodeproj`
2. 选择你的开发者 Team，按需修改 Bundle Identifier
3. 选择 iOS 27 模拟器或真机运行

真机自签：免费 Apple ID 7 天有效；付费开发者账号 1 年。到期重签即可。

## 使用

1. 打开「音源」页 → **导入 LX 音源 (.js)** → 从文件 App 选择你的音源
2. 等待状态显示“已加载”，确认支持平台包含 KW / KG
3. 回到「搜索」页，选择酷我/酷狗，输入关键词，点歌播放
4. 「设置」页可以单独调整音质偏好；播放时会自动匹配，没有对应音质就用当前歌曲的最高音质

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

`SourceManager` 在 DEBUG 下还会自动导入 `Documents/ikun-music-source.js`（如果存在），方便模拟器测试；正式使用请用「音源」页导入。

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

- 只做了 KW/KG 搜索；没有歌单、歌词、下载、评论、换源
- 只支持一个当前音源
- 音质匹配基于搜索结果声明的音质；极少数字段缺失时会退回 128k
- 没有做 URL 请求头代理；如果音源返回的地址需要 Referer/Cookie，需要后续加本地代理
- 音频格式依赖 AVPlayer；常见 mp3/flac 可用，ape 等未验证
- `Info.plist` 放开了 ATS（任意 HTTP），仅适合个人自签
- 没有内置音源/key；key 失效时需要自行更新音源

## 相关文档

- [可行性分析](docs/FEASIBILITY.md)
- [M0 验证报告](docs/VERIFICATION.md)
