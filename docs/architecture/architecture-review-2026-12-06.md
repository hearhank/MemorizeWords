# Memorize 项目架构审核报告

日期：2026-12-06
审核角色：架构师 / HarmonyOS 应用开发
审核范围：`Words/src/main/ets` 全部 124 个 `.ets` 文件（38,491 行）、`docs/` 下现行文档与 ADR、工程配置、单元测试产物、当前工作区 Git 状态。

**一句话结论：核心数据层与领域排程的设计质量明显高于平均个人项目，613 条单测全部通过；主要风险不在算法，而在「超大模块 + 手写视图刷新 + 启动期主线程重活」，以及文档长期落后于代码和上架合规缺口。**

---

## 1. 项目画像

| 指标 | 实测值 | 说明 |
|---|---|---|
| ETS 文件 / 行数 | 124 / 38,491 | 不含测试与构建产物 |
| 分层文件数 | logic 35、view 32、data 16（含 store 9）、service 13、common 9、pages 2、model 1 | `widget/pages` 另有 4 个卡片 |
| 最大文件 | `AppDatabase` 2287 行、`SettingsView` 2257、`LearningStore` 2007、`PracticeView` 1788、`Scheduler` 1636 | 5 个文件超过 1600 行 |
| 数据库 | SQLite/RDB，19 张表 | `AppDatabase.ets:102-106` |
| 内置词典 | 7,892 条 / 4.11 MB | `rawfile/pep_dictionary.json`，实测条目数 7892 |
| 随包资源 | 9.21 MB / 515 个文件 | 词典 4.11MB + 289 张简笔画 + 48 段音标录音等 |
| 单元测试 | 613 条，最近一次 `Failure: 0, Error: 0` | `Words/.test/.../test_result.txt` |
| 状态装饰器 | `@State` 266、`@Prop` 41、`@Link` 0、`@Observed/@Trace` 0 | 全量手写本地状态 |
| 列表渲染 | `ForEach` 74、`LazyForEach` 0 | 无懒加载 |
| 无障碍属性 | 0 | 未接入 accessibility API |
| 并发能力 | `taskpool` / `worker` 0 处 | 无后台线程 |
| 导航 | `Navigation` / `NavDestination` 0 处 | 单入口字符串路由 |
| 当前版本 | 0.1.4 / versionCode 1004 | `AppScope/app.json5` |

---

## 2. 架构评估

### 2.1 分层与依赖（良好）

```
WordsAbility
  └─ pages/Index（单入口 + NavState 字符串路由）
       └─ data/AppStore（单例门面，实现 StoreHost）
            ├─ data/store/*（9 个域 Store）
            │    ├─ logic/*（纯逻辑）
            │    └─ data/AppDatabase（RDB 行级增量）
            └─ model / data 表结构 / 随包数据
```

- `logic/` 未 import `data/store`、`service`、`view`、`pages`（全量检索 0 命中），依赖方向基本单向。
- 领域 Store 按业务拆分（学习、词库、词典、用户、消息、卡片、备份、持久化），比单一大 Store 明显更易维护。
- `Index` 只做路由装配与副作用执行，返回键规则下沉到 `logic/NavState`（`Index.ets:136-200`），方向正确。

**评价：B+。** 分层成立，但 `Index` 与 `IndexActions` 仍承担较多业务编排，且单入口字符串路由是自研状态机，未使用系统 `Navigation`，长期会限制转场动效与深链能力。

### 2.2 数据层（优秀）

`PersistenceStore` 的设计成熟度较高：

- 400ms 合并写 + 关键节点 `persist()` 强制落盘（`PersistenceStore.ets:85-129`）。
- 脏域快照 + 行级 diff + 单事务提交 + 失败回滚 + 指数退避 + 连续失败降级 JSON（`:191-260`）。
- 启动时比较 JSON 与数据库时间戳，决定覆盖或丢弃（`:296-319`），避免“旧库覆盖新数据”。
- SQLite 失败后仍可用，降级路径有明确注释与错误上报。
- 保留策略完整：`day_score` 180 天、`round_log` 每人 200 轮、消息 500 条上限。

**评价：A-。** 主要遗留是“迁移不靠版本号、靠每次 open 幂等补列/重建表”，以及降级模式下同步全量写 JSON。

### 2.3 领域逻辑层（良好，但存在死链路）

- 学习闭环清晰：建池 → 抽卡 → 冻结题型 → 作答计分 → 日终结算 → 毕业 → 抽查/降级 → 巩固链。
- 纯逻辑模块（Score、Graduation、RoundPlanner、Consolidation、TodayPool 等）被单测覆盖，613 条用例是可观的资产。
- 但 `Scheduler.ets` 导出 54 个函数，混合“日设置解析、题型可用性、出题工厂、轮次闸门、词形回退”等职责，是典型的 God Module。
- `LearningStore` 2007 行，承担学习状态机、快照恢复、计分、结算、巩固链落地、消息写入，变更半径过大。

**评价：B。** 算法表达清楚、注释质量高，但模块边界随功能增长已明显失控。

### 2.4 视图层（主要短板）

- 刷新模型是“全局 `stateRev` 计数 + 每个视图 `@StorageProp('stateRev')` + 把数据抄进本地 `@State`”。没有 `@Observed/@Link`，也没有细粒度可观察对象。
- 语言切换、切换用户时靠 `pageGen += 1` / `todayKey += 1` 强制整页重建（`Index.ets:105-118, 304-321`）。这能修好“不刷新”，但代价是整树重绘，且新增页面若忘记订阅就再次出现同类问题。
- `SettingsView` 2257 行，内含大量 `@State` 镜像与二级分区逻辑；`PracticeView` 1788 行，卡片、弹层、录音、跟读、结算混在一个组件。
- 列表全部 `ForEach`，无 `LazyForEach`；目前靠词典分页 50、轮次 200、消息 500 兜底，短期可接受，但记录页与词典页仍有优化空间。

**评价：C+。** 交互细节（固定占位防跳动、音频锁、深浅色、手势返回）做得认真，但组件粒度与刷新机制已成为可维护性瓶颈。

### 2.5 平台服务层（良好）

- 音频：`AudioLock` 按 owner 持有，`TtsService` / `PhonemeAudio` / `WordAudioPlayer` 都有超时与失败释放路径（`common/AudioLock.ets:2-33`、`service/PhonemeAudio.ets:12-62`、`service/WordAudioPlayer.ets:56-66`），已针对“永久置灰”历史问题加了兜底。
- 提醒：新提醒发布成功后才取消旧提醒，配额满时只清理无引用提醒（`service/ReminderService.ets:98-141`），思路正确。
- 桌面卡片：`WordsFormAbility` + 独立快照文件 + `CardService`，与主存档解耦，方向正确。
- 在线查词：仅 https、响应体 512KB 上限、不跟随重定向（`service/LookupService.ets`），安全边界清楚。

**评价：B+。** 平台能力使用到位，剩余风险集中在权限合规与系统配额差异。

---

## 3. 问题清单

### P0 · 上架阻塞（必须在上架前解决）

| 编号 | 问题 | 证据 | 影响 |
|---|---|---|---|
| P0-1 | 应用内没有隐私政策页面与首启同意流程 | 全量检索 `privacy` / `隐私政策` / `consent` 均 0 命中；`docs/release-process.md:77` 自述为阻塞项 | 已声明 `INTERNET`、`MICROPHONE`、提醒权限，审核大概率驳回 |
| P0-2 | 发布信息失真 | 实际 `0.1.4 / 1004`（`AppScope/app.json5`），`docs/release-process.md:14,50` 仍写 `0.1.3 / 1003`；权限表只列 2 项，缺 `MICROPHONE` | 发布核对、权限说明、隐私披露都会按旧信息填写 |

### P1 · 架构与性能

| 编号 | 问题 | 证据 | 影响 |
|---|---|---|---|
| P1-1 | 5 个超大模块（1600–2300 行） | `AppDatabase:2287`、`SettingsView:2257`、`LearningStore:2007`、`PracticeView:1788`、`Scheduler:1636`；`Scheduler` 导出 54 个函数 | 变更半径大、评审困难、视图层零测试 |
| P1-2 | 视图刷新依赖人工纪律 | 0 个 `@Observed/@Link`；266 个 `@State`；`pageGen`/`todayKey` 整页重建（`Index.ets:105-118, 304-321`） | 历史上多次出现“操作后界面不刷新”，新增页面容易复发 |
| P1-3 | 启动期主线程解析 4.11MB 词典 | `DictionaryStore.readBundled` 使用 `getRawFileContentSync` + `JSON.parse`（`DictionaryStore.ets:53-81`），由 `AppStore.init` 直接调用（`AppStore.ets:180`）；全仓 `taskpool/worker` 0 处 | 冷启动卡顿，低端机有 ANR 风险 |
| P1-4 | i18n 是调用点内联双语字符串 | `common/I18n.ets:8-16`；`SettingsView` 内 209 处 `this.t(en, zh)` | 无法用系统资源做翻译校验/外包，文案一致性靠人工，视图文件被文案撑大 |
| P1-5 | 数据库迁移无版本驱动 | `DB_VERSION = 11` 仅作标记（`AppDatabase.ets:29-31`），每次 open 靠补列/重建；`RowShape` 列清单需与 DDL 手工三方同步 | 长期 schema 演进缺少可审计、可回滚的顺序迁移 |
| P1-6 | 架构文档与代码规模脱节 | `docs/architecture/README.md:33-37` 声称 2026-11-30 全部 9/9 校验通过；实际 logic 35 / view 32 / store 9、19 表、7892 词；架构图 JSON/HTML 未重生成 | 新成员会按错误模块数/词库规模理解系统 |

### P2 · 一致性与工程质量

| 编号 | 问题 | 证据 | 影响 |
|---|---|---|---|
| P2-1 | 补考（Recheck）整条链路已是死代码，但文档仍当作现行功能 | 全仓没有任何 `pendingRecheck = 1` 的写入；启动时反而清零（`StateNormalize.ets:327-330`）；`spotBacklog` 恒返回 0 并注释“补考机制已取消”（`Graduation.ets:362-365`）；但 `RoundPlanner.ets:319-323` 仍优先收集补考词，`applyRecheckResult` / `recheckTypeOf` 仍被调用；`docs/CONTEXT.md:72-75` 仍定义 Recheck | 读者误判行为；若未来恢复补考，缺少置位入口 |
| P2-2 | 死常量 / 死列 | `NEARING_SCORE`（`Score.ets:151`）、`isTypeEnabled`（`:286`）、`ROUNDS_PER_WORD_PER_DAY`（`:606`）、`pause_new_ratio` 列（`RowShape.ets:25-26`、`TableDdl.ets:5`） | 维护噪音，增加误改概率 |
| P2-3 | 持久化事务读取的是活引用 | `flushState` 取脏域副本后把 `this.host.state` 引用交给异步事务（`PersistenceStore.ets:214-219`），事务 `await` 期间状态仍可变 | 单次事务可能写入混合版本；虽有补写收敛，仍建议按表冻结 |
| P2-4 | 降级模式同步全量写 JSON | `flushStateFile` 用 `fs.writeSync` 写整份状态（`PersistenceStore.ets:263-293`） | 数据库故障时每次保存都可能卡 UI，恰是用户最脆弱的时候 |
| P2-5 | 列表无懒加载 | 74 个 `ForEach`、0 个 `LazyForEach` | 数据量增长后首帧与滚动成本线性上升 |
| P2-6 | 无障碍零覆盖 | 全仓 0 个 `accessibilityText/Description/Level`；`docs/TODO.md:248` 仍为未完成项 | 系统字体/读屏用户无法完整使用 |
| P2-7 | 缺少 CI 门禁 | 只有本地 `scripts/run-tests.ps1`；无自动构建、静态检查、回归流水线 | 613 条测试的价值依赖开发者自觉执行 |

---

## 4. 文档审核

### 4.1 已经做得好的部分

- `docs/architecture/implementation-reference.md` 是少见的“从代码反推”文档，分层、模块职责、算法要点、关键接口与当前代码基本一致（logic 35 个文件、19 表、7892 词均正确）。
- `docs/adr/0010-score-based-graduation.md` 把分数制毕业与两级降级讲清楚，并明确替代旧 ADR 的哪些章节；`adr/0005` 也已加默认值注记（`0005:23`）。
- `docs/old/README.md` 对归档文档给出了理由，历史资料没有污染现行口径。

### 4.2 仍需修正的漂移

| 文档 | 文档说法 | 代码/实际 | 处理建议 |
|---|---|---|---|
| `docs/architecture/README.md:33-37` | 2026-11-30 四张图 9/9 校验通过 | 模块数、词库规模、表数均已变化 | 重新生成 JSON/HTML，或标注“截至 2026-11-30，仅示意” |
| `docs/architecture/doc-code-alignment-report.md:51` | 内置词典 3726 条 | 7,892 条 / 4.11 MB | 该报告本身已过时，建议归档或补“已被 2026-12-06 报告取代” |
| `docs/TODO.md:113,134` | 552 条单测 | 613 条（最近一次全通过） | 更新数字 |
| `docs/TODO.md:266` | 内置词库 3726 条 | 同文件 `:24` 已写 7892 条 | 修正“已知限制”段，消除自相矛盾 |
| `docs/CONTEXT.md:72-75` | Recheck 是现行机制 | 代码已无置位入口 | 删除术语或明确标注“已取消” |
| `docs/CONTEXT.md:14,106` | 例句 MVP 不展示；内置词库以 PEP 3–6 为基线 | 例句已可编辑展示；词库已换 ECDICT 考纲 7892 条 | 改写“内容与词库”两段 |
| `docs/release-process.md:14,50,64-69` | 0.1.3 / 1003；权限仅 2 项 | 0.1.4 / 1004；另有 `MICROPHONE` | 上架前必须更新 |
| `docs/architecture/implementation-reference.md:53` | view 29 个 | 32 个 | 小修 |

---

## 5. HarmonyOS 专项风险

| 领域 | 现状 | 风险判断 |
|---|---|---|
| RDB / 事务 | 单事务 + 回滚 + 快照失效重写 | 设计正确；迁移版本治理是长期风险 |
| 主线程阻塞 | 启动同步解析 4.11MB；无 taskpool | **中高风险**，建议至少把词典解析移出首屏关键路径 |
| 状态管理 | `AppStorage` + `stateRev` + 本地 `@State` | 可用但粗糙；ArkUI 推荐细粒度可观察数据 |
| 页面路由 | 自研字符串路由 + 手动栈，`onBackPress` 集中处理 | 返回语义可控；但无系统转场、无标准深链 |
| 权限与隐私 | `INTERNET` / `MICROPHONE` / `PUBLISH_AGENT_REMINDER` 已声明；无隐私页面 | **上架阻塞** |
| 提醒 | `reminderAgentManager`，配额满时清理无引用提醒 | 逻辑成熟；仍需真机覆盖系统配额差异 |
| 桌面卡片 | FormExtensionAbility + 独立快照 JSON | 解耦良好；注意快照与主存档的版本兼容 |
| 音频 | TTS 单例 + 音频锁 + 超时释放 | 历史问题已修；仍建议补一条“引擎重建失败”真机回归 |
| 构建与签名 | Debug 证书；无混淆配置 | 上架前必须换发布证书 |
| 测试 | 613 条本地单测全通过；无 CI | 资产好，缺流水线保护 |

---

## 6. 改进路线（按“价值 ÷ 成本”排序）

### 立即（上架前，成本低、收益高）

1. 补隐私政策页面、首启同意流程、设置页常驻入口，并在 AGC 逐项填写三项权限用途。
2. 替换发布证书/Profile，更新 `versionName/versionCode`，同步修正 `release-process.md`。
3. 重新生成或明确标注 `docs/architecture/*.json|html`，修正 TODO 与 CONTEXT 的过时数字/术语。

### 近期（1–2 个迭代，优先做“拆”和“减负”）

4. **拆 `SettingsView`**：按已有一级分区拆成子组件，先搬纯展示块，不改行为；这是收益最高、风险最低的一刀。
5. **拆 `Scheduler`**：至少分为 `DaySettings`、`QuizFactory`、`RoundGate` 三个文件，保留现有导出名做薄转发，避免调用点大改。
6. **拆 `LearningStore`**：把“快照恢复”“巩固链落地”“计分结算”抽成协作类，状态机保留在主类。
7. **启动提速**：词典 JSON 解析移入 `taskpool`，或首屏只加载当前词库引用到的词条，其余按需合并。
8. **清理补考死链路与死常量**：删除或明确标注，同时修正 CONTEXT 的 Recheck 定义。

### 中期（结构性改造）

9. 引入 `user_version` + 顺序迁移脚本，替代“每次 open 幂等补列”；保留现有幂等逻辑作为兜底。
10. 视图状态从“全局 revision + 整页重建”迁移到细粒度可观察数据（`@ObservedV2/@Trace` 或领域 Store 暴露只读快照），优先改 `TodayView`、`RecordsView`、`DictionaryView`。
11. 长列表改 `LazyForEach`；补无障碍描述；把 `run-tests.ps1` 接入 CI，增加构建 + 静态检查门禁。
12. 持久化降级路径改异步写，并对事务入参做行级冻结，消除混合版本窗口。

---

## 7. 结论

- **可以继续在这个架构上迭代**：分层、数据持久化、领域逻辑和测试基础都足以支撑后续功能。
- **真正需要优先处理的不是算法，而是三件事**：上架合规、超大模块拆分、启动期主线程重活。
- **文档需要一次集中对账**：现行 `implementation-reference.md` 基本可信，但架构图、TODO、CONTEXT、release-process 已经落后于代码，容易让后续开发按错误前提做决策。

建议把本报告与 `docs/architecture/doc-code-alignment-report.md` 的关系写清楚：后者作为 2026-12-05 的快照保留，本报告作为 2026-12-06 的现行结论。
