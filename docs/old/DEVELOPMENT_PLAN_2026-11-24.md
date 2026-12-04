# Memorize 开发计划（基于 2026-11-24 评审问题清单）

- 依据：[PROJECT_REVIEW_2026-11-24.md](PROJECT_REVIEW_2026-11-24.md)（Blocker 3 / Major 5 / Minor 9 / Suggestion 4）
- 目标：先消除"丢数据 + 界面卡死"两类上线风险，再改善词典性能，最后做体验与工程化清理
- 工作量标记：**S**（单文件小改）/ **M**（跨 2–3 文件，需补测试）/ **L**（涉及数据结构或架构调整，需回归面较大）

---

## 1. 里程碑划分

| 里程碑 | 主题 | 包含任务 | 退出标准 |
|---|---|---|---|
| M1 稳定性（对应 P0） | 音频不再卡死、数据不再丢 | D1、D2、D3 | 评审 B1–B3、M1、M2、M5 全部关闭；数据层往返/回滚用例通过 |
| M2 性能（对应 P1） | 词典与启动提速 | D4、D5、D6、D7、D8 | 1 万词条输入延迟 < 50 ms；词条规范页首帧无长卡顿；冷启动有前后对比数据 |
| M3 体验与工程化（对应 P2） | i18n、安全、可维护性 | D9、D10、D11、D12、D13 | 中文界面零英文残留；非法查词 URL 被拒绝；异常可在消息中心定位 |
| M4 回归与发布 | 全量手工回归 + 构建 | D14 | 回归清单全绿，`assembleHap` 无新增警告 |

依赖关系：`D3 → D2 → D4`（测试先于持久化改造，索引在数据层稳定后接入）；`D1` 独立可先开工；`D7` 涉及表结构，必须排在 M1 之后。

---

## 2. 任务拆分

### M1 稳定性

#### D1 音频播放状态机重构（S/M，关闭 B1、M2，含 M5 的状态部分）

拆成三个可独立提交的子任务，按序执行：

| 子任务 | 内容 | 改动文件 | 验收 |
|---|---|---|---|
| D1.1 | `audioBusy` 由布尔改为**持有者计数**：`markAudioBusy(owner: string, busy: boolean)`，内部 `Set<string>`，对外仍暴露 `audioBusy` 布尔（`AppStorage` 键不变，消费者零改动） | `common/AudioState.ets`；调用方 `service/TtsService.ets`、`service/PhonemeAudio.ets` | 新增单测：TTS + 音标同时持有时，先结束一方不清锁；两方都结束才解除 |
| D1.2a | TTS 按请求 token 持锁：每次 `speak()` 生成 token 持有 `audioBusy`，`onComplete/onStop/onError` 只释放对应 token；**不引入 watchdog** | `service/TtsService.ets`、`common/AudioState.ets` | 连续点两句，先完成的一句不会解除后一句的锁 |
| D1.2b | TTS 队列感知 watchdog：deadline = 前方在播/排队请求估算之和 + 自身估算 + 余量；创建/提交超时只释放自身 token，带代次保护 | `service/TtsService.ets` | 注入永不回调的假引擎，锁在兜底时间内自动复位，且长句在前时短句不会提前截断 |
| D1.3 | 音标播放兜底：`prepare/play` 的 catch 中调用 `releasePlayer`（当前只打日志）；`releasePlayer` 加幂等状态位；保存 `rawFd` 并在释放时成对调用 `closeRawFd`，修复 fd 泄漏 | `service/PhonemeAudio.ets:50-88` | 手工：飞行模式/资源缺失下连点喇叭，按钮不会永久置灰；连续播放 100 次 fd 数量不增长 |

> 回归面：所有带喇叭和"下一步"的页面（Study、Practice、Card、SoundPractice、Dictionary、WordLookupDialog）都要过一遍。

#### D2 持久化可靠性改造（L，关闭 B2、B3、M1）

按以下顺序做，每步单独提交、单独回归：

| 子任务 | 内容 | 改动文件 | 验收 |
|---|---|---|---|
| D2.1 | 脏标记时机修正：`flushState()` 不再提前 `dirty = emptyDirty()`；改为 `db.sync()` 成功后按域清脏；增加 `flushing` 标志，避免并发 flush 相互覆盖 | `data/AppStore.ets:665-690`、`data/AppDatabase.ets:252-299` | 单测：sync 抛错后脏标记仍在，下次 flush 能补齐 |
| D2.2 | 失败重试与降级：写库失败指数退避（400 ms → 3.2 s，最多 5 次）；超过则切文件存档 + `logMessage('error')` 提示一次；不再无限全表重扫 | `data/AppStore.ets:680-686` | 注入必然失败的事务，5 次后停止重试且用户可见 |
| D2.3 | 提供真实落盘 API：`async persist(): Promise<boolean>`（等待 `writeChain` 并返回结果）；关键节点改为 await——答题提交、`completeRound`、切换/删除用户、导入备份、词库增删改 | `data/AppStore.ets:607-645` 及各调用点 | 提交后立即杀进程，重启进度不丢（手工） |
| D2.4 | 降级会话恢复：读库失败关闭 DB 时写入 `pending-merge` 标记；下次启动若标记存在，比较 JSON 与 DB 的 `last_saved_at`，用较新一方 `importAll` 覆盖后再清标记 | `data/AppStore.ets:331-396`、`data/AppDatabase.ets:184-213` | 模拟读库抛错 → 建档案 → 重启，数据保留（可用故障注入单测） |

#### D3 持久化层可测化与用例（M，关闭 M7 的核心部分，前置 D2.1）

- 把 `syncDictionary` 的 diff 算法抽成纯函数：`diffEntries(previous: Map<string,string>, next: DictEntry[]): string[]`，`AppDatabase` 只负责执行 SQL。
- 新增 `AppDatabaseTest.ets`（或纯函数测试）：①状态 → 行 → 状态往返；②事务失败回滚；③旧 JSON 首次迁移幂等；④降级标记覆盖。
- 现状说明：`src/test` 现有 1285 行用例覆盖 `logic/`，本次新增后持久化层不再是零覆盖。
- 验收：本地按 DevEco 本地单测方式全部通过；若受设备限制，纯 diff 函数必须可在无设备环境验证。

---

### M2 性能

#### D4 词典索引与搜索防抖（M，关闭 M3）

| 子任务 | 内容 | 改动文件 |
|---|---|---|
| D4.1 | 新增 `DictionaryIndex`：`Map<normalizedWord, DictEntry>` + 首字母桶；在 `init`、词典导入、词条编辑后重建（带失效标记，避免每次查询重建） | 新增 `logic/DictionaryIndex.ets`，接入 `data/AppStore.ets` |
| D4.2 | `findEntry` 改走索引；`suggestedBase` 从逐条 `find` 改为常数次 Map 命中 | `logic/Scheduler.ets:213-216`、`view/DictionaryView.ets:327-354` |
| D4.3 | 搜索输入 200 ms 防抖；`spellingMatched()` 结果缓存，`suggestionWord()` 每次渲染只算一次 | `view/DictionaryView.ets:623-643` |

验收：1 万词条下连续输入 10 个字符无掉帧；搜索建议仍正确（用现有 `DictionaryLookup.test.ets` 数据回归）。

#### D5 缺口词条查询优化（S，关闭 M4）

- `missingWordsForAllLibraries()` / `missingWordsFor()` 复用 D4 索引，去掉 `findEntry` 线性扫描与 `some()` 去重。
- 验收：构造 500 词词库，`reloadSpec()` 耗时降到 50 ms 内（DevEco Profiler 打点）。

#### D6 启动与内存（M，关闭 M6、m3、S3）

- 合并完成后释放 `bundledDictionary`（`init` 末尾置空）；
- `syncDictionary` 改为"先收集差异、再 `batchInsert` 500 条一批"，替代逐行 `await insert`（[AppDatabase.ets#L415-L436](Words/src/main/ets/data/AppDatabase.ets#L415-L436)）；
- `flushNow()` 只在卡片相关数据（当前用户进度、设置、绑定）变化时执行 `publishCard()`，避免每次写盘都重建卡片快照（[AppStore.ets#L644](Words/src/main/ets/data/AppStore.ets#L644)）；
- 评估词典按单元/首字母分片，二次启动走 SQLite 缓存、不再解析 rawfile；
- 验收：冷启动耗时与内存峰值有 Profiler 前后对比；二次启动不再读 3 MB JSON；捆绑词典整体更新时写库不出现逐行等待。

#### D7 表结构与级联删除（M，关闭 m5）

- `SCHEMA` 增加 `CREATE INDEX idx_review_user ON review(user_id)`、`idx_unit_library ON unit(library_id)`；
- 表结构变更走 `store.version` 升级路径（先建新表 → 迁移 → 删旧表），并在 D3 覆盖升级用例；
- `syncUsers` 删除用户时显式清理 `library/unit/unit_word/pinned/review/day/cursor`，与 `deleteUserRows` 对齐。
- 验收：从当前版本升级不丢数据；删除用户后无残留行（可用 `SELECT count(*)` 断言）。

#### D8 提醒配置与失败可见（S，关闭 m2）

- 包名/ability 从 `context.applicationInfo.name` 与常量取，不再硬编码；
- `publishReminder` 失败写入消息中心（`logMessage('error', ...)`），不再静默。
- 验收：改包名后提醒仍能发布；关闭通知权限时用户能在消息中心看到原因。

---

### M3 体验与工程化

#### D9 i18n 清理（M，关闭 m1）

- 扫描并替换硬编码英文：`StudyView:389/459/478`、`PracticeView:636/658/755/805`、`CardView:243/425`、`SoundPracticeView:535/565/567`，以及 `Index.ets` 中 6 处 `toast('Add a user first')`、`'Failed to load local data'`。
- 加一个本地检查脚本/单测：中文分支为空或与英文相同即报错（放在 `src/test`）。
- 验收：切到中文，全部按钮/提示无英文残留。

#### D10 在线查词安全收口（S，关闭 M8）

- 仅允许 `https:`；域名白名单（有道 `dict.youdao.com` + 用户自建域名在设置页显式登记）；
- 响应体上限 512 KB（读流截断），超限返回失败提示；非法 URL 在设置页即时校验。
- 验收：配置 `http://` 或非白名单地址被拒绝并提示。

#### D11 代码清理（S，关闭 m4、m6、m7 说明项）

- 删除未被引用的 `view/WordsView.ets`；
- 移除 `PracticeView`/`StudyView` 中未使用的 `revision` 属性（或补 `@Watch` 并真正使用）；
- 为 `revision` / `mainKey` / `themeKey` 三个重建计数器补充注释，写清各自负责的重建范围；`switchUser` 时不再整体重建 `Tabs`，只重建依赖当前用户的子树（[Index.ets#L870-L875](Words/src/main/ets/pages/Index.ets#L870-L875)）；
- `Palette` 保持现状，但在 `Ui.ets` 注释说明"Dialog/Toast 不参与 themeKey 重建"的约束。
- 验收：构建无未使用告警，全文搜索无 `WordsView` 引用；切换用户无整页闪动。

#### D12 异常可观测性（S，关闭 S4、m9）

- 统一封装 `store.reportError(scope, code, message)`：写 24 小时消息中心（去重，避免刷屏），控制台只留 error 级；
- 先接入 `relationalStore`、`media`、`reminder` 三类异常。
- 验收：人为触发一次写库失败，消息中心出现一条可读提示。

#### D13 AppStore 渐进拆分（L，关闭 m8，排在最后）

- 分批抽取，每批一个独立提交、配套回归：
  1. `DictionaryRepository`（词典合并、编辑、CSV 导入导出）；
  2. `LearningSession`（study/quiz 会话状态，现有 `session/quiz` 字段）；
  3. `MessageCenter`（logMessage/syncNotices/pruneMessages）。
- 目标：`AppStore.ets` < 800 行，`state` 对外只读（`getState(): Readonly<AppState>`）。
- 验收：现有单测全绿 + 手工回归清单通过；不改变外部行为。

---

### M4 回归与发布

#### D14 回归清单与验证（S，持续）

每次提交前执行：

1. `assembleHap`（debug）构建通过，且不新增 ArkTS 警告；
2. `src/test` 单测全绿（含新增数据层用例）；
3. 手工回归：
   - 朗读中切卡/下一步被正确禁用，读完后自动恢复；
   - 音标连点 10 次、飞行模式下点喇叭；
   - 练习答错重试、弱项学习退出、设置二级页返回；
   - 词条规范大列表滚动 + 搜索；
   - 备份导出 → 清数据 → 导入 → 重启；
   - 删除用户/词库后重启无残留；
   - 系统提醒开关切换后下次提醒时间正确。
4. 关键路径验证"提交后立即杀进程，重启进度不丢"（D2.3 验收）。

---

## 3. 任务总表

| 任务 | 里程碑 | 对应问题 | 工作量 | 依赖 | 主要文件 |
|---|---|---|---|---|---|
| D1 音频状态机 | M1 | B1、M2、M5 | M | — | AudioState、TtsService、PhonemeAudio |
| D2 持久化可靠性 | M1 | B2、B3、M1 | L | — | AppStore、AppDatabase |
| D3 数据层测试 | M1 | M7 | M | D2.1 | AppDatabase、新增测试 |
| D4 词典索引/防抖 | M2 | M3 | M | D3 | 新增 DictionaryIndex、Scheduler、DictionaryView |
| D5 缺口词条查询 | M2 | M4 | S | D4 | AppStore |
| D6 启动与内存 | M2 | M6、m3、S3 | M | D4 | AppStore、AppDatabase、resources |
| D7 表结构与级联 | M2 | m5 | M | D2、D3 | AppDatabase |
| D8 提醒配置 | M2 | m2 | S | — | ReminderService |
| D9 i18n 清理 | M3 | m1 | M | — | 5 个 View、Index |
| D10 查词安全 | M3 | M8 | S | — | LookupService、DictionaryLookup、SettingsView |
| D11 代码清理 | M3 | m4、m6、m7 | S | — | WordsView、PracticeView、StudyView、Index、Ui |
| D12 异常可观测 | M3 | S4、m9 | S | D2.2 | AppStore、各 service |
| D13 AppStore 拆分 | M3 | m8 | L | D2、D4 | AppStore 及新增仓库 |
| D14 回归与构建 | M4 | — | S | 全部 | — |

---

## 4. 建议的开工顺序（首批 5 个）

1. **D1.1 + D1.3**：音频持有者计数与音标兜底——改动面小、直接消除"按钮永久灰色"。
2. **D1.2a + D1.2b**：TTS 按请求 token 持锁，再做队列感知 watchdog，补齐 D1。
3. **D2.1 + D2.2**：脏标记时机与重试上限，先止血再优化。
4. **D2.3**：`persist()` 真实落盘并替换关键路径。
5. **D2.4 + D3**：降级恢复与数据层用例，收口 M1。

每完成一个子任务：构建 → 单测 → 手工回归对应页面 → 提交（提交信息带任务号，如 `fix(audio): D1.1 音频锁改为持有者计数`）。

---

## 5. 风险与对策

| 风险 | 影响 | 对策 |
|---|---|---|
| 音频改造影响所有播放按钮 | 回归面大，易引入新卡死 | 先加单测覆盖计数逻辑，再逐页手工回归；保留 `audioBusy` 键名，消费者不改 |
| 表结构升级失败 | 老用户数据丢失 | 升级前自动导出一次备份；迁移在事务内执行；D3 用例覆盖"旧版本库 → 新版本" |
| 写盘 API 改造触碰大量调用点 | 遗漏关键路径 | 先新增 `persist()`，再逐个替换并加注释；用搜索清单核对所有 `await this.save()` |
| `AppStore` 拆分引入行为变化 | 隐性回归 | 放最后、按仓库分批，每批单测 + 手工回归，不追求一次到位 |
| 无设备环境 | 单测/真机验证受限 | 优先把 diff 逻辑抽为纯函数；音频用可注入的假引擎做本地验证 |

---

## 6. 完成定义（DoD）

任一任务视为完成需同时满足：

1. 代码已实现，且未引入新的 ArkTS 警告；
2. 对应验收标准有可复现的验证记录（单测或手工步骤）；
3. 评审报告中对应问题编号标记为已关闭，并在报告末尾追加一行变更说明；
4. 提交信息包含任务号与问题编号，便于回溯。
