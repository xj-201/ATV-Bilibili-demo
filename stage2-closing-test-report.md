# 阶段 2 收尾测试报告（BiliMusic 并入 ATV-Bilibili-demo）

## 1. 基本信息与核对方式

| 项目 | 内容 |
|---|---|
| 测试对象 | `feat/bimusic-integration` @ `2c65a51cb7699480736ceee7dbcf72b0a38c05d8` |
| 前置基线 | `main` @ `229b473`（已验证为 `2c65a51` 祖先） |
| Bundle 校验 | 本地 `/home/trae/biliMusic/stage2/stage2-signing.bundle`，sha256 `1dcac891ed149945d68d284bb96702091966b36552c90b1656cb9eb9e101903b`（与任务基线一致）；`git bundle verify` 通过，已本地导入 `refs/heads/feat/bimusic-integration`。沙箱内不存在 `/workspace/biliMusic-stage2/stage2-signing.bundle`，本次使用本地副本核对。 |
| 变更规模 | `229b473..2c65a51` 共 33 个提交、34 个文件，+3702 / -32；新增 Music 模块（Core + Library + 播放器/歌词视图）、Request 扩展、Component 播放器音轨能力、设置/搜索/Tabbar/共享 Feed 基类适配、签名与 CI 配置改动 |
| 审查手段 | 静态代码核对 + 公开只读 B 站 API 实测（用于验证接口契约）；未在本地编译或运行 tvOS（Linux 沙箱无 Xcode/tvOS SDK） |
| 真机依据 | 引用任务提供的既有结果：Mac mini 本地 Release 真机构建成功、已安装「主卧」Apple TV（tvOS 27.2.1）、用户真机验收通过（安装包 `2c65a51`、bundle id `com.etan.tv.BilibiliLive.y336gmxajk`）；**本报告不声称本次亲自执行了 tvOS 构建或真机运行** |

## 2. 门禁结论

**结论：不通过（暂缓阶段 2 收尾）——存在 1 个高严重度功能阻断缺陷（D1），另有 1 个中严重度分页/性能缺陷（D2）和 1 个待真机复核的播放器退出清理风险（D3）。**

用户真机验收通过结论有效，但结合代码与公开接口实测，验收未覆盖「已收藏收藏夹」内容加载与大合集分页场景；这两项属于本次门禁明确要求的资料库验收范围，因此不能直接放行。

| 门禁范围 | 代码核对结果 | 说明 |
|---|---|---|
| 1) 视频主线回归、直播与弹幕、普通搜索、原有列表不受影响 | 通过（代码静态） | 未发现视频/直播/弹幕主路径逻辑改动；共享组件改动向后兼容；真机运行结论引用用户验收 |
| 2) 五个资料库列表可加载/翻页/选择播放 | **部分不通过** | 收藏夹（自建）通过；**已收藏收藏夹内容接口错误（D1 阻断）**；已收藏合集可加载但分页失效（D2）；稍后再看/历史/关注 UP→UP 投稿代码路径通过，需账号/真机复核 |
| 3) 列表播放后队列与「继续播放」一致、多 P 来源上下文与上次位置 | 通过（代码静态），附边界风险 | 队列状态、来源、当前索引、上次位置、P 选择持久化与恢复链路完整；存在 5s 节流与合集入口风险（D3） |
| 4) 搜索直达 BV/AV/链接/b23.tv/?p=N | 通过（代码静态），附低风险边缘 | 解析、大小写敏感 BV 校验、b23 HEAD 重定向、`?p=N` 传递、成功清空搜索框且不写历史均已实现 |
| 5) 设置页音乐分组（音质、歌词开关） | 通过（代码静态） | 新分组、5 档音质、歌词开关持久化与播放器读取/跳过歌词请求链路完整 |
| 6) 只读性、分层与 SPM 依赖不变 | 通过（代码静态） | 音乐相关请求全部为只读 GET/HEAD；无远程写操作；SPM 13 个依赖与工程包引用数量一致；分层沿用既有目录与依赖方向 |

## 3. 缺陷与风险清单（按严重程度）

### D1【高 / 阻断】音乐资料库「收藏夹 → 已收藏收藏夹」内容接口错误，无法加载

- **影响范围**：音乐资料库 → 收藏夹 → 已收藏的他人收藏夹（`x/v3/fav/folder/collected/list` 返回 `type != 21`，即普通收藏夹，如 `type=11`）。自建收藏夹不受影响。
- **代码位置**：
  - `BilibiliLive/Module/Music/Library/MusicLibraryFavoriteViewControllers.swift:84-91`
    - `isCreatedBySelf == true` → `WebRequest.requestFavVideos(mid:)`（`x/v3/fav/resource/list`，正确）
    - `isCreatedBySelf == false` → `WebRequest.requestFavSeason(seasonId:)`（`x/space/fav/season/list`，**错误**）
  - `BilibiliLive/Module/Music/Library/MusicLibraryFavoriteViewControllers.swift:36-49` 将 `type != 21` 的已收藏项标记为 `isCreatedBySelf: false`
  - `BilibiliLive/Request/WebRequest.swift:378-384` `requestFavSeason` 请求 `/x/space/fav/season/list`
- **复现步骤**：
  1. 登录一个已收藏他人普通收藏夹的 B 站账号；
  2. 音乐 Tab → 清空搜索框 → 选择搜索建议「音乐资料库」；
  3. 进入「收藏夹」分类 → 选择任一「已收藏」收藏夹；
  4. 预期：加载该收藏夹视频列表并分页；实际：列表为空并提示 `啥都木有`（服务端 `-404`）。
- **实测证据（公开只读接口，非 tvOS 运行）**：
  - 通过公开收藏列表接口抽样到真实用户 `up_mid=37519906` 的已收藏项：
    - `{"id":4031674084,"title":"参考","type":11,"media_count":59}`（普通收藏夹）
    - 其他样本 `type=21`（合集）
  - 对 `type=11` 的 `4031674084` 调用代码当前使用的接口：
    - `GET https://api.bilibili.com/x/space/fav/season/list?season_id=4031674084&ps=20&pn=1&platform=web` → `{"code":-404,"message":"啥都木有"}`
  - 调用正确接口：
    - `GET https://api.bilibili.com/x/v3/fav/resource/list?media_id=4031674084&ps=20&pn=1&platform=web` → `code=0`，20 条，`has_more=true`；`pn=2` 20 条；`pn=3` 19 条、`has_more=false`
- **预期修复**：已收藏的普通收藏夹应走 `requestFavVideos(mid: String(folderID), page:)`（`x/v3/fav/resource/list`），仅 `type == 21` 的合集走 `requestFavSeason`；建议同时核对既有 `FavoriteViewController` 中相同的 `createBySelf ? fav : favSeason` 分流逻辑（属既有实现问题，但本阶段音乐资料库沿用了它）。
- **备注**：该结论由代码路径与公开接口契约直接确定；建议修复后在登录账号上真机回归「已收藏收藏夹」以及携带分页的收藏夹。

### D2【中】已收藏合集内容分页失效：一次返回全量、无法进入结束态，反复重复请求

- **影响范围**：音乐资料库 → 合集 → 已收藏合集（`type == 21`）内容列表；尤其是包含几十/上百条的合集。
- **代码位置**：
  - `BilibiliLive/Module/Music/Library/MusicLibrarySeasonViewControllers.swift:94-101` 使用 `requestFavSeason(seasonId:page:)`
  - `BilibiliLive/Module/Music/Library/MusicLibraryListViewController.swift:87-89, 151-156` 以 `rawCount < pageSize - 5` 判断末页并持续允许翻页
  - `BilibiliLive/Request/WebRequest.swift:378-384` 的 `x/space/fav/season/list` 传入 `pn/ps`
- **实测证据（公开只读接口）**：
  - `GET /x/space/fav/season/list?season_id=2222154&ps=20&pn=1` → `code=0`，`medias` 长度 880，无 `has_more`；
  - 同接口 `pn=2` → 仍返回同一批 880 条（首条 id 相同）。即该接口忽略 `pn/ps`，一次性返回合集全量。
- **实际行为**：
  - 首屏一次拉取并渲染全部条目（大合集可能明显卡顿/内存占用升高）；
  - `rawCount=880 >= 15` → 列表始终认为还有下一页，滚动到底会再次请求 `pn=2/3/...`，每次返回同一份全量数据，去重后不新增条目，列表永远不置 `finished`，形成重复大请求；
  - 队列映射虽按选中项截取 200 条窗口，但列表展示仍为全量。
- **预期修复**：对 `x/space/fav/season/list` 的全量结果在本地按页切片并在末页置结束；或直接将合集内容视为一次性加载（`supportsPagination = false`）并在本地分页；或换用支持分页的接口。修复后需覆盖 >20 条合集的翻页/结束态回归。

### D3【中高 / 待真机复核】音乐播放器内打开「合集」列表会触发退出清理，返回后播放器可能失效

- **代码位置**：
  - `BilibiliLive/Module/Music/MusicPlayerViewController.swift:120-130`：`viewDidDisappear` 在 `view.window == nil` 时执行 `stopPlaybackForExitIfNeeded()`
  - `BilibiliLive/Module/Music/MusicPlayerViewController.swift:779-784`：`showUgcSeason()` 以 `.fullScreen` 方式 `present(MusicSeasonContentViewController)`
  - `MusicPlayerViewController.swift:862-881`：`stopPlaybackForExitIfNeeded()` 设置 `isStoppingForExit = true`、取消任务、暂停并释放 `player`、移除观察者
- **风险描述**：播放器被自己的全屏模态「合集列表」覆盖时，`viewDidDisappear` 会因 `view.window == nil` 命中退出清理（播放停止、资源释放）；若用户在合集列表按返回键回到播放器，播放器没有 `viewDidAppear` 重新加载逻辑，`togglePlayPause()` 在 `guard let player` 处直接返回，界面可能显示为暂停/无响应且无法继续播放。
- **验证状态**：**静态推断，需真机确认**（tvOS 全屏模态覆盖时 presenting view 通常会从 window 移除并触发 `viewDidDisappear`）。建议真机验证「播放含 ugc_season 的视频 → 点击合集 → 不选集返回」与「进入合集选集播放」；修复方向为区分“自身被关闭”和“被全屏子页面覆盖”（例如移除仅由 `view.window == nil` 触发，或记录是否正在 present 子页面，并在返回时恢复播放器）。

### 低风险 / 行为观察（不阻断，但建议记录）

- **O1 播放器 `isAudioOnly` 未使用**：`BilibiliLive/Component/Player/BilibiliVideoResourceLoaderDelegate.swift:48, 428` 仅赋值未读取，无功能影响，可清理或补用到音频专用分支判断。
- **O2 队列与「继续播放」持久化细节**：
  - 位置写入有 5 秒节流（`MusicQueueStore`），暂停/退出/切歌会强制落盘；播放中强杀进程最多丢失约 5 秒进度。
  - 队列由“当前已加载的列表项”构建并做 200 条窗口截断；这是当前设计，但需产品知悉“资料库翻页未加载的项不会进入队列”。
  - 音乐播放器总是恢复上次位置，未读取全局 `Settings.continuePlay` 开关；若要求与视频设置保持一致需确认。
  - 列表播放后「继续播放」建议项仅音乐 Tab 搜索框空态展示（含“来自收藏夹/稍后再看/UP 投稿/历史记录/收藏合集/合集/搜索/直达链接”），无队列列表 UI（已知限制）。
- **O3 搜索直达边缘**：
  - `MusicLinkResolver.looksLikeLink` 对任意以 `BV` 开头的字母数字串返回 true，类似 `BVD` 的普通搜索词会弹“无法识别链接”而不是进入普通搜索；
  - 小写 `bv...` 不被识别为 BV 链接，会按普通关键词搜索；
  - 链接后紧跟无空格中文文本时，`https?://[^\s]+` 会把中文并入 URL，可能导致解析失败。
- **O4 历史记录极端空页**：`MusicHistoryListViewController.requestPage` 在连续 5 次 cursor 页全部被过滤（非 archive）且仍有下一页时，会返回空结果但 `hasMore=true`，首屏无 cell 可触发后续翻页，可能停在“暂无历史记录”（低概率边界）。
- **O5 历史/稍后再看/关注列表**：历史 cursor 接口、稍后再看接口、关注 UP 列表需要登录 Cookie，本次未做真实账号接口探测；用户真机验收通过可作为主依据，但仍建议用测试账号补测分页与异常提示。
- **O6 Tabbar 行为变化（阶段 1 设计延续）**：
  - `TabBarPage.defaultTabBarPages` 移除 `.ranking` 并加入 `.music`；老用户首次升级时一次性迁移会把音乐放入导航栏、把排行榜移到「我的」；新安装默认导航栏也不含排行榜；
  - 自定义 8 个导航栏且不含排行榜的老用户，会被迁移逻辑降级最后一个非固定页以腾出音乐位置；
  - 迁移后用户可自行改回，属于预期产品改造但影响「排行榜」「Tab 自定义」回归口径，建议在验收说明中明确。
- **O7 签名/CI 改动（2c65a51 及分支内 CI 提交）**：
  - `BilibiliLive.xcodeproj/project.pbxproj`：`DEVELOPMENT_TEAM = Y336GMXAJK`，`PRODUCT_BUNDLE_IDENTIFIER = com.etan.tv.BilibiliLive.y336gmxajk`（与真机安装包一致）；导致新 Bundle ID 下登录态/设置/音乐队列从零（已知限制）；
  - `.github/workflows/build.yml` 使用 `macos-26-intel` 并增加 fastlane settings 超时环境变量；SwiftFormat 构建阶段在 CI 下清理 SwiftPM 缓存。若合并上游，需要明确是否保留个人签名团队/Bundle ID 配置以及 runner 变更。

## 4. 门禁分项核对说明

### 4.1 视频主线、直播与弹幕、普通搜索、原有列表

- **改动面**：未改动 `Live/`、直播弹幕、`VideoDetailViewController`、`DanmakuKit`、FeedCell、推荐/热门/排行榜/关注/收藏/稍后再看/历史等既有业务控制器。
- **共享组件改动均为向后兼容增量**：
  - `FeedCollectionViewController.appendData(displayData:rawCount:)` 新增可选 `rawCount`、页内去重、`displayDatas` 赋值时复位 `isLoading`、`resetLoading()`；原有调用不传 `rawCount` 时行为等价，且 `autoLoadMoreWhenFewItems` 默认 `true`。
  - `StandardVideoCollectionViewController` 首屏/翻页失败时复位加载态并允许重试（此前失败会停在 loading=true 无法翻页，属修复）；正常成功路径不变。
  - `BilibiliVideoResourceLoaderDelegate.setBilibili` 与 `PlayerMediaFactory.prepare` 新增带默认值的 `audioOnly/audioQuality` 参数；`audioOnly=false` 时字幕、视频流选择、HDR、代理逻辑保持原路径。
  - `SearchResultViewController` 新增能力均由 `videoOnlySearch` 或可选回调控制；普通搜索仍并行请求视频+直播，仍展示番剧/影视/用户/直播分区，视频选中仍进详情页；仅搜索历史写入增加 trim 与空串过滤。
  - `Settings` 仅新增独立 key，不改既有 key；`SettingsViewController` 仅新增「音乐」分组，不调整既有项。
- **真机结论**：引用用户已完成验收（通过）；本次未亲自运行 tvOS。

### 4.2 五个资料库列表

| 列表 | 加载 | 翻页 | 选择播放 | 结论 |
|---|---|---|---|---|
| 收藏夹-自建 | `requestFavVideosList` + `requestFavVideos` | 支持（`ps=20/pn`） | 入队映射 aid 正确 | 通过 |
| 收藏夹-已收藏普通收藏夹 | **调用 `space/fav/season/list` 返回 -404** | 不适用 | 无内容可选 | **不通过（D1）** |
| 合集-已收藏合集 | 可加载（接口一次返回全量） | 接口忽略 pn/ps，列表无法置结束并重复请求 | 可入队 | **部分不通过（D2）** |
| 合集-视频详情 `ugc_season` | 从详情本地展开 | 一次性列表（按设计） | 保留剧集 cid，可入队 | 通过（D3 入口风险） |
| 稍后再看 | `requestToView` | 一次性（代码设定 `supportsPagination=false`） | 映射 aid/cid，可入队 | 通过（非分页需口径确认） |
| 历史记录 | `history/cursor` 支持 cursor | 支持，失败回退一次性并显示提示 | 保留 cid/page，可入队 | 通过（O4 低风险） |
| 关注 UP → UP 投稿 | `relation/followings` → `space/wbi/arc/search` | 均分页（ps=20） | UP 项仅导航，投稿项入队 | 通过（需登录账号复核） |

- 列表统一映射 `MusicQueueItemMapper`：`aid` 必填且归一化 `cid/page <= 0` 为 nil，`limitQueue` 200 条窗口；`MusicLibraryItem` 映射保留 history 的 `cid/page`、ugc_season 的 `cid`，fav/toView/upSubmission 按接口能力。
- 错误/空态：未登录提示、空态、首屏错误、翻页失败回退页码并复位加载态均已实现。
- 只读性：`WebRequest+MusicLibrary` 全部为 GET（`request(method:.get)` 或默认 GET），无收藏/关注/稍后再看写接口；列表无长按快捷写操作。

### 4.3 队列与「继续播放」、多 P、上次位置

- **队列与继续播放一致**：`MusicQueueStore` 以 `BiliMusic.queueState` 持久化 `items/currentIndex/source/lastPosition`；从资料库/搜索/链接进入播放器均传入 `source`（含 kind/id/title/page/cursor），「继续播放」建议项读取同一份状态并展示 `displayKindName`，点击后按原队列、原索引、原来源、原位置恢复。
- **多 P 上下文与位置**：
  - `MusicPlayerViewController.resolvePage` 优先按 `cid` 匹配分 P，其次按 `page`，最后回退 P1；
  - 历史条目保留 `cid/page`，链接保留 `?p=N`，ugc_season 剧集保留 `cid`；播放器内切换分 P 会更新队列项 `cid/page/title` 并写入状态；
  - 续播在资源准备完成后 seek 到 `lastPosition`；播放中 0.5s 更新 UI、5s 节流持久化，暂停/退出/切歌/重试质量时保留位置；队列播完最后一首时保存位置归零（S8）。
- **验证边界**：队列/续播属静态核对；真机交互（遥控器播放/暂停/下一首/退出/重进）以用户验收为准；D3 为播放器内合集入口的静态风险。

### 4.4 搜索直达

- 支持：12 位大小写敏感 BV（`BvidConvertor` 正反向校验）、`av`/`AV` + 数字、`bilibili.com`（含 `m.`/无协议）`/video/` 链接、`b23.tv` 短链（HEAD 跟随重定向，补 UA/Referer/Accept）、`?p=N` 正整数分 P 传递。
- 音乐 Tab 搜索仅取视频结果（不请求直播/番剧/影视/用户）；选中视频按当前结果列表构建队列；链接解析成功清空搜索框并跳过搜索历史写入；解析失败提示“无法识别链接”；普通搜索 Tab 不受影响。
- 低风险边缘见 O3。

### 4.5 设置页音乐分组

- `SettingsViewController` 新增「音乐」分组：
  - 「音乐音质」Actions：`自动 / 无损·杜比 / 高音质 AAC / 标准 AAC / 低音质 AAC`，写入 `Settings.musicAudioQuality`，播放器读取并在失败时按 `nextRetryQuality` 逐级降级；
  - 「显示歌词」Toggle：写入 `Settings.musicShowLyrics`（默认开）；关闭时播放器初始化隐藏歌词面板，且 `startLyrics` 直接返回不发起 LRCLIB 请求；
- 翻译/罗马音两个存储键已预埋但未暴露 UI（阶段 3），与本阶段范围一致。

### 4.6 只读性、分层与 SPM 依赖

- **只读性**：新代码远程调用清单均为只读：`requestDetailVideo`、`requestMusicPlayUrl`、`requestFavVideosList`、`requestFavVideos`、`requestFavSeason`、`requestMusicCollectedFolders`、`requestMusicFollowings`、`requestMusicUpSubmissions`、`requestMusicHistoryCursor`、`requestMusicHistoryFallback`、`requestToView`、`requestLRCLIBTracks`、b23 HEAD。Music 目录无 `reportWatchHistory`/点赞/投币/收藏/关注/稍后再看写操作；音乐播放不写 B 站历史。本地只写 `UserDefaults`（队列、设置）与歌词缓存目录。
- **分层**：新代码位于 `Module/Music/Core`、`Module/Music/Library`、`Component/Player/MusicAudioQuality.swift`、`Request/WebRequest+MusicLibrary.swift`、`Request/WebRequest+LRCLIB.swift`；既有视频播放器/Feed/Search/Tabbar 通过默认参数、可选回调和扩展点接入，未引入新架构层或独立模块。`Music/Core/MusicLinkResolver` 引用 `Request/BvidConvertor` 与顶层 `Keys`，沿用仓库既有跨目录引用方式，未新增层。
- **SPM/工程**：`project.pbxproj` 中 `XCRemoteSwiftPackageReference` 引用数 main 与 feat 均为 55 条（13 个包），包名/仓库地址无变化；无 `Package.resolved`/`Package.swift` 变更；新增 import 仅为既有依赖（Kingfisher/SnapKit/Combine 等）与系统框架（AVFoundation/MediaPlayer/CryptoKit）。工程使用 `PBXFileSystemSynchronizedRootGroup`（`BilibiliLive` 目录自动纳入 target），因此 pbxproj 无需登记新文件；pbxproj 仅改动签名配置与 CI 清理 SwiftPM 缓存脚本。

## 5. 未覆盖项 / 需真机确认

1. **未本地编译/运行**：Linux 沙箱无法执行 tvOS 构建与模拟器；Release 构建成功与真机安装/验收依据任务提供的既有结果。
2. **需登录账号的接口未做本次实时实测**：历史 cursor/回退、关注 UP 列表、UP 投稿 WBI 接口（公开无 Cookie 探测被 `-352` 风控拒绝）、稍后再看、登录态收藏夹数据；仅完成代码契约核对。
3. **需真机确认的交互**：
   - D1 修复后：已收藏普通收藏夹（type=11）内容加载/分页/播放；
   - D2：>20 条已收藏合集的内容展示、滚动到底、返回/重进性能；
   - D3：播放器内打开合集列表再返回的播放器状态；
   - 多 P 历史条目从指定 P 继续播放、链接 `?p=N`、ugc_season 剧集入队与续播；
   - 队列来源展示、播放结束位置归零后的继续播放；
   - 仪表盘焦点/遥控器播放暂停/下一首/上一首/音频中断、音质降级；
   - 搜索直达 b23.tv 短链在 tvOS 网络/ATS 下的 HEAD 重定向；
   - 视频主线、直播与弹幕、普通搜索、Tab 自定义迁移路径的实际运行（本次仅静态确认未改主路径，真机结论引用用户验收）。
4. **范围/后续阶段**：UP 空间合集列表（代码注释按 D2 后置）；队列列表 UI（已知暂无）；歌词翻译/罗马音设置 UI（阶段 3 预埋）；LRCLIB 歌词匹配质量与大样本缓存表现未覆盖。

## 6. 剩余风险与建议

1. **外部未公开接口契约风险（最高）**：`fav/folder/collected/list` 的 `type` 语义、`space/fav/season/list` 无分页/无 `has_more`、`history/cursor` 字段兼容、`relation/followings`、WBI 的 `space/wbi/arc/search`、b23 重定向及 LRCLIB 可用性/限流均不受客户端控制，任一变更会导致资料库/歌词失效。建议上线前冒烟优先级：
   - P0：音乐入口与搜索 → 资料库五个列表（重点已收藏收藏夹/已收藏合集）→ 选择播放 → 退出 → 继续播放；
   - P0：登录/登出、推荐/热门/排行榜/搜索/视频详情播放、收藏/稍后再看/历史/关注；
   - P1：多 P 切换/历史指定 P 续播、`?p=N`/b23 直达、设置音乐音质与歌词开关、Tab 自定义迁移；
   - P1：直播与弹幕、DLNA、弹幕防挡（本次未改动但共享构建与 Tabbar 默认布局变化）。
2. **D1 修复前不建议合并/收尾**：至少需要修复已收藏收藏夹接口分流并回归；D2 建议同批修复分页策略；D3 在真机确认后决定是否阻断。
3. **Bundle ID / 签名配置风险**：独立 Bundle ID `com.etan.tv.BilibiliLive.y336gmxajk` 与 `DEVELOPMENT_TEAM=Y336GMXAJK` 已随 `2c65a51` 进入分支，导致新包数据从零（已知限制）；若该分支后续合入上游，需明确是否保留个人签名与 Bundle ID、以及 CI `macos-26-intel`/超时配置，避免影响上游签名与发布流程。
4. **已知限制**：新 Bundle ID 下登录态/设置/音乐队列从零；暂无队列列表 UI；本次未推送、未改远端（仅本地导入 `feat/bimusic-integration` 分支用于只读核对）。

## 7. 关键证据摘要

- Bundle：sha256 匹配；`git bundle list-heads` 显示 `2c65a51... refs/heads/feat/bimusic-integration`，`git bundle verify` 通过且需要 `229b473`。
- 变更统计：34 files changed, 3702 insertions(+), 32 deletions(-)；新增请求文件仅 `WebRequest+MusicLibrary.swift`（245 行，全只读）与 `WebRequest+LRCLIB.swift`（41 行，GET）。
- 只读性检索：Music 模块无 `method: .post`、`requestJSON`、`reportWatchHistory`、收藏/关注/稍后再看写接口调用。
- 接口实测（公开只读）：
  - `collected/list` 样本同时含 `type=11`（收藏夹，`id=4031674084`, 59 条）与 `type=21`（合集）；分页 `pn=1/2/3` 返回 20/18/0 条，`has_more` 正确；
  - `space/fav/season/list?season_id=4031674084`（type=11 收藏夹 id）→ `code=-404, message=啥都木有`；
  - `v3/fav/resource/list?media_id=4031674084` → `code=0`，20 条且分页 `has_more=true→false`；
  - `space/fav/season/list?season_id=2222154`（type=21 合集，880 条）：`pn=1` 与 `pn=2` 均返回 880 条同一批数据、无 `has_more`。
