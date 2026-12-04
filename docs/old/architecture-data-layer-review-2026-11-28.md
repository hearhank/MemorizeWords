# Memorize 架构审查报告

- 审查对象：`Words/src/main/ets`（ArkTS / Stage / relationalStore），共 26 个视图文件、23 个 logic 模块、8 个域 Store、19 张表
- 审查方式：静态阅读源码 + 交叉核对 `docs/architecture/memorize-architecture.json`（该图已冻结，本次不改）
- 未执行任何测试或设备运行；下文所有"行数/调用点"为静态统计，"主线程耗时"类判断标注置信度
- 审查日期：2026-11-28

> **处置状态（2026-11-29 更新）**：本报告是快照，不是待办清单。
> 已关闭：P0-1、P1-2（短期止血）、P1-3、P1-4、P1-5、P2-1~P2-8。
> 仍开着：P1-1（`Index` 拆分——只完成了 `CardStack` 可测部分，仍 1472 行）、P1-2 中期（`revision` 迁 `AppStorage` 计数）。
> 逐项证据与提交见 `docs/EXECUTION_STATUS.md`；待办与具体做法见 `docs/TODO.md` 的「架构评审遗留」一节。
> 下文行数、调用点均为 2026-11-28 的静态统计，改动后不再回填，引用前先核实。

---

## 1. 结论

Han，这套代码的**分层骨架是真实的，不是画出来的**：`logic/` 确实不反向依赖 `view/` 或 `store/`（全库 grep 无命中），写库确实走"事务 + 行级 diff + 失败清快照全量重写"的闭环，`pinned/dictionaryIndex` 之类的读取路径也做了缓存和抽样优化，比大多数个人鸿蒙项目扎实。问题不在"结构不存在"，而在**三个地方结构被自己架空**：一是 `Index.ets` 已经长成 1457 行的"总控 + 路由 + 演示 + 卡片栈 + toast + 提醒调度"复合体，所有刷新靠一个手工 `revision` 递增广播，已经出现"视图写了 store 却没人 bump"的破口；二是持久化的 `DirtyFlags` 设计在 `flushState` 里被自己无条件置脏 13/16 个域，所谓"增量"退化成每次落盘都对全表做一遍 JSON 签名比对——这活儿跑在 UI 线程上，是当前最实际的卡顿源；三是记录的"图表"入口指向了错误的 Tab，而真正的 `ChartView.ets`（250 行）已经成了孤儿。图上另有 4 处数字/命名与代码不符（18 张表实为 19、44 个音标录音实为 48、`EntryAbility` 实为 `WordsAbility`、"无路由模块"实为有 `NavState`）。

**总评分：72 / 100，等级「需关注」**。数据不丢、行为不离谱；但主线程落盘成本、单一刷新通道、巨型组件这三项不改，功能继续加下去会以指数速度变贵。

---

## 2. 架构事实（逐条核实）

1. **单向依赖：`logic` → `model` 单向，无反向引用。** `logic/*.ets` 只 import `../model/*` 与 `../data/PhonemeData`（`logic/Scheduler.ets:27`、`logic/PhonemePlan.ets:2`），全库无 `logic → view/store/pages` 的 import。
2. **`service` 层存在反向依赖：服务依赖门面。** `service/ReminderService.ets:2` 直接 `import { AppStore }`，`reschedule(store: AppStore)` 拿整个门面；`service/LookupService.ets:2`、`service/PhonemeAudio.ets:6` 依赖 `logic`/`data` 则是正常方向。
3. **门面 + 8 个域 Store 的构造是真实的。** `AppStore implements StoreHost`（`data/AppStore.ets:68`），私有持有 `dictionaryStore / libraryStore / learningStore / userStore / cardStore / messageStore / backupStore / persistenceStore`（`AppStore.ets:94-101`），`data/store/` 下确为 8 个实现类 + 1 个接口文件 `StoreHost.ets`。
4. **域 Store 之间只通过 `StoreHost` 交互（一处例外）。** 各 store 全部 `constructor(host: StoreHost)`，唯一跨域直连是 `data/store/BackupStore.ets:8` → `DictionaryStore`。
5. **视图不改集合字段，但会就地改写 `state.settings`。** `view/`、`pages/` 里没有对 `state.users/dictionary/itemStates…` 的赋值或 push（全库 grep 零命中），视图通过可变 action 与系统服务改状态（`view/TodayView.ets:38,40`、`view/PracticeView.ets:191,194`、`view/CardView.ets:148,208`）；**例外**：`AppStore.settings()` 直接返回 `state.settings` 活引用（`AppStore.ets:493-495`），`SettingsView` 在 5 处先就地改再调 `updateSettings`（`view/SettingsView.ets:155-158,162-164,171-173,179-181,480-482`）。
6. **刷新是单通道：`index.revision` 手工递增，经 `@Prop @Watch` 下发。** 声明 `pages/Index.ets:57`，唯一递增点 `Index.ets:257-273`，20 个视图靠 `@Prop @Watch('onRevisionChanged') revision` 重算（如 `view/RecordsView.ets:39,72`）。全库无 `@Observed`/`@ObservedV2`/`@Trace`，`AppState` 不是可观测对象。
7. **持久化：内存为读缓存，`sync()` 按脏域做 Map 签名 diff，单事务提交。** `data/AppDatabase.ets:594-657`、签名构建 `AppDatabase.ets:679-698` / `215-233`、diff 纯函数 `data/RowDiff.ets:8-21`；失败时 `invalidateSnapshots()` 清空快照强制下次全量重写（`AppDatabase.ets:650-657`）。
8. **写盘节流 + 退避 + 文件降级三级兜底。** 400ms 合批（`PersistenceStore.ets:11,89-101`），失败回填脏域并按 400→3200ms 指数退避（`PersistenceStore.ets:194-205`、`data/SaveRetry.ets:2-14`），连续 5 次失败切 JSON 文件存档（`PersistenceStore.ets:209-218`）；Ability 退后台/销毁强制 flush（`wordsability/WordsAbility.ets:61,105`）。
9. **内置词条以 rawfile 为唯一来源，每次启动重建，库内只存用户增量。** `AppStore.ets:159-167` 调 `mergeBundledFromDisk` + `purgeBundledDictionaryRows`；`logic/DictionaryMerge.ets:22-35` 的 `persistedEntries` 明确剔除 `builtin` 与带 `origin` 的副本。
10. **单页路由由 `logic/NavState` 的纯函数裁决、`Index` 执行副作用。** `logic/NavState.ets:27-28`（`resolveBack` → `BackCommand`），`Index.ets:108-153` 只做 switch 执行；路由名全部是可读字符串（事故点见 P1-4）。

---

## 3. 问题清单

### 3.0 建议核查的 11 项结论速览

| # | 疑点 | 结论 |
|---|---|---|
| 1 | `Index.ets` 巨型组件 | **成立**，1457 行 / 29 处 `@State` / 57 个私有方法 / 46 处 `toast` / 23 处 `route ===` |
| 2 | `StoreHost` + 8 store 是否真解耦 | **基本成立**，仅 `BackupStore → DictionaryStore` 一处直连 |
| 3 | 视图层是否既渲染又编排业务又调系统服务 | **成立**，见 P1-5 三个例子 |
| 4 | `revision` 手动 bump | **成立**，且已有漏 bump 的现网路径，见 P1-2 |
| 5 | 常量/映射重复 | **成立**，`WORD_QUIZ_TYPES` 两份；题型名称两套文案（`CardView.typeLabel` 是音标类型，不算重复） |
| 6 | 巨型视图 | **成立**，`SettingsView`1810 / `PracticeView`1454 / `DictionaryView`1160 / `CardView`914 / `RecordsView`589 |
| 7 | 死代码与死资源 | **部分成立**：`showWrongPair` 永不为 true、`ic_answer_wrong.svg` 无引用；`weakItems` 确为 1 个调用点（正常） |
| 8 | 记录页/排序/快照性能 | **成立**（记录页 + 落盘两条都成立），见 P0-1、P1-3 |
| 9 | 增量落盘中断漏写 | **不成立**：事务 + 失败清快照 + 脏域回填闭环完整；真正的病灶是 P0-1（成本） |
| 10 | 测试结构 | **成立**：36 个测试文件 312 条 `it()`，全部落在 `logic`/纯数据；`view`/`pages`/`service`/`AppDatabase`/`AppStore` 零测试；护栏 `RowConsistency` 只覆盖 4 张表 |
| 11 | 跨层反向依赖 | **不成立**（logic 层干净）；但 `service → AppStore` 属于跳层依赖 |

### P0

**P0-1 "增量落盘"在 UI 线程退化成每次全表签名比对**
- 现象：`flushState()` 在声明"行级 diff 只提交变化行"之后，紧接着无条件把 13 个域置脏；随后 `db.sync()` 对每个域重建全表 `Map<key, signature>`，而签名是逐行拼字符串（每行还要 new 一个 Record）。
- 证据：`data/store/PersistenceStore.ets:157-170`（`dirty.users = true … dirty.meta = true`，只放过 `dictionary/dictionaryEdits/rounds`）；`data/AppDatabase.ets:679-698`、`748-754`、`data/RowShape.ets:97-104`（`rowCells` 逐列拼串）；调用点 `PersistenceStore.ets:176-177`。
- 影响：答题时几乎每个 action 都 `save()`，400ms 内必有一次 flush；一次 flush 的同步开销 ∝（`item_state` + `graduated_word` + `type_score` + `day_score` + `day` 行数）。重度用户 `day_score` 按"每人每天 × 词数 × 6 题型"累积（仅按 180 天裁剪：`AppDatabase.ets:464-471`），量级可达万行，单次同步签名即为数十毫秒级主线程阻塞；ArkTS 业务代码与 UI 同线程，直接表现为滑动/输入掉帧。置信度：中（机制确定，绝对耗时需 Profiler 实测）。
- 建议改法：①`flushState` 删除第 158-170 行的无条件置脏，改为"写操作处显式 `markDirty(domain)`"，脏域收集后只对脏域建签名；②`meta` 单独走 `putMeta`，不要每轮都参与全量 diff（当前每次 flush 都会改 `lastSavedAt` 而必然写库）；③若 ①② 后仍 >8ms，把签名计算移入 Worker，主线程只收 key 列表。
- 工作量：1.5 人日（含补一个"脏域 → 写行数"的单测）。

### P1

**P1-1 `Index.ets` 已是复合职责总控（1457 行）**
- 现象：路由栈执行、Tabs 常驻、主题/语言整页重建、卡片栈（上限 50）、演示模式、导入导出对话框、46 处 toast、提醒重排全在同一 struct。
- 证据：`pages/Index.ets:57-98`（29 个 `@State`/`@StorageProp`）、`257-273`（bump 里夹带语言与用户变更检测）、`448-500`（卡片栈）、`1235-1287`（演示三态）、`240-255`（boot 里做提醒重排）。
- 影响：任何导航/刷新改动都要在这一个文件里 grep 23 个 `route ===` 分支；`bump()` 同时承担"版本号 + 整页重建 + 用户名镜像"三种语义，改一处易破另一处。
- 建议改法：把"卡片栈 + 演示"抽成 `view/CardStackHost`（纯状态 + 回调），把"媒体与业务动作"抽成 `pages/IndexActions`（普通类，非 UI），`Index` 只留 `route/tab/revision` 与 `build`；路由分支改 `Map<string, () => void>` 注册表消除 if-else 链。
- 工作量：2-3 人日（回归面大，需逐路由点验）。

**P1-2 `revision` 是唯一刷新通道，且已有"写了 store 没人 bump"的破口**
- 现象：`TodayView` 没有任何 `onChange/onBump` 回调属性，却在 `aboutToAppear` 里 `beginDay()` + `syncNotices()` 改状态；60 秒定时器里还调 `refreshConsolidation()`（内部 `host.save()`）。
- 证据：`view/TodayView.ets:34-40`、`48-57`、`243-251`、`data/store/LearningStore.ets:1158-1171`（`refreshConsolidation` 内 `this.host.save()`）；对照 `view/SettingsView.ets:21,102`（有 `onChange` 通道）。
- 影响：`beginDay` 会物化当天音标集合与日状态，`RecordsView` 只在 `revision` 变化时重算（`RecordsView.ets:72-83`），因此"打开首页 → 切到记录页"可能读到旧的 `day.phonemes`；反之业务侧改状态后无人 bump，界面与内存短暂不一致。
- 建议改法：短期——给 `TodayView` 加 `onChange` 并在三个写点后调用；中期——把 `revision` 换成 `AppStorage` 计数（`AppStorage.setOrCreate('stateRev', n)`）+ 各视图 `@StorageProp('stateRev') @Watch`，写操作在 store 内部统一自增，彻底消除"谁负责 bump"的问题（现有 `cardRouteSeq`/`memorizeDark` 已是这个模式的成熟先例：`WordsAbility.ets:48-51`、`97-98`）。
- 工作量：短期 0.5 人日；中期 2 人日（需把 20 个 `@Prop revision` 统一替换并回归）。

**P1-3 记录页每次 refresh 重建全库顺序 + 全量池**
- 现象：`refresh()` 每次调用 `poolEntries()`（扫全量 `graduatedWords` + `itemStates` + `phonemeStates`）→ `sortEntries()`（`slice` + `Map` + `sort`）→ `libraryOrderOf()`（遍历用户所有词库 × 单元 × 单词并逐词 `normWord`）。
- 证据：`view/RecordsView.ets:85-111`、`logic/TodayPool.ets:42-115,136-196,198-213`；`RecordsView` 位于常驻 Tabs 内（`pages/Index.ets:1438-1445`，常驻设计见 `980-983` 注释），因此**不在记录页时也在重算**。
- 影响：主页面每次答题都触发一次（`PracticeView` 每个答案后 `onChange` → `Index.bump` → 全部 `@Watch` 生效）。万词词库下 `libraryOrderOf` 单次约万次 `normWord` + Set 插入，`sort` 为 n log n，叠加 P0-1 形成双重主线程负担。
- 建议改法：①`refresh()` 加"仅当 `route === 'main' && tab === 2` 时重算"的可见性门控（或 `@Watch` 里比对 `revision` 粒度）；②`libraryOrderOf` 结果按 `(userId, librariesRef)` 缓存，只在词库变更时失效（复刻 `DictionaryIndex` 的失效策略）；③排序键预计算进 `PoolEntry`，避免 comparator 内多次取值。
- 工作量：1 人日。

**P1-4 "图表"入口指向错误的 Tab，`ChartView.ets` 已是孤儿（250 行）**
- 现象：`ChartView` 全库无任何 import；`route === 'chart'`（桌面 `DueChartCard` 点击、首页指标卡）直接 `goMain(2)`，而 Tabs 第 2 号是**记录页**（0=音标 1=今天 2=记录）。
- 证据：`view/ChartView.ets:14`（唯一出现处）、`pages/Index.ets:201-204`、`widget/pages/DueChartCard.ets:57`、`pages/Index.ets:1438-1445`、`view/TodayView.ets:486-491`（`onOpenChart`）。
- 影响：用户点"查看图表"落到记录页；同时 250 行图表代码 + 其依赖（`logic/Graduation.sortSpotCandidates`）成为维护负担，且没人会发现它坏了。
- 建议改法：二选一——恢复第 4 个 Tab 挂 `ChartView`（并修 `goMain(2)`），或删除 `ChartView.ets` 并把 `chart` 路由改为打开 `ReportView`。倾向后者：报告页已含柱状图语义（`view/ReportView.ets`）。
- 工作量：0.5 人日。

**P1-5 视图层同时承担渲染 / 业务编排 / 系统能力调用**
- 现象与证据：
  - `view/CardView.ets`：渲染 + 在线查词请求（`148` `LookupService.fetchWord`）+ 音频播放（`208`）+ TTS（`113,391,824`）+ 词条入库（`187-202` 直接 `store.addWord`）。
  - `view/PracticeView.ets`：渲染 + 轮次结算（`191`）+ 提醒重排（`194`）+ 音标播放（`360,377,402`）+ TTS（`369,406`）+ 复习卡三试判定（`498-521`）。
  - `view/DictionaryView.ets`：渲染 + CSV 落盘/选文件（`476,492` `FileService`）+ TTS（`841`）。
- 影响：`view` 成为最厚的一层（`view/` 共 11 186 行 vs `logic/` 5 233 行），业务规则在视图与 store 之间来回；同一规则（如"何时重排提醒"）散落在 `Index.ets:254,332`、`SettingsView.ets:310,324`、`PracticeView.ets:194` 四处。
- 建议改法：引入 `AudioFacade`（TTS/音标播放合并，含 `audioBusy` 判定）与 `ReminderFacade`（订阅"轮次完成/设置变更"事件后自行重排），视图只发 intent；`CardView` 的"查词 → 入库"下沉为 `AppStore.lookupAndAdd(key)`。
- 工作量：2-3 人日（可分批：先 `ReminderFacade`，收益最快）。

### P2

- **P2-1 常量与文案重复。** `WORD_QUIZ_TYPES` 在 `logic/Score.ets:4` 与 `logic/Scheduler.ets:646` 各写一遍（同值，靠人同步）；题型显示名 `ReportView.ets:145-166` 与 `SettingsView.ets:257-275` 两套实现且英文文案不同（`Listening` vs `Listen and choose the meaning`）。建议删 `Scheduler` 的副本改为从 `Score` 导入；文案表收敛到 `logic/Score.ets` 旁一张 `QUIZ_TYPE_LABEL`。0.3 人日。
- **P2-2 死代码/死资源。** `@State showWrongPair` 只有置 `false`（`1146行附近`：`view/PracticeView.ets:1073,1188`），读点 `570`，`wrongPairOverlay()`（`1056`）永不可达；`resources/base/media/ic_answer_wrong.svg` 全库零引用（`ic_answer_correct.svg` 有引用）。建议删除或补上置 true 的触发路径。0.2 人日。
- **P2-3 门面名不副实：`AppStore` 里混着业务。** `weekSessions/monthSessions`（`AppStore.ets:814-845`）在门面里手搓日期 key 并遍历 `state.days`；`pinnedWords/togglePinnedItem`（`628-678`）直接改 state；`init()` 90 行迁移编排（`103-194`）。建议把日期统计移入 `logic/Records` 或新建 `ReportStore`；`isPinned/togglePinned`（`680-699`，旧单词版）与 `*Item` 版重复，前者只剩 `FavoritesView.ets:57` 一个调用点，应合并。1 人日。
- **P2-4 演示模式的"零写盘"契约缺守卫（当前不可达，属护栏缺口）。** `StoreHost.ets:12-13` 明文要求"demo 置位时任何地方都不得写 state 或落盘"，但 `DictionaryStore.addWord()`（`data/store/DictionaryStore.ets:95-113`）没有任何 `host.demo` 判断，`CardView.addOnlineWord`（`187-202`）也不判；`CardView` 全文只有 `775` 一处 demo 门控。当前示例词都取自 `state.dictionary`（`logic/CardDemo.ets:167-188`），查词分支不可达，故非现网缺陷；建议在 `StoreHost` 契约上加统一断言（`addWord` 等写方法首行 `if (this.host.demo) return false;`）。0.3 人日。
- **P2-5 路由名 stringly typed 且跨 4 个文件手写。** 同一个 `'chart'` 字符串出现在 `Index.ets:201`、`TodayView` 回调、`DueChartCard.ets:57`、`WordsAbility.ets:34`；`'card'/'study'/'settings'` 同样在 `logic/NavState.ets:27-60` 里硬编码。P1-4 就是这种漂移的产物。建议提取 `const ROUTE = { CHART: 'chart', ... } as const` 并全量替换。0.5 人日。
- **P2-6 测试护栏只覆盖一半数据层。** 312 条 `it()` 全在 `logic/` 与纯数据 helper；`AppDatabase`/`AppStore`/`view`/`pages`/`service` 无测试。护栏 `RowConsistency`（`Words/src/test/RowConsistency.test.ets:104-144`）只覆盖 `day / item_state / phoneme_state / graduated_word` 四张表，`user / user_word / dict_edit / library / unit / unit_word / type_score / day_score / round_log / cursor / message` 的列清单与 DDL 无同源校验——加列忘改形状会静默把新列写成默认值（该风险 `data/RowShape.ets:3-5` 自己写明了）。建议按同款模式补齐剩余 11 张表。1 人日。
- **P2-7 `service → 门面` 跳层。** `ReminderService.ets:2` 拿整个 `AppStore`，仅为读 `settings/activeUser/ungraduatedTotal/spotDueTotal/setReminderId`。建议改为传入窄接口（`ReminderContext`），与 `StoreHost` 的做法保持一致。
- **P2-8 `settings()` 暴露活引用，视图已绕过 action 边界。** `AppStore.ets:493-495` 直接 `return this.state.settings`，无拷贝；`view/SettingsView.ets:155-158,162-164,171-173,179-181,480-482` 均"先就地改字段，再 `saveSettings(next)`"。影响：`updateSettings` 内若 `cardConfigChanged`/`persist` 抛错，内存已改而 UI 认为未保存；也让"视图只读"的口径无法用静态规则守住。建议 `settings()` 返回浅拷贝、统一走 `updateSettings(patch)`，并用 `Object.assign` 替代 5 处手工赋值。0.5 人日。

---

## 4. 架构图保真度核对

### 4.1 数字

| 图上说法 | 代码事实 | 判定 |
|---|---|---|
| 26 个视图 | `view/` 下 26 个 `.ets`，但只有 **20 个是被路由的页面**（`Index.ets:986-1228` 的 20 个 `route ===`），另 4 个是对话框（`ConfirmDialog/ImportResultDialog/PasteImportDialog/WordLookupDialog`）+ `IpaLine`（子组件）+ `ChartView`（孤儿） | ⚠️ 数字对、口径错 |
| 8 个域 Store | `data/store/` 下 8 个实现类 + `StoreHost` 接口 | ✅ |
| 23 个逻辑模块 | `logic/` 下 23 个 `.ets` | ✅ |
| 18 张表 | `AppDatabase.ets:62-66` 的 `TABLES` 为 **19 项**，`SCHEMA` 亦 19 条（`68-101`） | ❌ 应为 19（若排除 `app_meta` 才是 18） |
| 10000 词条 | `rawfile/pep_dictionary.json` 解析后长度 10000 | ✅ |
| 44 个音标录音 | `rawfile/audio/` 下 **48** 个 mp3；`PhonemeData.ets:90-115` 也是 48 条，注释自称"48 个音标录音"（`89`） | ❌ 应为 48 |
| DB_VERSION 4（卡片） | `AppDatabase.ets:24` | ✅ |

### 4.2 "图上说 A、代码里是 B"

1. **边界标签 `EntryAbility 进程`** → 代码里没有 `EntryAbility`，入口 Ability 是 `WordsAbility`（`wordsability/WordsAbility.ets:9`，`module.json5` `mainElement/service`）；同时应用还有 `WordsBackupAbility`（备份扩展）与 `WordsFormAbility`（卡片扩展）两个**能力进程**，图上只画了后者。
2. **`logic 层全是纯函数，输入 AppState，输出新状态`** → 不成立。`tallyAttempt` 直接 `state.dayScores.push(row)`（`logic/Score.ets:226-252`），`settleAndGraduate` 就地改写（`logic/Scheduler.ets:1198-1222`），模块级还有可变缓存（`logic/DictionaryIndex.ets:63-66`、`logic/WordForms.ets:134`）。准确表述是"**无 I/O 副作用的就地改写函数 + 少量记忆化缓存**"。
3. **卡片"无路由模块、无第三方状态库，Index 自己管路由栈"** → 后半句对，前半句错：有专职路由策略模块 `logic/NavState.ets`（158 行，9 种 `BackKind`），`Index` 只执行命令。
4. **卡片"视图只读 store.state，写操作一律走 action"** → 不成立。视图确实不碰集合字段，但 `settings()` 返回活引用（`AppStore.ets:493-495`），`SettingsView` 就地改写 `state.settings`（`SettingsView.ets:155-158` 等 5 处），已越过 action 边界；同时视图**直接调用系统服务并编排业务**（`CardView.ets:148,208`、`PracticeView.ets:194`、`DictionaryView.ets:476`），这层职责图上完全没有节点体现。
5. **视图注记"写操作一律经 AppStore 落到关系库"** → 不成立：备份/CSV 走 `FileService` 写**用户选定的外部文件**（`Index.ets:893`、`DictionaryView.ets:476`），桌面卡片走 `CardService` 写**私有 JSON 快照**（`cardStore.publishCard` → `CardService.writeActiveSnapshot`，`WordsFormAbility.ets:15` 读回），这些都不经过关系库。
6. **`rawfile → store` 边标签"启动重建内置词典"** → 只覆盖了一半：启动时确实重建 `pep_dictionary.json`（`AppStore.ets:159-167`），但另有 10 个分级词库包 `library_01..10.json` + `library_packs.json` 是**按需**读的（`data/store/LibraryStore.ets:98-120`），图上没有这条边。

### 4.3 代码里重要、图上没有的结构

- **`service/` 层整体缺失**：`TtsService / PhonemeAudio / LookupService / ReminderService / FileService / CardService` 六个服务在图上被压成 4 个外框，`FileService`（文件选择器 + 文本/CSV/备份读写）完全没有节点。
- **`WordsBackupAbility`**（系统备份扩展，`wordsbackupability/WordsBackupAbility.ets:6`）缺失。
- **字母维度**：`ItemKind.LETTER` + `data/AlphabetData.ets` + `data/PhonemeData` 的 48 音标，构成"音标卡 + 字母卡"两条阅读路径；图上 UI 节点未提。
- **289 张简笔画** `rawfile/wordart/*.png`（`common/WordArt.ets`）是体积与加载路径的一部分，图上无。
- **`logic/NavState`** 作为路由策略模块缺失（见 4.2-3）。
- **`common/` 横切层**（`Ui/Palette/I18n/AudioLock/AudioState/DeadlineQueue/ErrorReporter/TappableText`）未体现；其中 `AudioState` 用 `AppStorage` 做全局音频互斥，是跨视图的隐式耦合点。

### 4.4 边方向抽查

| 边 | 判定 |
|---|---|
| `ui → store`（读 state · 调 action） | ✅ 方向正确（`Index.ets:1064-1088` 等全部 props 装配） |
| `store → db`（行级增量落盘） | ✅ `AppStore.persistenceStore → AppDatabase.sync`（`PersistenceStore.ets:176-177`） |
| `store → logic`（排程/结算） | ✅ `AppStore` 直接 import `logic/Scheduler`（`AppStore.ets:44-62`） |
| `ui → voice / lookup / reminder` | ✅ 但**漏了 `ui → service/FileService`** 与 `store → CardService`（图上画的是 `store → formcard` 直连，实际是经文件快照解耦，属"画得比实际更紧"） |
| `rawfile → store` | ⚠️ 方向对、覆盖不全（见 4.2-6） |
| 缺失的反向边 | **`service/ReminderService → AppStore`**（`ReminderService.ets:2`）是图上唯一未画的方向性依赖 |

---

## 5. 值得保留的设计

1. **`DictionaryIndex` 的共享索引 + 失效策略**（`logic/DictionaryIndex.ets:63-79`）：按"数组引用 + 长度"自动失效，配合 `markDictionaryIndexDirty()` 处理原地改写。这是本项目里最干净的一处性能设计，`findEntry` 才敢被 10 个视图高频调用。
2. **`RowShape` / `TableDdl` 同源 + `RowConsistency` 测试**（`data/RowShape.ets:3-5` 的注释、`Words/src/test/RowConsistency.test.ets`）：把"行形状 / 列清单 / DDL 列数"三者用测试钉死，是防止增量落盘静默写坏数据的正确姿势——问题只是覆盖面还不够（P2-6），思路值得扩到全部 19 张表。
3. **行级 diff + 单事务 + 失败清快照 + 文件降级**（`AppDatabase.ets:594-657`、`PersistenceStore.ets:144-218`）：三重兜底，且"写库前取脏域副本、写库期间的新改动留在原对象"（`PersistenceStore.ets:154-156`）避免了并发覆盖。这是本项目数据不丢的根本原因，P0-1 的改造必须在这个框架内做，不要重写。
4. **在线查词的安全边界**（`service/LookupService.ets:5-41`）：https + 域名白名单校验在 `logic/DictionaryLookup`、`maxRedirects: 0` 防 302 越权、512KB 上限、`finally` 里 `destroy()`。这类"看起来是小事"的边界做得比多数商用代码严谨。
5. **桌面卡片经文件快照解耦**（`data/store/CardStore.ets:29-57` + `service/CardService` + `WordsFormAbility.ets:15`）：卡片扩展进程只读 JSON 快照，不共享 `AppState`，避免了两套进程同时写同一个状态；同时 `cardConfigChanged()`（`CardStore.ets:89-103`）只在影响卡片的设置变化时推送，省电。

---

## 6. 建议的下一步（按优先级）

1. **先修 P0-1**：删掉 `flushState` 里的无条件置脏，改成真正按脏域签名，`meta` 与业务表分离；改完用一次答题流程做 Profiler 对比。
2. **补 P1-2 的破口**：给 `TodayView` 加 `onChange` 通道止血，再排期把 `revision` 整体迁到 `AppStorage` 计数（照抄 `cardRouteSeq` 的成功模式）。
3. **修 P1-4**：`chart` 路由与 `ChartView` 二选一落地，顺手把 `ROUTE` 常量表建起来（P2-5），避免下一次漂移。
4. **给 P1-3 加可见性门控 + `libraryOrderOf` 缓存**，让记录页只在被看见时计算。
5. **补 P2-6 的行形状护栏到剩余 11 张表**，这是成本最低、收益最久的一项；之后再做 P1-1 / P1-5 的组件拆分。
