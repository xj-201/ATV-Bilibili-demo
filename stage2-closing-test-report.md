# 阶段 2 收尾测试报告（BiliMusic 并入 ATV-Bilibili-demo）— fddae1f 复测版

## 1. 基本信息与核对方式

| 项目 | 内容 |
|---|---|
| 本轮测试对象 | `feat/bimusic-integration` @ `fddae1f67f1b36edc4c581d1df68eec0a20fd1f5` |
| 版本关系 | 基于上一轮 `2c65a51`，新增 5 个修复提交：`5bed662`(D1)、`49592ac`(D2)、`4c3f82a`(D3)、`5b57fcb`(D3-1)、`fddae1f`(FavListData Hashable)；`229b473` 仍为共同前置基线 |
| Bundle 校验 | `/home/trae/biliMusic/stage2/stage2-d31.bundle`，大小 `94,390` 字节，sha256 `cdf91707d8cb75ab16db85c5d13570a374169d8b869879efbd66e7c0899d3f4e`；`git bundle list-heads` 指向 `fddae1f... refs/heads/feat/bimusic-integration`；`git bundle verify` 通过（需要 `229b473`），已本地导入 `refs/heads/feat/bimusic-integration` |
| 变更规模 | 相对 `2c65a51`：5 个提交、6 个文件，+66 / -19；相对 `229b473`：38 个提交、35 个文件，+3752 / -35 |
| 审查手段 | 静态代码核对 + 公开只读 B 站 API 探测；Linux 沙箱无 Xcode/tvOS SDK，**未在本地编译或运行 tvOS** |
| 真机状态（重要） | **fddae1f 尚未真机验证**。上一轮真机构建/用户验收结论（Mac mini Release 构建、安装到「主卧」Apple TV tvOS 27.2.1、bundle id `com.etan.tv.BilibiliLive.y336gmxajk`）对应的是 `2c65a51`，**不能直接等同于 fddae1f 已通过真机**；本报告结论为代码复测结论，fddae1f 的构建与真机运行待用户复核 |

### 1.1 本轮复测结论

**代码复测结论：有条件通过（待 fddae1f 真机复核后最终放行）。**

- `D1` 已修复：普通收藏夹（自建与已收藏 `type=11`）统一走 `x/v3/fav/resource/list`，音乐侧与视频侧均修正；公开只读接口验证通过。
- `D2` 已修复：已收藏合集（`type=21`）改为首屏一次性加载并标记结束，不再因忽略 `pn/ps` 的接口反复发起全量请求；视频侧收藏合集也同步处理。
- `D3` 主路径已修复：区分“全屏模态覆盖”与“真正退出”；打开合集列表时暂停当前播放；合集列表选中条目后由当前播放器 A 替换队列，不再弹出播放器 B；`MusicQueueStore` 写入新队列/来源/位置 0；返回播放器后可手动续播；正常退出仍保存位置。
- `FavListData` Hashable 已在 `id` 基础上纳入 `type`，避免视频侧收藏夹/合集 `id` 碰撞时被误判相等而折叠。
- 增量改动仅涉及 6 个文件，视频主线、直播/弹幕、普通搜索、既有列表代码未被额外改动，回归影响面与上一轮一致。
- **残留风险（不构成当前阻断，但需真机重点复核）**：D3 的“覆盖期间暂停”仅在 `player.rate > 0` 时显式调用 `performPause()`；如果用户在“详情已返回、取流/缓冲尚未起播”的加载窗口打开合集，播放器加载任务仍可能完成并在模态覆盖期间自动起播（详见 3.3 与 6.1 P2-1）。另有大合集首屏全量渲染、登录态接口未实测、外部 API 契约等剩余风险。

## 2. 上一轮缺陷处理状态

| 编号 | 上一轮问题 | 本轮状态 | 代码/证据 |
|---|---|---|---|
| D1【高/阻断】 | 音乐资料库已收藏普通收藏夹内容误用 `space/fav/season/list`，返回 `-404 啥都木有` | **已修复（代码+公开接口核对）** | `MusicFavContentViewController.requestPage` 统一 `requestFavVideos(mid:)`；`FavoriteVideoContentViewController` 改为 `createBySelf || type != 21` 走 `fav/resource/list` |
| D2【中】 | 已收藏合集 `space/fav/season/list` 忽略 `pn/ps`，一次返回全量且列表永不结束、滚动到底重复全量请求 | **已修复（代码核对）** | 音乐侧 `MusicSeasonContentViewController.supportsPagination = false`；视频侧 `FavoriteVideoContentViewController` 对 `isCollectedSeason` 禁止翻页并在 reload 后置 `finished = true` |
| D3【中高/待真机】 | 播放器内打开合集列表时 `viewDidDisappear` 的 `view.window == nil` 误触发退出清理，返回后播放器失效 | **已修复（代码核对，待真机复核）** | `viewDidDisappear` 排除被全屏模态覆盖（`presentedViewController != nil`）；`showUgcSeason` 暂停当前播放；返回后保留播放器实例可手动续播 |
| D3-1【中】 | 播放器内合集列表选中条目会弹出第二个播放器，导致双音频与队列覆盖 | **已修复（代码核对，待真机复核）** | `MusicLibraryPlayableListViewController.onQueueSelected` 回调；`MusicPlayerViewController.replaceQueue` 更新队列/索引/来源、写入 `MusicQueueStore`、dismiss 合集模态并复用当前播放器 `startLoading` |
| Hashable 观察 | 视频侧 `FavListData` 仅按 `id` 判等，收藏夹与合集 id 碰撞可能误折叠 | **已修复（代码核对）** | `FavListData` 增加 `type: Int?` 并纳入 `CodingKeys`、`==`、`hash(into:)` |

## 3. 重点修复项复测（基于 fddae1f 代码）

### 3.1 D1：收藏夹 type=11 走 `fav/resource/list`，可加载/分页

- **音乐侧** `BilibiliLive/Module/Music/Library/MusicLibraryFavoriteViewControllers.swift`
  - `MusicFavFolderListViewController` 仍将自建收藏夹与已收藏普通收藏夹（`type != 21`）放入「收藏夹」分类；
  - `MusicFavContentViewController.requestPage(page:)` 不再按 `isCreatedBySelf` 分流，统一调用 `WebRequest.requestFavVideos(mid: String(folderID), page: page)`，即 `x/v3/fav/resource/list`，支持 `pn/ps` 分页；
  - `MusicLibraryFolderItem.isCreatedBySelf` 仅保留用于列表来源文案，不再影响内容接口。
- **视频侧** `BilibiliLive/Module/ViewController/FavoriteViewController.swift`
  - `FavoriteVideoContentViewController.request(page:)` 改为 `info.createBySelf || info.type != 21` 时调用 `requestFavVideos(mid: String(info.id), page: page)`，仅 `!createBySelf && type == 21` 调用 `requestFavSeason`；
  - `FavListData` 新增 `type: Int?`，与 `id` 一起参与等值/哈希，避免同 id 的收藏夹与合集被去重折叠。
- **接口证据（公开只读探测，非 tvOS 运行）**：
  - 公开用户 `up_mid=37519906` 的已收藏列表样本包含 `type=11`（收藏夹 `id=4031674084`，59 条）与 `type=21`（合集）；
  - `GET /x/space/fav/season/list?season_id=4031674084&ps=20&pn=1` → `code=-404, message=啥都木有`（错误接口）；
  - `GET /x/v3/fav/resource/list?media_id=4031674084&ps=20&pn=1` → `code=0`，20 条，`has_more=true`；`pn=2` 20 条；`pn=3` 19 条，`has_more=false`（修复后接口正确且可翻页）。
- **结论**：D1 代码路径与接口契约已修复；**需在真实登录账号上用“已收藏普通收藏夹”真机复核**（同时复核视频侧「收藏」页的已收藏普通收藏夹/已收藏合集）。

### 3.2 D2：已收藏合集首屏一次性、无重复全量请求

- **音乐侧** `BilibiliLive/Module/Music/Library/MusicLibrarySeasonViewControllers.swift`
  - `MusicSeasonContentViewController.supportsPagination` 固定返回 `false`（原为 `ugcEpisodes == nil`）；注释说明 `space/fav/season/list` 忽略 `pn/ps` 且一次返回全量，`ugc_season` 也是本地一次性数据；
  - `MusicLibraryListViewController.loadPage` 在 `supportsPagination == false` 时首屏加载完成后即 `hasFinished = true`、`collectionVC.finished = true`、`resetLoading()`；`FeedCollectionViewController.willDisplay` 因 `finished == true` 不会再次触发 `loadMore`（`loadMore` 自身也 guard `supportsPagination`），因此不会重复请求全量数据。
- **视频侧** `FavoriteVideoContentViewController`
  - `supportPullToLoad()` 对 `isCollectedSeason` 返回 `false`；
  - `reallyReloadData()` 覆写并在 `super` 完成后设置 `collectionVC.finished = true`，防止 880 条的合集仍继续翻页。
- **接口证据**：`space/fav/season/list?season_id=2222154&ps=20&pn=1` 返回 880 条、无 `has_more`；`pn=2` 仍返回同一批 880 条。修复后只请求一次首屏并结束，符合“首屏一次性、无重复全量请求”的约定。
- **残留注意**：大合集（如 880 条）仍会一次性返回、映射并渲染，列表首屏可能出现较大内存/渲染开销；这是“一次性首屏”方案的固有代价，建议真机用大合集复核滚动流畅度与内存。若后续产品要求分页，需要在本地对全量结果切片或改用支持分页的接口。

### 3.3 D3 / D3-1：播放器内合集覆盖、暂停、单音频、替换队列、续播与退出保存

- **区分覆盖与退出**（`MusicPlayerViewController.viewDidDisappear`）：
  - 现在计算 `isLeaving = isBeingDismissed || isMovingFromParent || navigationController?.isBeingDismissed == true`；
  - 仅当 `isLeaving || (presentedViewController == nil && view.window == nil)` 时才调用 `stopPlaybackForExitIfNeeded()`；
  - 被全屏模态（合集列表）覆盖时 `presentedViewController` 非空，`view.window == nil` 不再触发退出清理；真正 dismiss 玩家时 `isLeaving` 为 true（或 `presentedViewController == nil && window == nil`），正常保存位置并清理。
- **覆盖期间暂停**（`showUgcSeason`）：
  - 打开合集列表前，若 `(player?.rate ?? 0) > 0` 则执行 `performPause()`（保存当前进度、更新状态/Now Playing 为暂停）；
  - 随后以 `.fullScreen` 展示 `MusicSeasonContentViewController(ugcSeason:ownerName:)`。
- **D3-1 选中后由 A 替换队列**：
  - `MusicLibraryPlayableListViewController` 新增 `onQueueSelected: (([MusicQueueItem], Int, MusicQueueSource?) -> Void)?`；
  - `didSelectItem` 在存在回调时直接 `onQueueSelected(result.items, result.startIndex, makeQueueSource())` 并 `return`，不再 present 新的 `MusicPlayerViewController`（避免双播放器/双音频）；
  - `showUgcSeason` 设置回调，调用当前播放器 A 的 `replaceQueue(with:startIndex:source:dismissing:)`：
    1. `queue = items`、`currentIndex = resolvedIndex`、`source = source`（`source` 由 `let` 改为 `var`）；
    2. `persistQueueState(position: 0)` 将**新队列、新索引、新来源、位置 0**写入 `MusicQueueStore`；
    3. `presented?.dismiss(animated: true)` 关闭合集列表；
    4. `startLoading(preservePosition: nil, quality: Settings.musicAudioQuality)` 复用播放器 A 加载并播放选中项。
- **返回后可手动续播**：若只打开合集列表未选集，原播放器实例、播放资源未释放，且已被 `performPause()` 暂停；返回后 `player` 仍存在、`loadFailed` 仍为 false，按播放键触发 `togglePlayPause -> performPlay` 即可从暂停位置继续。
- **正常退出保存位置**：真正 dismiss 时 `viewDidDisappear` 的 `isLeaving` 为真，执行 `stopPlaybackForExitIfNeeded()` -> `persistQueueState(position: currentElapsed)`；若选集替换队列后退出，则保存的是替换后新队列与当前播放位置（或 0）。`MusicQueueStore` 仍保存新队列，不会被旧队列回写覆盖。
- **D3 残留风险（P2-1，待真机复核）**：
  - `showUgcSeason` 只在 `player?.rate > 0` 时调用 `performPause()`；若处于“详情已返回、`requestMusicPlayUrl`/`prepare` 尚未完成（`player == nil`）”或“播放器已创建但处于缓冲/等待（`rate == 0` 但期望播放）”的加载窗口，打开合集列表不会暂停/取消加载，`loadAndPlay` 仍可能在覆盖期间完成并执行 `player.play()`，造成合集列表背后出声；同时旧 `loadAndPlay` 在 `player.play()` 之后才检查 `Task.isCancelled`，在取消竞态下需真机确认不会出现短暂双音频。
  - 建议修复（可选但推荐）：打开合集前无条件暂停/挂起加载（或在 `loadAndPlay` 起播前检查 `presentedViewController != nil`，有模态覆盖时暂停而不是 `play()`）；真机重点覆盖“起播中快速打开合集”“播放中打开合集”“暂停打开合集”“选集替换”“返回手动续播”“退出保存位置”六条路径。

### 3.4 FavListData Hashable 纳入 type

- `BilibiliLive/Request/WebRequest.swift`：
  - `FavListData` 新增 `var type: Int? = nil`，`CodingKeys` 增加 `type`；
  - `==` 改为 `lhs.id == rhs.id && lhs.type == rhs.type`；
  - `hash(into:)` 同时 `combine(id)` 与 `combine(type)`。
- 效果：视频侧收藏列表/合集列表中，若出现相同 `id` 但类型不同（`type=11` 收藏夹 vs `type=21` 合集），不再被 Hashable 判等折叠；自建收藏夹（`type` 可能为 nil 或 11）仍与已收藏同 id 项按实际字段区分，不影响自建收藏夹原有展示逻辑。
- 兼容性注意：`type` 为可选 `Int?`，已观测公开接口返回整数 `11/21`；若后续接口返回字符串类型字段，`FavListData` 的解码可能失败（`MusicCollectedFolder` 已有 flexible int 解码，视频侧 `FavListData` 没有），属于外部接口契约风险，建议真机回归视频收藏页。

## 4. 回归项核对（相对 2c65a51 的增量）

本轮增量仅 6 个文件；除上述 3 个问题修复文件外，未触碰直播/弹幕/视频详情/推荐/热门/排行榜/历史/关注等控制器与播放器主路径。

| 门禁范围 | fddae1f 代码复测结论 | 说明 |
|---|---|---|
| 1) 视频主线（推荐/热门/排行榜/搜索/详情播放/收藏/稍后再看/历史/关注/我的/Tab 自定义）、直播与弹幕、普通搜索、原有列表 | **代码回归通过；真机待用户复核** | 本轮仅改动 `FavoriteViewController`（收藏页分流/合集一次性）及 `FavListData`；其余主路径与共享组件沿用上一轮已验证的向后兼容改动（Feed `autoLoadMoreWhenFewItems`/`rawCount` 默认值、`resetLoading`、`PlayerMediaFactory`/ResourceLoader 默认 `audioOnly=false`、Search `videoOnlySearch` 门控等）未见新增影响。真机需重点回归视频收藏页普通收藏夹/合集、收藏去重与翻页。 |
| 2) 资料库五列表加载/翻页/选择播放 | **代码复测通过；真机待用户复核** | 自建/已收藏普通收藏夹统一 `fav/resource/list` 可分页；已收藏合集一次性、无重复请求；稍后再看/历史/关注 UP→UP 投稿逻辑未变（同上一轮通过）；D1 修复后视频侧收藏页也需复核。 |
| 3) 队列与「继续播放」一致、多 P 上下文与上次位置 | **代码复测通过，附 D3 P2-1 风险** | `replaceQueue` 正确构建新队列并写入 `MusicQueueStore`；来源/索引/位置保持；多 P 来源上下文与原逻辑未改；正常退出保存位置逻辑未改；合集入口见 P2-1 加载窗口风险。 |
| 4) 搜索直达 BV/AV/链接/b23.tv/?p=N | **代码复测通过（无改动）** | `SearchResultViewController`、`MusicLinkResolver` 本轮未修改，沿用上一轮通过结论；低风险边缘同上一轮。 |
| 5) 设置页音乐分组（音质、歌词开关） | **代码复测通过（无改动）** | `SettingsViewController`、`Settings`、`MusicPlayerViewController` 设置读取逻辑本轮未修改，沿用上一轮通过结论。 |
| 6) 只读性、分层、SPM 依赖、工程不变 | **代码复测通过** | 本轮新增请求调用仍全为只读 GET/HEAD；无远程写操作、无新 SPM 依赖、无新工程文件引用变化；`WebRequest.swift` 仅给 `FavListData` 增加字段及等值/哈希实现；分层不变。 |
| 7) 视频侧收藏夹/合集不误折叠 | **代码复测通过** | `FavListData` 的 `==`/`hash` 已纳入 `type`；需登录账号真机验证收藏页列表不丢项、不误折叠（含自建+已收藏普通收藏夹+已收藏合集）。 |

## 5. 未覆盖项 / 需用户真机复核

1. **fddae1f 尚未构建/真机运行**：本沙箱 Linux 无法编译/运行 tvOS；用户现有 Mac mini Release 构建与真机验收仅对应 `2c65a51`。请对 `fddae1f` 重新构建安装并复核，报告不声称 fddae1f 已通过真机。
2. **需登录账号接口未做实时实测**：收藏夹列表/内容（含 type=11/21 真实账号数据）、历史 cursor/回退、关注 UP、UP 投稿 WBI（无 Cookie 公开探测被 `-352` 风控拒绝）、稍后再看；本次仅代码核对，D1 接口契约用公开数据探测验证。
3. **fddae1f 真机重点复核清单**：
   - 音乐资料库 → 收藏夹 → 已收藏普通收藏夹（type=11）：首屏加载、翻页、选择播放、来源上下文；
   - 音乐资料库 → 合集 → 已收藏合集（type=21，建议选 >20 条/大合集）：只发一次全量请求、无滚动到底重复请求、首屏渲染性能、可选择播放；
   - 播放器内打开合集列表：覆盖期间无音频继续播放（重点：起播中/缓冲中立即打开、播放中打开、暂停中打开）；列表内只有一路音频；选中条目后由原播放器 A 替换队列，`MusicQueueStore` 为新队列、来源为 ugcSeason、位置从 0 开始；不选集返回后按播放可手动续播；正常退出保存位置；
   - 视频侧「收藏」页：自建收藏夹、已收藏普通收藏夹、已收藏合集不误折叠，普通收藏夹可翻页，收藏合集一次性加载不重复请求；
   - 视频主线回归：推荐/热门/排行榜/搜索/详情与播放/稍后再看/历史/关注/我的/Tab 自定义；直播与弹幕；普通搜索；原有列表分页错误恢复；
   - 搜索直达 BV/AV/链接/b23.tv/?p=N、设置音乐音质/歌词开关、只读性回归抽查。
4. **范围外/后续阶段**：UP 空间合集列表（代码注释 D2 后置）；队列列表 UI（已知暂无）；歌词翻译/罗马音设置 UI（阶段 3 预埋）；D3 加载窗口竞态与极端大合集性能未在真机验证。

## 6. 剩余风险与建议

1. **D3 加载/缓冲窗口覆盖时自动起播风险（P2-1）**：`showUgcSeason` 仅在 `rate > 0` 时暂停；若正在取流/等待缓冲或旧加载任务尚未取消完成，合集模态覆盖期间可能出声；建议打开合集前无条件暂停/挂起加载，并在 `loadAndPlay` 的 `player.play()` 前增加“无模态覆盖”检查；同时真机验证 `performPause` 后返回播放器播放键可用、正常退出位置保存正确。
2. **外部未公开接口契约风险**：`fav/folder/collected/list` 的 `type` 语义、`space/fav/season/list` 无分页/全量返回、`history/cursor`、`relation/followings`、WBI `space/wbi/arc/search`、b23 重定向、LRCLIB 可用性/限流均为外部依赖；`FavListData.type` 对非整型字段的兼容性也依赖接口稳定。
3. **大合集一次性加载性能**：已收藏合集 880 条全量进入内存/渲染，虽已消除重复请求，仍可能出现首屏卡顿/内存压力；若真机明显卡顿，建议本地分页切片或改用分页接口。
4. **原有已知限制与配置风险**：
   - 独立 Bundle ID `com.etan.tv.BilibiliLive.y336gmxajk` 与 `DEVELOPMENT_TEAM=Y336GMXAJK` 仍在 `fddae1f` 中，新包登录态/设置/音乐队列从零；合入上游前需明确是否保留个人签名团队/Bundle ID。
   - `.github/workflows/build.yml` 的 `macos-26-intel` 与 SwiftPM 缓存清理脚本变更仍在分支中，合入上游前需确认 CI 兼容性。
   - Tabbar 默认布局变更（音乐入导航栏、排行榜默认移入「我的」、老用户一次性迁移）仍生效，需按产品口径复核。
   - 低风险观察沿用上一轮：`isAudioOnly` 未使用、队列位置 5s 节流、队列由已加载列表项构建并 200 条截断、`Settings.continuePlay` 不影响音乐续播、搜索直达对 `BV` 前缀非标准串/小写 `bv`/链接后紧跟中文的边缘行为、历史连续过滤页可能空态、Tabbar 自定义 8 项迁移降级等（均非本轮阻断项）。
5. **冒烟优先级建议**：
   - P0：fddae1f 真机构建安装 → 已验证的 2c65a51 主线冒烟（登录/推荐/热门/搜索/视频播放/收藏/稍后再看/历史/关注/直播弹幕）→ 音乐资料库五列表（重点已收藏普通收藏夹、已收藏合集）→ 播放器内合集全路径；
   - P1：视频收藏页三类型不误折叠/分页；队列与继续播放、多 P、退出位置；搜索直达；设置音乐音质/歌词；Tab 自定义；
   - P2：大合集性能、加载窗口竞态、异常网络/接口错误提示。

## 7. 关键证据摘要

- Bundle：`stage2-d31.bundle` 大小 94,390 字节、sha256 `cdf91707d8cb75ab16db85c5d13570a374169d8b869879efbd66e7c0899d3f4e`；ref `fddae1f`；前置 `229b473` 校验通过。
- 增量提交：`5bed662` D1、`49592ac` D2、`4c3f82a` D3、`5b57fcb` D3-1、`fddae1f` FavListData Hashable；增量 6 文件 +66/-19。
- D1 代码：`MusicFavContentViewController.requestPage` 统一 `requestFavVideos(mid:)`；`FavoriteVideoContentViewController` 用 `info.createBySelf || info.type != 21` 分流；公开接口实测 `fav/resource/list`（type=11）可返回 20/20/19 条并 `has_more=true→false`，`space/fav/season/list`（type=11）返回 `-404`。
- D2 代码：`MusicSeasonContentViewController.supportsPagination = false`；`FavoriteVideoContentViewController` 对 `isCollectedSeason` 禁止翻页并 `finished = true`；实测 `space/fav/season/list?season_id=2222154` 的 `pn=1/2` 均返回同一批 880 条。
- D3 代码：`viewDidDisappear` 仅 `isLeaving || (presentedViewController == nil && view.window == nil)` 触发退出清理；`showUgcSeason` 在 `rate > 0` 时 `performPause()`；`onQueueSelected` → `replaceQueue` 更新 queue/currentIndex/source 并 `persistQueueState(position: 0)`、`dismiss` 合集模态、`startLoading` 复用播放器 A。
- Hashable 代码：`FavListData` 增加 `type: Int?`，`==`/`hash` 纳入 `type`；`CodingKeys` 包含 `type`。
- 只读性/依赖：本轮无新增写请求；无新 SPM 依赖（13 个包、工程引用数与之前一致）；`WebRequest.swift` 仅 `FavListData` 字段与哈希变更。
