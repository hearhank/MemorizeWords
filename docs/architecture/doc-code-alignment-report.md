# 文档与代码一致性核查报告

日期：2026-12-05

> 注：本报告为 2026-12-05 快照，部分数字（词库规模、测试数等）与结论已被 `architecture-review-2026-12-06.md` 更新；补考机制已恢复为现行功能，以最新报告与代码为准。
方法：两个只读子 agent 分头调研 —— 一个通读 `docs/` 全部 md，一个通读 `Words/src/main/ets`（model / logic / data 精读，view 只看职责）。本报告是两边对照后的结论。

**一句话结论：代码在毕业模型、抽卡、题型这几个核心算法上已经迭代了两到三代，文档链跟丢了。归档与三处口径修正已完成，剩余冲突集中在架构图资产和一条真实的持久化缺陷上。**

---

## 1. 架构对照

| 事实 | 文档说法 | 代码实际 | 判断 |
|---|---|---|---|
| 分层 | `pages/Index → view → data/AppStore → logic/model`（`doc-code` 前的评审快照） | 同左；`AppStore` 实现 `StoreHost`，下挂 9 个域 Store | 一致 |
| 逻辑模块数 | 23（`docs/old/architecture-data-layer-review-2026-11-28.md`）→ 29（`docs/architecture/memorize-architecture.json`） | **33** 个 `.ets` | 文档落后 |
| 表数量 | 18（旧）→ 19（图 JSON 已改） | **19** | 图已对，旧文已归档 |
| `Index.ets` 行数 | 816 / 1457 / 1472 / 1385 四种 | 以文件为准 | 各文档引用不同快照 |
| `logic` 是否纯函数 | 「全是纯函数」，同一篇又自我否定 | 部分是就地改写（`tallyAttempt`、`settleAndGraduate`） | 表述不准 |
| 事实来源指向 | `docs/architecture/README.md` 指向 `logic/Queue.ets` | 该文件已不存在，拆成 `RoundPlanner.ets` + `QuizQueue.ets` | **已修** |

## 2. 模块对照

模块划分本身没有分歧（词典 / 词库 / 学习轮 / 练习 / 巩固 / 音标 / 记录 / 设置 / 备份 / 小组件十块），分歧全在**每块的具体规则**，见 §3。

现行模块职责与文件对应关系已落到 `docs/architecture/implementation-reference.md` §2。

## 3. 核心算法对照（冲突重灾区）

| 主题 | 文档说 | 代码实际 | 严重度 |
|---|---|---|---|
| **毕业判定** | 五题型各通过 + `pass_days ≥ 3` + 当天净胜（`CONTEXT.md` 旧版、`adr/0005`、`adr/0006`、`adr/0007`） | **分数制**：选择 ±40、拼写 ±60，夹 [−100,100]，`≥100` 毕业 | **P0** |
| 毕业的兜底 | 无 | 全部已启用题型都 N/A 时也毕业 | P2 |
| 降级 | 补考再错 / 5 天没成功 / 15 天未毕业，清空题型通过**与学习天数** | 分两种：①毕业词跌到 −100 → **归零** + `graduateCount−1`，减到 0 退回旧词；②断档 5 天/15 天归零重学 | **P0** |
| 「将毕业」 | 进度 > 90%（`adr/0006`） | 只有常量 `NEARING_SCORE = 60`，**全仓零引用**；首页并无此提示 | P1 |
| 每日轮次默认 | 3 轮（`adr/0005`）；10 轮（`daily-learning-plan`，已归档）；2–6 可调 | **10**（`wordsPerSession 12` × `maxSessionsPerDay 10`） | P1 |
| 学习池容量 | 120 = 12 × 10，词与音标共用（`adr/0007`） | 同左 | 一致 |
| 池填充顺序 | `adr/0007` 7 行池内顺序 | 新词名额 → 补考 → 到期抽查 → 未毕业旧词按难度 → 超名额继续引新词 | 文档偏旧 |
| 抽卡顺序 | 四代写法并存（0005 五段 / 0006 十段 / 0007 七段 / daily-plan 另一版） | 补考 → 第一轮新词 → 抽查 0~2 → 负分 0~2 → 按当日练次升序 → 毕业词补位 → 同轮重复兜底 | P1 |
| 抽查 | 毕业满 7 天、间隔 7 天、单轮 ≤2、额度按比例 | 一致；但 `spotBacklog()` 恒返回 0，`pendingRecheck` 仍活跃 | P2 |
| 题型降级 | **无任何文档** | 只在「已启用题型」内降级；全都凑不出 → `unavailable` 说明卡，不计分不计练次 | P1 |
| 题型均衡 | **无任何文档** | 按当日题型练次升序、同次数随机，一轮内本地递增 | P1 |
| 首页三档 | 「待学习 / 待复习 / 薄弱项」（`TODO.md`） | 按**当天池子**统计，**含池内音标**；池未建时退回已引入词口径 | P2 |
| 进度四档 | 「池内未引入的词进度 0%」（`TODO.md`） | 一致，且含音标 | P2 |
| 巩固范围 | 抽样 6 / 整轮全量 / 不过期 / 跨日作废，四种说法 | `full` 整轮全量、`sample` 按 `consolidationSize`；提示不因时间过期 | P2 |
| 音标计划 | 每日均摊 / 每天固定集合 / 每轮随机，三种说法 | 每天 3 个集合，每轮 0~1（前三轮保底），同一音标每天 ≤2 轮 | P1 |

## 4. 数据与接口对照

| 事实 | 文档说 | 代码实际 | 严重度 |
|---|---|---|---|
| 内置词典规模 | 10000 条 / 3.06 MB（`TODO.md` 旧版、`release-process.md`、架构图 JSON）；5665 条（`TODO.md` 旧版） | **3726 条 / 2.03 MB** | **已修**（TODO、release-process）；架构图仍写 10000 |
| 分级词库 | `library_01..10.json`、`level-04..10` 优先级（`adr/0008`） | 只有 `library_01/02.json` + `library_packs.json` | P1 |
| `ipa_word_index.json` | 记作「已生成的音标反查索引」 | **代码零引用**，纯资产 | P1 |
| `DB_VERSION` | 4 / 5 / 7 / 9 各处 | **11** | P2 |
| `dict_entry` 表名 | 部分文档仍写 `dict_entry` | 已改名 `user_word` | **已修**（TODO） |
| 测试数量 | 84 → 157 → 312/322 → 430 | **552** | **已修**（TODO） |
| 音标录音数 | 44（评审） / 48（`adr/0009`） | **48** | P2 |
| 快照有效期 | 「30 分钟内重新进入」（`Models.ets:415` 注释、`LearningStore.ets:256` 注释） | **同一自然日有效**（`SessionResume.ets:85-94`） | P2 |
| 记录页薄弱项 | `errorCount > 0` 与 `>= correctCount` 同文件互斥 | `graduationScore < 0` | **已随归档消失** |

---

## 5. 冲突清单（文档 ← → 代码）

| 编号 | 主题 | 文档 | 代码 | 处置 |
|---|---|---|---|---|
| C1 | 毕业与降级 | 天数制 | 分数制 | **已修**：新增 `docs/adr/0010-score-based-graduation.md`，改写 `CONTEXT.md` 的 Unfinished / Graduated / Demotion |
| C2 | 每日轮次默认值 | 3 轮（0005） | 10 轮 | **待修**：`adr/0005:23` 需加注记指向现行默认 |
| C3 | 「将毕业」阈值 | 进度 > 90% | 常量 60 未接入，功能实际不存在 | **已修**：ADR 0010 §5 改写为「定义了但未接入」；不再声称有该提示 |
| C4 | 抽卡顺序 | 四代并存 | 第五版 | **部分处理**：现行顺序写进 `implementation-reference.md` §3；0006 头部已加「以 0010 与代码为准」 |
| C5 | 题型降级 / 说明卡 / 题型均衡 | 无文档 | 已实现 | **部分处理**：写进 `implementation-reference.md` §3；缺一篇专题说明 |
| C6 | 首页三档与四档口径 | 只说「池内」，未提音标 | 含池内音标 | **部分处理**：`implementation-reference.md` §3 已写明；`TODO.md` 段落仍模糊 |
| C7 | 词典规模 | 10000 / 5665 | 3726 | **已修**：`TODO.md`、`release-process.md`；架构图 html/json 未动 |
| C8 | 架构图数字 | 23 模块 / 10000 词 | 33 模块 / 3726 词 | **待修**：`docs/architecture/*.json` + `*.html` 需重新生成 |
| C9 | DB_VERSION | 4/5/7/9 | 11 | **待修**：只出现在已归档文档与 0006/0007 正文，建议不改历史 ADR，改由 `implementation-reference.md` 承担 |
| C10 | `ipa_word_index.json` | 记作可用索引 | 零引用 | **已处理**：删除文件与生成代码；按音标取词统一走运行时 `wordsForSymbol(state.dictionary, …)`，自动对齐用户修改 |
| C11 | 快照有效期 | 30 分钟（两处代码注释也这么写） | 同一自然日 | **待修**：优先修代码注释 |
| C12 | 巩固范围/时效 | 四种说法 | full/sample + 不因时间过期 | **待修**：0005/0006 正文与代码不一致 |
| C13 | 音标计划 | 三种互斥说法 | 集合制 + 每轮 0~1 + 每天 ≤2 轮 | **待修**：需在 0007 或新 ADR 里定稿 |
| C14 | 音标录音数 | 44 / 48 | 48 | **已随归档**：只剩 `adr/0009` 的正确数字 |
| C15 | 测试数量 | 157 | 552 | **已修**（`TODO.md:113`） |

## 6. 代码侧发现（不是文档问题，但建议一并修）

| 编号 | 问题 | 影响 | 严重度 | 证据 |
|---|---|---|---|---|
| K1 | `DayScore.roundIndex` 不落库 | 重启后同一 (词,题型) 的不同轮次行会被合并，`recordRoundOutcome` 的轮次归集失真 | **P0** | `Models.ets:284`、`RowShape.ets:216-231`、`TableDdl.ets:80-83` |
| K2 | `maxSessionsPerDay` 未在 `startRound` 拦截 | 绕过 UI 的入口（深链、复习入口）可以超过当日轮次上限 | P1 | `TodayView.ets:257` vs `LearningStore.startRound` |
| K3 | `RoundContext` 的 `newIntroducedToday` / `newWordsPerDay` / `dailyPhonemes` / `newCandidates` 传进去后从未读取 | 新词定额只在建池时生效一次，容易误判 | P2 | `RoundPlanner.ets:39-66` vs `:400-629` |
| K4 | `spotBacklog()` 恒返回 0，但 `pendingRecheck` 仍活跃 | 「补考挤占抽查额度」的防线是空的 | P2 | `Graduation.ets:362-365` |
| K5 | 注释与实现不符：快照「30 分钟」、`graduateCount`「抽查重新毕业 +1」、弱项「进度 < 50%」 | 误导后续维护 | P2 | `Models.ets:236,415`、`LearningStore.ets:256,552` |
| K6 | `ipa_word_index.json` 无消费者 | 45 KB 白打包 | P1 | 全仓 grep 无引用 |
| K7 | 死代码/死列：`NEARING_SCORE`、`isTypeEnabled`、`ROUNDS_PER_WORD_PER_DAY`、`pause_new_ratio`、`library.ord` | 维护噪音 | P2 | 已在源码处加「pre-dead 无引用」标记，未删除（保留备查） |

---

## 7. 本次已完成的文档改动

1. **新增** `docs/adr/0010-score-based-graduation.md` —— 把分数制毕业、两级降级、`graduateCount`、`NEARING_SCORE` 写清，并声明取代 0006/0007 的毕业部分。
2. **新增** `docs/architecture/implementation-reference.md` —— 从代码反推的分层、模块职责、算法要点、数据资产、关键接口。此前没有任何文档覆盖「当前实现」。
3. **新增** 本报告。
4. **改写** `docs/CONTEXT.md` 的 Unfinished Word / Graduated / Demotion 三条定义，去掉天数制。
5. **修正** `docs/TODO.md`：测试数 157→552；词典 3.06 MB/10000 条→2.03 MB/3726 条；已知限制与数据形态两处的 5665/10000。
6. **修正** `docs/release-process.md`：内置词库 10000→3726。
7. **修正** `docs/architecture/README.md`：事实来源 `logic/Queue.ets` → `logic/RoundPlanner.ets` + `logic/Graduation.ets`。
8. **加注记** `adr/0006`、`adr/0007` 文件头：标注哪几节已被 0010 取代。
9. **归档 14 份** 一次性计划与评审快照到 `docs/old/`，并写 `docs/old/README.md` 说明每份的归档理由。

## 8. 建议

### 文档侧

| 优先级 | 动作 | 说明 |
|---|---|---|
| P1 | 给 `adr/0005:23` 的「默认 3 轮」加注记 | 代码默认 10 轮；不改正文，只加一行「现行默认见 `dailySettings`」 |
| P1 | 重生成 `docs/architecture/*.json` 与 `*.html` | 图里 23 模块/10000 词/18 表全部过时；或直接在图 README 标注「截至 2026-11-30，仅示意」 |
| P1 | 补一篇「题型系统」说明（可并入 0010 或新 ADR 0011） | 降级只在已启用题型内、N/A 三次、说明卡、题型均衡，这四条现在只存在于代码 |
| P2 | 0006 §将毕业、§抽卡、§音标三节加注记 | 指示读 `0010` 与 `implementation-reference.md` |
| P2 | `docs/pages/*.png` 4 张截图无任何引用 | 建议移入 `docs/old/pages/` |
| P2 | `release-process.md` 版本号 0.1.3 | 上架前核对当前版本 |

### 代码侧

| 优先级 | 动作 | 理由 |
|---|---|---|
| **P0** | 给 `day_score` 补 `round_index` 列并落库 | **已执行**：加列 + 主键扩到含轮次 + 老表重建；否则重启后轮次归集失真 |
| P1 | 决定 `ipa_word_index.json` 的去留 | **已执行**：删除；按音标取词改用运行时 `wordsForSymbol`（对齐用户修改副本） |
| P1 | `startRound` 里加当日轮次上限拦截 | 上限目前只由 UI 控制，绕过 UI 就能超 |
| P2 | 修 K5 的三处错误注释 | 成本极低，收益是后来人不再被误导 |
| P2 | 清理 K3 死参数、K4 `spotBacklog` 语义、K7 死代码 | 降低后续改动误判风险 |

### 建议顺序

1. ~~先修 **K1**~~ 已完成（2026-12-05）
2. 再补 **题型说明文档**，把这次刚改的降级/说明卡/均衡固化下来
3. 然后才是架构图重生成与 ADR 注记（纯文档，可批量做）
4. 旧的 `docs/old/` 保持只读，不再往里加新东西
