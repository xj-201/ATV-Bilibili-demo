# 阶段 2 收尾测试报告（BiliMusic 并入 ATV-Bilibili-demo）— 770d66d 复测版

## 1. 基本信息与核对方式

| 项目 | 内容 |
|---|---|
| 本轮测试对象 | `feat/bimusic-integration` @ `770d66dc8da3ac177265d32dd792114def875974` |
| 版本关系 | 父提交 `3e7ecaa`；`3e7ecaa..770d66d` 仅 1 个提交 `770d66d fix(music): P2-2 合集列表关闭后恢复播放/暂停按钮焦点`，仅改 `BilibiliLive/Module/Music/MusicPlayerViewController.swift`（+15 / -0）；`fddae1f` 的 D1/D2/D3/D3-1/FavListData 修复与 `3e7ecaa` 的合集不暂停、许可证声明均保留 |
| Bundle 校验 | `/home/trae/biliMusic/stage2/stage2-p22.bundle`，大小 `4,251,448` 字节，sha256 `7c1a5acfca0941a857d0a7a581398d9440a7991dbbab9172fe7151e7588bc172`；`git bundle list-heads` 返回 `770d66d... refs/heads/feat/bimusic-integration`；bundle 声明前置 `229b473` |
| 对象核对方式 | 当前工作区为浅克隆且不含 `229b473`，标准 `git bundle verify` 会报缺少前置提交；本次将 bundle 内 pack 提取到隔离临时仓库 `/tmp/p22.git` 做只读核对，确认 `770d66d` 父提交为 `3e7ecaa`、`3e7ecaa..770d66d` 仅 1 提交 1 文件 +15/-0，且 `3e7ecaa`/`770d66d` 对象完整可读 |
| 审查手段 | 静态代码核对（基于 `770d66d` 全量源码）；Linux 沙箱无法编译/运行 tvOS，**未在本地编译、未真机运行** |
| 真机状态（重要） | **770d66d 尚未真机验证，本报告为代码复测结论，构建与真机运行待用户复核。** 既有真机验收（Mac mini Release 构建、安装「主卧」Apple TV tvOS 27.2.1、bundle id `com.etan.tv.BilibiliLive.y336gmxajk`）只对应 `2c65a51`；`fddae1f`、`3e7ecaa`、`770d66d` 均无真机通过记录 |

### 1.1 复测结论

**代码复测结论：有条件通过（P2-2 修复代码核对通过，待 770d66d 真机复核后最终放行）。**

- 本轮增量仅 1 个文件 +15/-0：新增 `shouldRestorePlayPauseFocusAfterUgcSeason` 状态；`showUgcSeason` 置位；`viewDidAppear` 在 flag 为真时清除并异步 `setNeedsFocusUpdate()`/`updateFocusIfNeeded()`，复用既有 `preferredFocusEnvironments -> [playPauseButton]`；未改动播放/暂停、选集、`replaceQueue`、`onQueueSelected`、`viewDidDisappear`、`playNext` 及许可证声明，P2-1 行为未变。
- P2-2 静态核对：不选集返回与选集 dismiss 后均能触发 `viewDidAppear` 恢复焦点到播放/暂停；首次进入 flag 为 false 不误触发；连续开关每次置位/清除状态稳定；正常退出与 P2-1 继续播放/单路切换无回归。
- **残余风险（已在报告登记）**：`viewDidAppear` 中先把 flag 同步清零，再在 `DispatchQueue.main.async` 中判断 `self.view.window != nil`；若异步回调执行时 `view.window` 为 nil（如转场/再次被覆盖），本次焦点恢复会被跳过且 flag 已清零，不会重试。属于非阻塞残余风险，建议真机重点覆盖快速连续开关/转场场景；如出现丢焦点，可将 flag 清零延后到 window 非空并完成更新时，或失败时保留/重试一次。
- **P2-1 验收口径未变**：打开合集音频不断、覆盖期间单路音频、不选集返回继续、选集单路切换（允许短暂静音、不得双声）、队列=合集/索引=选中/来源=ugcSeason/位置归零自动播放、正常退出保存停止；本轮 diff 未触及这些逻辑。

## 2. 本轮变更核对（3e7ecaa → 770d66d）

增量 diff 共 3 处（全部位于 `BilibiliLive/Module/Music/MusicPlayerViewController.swift`，共 +15/-0）：

1. 第 36 行新增状态：
   `private var shouldRestorePlayPauseFocusAfterUgcSeason = false`
2. 第 121-131 行新增 `viewDidAppear(_:)` 覆写：
   - `guard shouldRestorePlayPauseFocusAfterUgcSeason else { return }`（首次进入不触发）；
   - `shouldRestorePlayPauseFocusAfterUgcSeason = false`（清除，避免后续普通 appear 重复抢焦点）；
   - `DispatchQueue.main.async { [weak self] in guard let self, self.view.window != nil else { return }; self.setNeedsFocusUpdate(); self.updateFocusIfNeeded() }`；
   - 焦点目标沿用既有 `preferredFocusEnvironments`（第 97-99 行）返回 `[playPauseButton]`。
3. 第 794-805 行 `showUgcSeason()`：仅新增 1 行注释与 `shouldRestorePlayPauseFocusAfterUgcSeason = true`；其余（guard、构造合集列表、`.fullScreen`、`onQueueSelected`、`present`）与 `3e7ecaa` 完全一致，仍无 `performPause`。

未改动核对（diff 仅上述 3 处，以下均未变）：

- `performPause` 仍在第 693 行起保留；`togglePlayPause`/远程命令/音频中断路径未改；
- 播放/暂停逻辑、`loadAndPlay`、`startLoading`、`persistQueueState`、`stopPlaybackForExitIfNeeded` 未改；
- `replaceQueue`（第 807-823 行）逻辑未改，许可证声明注释保持原样（第 808-809 行：BBPlayer MIT / Kodi GPL-2.0-or-later / Coda AGPL-3.0 仅设计参考，未复制代码）；
- `MusicLibraryPlayableListViewController.onQueueSelected` 及 `didSelectItem` 未改（仅 `MusicPlayerViewController.swift` 变更）；
- `viewWillDisappear`/`viewDidDisappear` 的退出/覆盖判断未改；`playNext` 未改；
- 其余 Music/Request/Component/Module 文件、SPM 依赖、工程文件未改。

## 3. 重点 P2-2 验收项核对（770d66d）

| 验收口径 | 代码核对结果 | 真机状态 |
|---|---|---|
| 不选集返回：焦点回播放/暂停 | **通过（静态）**：`showUgcSeason` 置 flag=true；关闭合集全屏模态后播放器 `viewDidAppear` 命中 flag，清零并异步 `setNeedsFocusUpdate()/updateFocusIfNeeded()`；`preferredFocusEnvironments` 返回 `[playPauseButton]`，焦点目标为播放/暂停按钮。 | 待用户复核 |
| 选集 dismiss 后焦点回播放/暂停 | **通过（静态）**：`replaceQueue` 保持原逻辑（更新队列/索引/来源、`persistQueueState(0)`、`presented?.dismiss`、`startLoading`）；dismiss 后播放器 `viewDidAppear` 同样命中 flag 并恢复焦点到 `playPauseButton`（加载中按钮仍存在且可聚焦，标题显示“加载中…”）。 | 待用户复核 |
| 首次进入不误触发 | **通过（静态）**：flag 默认 false；首次 `viewDidAppear` 在 `guard` 直接返回，不执行额外 `setNeedsFocusUpdate`；初始化时仍走既有 `preferredFocusEnvironments` 与 `loadAndPlay` 原有焦点更新逻辑，无新增抢焦点。 | 待用户复核 |
| 连续开关稳定 | **通过（静态）**：每次 `showUgcSeason` 重新置 true，每次返回 `viewDidAppear` 清除，布尔状态不会累积；重复打开/返回播放器均走同一路径。极端快速转场下若异步块执行时 `view.window == nil`，见残余风险 R1（可能丢一次恢复）。 | 待用户复核 |
| P2-1 打开合集继续播放/单路切换不回归 | **通过（静态）**：本轮未改 `showUgcSeason` 不暂停行为、`replaceQueue`、`onQueueSelected`、`viewDidDisappear`、`playNext`、`stopPlaybackForExitIfNeeded`、`loadAndPlay`；上一轮 3e7ecaa 的静态结论全部保持：打开合集不暂停、单路音频、不选集继续、选集同步 teardown 旧播放器后加载新曲、队列/索引/来源/位置 0 持久化与继续播放一致、合集按钮刷新路径不变。 | 待用户复核 |
| 正常退出保存/停止 | **通过（静态）**：`viewWillDisappear`/`viewDidDisappear` 的 `isLeaving` 逻辑未改；正常 dismiss 仍调用 `stopPlaybackForExitIfNeeded()` 保存 `currentElapsed`、取消任务、暂停并释放播放资源；新增 `viewDidAppear` 仅在返回时恢复焦点，不影响退出清理，也不会在退出后重新起播。 | 待用户复核 |
| 只改 1 文件 +15 | **通过（静态）**：`3e7ecaa..770d66d` 仅 `BilibiliLive/Module/Music/MusicPlayerViewController.swift`，+15/-0。 | 代码确认 |
| 许可证声明未变 | **通过（静态）**：`replaceQueue` 上方 2 行许可证/独立实现声明原样保留；本轮未新增/修改可执行代码或引入外部源码。 | 代码确认 |

## 4. 前轮修复保持与回归

- **D1/D2（fddae1f 保持）**：收藏夹 `type=11` 走 `fav/resource/list`；已收藏合集 `space/fav/season/list` 首屏一次性、`supportsPagination=false`、`finished=true`；本轮未修改相关文件。
- **D3/D3-1（fddae1f + 3e7ecaa 保持）**：`viewDidDisappear` 模态覆盖不退出清理；`showUgcSeason` 不暂停，播放器 A 继续播放；`replaceQueue` 复用播放器 A 替换队列，无第二播放器；`MusicQueueStore` 写入新队列/索引/来源/位置 0；本轮未改这些逻辑。
- **FavListData Hashable（fddae1f 保持）**：`type` 入等值/哈希/解码；本轮未改。
- **视频主线、直播弹幕、普通搜索、原有列表**：本轮仅改音乐播放器焦点恢复 15 行，未触及视频/直播/弹幕/搜索/列表/请求层/设置/工程；代码静态回归通过。真机回归仍待用户按第 6 节执行。
- **只读性、分层、SPM**：本轮无新增请求、无远程写操作、无新 SPM 依赖（仍为既有 13 个包），分层与工程引用不变；签名配置（`com.etan.tv.BilibiliLive.y336gmxajk`、`DEVELOPMENT_TEAM=Y336GMXAJK`）与 CI runner 改动仍保留，合入上游前需确认。

## 5. 残留风险与观察

1. **R1（P2-2 残余风险，非阻塞）**：`viewDidAppear` 先同步 `shouldRestorePlayPauseFocusAfterUgcSeason = false`，再异步检查 `self.view.window != nil`；若异步块执行时 window 为 nil（快速连续开关、转场中再次覆盖/退出等），此次焦点恢复被跳过且不会重试。建议真机重点验证快速连续开关合集列表；若复现丢焦点，可将 flag 清零延后至 window 非空并执行 `updateFocusIfNeeded` 之后，或在 window 为空时保留标志下次 `viewDidAppear` 重试。
2. **R2（P2-1 口径相关）**：打开合集期间音乐持续播放（按验收口径）；若停留较久，音乐可能播完并触发 `playNext()` 自动切下一集，建议真机确认该边界行为是否符合预期（与“音频不断”口径的权衡）。
3. **R3（外部接口契约）**：`fav/resource/list`、`space/fav/season/list`（全量无分页）、收藏 `type` 语义、历史 cursor、关注 UP、UP 投稿 WBI、b23 重定向、LRCLIB 限流等外部依赖仍存在变更风险；大合集一次性全量返回/渲染性能待真机观察；`FavListData.type` 对非整型字段无兼容解码。
4. **R4（发布/工程）**：独立 Bundle ID 与本地签名团队配置导致新包数据从零（已知限制）；CI `macos-26-intel` 与 SwiftPM 缓存清理脚本变更；Tabbar 默认布局将音乐入导航栏、排行榜默认移入「我的」及老用户迁移；合并上游前需确认。
5. **低风险观察（沿用）**：`BilibiliVideoResourceLoaderDelegate.isAudioOnly` 赋值未读取；队列位置 5s 节流最多丢约 5s；队列由已加载列表项构建并 200 条截断；`Settings.continuePlay` 不影响音乐续播；搜索直达 `BV` 前缀非标准串/小写 `bv`/链接后无空格中文的边缘行为；历史连续过滤页极端空态；Tabbar 自定义 8 项迁移降级。

## 6. 未覆盖项 / 需用户真机复核

1. **770d66d 尚未真机验证**：需重新构建安装并逐项复核；本报告不声称通过真机。当前工作区浅克隆不含 `229b473`，标准 `git bundle verify` 报缺前置提交，本次以隔离临时仓库提取 bundle pack 对象完成只读核对；未修改工作区源码、未推送、未改远端。
2. **真机重点复核清单**：
   - P2-2：不选集从合集列表返回后焦点落在播放/暂停；选集后合集 dismiss 后焦点落在播放/暂停；首次进入音乐播放器不额外抢焦点；连续多次打开/关闭合集列表焦点恢复稳定（重点快速连续操作、加载中选集、选集中返回）；
   - P2-1：打开合集音频不断且只有一路音频；不选集返回不重播/不 seek/不重置；选集只有一路音频（允许短暂静音、不得双声）、队列=合集、索引=选中、来源=ugcSeason、位置归零自动播放、继续播放=新队列、合集按钮刷新；覆盖期间播放键、切后台、音频中断不触发 teardown；
   - 正常退出保存/停止；D1 已收藏普通收藏夹加载/分页/播放；D2 已收藏合集首屏一次性/无重复全量请求；视频侧收藏夹/合集不误折叠；视频主线（推荐/热门/排行榜/搜索/详情播放/收藏/稍后再看/历史/关注/我的/Tab 自定义）、直播弹幕、普通搜索、原有列表回归。
3. **登录态接口未实测**：历史 cursor/回退、关注 UP、UP 投稿 WBI（公开无 Cookie 受 `-352` 限制）、稍后再看、登录态收藏数据；`FavListData.type` 真实解码；外部接口契约。
4. **范围外**：UP 空间合集列表（代码注释 D2 后置）、队列列表 UI（已知暂无）、歌词翻译/罗马音设置 UI（阶段 3 预埋）。

## 7. 关键证据摘要

- Bundle：`stage2-p22.bundle` 4,251,448 字节，sha256 `7c1a5acfca0941a857d0a7a581398d9440a7991dbbab9172fe7151e7588bc172`；`list-heads` → `770d66d`；父提交 `3e7ecaa`；`3e7ecaa..770d66d` 1 commit / 1 file / +15 -0。
- 增量 diff：仅新增 `shouldRestorePlayPauseFocusAfterUgcSeason` 属性、`viewDidAppear` 焦点恢复覆写、`showUgcSeason` 置位与注释；`performPause` 保留，`replaceQueue` 许可证声明未变，播放/选集/D3/playNext 未改。
- 关键行：`preferredFocusEnvironments` 第 97-99 行返回 `[playPauseButton]`；`viewDidAppear` 第 121-131 行；`showUgcSeason` 第 794-805 行；`replaceQueue` 第 807-823 行；许可证声明第 808-809 行。
- 真机：**770d66d 未真机验证，待用户复核**；本报告仅代码复测结论。
