# 音源与搜索可行性验证（M0，最终）

- 日期：2026-12-06
- 输入音源：用户提供的 LX 音源（v3）
- 目标：验证在**原生 iOS**方案中，能否加载该音源、用 KW/KG 搜索、拿到可播放的完整地址
- 结果：**全部通过，骨架已在 iOS 27.2 模拟器跑通整首播放**

---

## 1. 最终结论

| 项目 | 结果 | 证据 |
|---|---|---|
| 加载 LX 音源 | **通过** | JSCore + 官方 preload，`inited` 成功，支持 `kw/kg/tx/wy` |
| KW 搜索 | **通过** | 酷我接口返回真实结果 |
| KG 搜索 | **通过** | 酷狗接口返回真实结果 |
| 获取播放地址 | **通过** | 返回酷我/酷狗完整 CDN 地址 |
| 播放整首 | **通过** | AVPlayer 实测时长 299.28s / 269.79s |
| iOS 27 原生 | **通过** | Xcode 27.2 + iOS 27.2 模拟器构建、安装、播放 |

**最终结论：你的音源可以在自建原生 iOS App 中正常使用，KW/KG 搜索 + 完整播放都可行。**

---

## 2. 实测记录（Xcode 27.2 / iPhone 17 模拟器 / iOS 27.2）

App 内真实搜索、真实音源、真实 `musicUrl`、真实 AVPlayer：

| 场景 | 音源返回 | AVPlayer 时长 |
|---|---|---|
| KW 搜索“周杰伦” → 发如雪 128k | `http://car-er.kuwo.cn/.../M5000027oMO61wWi55.mp3` | **299.28s** |
| KW 发如雪 flac | `http://car-er.kuwo.cn/.../F0000027oMO61wWi55_1.flac` | **299.26s** |
| KG 搜索“周杰伦” → 晴天 128k | `http://fsdg360.hw.kugou.com/.../b3a52a7a.../...mp3` | **269.79s** |

调试日志（`Documents/lx-debug.log`）实际输出：

```text
[SOURCE] loaded ["kg", "kw", "tx", "wy"]
[URL] 发如雪 [128k] -> http://car-er.kuwo.cn/.../M5000027oMO61wWi55.mp3
[PLAY] ready duration=299.2848979591837

[URL] 晴天 [128k] -> http://fsdg360.hw.kugou.com/.../b3a52a7a.../...mp3
[PLAY] ready duration=269.7926530612245

[URL] 发如雪 [flac] -> http://car-er.kuwo.cn/.../F0000027oMO61wWi55_1.flac
[PLAY] ready duration=299.2587755102041
```

音源 `inited` 返回：

```json
{
  "kw": { "type": "music", "actions": ["musicUrl"], "qualitys": ["128k","320k","flac","flac24bit"] },
  "kg": { "type": "music", "actions": ["musicUrl"], "qualitys": ["128k","320k","flac","flac24bit"] },
  "tx": { "type": "music", "actions": ["musicUrl"], "qualitys": ["128k","320k","flac","flac24bit"] },
  "wy": { "type": "music", "actions": ["musicUrl"], "qualitys": ["128k","320k","flac","flac24bit"] }
}
```

---

## 3. 重要更正：之前的“7 秒试听”是探测方式导致的误判

在骨架完成前，曾用最小 `musicInfo`（只传 `songmid`，音质选 `flac`）直接探测音源，得到固定的 7 秒 GitCode 试听，并据此推测“key 被降级/缓存”。

**这个结论是错的。** 原因：

- 音源脚本的 `musicUrl` 不只需要 `songmid`；真实 App 会传入**完整的搜索 `musicInfo`**（名称、歌手、专辑、`types`、`_types`、`hash`、`albumId` 等）。
- 最小 payload 被音源当成“信息不完整”的请求，服务端返回了统一的试听占位文件。
- 用完整搜索结果后，KW/KG 的 `128k`、`flac` 都返回完整 CDN 地址，时长与歌曲一致。

**教训：验证音源时必须用 App 真实搜索产生的完整 `musicInfo`，不能用手写的最小对象。**

之前 LX 官方 App 播放完整是正常的；我们的原生 App 现在也能完整播放。

---

## 4. 音源协议验证

使用官方 `user-api-preload.js`（移动版 v2.0.0）在 JavaScriptCore 中运行：

- `lx.on('request', handler)` ✅
- `lx.send(EVENT_NAMES.inited, …)` ✅
- `POST /lx/init` 握手 ✅
- `handler({ source, action: 'musicUrl', info: { type, musicInfo } })` ✅
- `lx.request` 回调式网络桥 ✅
- `lx.utils.crypto`（MD5 / AES / RSA）✅
- `lx.utils.buffer` / `setTimeout` ✅

原生桥实现：

- `URLSession`：支持 method/headers/body/form/timeout，JSON 自动解析
- MD5：CryptoKit `Insecure.MD5`（先 percent-decode，与官方 iOS 实现一致）
- AES：CommonCrypto `CCCrypt`（CBC/PKCS7、ECB/NoPadding）
- RSA：Security `SecKeyCreateEncryptedData`（Raw、OAEP-SHA1）
- 定时器：GCD 回调 `__set_timeout__`

这些都在真机/模拟器可用的公开 API 范围内。

---

## 5. 搜索验证

### KW

```text
GET http://search.kuwo.cn/r.s?client=kt&all=周杰伦&pn=0&rn=30&…
```

- HTTP 200
- `abslist[]` → `MUSICRID`、`SONGNAME`、`ARTIST`、`ALBUM`、`ALBUMID`、`DURATION`、`N_MINFO`
- `songmid = MUSICRID` 去掉 `MUSIC_`
- `N_MINFO` 解析 128k/320k/flac/flac24bit

### KG

```text
GET http://songsearch.kugou.com/song_search_v2?platform=AndroidFilter&keyword=周杰伦&page=1&…
```

- HTTP 200
- `data.lists[]` → `Audioid`、`FileHash`、`HQFileHash`、`SQFileHash`、`MixSongID`、`AlbumID`、`OriSongName`、`Singers`、`Duration`
- `songmid = Audioid`
- payload 额外带 `hash`、`albumAudioId`

两个接口都是 HTTP，工程 `Info.plist` 已放开 ATS（仅个人自签）。

---

## 6. iOS 实现验证

已完成的最小工程：`LXMusicNative`

- SwiftUI（iOS 27）
- `LXSourceRuntime`：JavaScriptCore + 官方 preload + 原生加密/网络桥
- `SearchService`：KW/KG 搜索
- `SourceManager`：音源导入、持久化、加载、`musicUrl`
- `PlayerEngine`：AVPlayer、后台音频、Now Playing、远程控制
- UI：搜索页、音源页、迷你播放条、播放页

已在 iPhone 17 模拟器（iOS 27.2）安装并实测整首播放。

---

## 6.1 本轮 UI 调整（2026-12-06）

根据试用反馈已完成：

- 播放页从 `sheet` 改为 `fullScreenCover`：全屏播放页，顶部下拉按钮/下滑手势收起。
- 音质偏好移入独立的「设置」页，持久化保存。
- 播放时自动匹配音质：优先使用设置项；当前歌曲没有该音质时，使用这首歌可获取的最高音质。
- 切换 KW/KG 平台时，自动用当前搜索关键词重新搜索（带请求 token，避免旧结果覆盖新结果）。
- 搜索结果行与播放页显示实际将使用的音质。

已验证：

- 设置 `Hi-Res` 偏好、歌曲只有 FLAC 时，实际请求 `flac`，播放 299.26s。
- 搜索“周杰伦”后从 KW 切到 KG，自动发起 `[SEARCH] kg 周杰伦`，结果更新。

---

## 6.2 本轮功能完善（2026-12-06）

已完成并实测：

- **封面**：KW 结果通过 `artistpicserver.kuwo.cn/pic.web` 解析真实封面地址；KG 直接使用 `Image` 字段（替换 `{size}`）。搜索列表、全屏播放页、下载页均显示封面；离线播放使用下载到本地的封面。
- **下载**：新增「下载」Tab；搜索结果/播放页都有下载按钮。下载文件与 `downloads.json` 存在 `Application Support/LXMusicDownloads`，同一 Bundle ID 重新安装/自签后仍在。
- **下载音质**：设置页独立“下载音质”，默认 320k；按音源支持音质和歌曲可用音质自动匹配。
- **离线播放**：下载页点歌直接播放本地文件，不请求音源；实测 320k MP3，299s。
- **音源链接导入**：音源页支持粘贴 http(s) 链接导入/更换；可移除。脚本和 key 只保存运行时容器，不写入工程。
- **音源信息**：工程内没有真实链接、key、音源脚本或源名称；截图已移除含音源名称的页面。

实测记录：

```text
下载：kw_118990.mp3  11,972,641 bytes（320k）
封面：kw_118990.jpg  46,595 bytes
下载 JSON + 文件在重装后仍存在
离线播放：duration=299.28s
链接导入：[SOURCE] loaded ["kg", "kw", "tx", "wy"]
```

---

## 6.3 播放列表 / 缓存 / 灵动岛（2026-12-06）

- **播放列表**：搜索结果形成队列；播放页支持上一首/下一首、顺序/随机、队列页。实测顺序下一首从“发如雪”切到“晴天”，两首都返回完整地址。
- **封面点击**：搜索列表整行/封面区域点击即播放；下载页同样。
- **播放地址缓存**：`MusicURLCache` 以“音源 ID + 平台 + songmid + 音质”为 key，在当前 App 运行期间复用；设置页可清除，并显示缓存条数。
- **锁屏封面**：播放时把封面图写入 `MPNowPlayingInfoCenter` 的 `MPMediaItemArtwork`；实测 `[ART] loaded 500x500`。
- **灵动岛/锁屏**：改为使用系统 Now Playing，不创建额外 Live Activity 小组件。锁屏显示 Apple 官方播放器样式；灵动岛复用 `MPNowPlayingInfoCenter` 的封面。实测封面已加载 500×500。
- **自定义歌单**：新增「歌单」Tab，支持新建、添加歌曲、歌单详情、队列播放；歌单持久化在 App 容器。
- **LX 数据同步**：实现 LX 同步服务器 v4 的认证（AES/RSA）、WebSocket + message2call，支持拉取/上传自定义歌单。用本地 LX sync server 实测：上传 1 个歌单，服务器 `remoteListData 1`；清空本机后拉取，歌单和歌曲恢复。
- **歌曲字段兼容**：LX MusicInfo 实际把歌曲 ID 放在 `meta.songId`（KG 为 `meta.hash`），专辑/封面/音质也在 `meta` 下。现已同时兼容嵌套 `meta` 与旧扁平字段，修复“只同步歌单名、歌单内歌曲为空”。推送时也输出 LX 标准 `meta` 结构。
- **本地文件优先**：播放队列/歌单歌曲时按 id 或平台+songmid 命中下载记录，优先播放本地文件。
- 工程不包含真实音源链接/key；音源信息只在运行时容器。

---

## 6.4 多平台搜索 / 排行榜（2026-12-06）

- **搜索平台**：在原有 KW/KG 基础上新增 QQ音乐、网易云、咪咕。QQ 使用 H5 搜索接口，网易云使用公开搜索接口，咪咕使用旧版 search_all 接口。
- **播放**：QQ音乐用当前音源实测可返回地址并播放；网易云/咪咕是否可播取决于导入音源是否实现对应 source。
- **排行榜**：搜索页右上角图表按钮进入；覆盖 KW、KG、QQ音乐、网易云。
  - KW：`kbangserver.kuwo.cn` 榜单接口，实测“飙升榜”100 首。
  - KG：`mobilecdnbj.kugou.com` 榜单接口，实测 TOP500 100 首。
  - QQ：`fcg_v8_toplist_cp.fcg`，实测热歌榜 50 首。
  - 网易云：`api/playlist/detail`，实测热歌榜 200 首。
- 排行榜歌曲可播放、下载、加入歌单；播放/下载使用当前导入音源。

---

## 6.5 搜索类型：单曲 / 歌单 / 歌手（2026-12-06）

- 搜索页新增「单曲 / 歌单 / 歌手」类型切换，平台和类型都可组合。
- **歌单**：KW、KG、QQ音乐、网易云支持；已实测酷我歌单搜索、歌单详情歌曲。
- **歌手**：KW、KG、网易云支持；点歌手后自动按歌手名切到单曲结果。
- **单曲**：原有五平台搜索不变。
- 咪咕目前仅支持单曲搜索；QQ/咪咕的歌手搜索暂未接入，会给出提示。

---

## 6.6 播放结束与自动下一首（2026-12-07）

- 监听 `AVPlayerItem.didPlayToEndTime`，并在周期时间回调接近总时长时兜底触发结束，避免进度走完但按钮延迟变回“播放”。
- 结束时把 `isPlaying` 置为 false、进度置为 1，并通知播放协调器。
- 顺序模式自动切到下一首；随机模式随机切下一首；最后一首/单曲播放结束后停在结束状态，不循环。
- 实测日志：`[END] 发如雪` → `[AUTO] next index=1` → 请求“晴天”地址并开始播放。
- 结束后再次点播放会从头重播当前歌曲。

---

## 6.7 跨音源播放回退（2026-12-07）

- 场景：歌单歌曲来源为咪咕，但当前音源不支持咪咕。
- 播放失败后按 KG → KW → TX → WY → MG 顺序搜索同名歌曲，匹配歌名/歌手/时长，逐个尝试 `musicUrl`。
- 成功后将当前队列项换成可播放版本并继续播放；播放页显示“已切换到 XX 播放”的短提示。
- 全部渠道失败才弹出“歌曲当前无法播放”。
- 实测：圣诞星（咪咕）→ 自动搜索并切换到酷狗版本，日志 `[FALLBACK] mg -> kg 圣诞星` 后成功播放。
- 回退只影响当前播放队列，不会修改用户保存的歌单。

---

## 6.8 系统 Now Playing 封面（2026-12-07）

- 修复 `MPNowPlayingInfoCenter` 只设置标题/歌手、没有设置 `MPMediaItemPropertyArtwork` 的问题。
- 封面异步加载完成后写入 `MPMediaItemArtwork`，并立即刷新 Now Playing。
- 增加当前曲目校验，避免快速切歌时旧封面覆盖新歌。
- 实测日志：`[ART] loaded 500x500` → `[ART] nowPlayingArtwork=true`。
- 系统锁屏/控制中心显示封面；不使用额外 Live Activity 小组件。

---

## 6.9 系统 Now Playing 上一曲/下一曲（2026-12-07）

- 注册并启用 `MPRemoteCommandCenter.nextTrackCommand`、`previousTrackCommand`，回调到 `PlaybackCoordinator`。
- 注册 `changePlaybackPositionCommand`，支持锁屏/控制中心拖动进度。
- Now Playing 写入 `MPNowPlayingInfoPropertyPlaybackQueueIndex`、`MPNowPlayingInfoPropertyPlaybackQueueCount`，系统可显示队列位置。
- 播放/暂停、上一曲、下一曲和拖动进度都走同一套队列逻辑。

---

## 6.10 歌词（2026-12-10）

- 新增 `LyricsController` + `LyricParser` + `LyricProvider`。
- 歌词获取三级回退：
  1. 当前音源 `lyric` action（需音源声明 lyric；本项目测试音源只声明 `musicUrl`）
  2. 同平台公开接口（酷我 `m.kuwo.cn/newh5/singles/songinfoandlrc`、酷狗 `krcs.kugou.com/search` + `lyrics.kugou.com/download`）
  3. 网易云搜索同曲 + `music.163.com/api/song/lyric`（跨平台兜底）
- 播放页点击封面或右上角歌词按钮切换封面/歌词；当前行高亮、自动居中、点击行跳转进度。
- 实测：
  - 酷我《发如雪》：`[LYRIC] kuwo api` → `lines=69`
  - 网易云《晴天》：`[LYRIC] netease api 2668397359` → `lines=65`
- 原有播放、队列、下载、同步、Now Playing 功能未改动。

---

## 7. 已知限制

- 只实现 KW/KG 搜索；播放依赖音源。
- 只支持一个当前音源。
- 未做自定义请求头代理；若音源返回的 URL 需要 Referer/Cookie，需后续加本地代理。
- 未做歌词、歌单、下载、换源、评论。
- 未做单元测试；当前以模拟器手工/调试开关验证。
- `Info.plist` 允许任意 HTTP，仅适合个人自签，不适合上架。

---

## 8. 复现

1. Xcode 27+ 打开 `LXMusicNative.xcodeproj`
2. 选择 iOS 27 模拟器/真机运行
3. 「音源」页导入你的 LX 音源（文件或链接）
4. 「搜索」页选 KW 或 KG，搜索“周杰伦”
5. 点“发如雪”，观察播放时长约 4:59

调试自动跑：

```bash
SIMCTL_CHILD_LX_AUTO_SEARCH='周杰伦' \
SIMCTL_CHILD_LX_AUTO_PLAY=1 \
SIMCTL_CHILD_LX_AUTO_PLATFORM=kw \
xcrun simctl launch --terminate-running-process booted com.owen.LXMusicNative
```

---

## 9. 参考

- [可行性分析](FEASIBILITY.md)
- 官方自定义源文档：https://lxmusic.toside.cn/desktop/custom-source
- 移动版 preload：`android/app/src/main/assets/script/user-api-preload.js`
- 桌面版 preload：`src/main/modules/userApi/renderer/preload.js`
