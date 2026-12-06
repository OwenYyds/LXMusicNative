# LX Music iOS 可行性分析

- 日期：2026-12-06
- 参考项目：[lx-music-mobile](https://github.com/lyswhut/lx-music-mobile)（v1.9.4，React Native，Apache-2.0）、[lx-music-desktop](https://github.com/lyswhut/lx-music-desktop)（v2.12.7，Electron + Vue，Apache-2.0）
- 分析对象：工作区现有 `LXMusicIOS` 原型 + 从零实现一条 iOS 27 原生路线
- 结论：**技术可行；App Store 不可行；原生骨架已完成并通过真实音源验证。**
- **2026-12-06 M0 验证更新**：真实音源（自定义音源 v3）已在原生 iOS 骨架中跑通：JavaScriptCore 加载、KW/KG 搜索、完整歌曲播放（实测 299s / 269s）。骨架代码在 `LXMusicNative`。详见 [VERIFICATION.md](VERIFICATION.md)。

---

## 1. 结论摘要

### 1.1 三句话结论

1. **能做成**：用 SwiftUI + JavaScriptCore 复刻 LX 的“音源宿主 + 内置搜索”两层结构，在 iOS 27 上搜索、播放、后台/锁屏控制都可以实现。社区已有 iOS 适配 fork 验证了 JavaScriptCore + CommonCrypto 跑 LX 音源的路线（[issue #990](https://github.com/lyswhut/lx-music-mobile/issues/990)）。
2. **“有音源”不等于“能搜索”**：LX 音源协议只提供 `musicUrl`（以及 local 源的 `lyric`/`pic`），**没有 search action**。搜索必须复用 lx-music 内置的 `musicSdk`（kw/kg/tx/wy/mg 五个平台）。
3. **不要为上架做**：App Store 审核指南 2.5.2 明确禁止下载并执行会改变 App 功能的代码，5.2.3 限制未授权的音视频下载/分享；国内上架还需要 ICP 备案与音乐版权资质。个人自签/侧载是现实路径。

### 1.2 推荐路线

**原生 SwiftUI（iOS 27）+ 两个 JavaScriptCore 运行时：**

- 运行时 A：LX 音源宿主（不可信脚本，按官方 preload 协议实现）。
- 运行时 B：内置搜索 SDK（可信代码，直接打包 lx-music-mobile 的 `src/utils/musicSdk`）。
- 原生层：URLSession 网络桥、CommonCrypto/Security 加密桥、AVPlayer 播放、后台音频、锁屏/控制中心。

不建议直接把 React Native 版整体移植到 iOS：能跑，但 RN 0.73 + Xcode 27 的工具链、Android 专用原生模块、包体积都会成为长期负担。社区 fork 适合“快速得到一个可用 App”，不适合“做一个界面自主可控的最小 App”。

### 1.3 现有原型判断

工作区 `LXMusicIOS` 已有 SwiftUI 外壳、搜索页、音源页、AVPlayer 基础播放，能在 iOS 27.2 模拟器运行。但它的“LX 脚本”协议是**自造协议**，不是 LX 真实协议，导入真实音源无法工作；同时没有内置搜索后端。详见第 6 节。

---

## 2. 参考项目是怎么做的

### 2.1 音源（自定义源 / User API）

LX 的“音源”本质是一段用户导入的 JavaScript，运行在 App 提供的沙箱里，通过事件与宿主通信。官方文档（[自定义源脚本编写说明](https://lxmusic.toside.cn/desktop/custom-source)）给出的模型是：

```js
const { EVENT_NAMES, request, on, send } = globalThis.lx

// 1. 注册请求处理器
on(EVENT_NAMES.request, ({ source, action, info }) => {
  // action: musicUrl / lyric / pic
  // 必须返回 Promise
})

// 2. 初始化完成后通知宿主
send(EVENT_NAMES.inited, {
  sources: {
    kw: {
      name: '酷我音乐',
      type: 'music',
      actions: ['musicUrl'],
      qualitys: ['128k', '320k', 'flac', 'flac24bit'],
    },
  },
})
```

宿主侧的关键行为：

| 环节 | 做法 |
|---|---|
| 脚本导入 | 读取 `.js`，解析头部 `@name/@description/@version/@author/@homepage` |
| 沙箱 | Android 用 QuickJS；桌面版用隐藏 BrowserWindow + preload；iOS fork 用 JavaScriptCore |
| 注入 API | `globalThis.lx`：`EVENT_NAMES`、`request`、`send`、`on`、`utils.crypto`、`utils.buffer`、`currentScriptInfo`、`version`、`env` |
| 网络 | 脚本不直接联网，统一走 `lx.request(url, options, callback)`，由宿主代发并限制 URL |
| 加密 | 脚本通过 `lx.utils.crypto` 调宿主原生 MD5/AES/RSA；不把 Node `crypto` 暴露给脚本 |
| 初始化 | 等待 `inited` 事件，拿到脚本支持的 source/actions/qualitys，超时/报错则标记音源不可用 |
| 播放取址 | 调 `handler({ source, action: 'musicUrl', info: { type, musicInfo } })`，脚本返回 URL 字符串 |
| 校验 | 宿主校验返回值必须是 `http(s)`、长度受限；失败可换下一个音源/音质 |

官方文档明确写着：**“除了 local 外，其他的固定为 `['musicUrl']`”**。也就是说，在线音源只负责“把某首歌的播放地址给我”，不负责“按关键词搜歌”。

> 这是本项目最容易踩的认知坑：用户说“我已经有音源”，只能解决播放地址；搜索仍然需要 App 自带搜索后端。

### 2.2 搜索（内置 musicSdk）

搜索是 lx-music 客户端内置的，不经过音源。移动版在 `src/utils/musicSdk`，桌面版在 `src/renderer/utils/musicSdk`，每个平台一个目录：

| source | 平台 | 搜索接口（示意） | 签名/加密 | 复用难度 |
|---|---|---|---|---|
| `kw` | 酷我 | `search.kuwo.cn/r.s` | 无，GET + JSON | 低（实测 200） |
| `kg` | 酷狗 | `songsearch.kugou.com/song_search_v2` | 无，GET + JSON | 低（实测 200） |
| `tx` | QQ 音乐 | `u.y.qq.com/cgi-bin/musics.fcg` | `zzcSign`：SHA1 + 自定义变换 | 中 |
| `wy` | 网易云 | `interface.music.163.com/eapi/batch` | eapi：AES-ECB + MD5 | 中 |
| `mg` | 咪咕 | `jadeite.migu.cn/music_search/v3/search/searchAll` | MD5 签名 + 固定常量 | 中（未签名会 411） |
| `xm` | 虾米 | 已停服 | — | 排除 |

调用形态：

```js
musicSdk[source].musicSearch.search(keyword, page, limit)
// -> { list, allPage, total, source }
// list[i] 是 LX.Music.MusicInfo：
// { source, songmid, name, singer, albumName, interval, img,
//   hash, strMediaMid, albumId, copyrightId, types, _types, typeUrl, ... }
```

搜索结果里的完整 `musicInfo` 必须原样传给音源。音源脚本可能用 `songmid`、`hash`、`strMediaMid`、`copyrightId` 等字段去换播放地址，少一个字段就可能失败。

**关键结论：**

- lx-music 没有“搜索服务端”。所谓“搜索后端”就是这组客户端 JS 模块，直接调用第三方音乐平台的接口。
- 想“直接套用”，正确做法是把这组 JS 打包进 App，在 JSCore 里跑；不是找一个 REST URL。
- 如果一定要服务端形态，只能自建一层代理/桥（见 3.4 方案 C），lx-music 本身不提供。

### 2.3 播放

LX 的播放链路是：

1. 搜索结果（`musicInfo`）→ 用户点播放。
2. 选中音源 → `musicUrl` → 得到 URL。
3. 按音源声明的 `qualitys` 与歌曲 `_types` 选音质，失败降级。
4. 播放器加载 URL；失败则换源/换音质。

移动版用 `react-native-track-player`（lyswhut fork），桌面版用 Electron 播放器。iOS 原生对应 `AVPlayer` + `AVAudioSession` + `MPNowPlayingInfoCenter`/`MPRemoteCommandCenter`，能力足够，但“自定义请求头”是坑（见 5.3）。

---

## 3. 可行性矩阵

| 需求 | 结论 | 依据 / 说明 |
|---|---|---|
| 导入并运行现有 LX 音源 | **可行** | JSCore + 官方 preload 协议；社区 iOS fork 已验证；需实测用户的具体脚本 |
| 复用 lx-music 搜索后端 | **可行，需打包改造** | `musicSdk` 是纯 JS，依赖 Buffer/pako/原生加密/fetch，需要适配层 |
| 搜索 kw/kg | **高可行** | 接口无签名，当前网络实测 200 |
| 搜索 tx/wy/mg | **中高可行** | 需要 SHA1/AES/MD5/RSA，原生都能实现；接口稳定性是主要风险 |
| 播放直链 | **可行** | AVPlayer 支持 mp3/aac/flac 等；ape 等格式需验证 |
| 带 Referer/Cookie 的播放 | **可行但需绕路** | AVPlayer 无公开自定义头 API，需要本地代理/下载/私有 key |
| 后台播放 + 锁屏控制 | **可行** | `UIBackgroundModes: audio` + AVAudioSession + NowPlaying |
| iOS 27 适配 | **可行** | 本机 Xcode 27.2 / iOS 27.2 SDK / Swift 6.4.2，已有模拟器运行记录 |
| App Store 上架 | **不可行** | 2.5.2（执行下载代码）+ 5.2.3（未授权媒体）+ 国内资质 |
| 个人自签安装 | **可行** | 免费 7 天 / 付费 1 年；SideStore 等可自动续签 |

---

## 4. 推荐架构

```text
┌─────────────────────────────────────────────────────────┐
│ SwiftUI (iOS 27)                                        │
│  SearchView  SourceView  PlayerView / MiniPlayer        │
└───────────────┬─────────────────────────┬───────────────┘
                │                         │
┌───────────────▼──────────────┐  ┌───────▼───────────────┐
│ SearchEngine (可信)          │  │ LXSourceHost (不可信) │
│  JSCore + bundled musicSdk   │  │  JSCore + preload     │
│  kw/kg/tx/wy/mg              │  │  lx.on/request/send   │
└───────────────┬──────────────┘  └───────┬───────────────┘
                │                         │
        ┌───────▼─────────────────────────▼───────┐
        │ Native Bridge                           │
        │  URLSession (headers/cookies/timeout)   │
        │  CommonCrypto/Security (MD5/SHA1/AES/RSA)│
        │  Timer / cancellation / size limits     │
        └───────┬─────────────────────────────────┘
                │
        ┌───────▼─────────────────────────────────┐
        │ Player                                  │
        │  AVPlayer + AVAudioSession(.playback)   │
        │  NowPlaying + RemoteCommand             │
        │  optional local HTTP proxy for headers  │
        └─────────────────────────────────────────┘
```

### 4.1 两个 JSCore 运行时，而不是一个

- **SearchEngine**：可信代码，打包进 App，负责五个平台的搜索。
- **LXSourceHost**：不可信代码，用户导入，负责 `musicUrl`。

分开的原因：

1. 安全边界：音源脚本不应看到搜索 SDK 的内部状态、cookie、网络桥实现。
2. 稳定性：音源脚本死循环/崩溃不拖垮搜索。
3. 升级：搜索 SDK 跟 App 版本走；音源可独立导入。

### 4.2 数据流

```text
用户输入关键词
  → SearchEngine.search(source, keyword, page)
  → [MusicInfo]（保留完整字段）
  → 用户点歌
  → 根据 musicInfo.source 选择音源
  → LXSourceHost.invoke("musicUrl", { type, musicInfo })
  → URL
  → Player.play(url)
```

### 4.3 音源与搜索源的匹配

- 音源 `inited` 后返回支持的 source 列表（如只有 `kw`、`kg`）。
- 搜索页只展示“音源支持的 source”对应的 tab；或展示全部但把不可播放的置灰。
- 这能避免“搜到了但播不了”的坏体验。

---

## 5. 关键技术点

### 5.1 音源宿主：按官方 preload 1:1 实现

不能只实现 `on('request')`。真实脚本会用到以下 API，缺一个都可能跑不起来：

| API | 说明 |
|---|---|
| `EVENT_NAMES` | `request` / `inited` / `updateAlert` |
| `on(name, handler)` | 目前只支持 `request` |
| `send(name, data)` | `inited` 必须发；`updateAlert` 可选 |
| `request(url, options, callback)` | 回调式，返回取消函数；支持 `method/headers/body/form/timeout/binary` |
| `utils.crypto.md5` | 原生 MD5 |
| `utils.crypto.aesEncrypt(buffer, mode, key, iv)` | CBC-PKCS7 / ECB-NoPadding |
| `utils.crypto.rsaEncrypt(buffer, key)` | Raw / OAEP-SHA1 |
| `utils.crypto.randomBytes` | JS 实现即可 |
| `utils.buffer.from/bufToString` | base64/hex/utf8/binary |
| `currentScriptInfo` | 脚本元信息 |
| `version: "2.0.0"`、`env: "mobile"` | 脚本可能据此分支 |
| `setTimeout/clearTimeout` | 脚本常用；JSCore 没有，需桥接 |

实现要点：

1. 在 `JSContext` 里先 `evaluateScript(preload)`，再执行用户脚本。
2. `send(inited)` 到达前，宿主处于“加载中”；超时（如 10s）或异常则失败。
3. `handler` 的返回值必须是 Promise；宿主用 `Promise.resolve(...)` 兼容。
4. `musicUrl` 返回的是**字符串 URL**，不是 `{url}`；这与现有原型不同。
5. 传给脚本的 `musicInfo` 必须是完整的嵌套对象，不能压成 `[String:String]`。
6. 所有 JSCore 调用放在同一条串行队列；网络回调再切回该队列。
7. 限制：脚本 ≤ 2MB、响应 ≤ 5MB、请求 ≤ 20s、URL 只允许 http(s)、屏蔽内网/回环地址。
8. 不建议暴露 `eval`/`Function`；官方 preload 会禁用动态代码执行。

### 5.2 搜索 SDK：打包而不是重写

基线选 **lx-music-mobile 的 `src/utils/musicSdk`**，不是桌面版：

- 移动版已经为 Hermes/RN 做过适配（`@/utils/nativeModules/crypto`、`react-native-quick-md5`、`pako`、`Buffer`）。
- 桌面版依赖 `needle`、`zlib`、`tunnel`、`dns`、Node `crypto`，搬到 iOS 更麻烦。

打包步骤（建议用 esbuild）：

1. 复制 `musicSdk/{kw,kg,tx,wy,mg}`、`utils.js`、`options.js`、`versionChars`，以及 `utils/index.ts` 里的 `decodeName/formatPlayTime/sizeFormate`。
2. 写一个 `request-ios.js`，替换 `src/utils/request.js`，把 `fetch` 换成原生 `__nativeFetch`，但保持返回结构 `{ statusCode, statusMessage, headers, body, url, ok }`。
3. alias 掉 RN 专用模块：
   - `@/utils/nativeModules/crypto` → 原生桥 shim（md5/sha1/aes/rsa）
   - `react-native-quick-md5` → 同上
   - `react-native-quick-base64` → JS `btoa/atob` 或原生
4. 注入 polyfill：`Buffer`（npm `buffer`）、`btoa/atob`、`TextEncoder/TextDecoder`、`setTimeout`、`console`。
5. 打包成单文件 IIFE，暴露：
   ```js
   globalThis.LXSearch = {
     sources: ['kw','kg','tx','wy','mg'],
     search(source, keyword, page, limit) { ... }
   }
   ```
6. 在 JSCore 里 `evaluateScript` 后调用；结果用 JSON 回传 Swift，再解码成 `MusicInfo`。

预计 bundle 体积：几百 KB（含 pako/he/Buffer），对 App 体积影响可接受。

**为什么不直接在 Swift 里重写搜索？**
- 违反“直接套用项目中可用的搜索后端”的要求。
- 五个平台的签名/字段解析会持续变化，跟着上游 JS 更新成本更低。
- 但可以保留“Swift 原生兜底”作为 Plan B（先只做 kw/kg）。

### 5.3 播放：AVPlayer 的坑

| 问题 | 方案 |
|---|---|
| 后台播放 | `UIBackgroundModes: audio`；`AVAudioSession.setCategory(.playback)`；处理中断/路由变化 |
| 锁屏/控制中心 | `MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`（play/pause/next/previous） |
| 进度 | 周期观察 `AVPlayerItem.currentTime`；`addPeriodicTimeObserver` |
| 自定义请求头 | AVPlayer 没有公开 API。优先级：① 直链直接播；② App 内本地 HTTP 代理（`NWListener`，转发时加 Referer/UA/Cookie，支持 Range）；③ 下载后本地播放。不要依赖 `AVURLAssetHTTPHeaderFieldsKey`（私有 key，上架风险） |
| HTTP 直链 | ATS 限制；个人版可 `NSAllowsArbitraryLoads`，或按域名加例外；媒体可 `NSAllowsArbitraryLoadsForMedia` |
| 格式 | mp3/aac/m4a/flac 一般可播；ape 等需验证，必要时转码/降级 |
| 失败换源 | `musicUrl` 失败/播放失败时，尝试同 source 的其他音源或降音质 |

对“基础最简单”的 MVP，可以先只做：直链播放 + 播放/暂停 + 进度 + 后台 + 锁屏。本地代理作为第二阶段。

### 5.4 iOS 27 适配

本机环境（已核查）：

- Xcode 27.2（Build 27B52）
- iOS 27.2 SDK（`iphoneos27.2`）
- Swift 6.4.2
- 模拟器：iPhone 17 / iPhone 18 Pro / iPad 等，iOS 27.2 runtime 已安装

建议：

- Deployment Target 设 iOS 27.0（用户明确说只需适配 iOS 27）。
- SwiftUI：`@Observable`（Observation）、`NavigationStack`、`TabView`、`.searchable`、`ContentUnavailableView`。
- iOS 27 的浮动 Tab Bar / Liquid Glass 会自动生效；无需刻意仿制参考项目 UI。
- `Info.plist`：`UIBackgroundModes = audio`；按需 ATS 例外。
- 若未来分发：补 `PrivacyInfo.xcprivacy`（UserDefaults 等 required reason API）。
- Swift 6 并发：`JSContext` 非 `Sendable`，用 actor/串行队列封装，避免在多个线程碰同一个 context。

> 环境备注：当前命令行 `xcodebuild` 曾报 `SwiftUIMacros.StateMacro` 插件 “malformed response”，属于本机工具链/插件缓存或沙箱层面的问题，不是代码错误；在 Xcode GUI 里需复核。现有 App 之前已成功安装到模拟器，方案本身不受影响。

---

## 6. 现有 `LXMusicIOS` 原型评估

工作区现有代码是 UI/播放骨架，能跑，但不是可用的 LX 客户端。README 里“LX 风格”的描述容易被误解为兼容官方音源，实际并不是。

| 模块 | 现状 | 问题 | 处理 |
|---|---|---|---|
| SwiftUI 外壳 | 搜索页 + 音源页 + 浮动 Tab | 可用 | **保留** |
| `AudioPlayer` | `AVPlayer` 直链播放/暂停 | 无队列、无进度、无后台、无锁屏、无错误恢复 | **增强** |
| `SourceStore` | UserDefaults 存音源配置 | 可用 | 保留/扩展 |
| `ScriptStorage` | 导入 `.js` 到 Application Support | 可用 | 保留 |
| `LXScriptMusicSource` | 自造 `handler(action, payload)` 协议 | **与真实 LX 音源不兼容**：缺 preload、`send(inited)`、`utils`、`setTimeout`、回调式 `request`；`musicUrl` 返回值格式也不对 | **重写** |
| 搜索 | iTunes + 自造 JSON HTTP | 没有 lx-music 搜索后端 | **替换/新增** |
| 数据模型 | `sourcePayload: [String:String]` | 丢失嵌套字段（`_types`、`typeUrl` 等），真实音源无法取址 | **改为完整 `MusicInfo` 字典** |
| 搜索去重 | 按 `title|artist` 跨源去重 | 抹掉 source，导致无法选对音源 | **按源分组，不跨源去重** |

具体不兼容点（可对照代码）：

- `LXScriptMusicSource.swift` 里注册的是 `handler`，调用 `handler(action, payload)`；真实协议是 `handler({ source, action, info })`。
- 没有 `EVENT_NAMES` / `send` / `on` 的完整语义，脚本不会进入“已初始化”状态。
- `lx.request` 被实现成 Promise；真实脚本用回调 `(err, resp)`，会直接挂起或报错。
- 没有 `lx.utils.crypto` / `lx.utils.buffer`，多数音源脚本会失败。
- `playbackURL` 用 `{id}` 调 `musicUrl`，真实脚本需要 `{ type, musicInfo }`。

**结论：UI 外壳可以留，音源/搜索/播放核心全部重做。**

---

## 7. 分发与合规

### 7.1 App Store：不建议投入

Apple 审核指南（[原文](https://developer.apple.com/app-store/review/guidelines/)）：

> **2.5.2** Apps should be self-contained in their bundles... nor may they download, install, or execute code which introduces or changes features or functionality of the app...

导入并执行用户提供的音源 JS，正是“下载/执行改变 App 功能的代码”，属于硬性违规。

> **5.2.3** Apps should not facilitate illegal file sharing or include the ability to save, convert, or download media from third-party sources... without explicit authorization...

即便不做下载，仅提供未授权音源的在线播放，也存在版权/授权风险。

国内上架还涉及：ICP 备案、软件著作权、网络文化经营许可、音乐版权授权等。**这不是技术能绕过的。**

### 7.2 可行的分发方式

| 方式 | 成本 | 有效期 | 说明 |
|---|---|---|---|
| 免费 Apple ID 自签 | 0 | 7 天 | 最多 3 个 App；到期重签 |
| 付费开发者账号（adhoc） | $99/年 | 1 年 | 最多 100 台设备；需 UDID |
| SideStore / AltStore + LiveContainer | 0 | 7 天自动续 | 社区反馈可用，需自行验证 iOS 27 |
| TestFlight | $99/年 | 90 天/构建 | 需审核；此类 App 容易被移除，不适合长期 |
| 企业证书 | — | — | 违规分发，不建议 |
| EU 第三方市场 | — | — | 中国大陆不可用 |

### 7.3 法律与命名

- 音源脚本、音乐内容版权由使用者负责；不要把音源打包进仓库分发。
- 个人使用可保留“LX Music”字样；若公开分发，注意项目名称/商标与 Apache-2.0 的 NOTICE/归属要求。
- 复用 lx-music 代码时保留 Apache-2.0 许可证与版权声明。

---

## 8. 工作量估算

以“现有 SwiftUI 外壳 + 重写核心”为基线，单人 + AI 辅助：

| 阶段 | 内容 | 预计 |
|---|---|---|
| M0 技术验证 | JSCore 跑真实音源 `musicUrl`；打包 kw/kg 搜索；模拟器播放 | 2–3 天 |
| M1 音源宿主 | preload 全量 API、加密桥、超时/错误、初始化握手、完整 musicInfo | 3–4 天 |
| M2 搜索 | musicSdk 打包、五源适配、分页、源筛选、结果模型 | 3–4 天 |
| M3 播放器 | 队列、进度、后台、锁屏、远程控制、失败换源 | 3–4 天 |
| M4 UI/联调 | 搜索/音源/播放页、持久化、异常提示、iOS 27 细节 | 2–3 天 |
| **合计** | | **约 2.5–3.5 周** |

压缩版：只做 kw/kg + 一个音源 + 直链播放 + 后台/锁屏，可压到 **7–10 天**。

如果改用社区 RN iOS fork：拿到可用 App 可能只要 1–3 天（构建 + 签名），但自定义 UI、包体积、后续维护成本更高；且依赖 RN 0.73 与 Xcode 27 的兼容性。

---

## 9. 风险清单

| 风险 | 概率 | 影响 | 缓解 |
|---|---|---|---|
| 用户音源脚本与 LX 2.0 协议不完全兼容（混淆/私有 API/版本差异） | 中高 | 高 | 用真实脚本做 M0；按官方 preload 逐项补齐；保留日志 |
| 搜索接口变更/风控/地区限制 | 高（长期） | 高 | 跟随上游 `musicSdk` 更新；多源兜底；服务端代理备选 |
| 播放 URL 需要 Referer/Cookie/UA | 中高 | 中高 | 本地 HTTP 代理；下载播放；优先选直链音源 |
| ATS 阻止 HTTP 搜索/播放 | 高 | 中 | 个人版放开 ATS；按域名例外；优先 HTTPS |
| JSCore 内存/死循环 | 中 | 中 | 串行队列、超时、响应大小限制、必要时重建 context |
| iOS 27 工具链/宏插件问题 | 低 | 低 | Xcode GUI 构建；清理 DerivedData/插件缓存 |
| 自签 7 天过期 | 高 | 中 | SideStore 自动续签；付费账号 |
| 版权/下架/法律风险 | 中 | 高 | 仅个人使用；不公开分发音源；不提供下载 |
| App Store 被拒 | 确定 | — | 不以上架为目标 |

---

## 10. 建议与待确认

### 10.1 建议

1. **先做 M0，不先做 UI**。M0 只验证三件事：
   - 你的音源脚本能在 JSCore + 官方 preload 下完成 `inited`；
   - 能对一首歌返回可播放的 `musicUrl`；
   - 打包后的 `musicSdk` 能在 JSCore 里跑通 kw/kg 搜索。
   这三件事过了，后面都是工程量；过不了，先修协议/换源，不要堆 UI。
2. **保留现有 `LXMusicIOS` 外壳**，替换 `LXScriptMusicSource`、新增 `SearchEngine`、增强 `AudioPlayer`。
3. **不要为 App Store 设计**。如果必须上架，需要改变产品形态（合法授权内容、无用户脚本、无未授权音源），那是另一个项目。

### 10.2 需要你确认的问题

1. **音源形态**：你的音源是标准 LX 2.x 的 `.js` 吗？支持哪些 source（kw/kg/tx/wy/mg）？能否放一份到工作区（可脱敏）做兼容性测试？
2. **搜索范围**：你主要用哪些平台搜歌？是否接受 MVP 先只做 kw/kg（这两个当前实测可直接用、无需签名）？
3. **分发方式**：自签（免费/付费开发者账号）还是必须上架？如果是上架，我们需要先讨论合规改造。
4. **现有工程**：是否保留 `LXMusicIOS` 这个目录继续做？我建议保留外壳、重写核心。

---

## 附录：参考链接

- lx-music-mobile：https://github.com/lyswhut/lx-music-mobile
- lx-music-desktop：https://github.com/lyswhut/lx-music-desktop
- 自定义源文档：https://lxmusic.toside.cn/desktop/custom-source
- 移动版音源 preload：`android/app/src/main/assets/script/user-api-preload.js`
- 移动版搜索 SDK：`src/utils/musicSdk`
- iOS 适配 issue：https://github.com/lyswhut/lx-music-mobile/issues/990
- iOS fork：https://github.com/ashimjenning/lx-music-mobile/tree/ios-adaptation
- App Store 审核指南：https://developer.apple.com/app-store/review/guidelines/
- 服务端桥接方案（备选）：https://github.com/donx0601/lx-melobridge
