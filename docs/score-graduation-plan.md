# 单词题型积分与毕业抽查 — 实施计划

> **已被取代（2026-11-26）**：排程、抽查与音标部分按 [`daily-learning-plan.md`](./daily-learning-plan.md) 与 [ADR 0005](./adr/0005-daily-rounds-and-appearance-review.md) 实施。本文仅保留历史记录，勿按本文开工。

配套 ADR：[`0004-word-score-graduation.md`](./adr/0004-word-score-graduation.md)
术语基线：[`CONTEXT.md`](./CONTEXT.md)

本计划替换现有简化 SM-2 排程层。项目仍处测试阶段，**不做历史数据兼容**：`review` 表直接废弃，新表从空开始。

---

## 1. 领域模型

四箱一终态，由 `item_state` 一行的字段组合表达，不新增状态枚举列：

| 箱 | 判定 | 排程位置 |
| --- | --- | --- |
| 未毕业 | `stage = -1` 且 `graduated_at = 0` | 日常学习队列 |
| 待满日 | 未毕业，5 题型 `pass_day` 齐全，`settled_days < 3` | 每日保底 1 次 |
| 毕业 | `graduated_at > 0`，`0 <= stage <= 5`，`relearn_deadline = 0` | 抽查队列 |
| 重学 | `graduated_at > 0`，`relearn_deadline > now` | 每轮必出 1 次 |
| 永久 | `stage = 6` | 不排程 |

六档抽查间隔 `GRADUATION_LADDER = [7, 30, 60, 120, 240, 480]`（天），`stage` 即下标。

```mermaid
stateDiagram-v2
    [*] --> 未毕业
    未毕业 --> 待满日: 5题型各取得通过
    待满日 --> 毕业: settled_days 达 3
    毕业 --> 重学: 抽查首次失败
    毕业 --> 永久: stage=5 抽查通过
    毕业 --> 未毕业: 抽查第二次失败 清空
    重学 --> 毕业: 3天内重新通过被清零题型
    重学 --> 毕业: 超时退一档
    重学 --> 未毕业: 超时且 stage=0 清空
    永久 --> [*]
```

---

## 2. 数据模型

### 2.1 新表

```sql
CREATE TABLE IF NOT EXISTS item_state (
  user_id TEXT NOT NULL,
  kind TEXT NOT NULL,            -- word | phoneme
  item_key TEXT NOT NULL,
  settled_days INTEGER NOT NULL DEFAULT 0,
  graduated_at INTEGER NOT NULL DEFAULT 0,
  stage INTEGER NOT NULL DEFAULT -1,
  next_check_at INTEGER NOT NULL DEFAULT 0,
  fail_count INTEGER NOT NULL DEFAULT 0,
  relearn_deadline INTEGER NOT NULL DEFAULT 0,
  relearn_type TEXT NOT NULL DEFAULT '',
  rollback_stage INTEGER NOT NULL DEFAULT -1,
  last_at INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, kind, item_key)
)

CREATE TABLE IF NOT EXISTS type_score (
  user_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  item_key TEXT NOT NULL,
  type TEXT NOT NULL,
  score REAL NOT NULL DEFAULT 0,
  pass_day TEXT NOT NULL DEFAULT '',      -- 首次题型通过的自然日
  pass_count INTEGER NOT NULL DEFAULT 0,
  fallback_count INTEGER NOT NULL DEFAULT 0,  -- 题型被降级生成次数，用于判定 N/A
  PRIMARY KEY (user_id, kind, item_key, type)
)

CREATE TABLE IF NOT EXISTS day_score (
  user_id TEXT NOT NULL,
  day TEXT NOT NULL,                      -- YYYY-MM-DD，行自带日期，跨午夜不串账
  kind TEXT NOT NULL,
  item_key TEXT NOT NULL,
  type TEXT NOT NULL,
  correct INTEGER NOT NULL DEFAULT 0,
  wrong INTEGER NOT NULL DEFAULT 0,
  settled INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, day, kind, item_key, type)
)
```

`day_score` 的主键里含 `day`，这就是"同一（词条，题型）每天只算一次"的全部实现，不需要额外的防重字段。

### 2.2 废弃

`review` 表整表删除。`ease` / `intervalDays` / `reps` / `dueAt` / `lastGrade` / `goodStreak` / `mastered` / `lapses` / `weakScore` 一律不再存在。

`day` 表的 `last_unmastered_ratio` 删除（它只统计学习卡评分，而学习卡恒为 Good，本来就是死值）。`day.rounds` / `day.sessions` / `new_introduced` 保留。

`app_meta` 新增键 `soundQuotaDay`（当日音标配额所属日期）与 `soundQuota`（当日配额 N），用于"日初定死后全天不变"。新增 `newWordGateOpen`（新词闸门滞回状态）。

### 2.3 物化规则

词条首次进入未毕业箱时，一次性写入 1 行 `item_state` + 5 行 `type_score`（`score = 0`，`pass_day = ''`）。这样"最低分题型"与"未通过题型"两个查询都不需要处理缺行。

---

## 3. 积分与结算

### 3.1 逐次作答

| 结果 | 暂记得分 |
| --- | --- |
| 答对 | +2 |
| 答错 | −1 |

写入 `day_score` 的 `correct` / `wrong` 计数（不直接写分数，避免浮点抖动，也便于回放）。

### 3.2 结算公式

```
net = 2 * correct - wrong
pass = net >= 1
```

验证过边界：一次答对 2 ≥ 1 通过；错一次再答对 2−1 = 1 通过；错两次再答对 0 不通过；一次答错 −1 不通过。这与"每轮同一题最多 3 次作答"的上限配合，等价于"最多容错一次"。

### 3.3 结算写回

对每条 `settled = 0` 的 `day_score` 行：

1. `type_score.score += net`
2. `pass = true` 且该行 `pass_day = ''` → `pass_day = day`，`pass_count += 1`
3. `pass = true` 且已有 `pass_day` → `pass_count += 1`（分数继续累计，但不再产生新的题型通过）
4. 该词当天首条结算 → `item_state.settled_days += 1`
5. 行标记 `settled = 1`

`settled_days` 的口径：该词在该自然日**有任何一条结算记录**即 +1，不论通过与否。这是"至少复习 3 次"的落地——3 个不同自然日。

### 3.4 结算时机

| 触发点 | 条件 |
| --- | --- |
| 即时 | `day.rounds >= maxSessionsPerDay` |
| 补算 | 应用启动、切换用户、跨日检测、完成一轮时，对所有 `day < today` 且 `settled = 0` 的行结算 |

结算必须**幂等**：以 `day_score.settled` 为唯一依据，重复调用不重复入账。

### 3.5 UI 表现

当日答对但尚未结算的题型格显示为"待结算"浅色态。理由：不给用户"我明明答对了为什么没反应"的错觉，同时保住日终结算这个仪式。

---

## 4. 毕业判定

结算完成后对涉及的词条检查：

```
所有 5 个题型的 pass_day 非空
且 item_state.settled_days >= 3
```

成立则：

1. 删除该词全部 `type_score` 行
2. `item_state.graduated_at = now`，`stage = 0`，`next_check_at = now + 7 天`

**待满日保底**：已满足题型条件但 `settled_days < 3` 的词进入保底位，每天必出 1 次，优先级高于新词。不设这条，词会在"题型全过"和"天数不够"之间卡死——排程器没有任何理由再把它排进来。

---

## 5. 抽查、重学、降级

### 5.1 抽查抽取

- 候选：`graduated_at > 0 && relearn_deadline = 0 && 0 <= stage <= 5 && next_check_at <= now`
- 每天上限 5 个；逾期天数分档，档内随机（逾期久的优先）
- 每题抽该词的 1 个题型

### 5.2 抽查结果

| 情况 | 处理 |
| --- | --- |
| 答对，`stage < 5` | `stage += 1`，`next_check_at = now + LADDER[stage]` |
| 答对，`stage = 5` | `stage = 6`，永久，不再排程 |
| 答错，`fail_count = 0` | `fail_count = 1`，进入重学 |
| 答错，`fail_count >= 1` | 降级（见 5.4） |

抽查是单题、即时判定，不走日终结算。

### 5.3 重学

进入重学：

1. 重新物化 5 行 `type_score`：被抽中的题型 `pass_day = ''`、`score = 0`；其余 4 个题型 `pass_day = 毕业日`、`score` 沿用 0（不继承分数，只继承通过）
2. `relearn_deadline = now + 3 天`
3. `relearn_type = 被抽中的题型`
4. `rollback_stage = (stage == 0) ? -1 : stage - 1`

重学期间：每轮必出 1 次，题型固定为 `relearn_type`，不占新词名额，优先级最高。

结束条件：

| 结果 | 处理 |
| --- | --- |
| 期限内该题型再次通过 | 删 5 行 `type_score`；`relearn_deadline = 0`；`next_check_at = now + LADDER[stage]`（留在原档） |
| 期限届满且 `rollback_stage >= 0` | 删 5 行；`stage = rollback_stage`；`next_check_at = now + LADDER[rollback_stage]`；`relearn_deadline = 0` |
| 期限届满且 `rollback_stage = -1` | 删 5 行；清空 `item_state` 的毕业字段；`settled_days = 0`；回到未毕业箱当新词 |

超时退档时，被清零的那个题型**不会**重新取得通过——它带着一个未验证的题型回到毕业箱，只是被降了一档、更早被抽查。这是有意的：退档本身就是"降低置信度"，不是"重新毕业"。

### 5.4 降级

`fail_count` **终身累计，补救成功也不清零**。第二次失败不再给重学窗口：

1. 删除 `type_score` 全部行后重新物化为 5 行零值
2. `item_state` 的 `graduated_at` / `stage` / `next_check_at` / `relearn_*` / `rollback_stage` 清空，`settled_days = 0`
3. `fail_count` 的处理见待确认 T8（推荐归零，历史写入抽查记录）
4. 回到未毕业箱，**占新词名额**

> ⚠️ 若 `fail_count` 在降级后不归零，这个词**再毕业一次后第一次抽查失败就会被再次立即降级**——惩罚会终身累积，永远拿不到重学窗口。见待确认 T8。

---

## 6. 音标

音标只有 `sound` 一种题型，不进毕业/抽查体系。

- 计分即时生效（不走日终结算）：答对 +1，答错 −1，夹在 `[0, 5]`
- 每日配额 `N ∈ [1, 5]`，当日首次打开时随机定死并写入 `app_meta`；`N = 1` 时全部落在第一轮
- 当轮份额：第一轮取 `min(2, N)`，其后每轮最多 2，全天总量不超过 N
- 抽样权重 `5 - score`；`score = 5` 不参与常规权重，只出现在"保底位"（每日 1 个名额）里，以 1/8 概率被抽中
- `score < 5` 的池子耗尽时，从稳固池补位

---

## 7. 每轮排程

```
base = wordsPerSession
soundShare = 当轮音标份额（见 6）
wordSlots = max(1, base - soundShare)
```

`wordSlots` 按以下优先级依次填充，不足则顺延：

1. **重学箱**（每轮 1 个，题型固定）
2. **待满日**（每天 1 次）
3. **抽查到期**（每天上限 5，每轮不超过 2）
4. **未毕业词**：排序键 = `min(未通过题型的 score)` 升序，同分 `last_at` 最久优先；出题题型 = 该词分数最低的未通过题型
5. **新词**：受闸门控制

### 新词闸门

- 积压量 = 未毕业箱词数（**不含**重学词、不含待满日已计入未毕业的部分）
- 积压 > `3 × wordsPerSession` → 停投
- 积压 < `2 × wordsPerSession` → 恢复
- 滞回状态存 `app_meta.newWordGateOpen`，避免在阈值上抖动

`pauseNewRatio` / `lastUnmasteredRatio` / `reviewBumpRatio` 全部废弃。

---

## 8. 出题规则

- 单词必须按"该词分数最低的未通过题型"出题，不再使用 `typeIndex % WORD_QUIZ_TYPES.length`
- 题型降级（`audio` → `meaning`、`sound` → `spelling`、`listen-spell` → 字母填空）按**实际生成**的 `question.type` 记分
- 同一意图题型连续被降级 3 次 → `type_score.fallback_count` 达阈值，该（词条，题型）标记为 **N/A**，毕业不要求它
- 需要新增导出 `buildWordQuestionOfType(state, key, type)`，并把 `wordQuestionOfType` 的降级结果回传（当前只返回题目，拿不到"是否降级"）

---

## 9. 影响面清单

### 9.1 模型与存储

| 文件 | 改动 |
| --- | --- |
| `Words/src/main/ets/model/Models.ets` | `ReviewState` 删除，改为 `ItemState` / `TypeScore` / `DayScore`；`Grade` 枚举退役；`Settings` 删 `pauseNewRatio` / `reviewBumpRatio`；`DayState` 删 `lastUnmasteredRatio`；`AppState` 换三个数组并加 `soundQuota` |
| `Words/src/main/ets/data/AppDatabase.ets` | 三张新表 DDL + 签名函数；删 `review` 表及其读 / 写 / 迁移分支（L36-44、L78-87、L125-131、L1168-1192、L1615-1627）；`day` 表删 `last_unmastered_ratio`；schema 版本号 +1 |
| `Words/src/main/ets/logic/StateNormalize.ets` | 删 `pauseNewRatio` / `reviewBumpRatio` 默认值（L52-60）；补新表默认值 |
| `Words/src/main/ets/data/store/BackupStore.ets` | 导入导出适配新表；旧备份的 `reviews` 段落丢弃 |

### 9.2 排程与逻辑

| 文件 | 改动 |
| --- | --- |
| `Words/src/main/ets/logic/Scheduler.ets` | **删除**：`ensureReview`、`applyGrade`、`dueWordKeys`、`dueWordCount`、`weakWordKeys`、`weakWordCards`、`withWeakWords`、`reviewWordTotal`、`oldLearnedWordCards`、`newPhonemeSymbol`、`dueWordBuckets`、`masteredCount`、`isUnitMastered`、`allDone` 旧实现、`buildQuizForKeys` 旧实现、`buildWordQuestion` 旧实现。**新增**：`settleDay`、`graduateReadyWords`、`spotCheckDue`、`applySpotCheckResult`、`enterRelearning`、`finishRelearning`、`demote`、`phonemePickWeight`、`buildWordQuestionOfType`、`wordPriority`、`newWordGateOpen` |
| `Words/src/main/ets/logic/Records.ets` | `weakItems` 改为"负分（词条，题型）按负分绝对值排序"；`wordItemsOnly` 口径跟随 |
| `Words/src/main/ets/logic/CardData.ets` | `roundWordEntries` 里 `review.mastered` 的起点判定（L210-214）改为"未毕业"判定；`buildCardSnapshot` 的进度桶换口径 |
| `Words/src/main/ets/data/store/LearningStore.ets` | `gradeStudy` → `advanceCard`（去掉 `applyGrade`，只写 `last_at`）；`recordQuizAttempt` 改写 `day_score`；`finalizeStudy` 删 `lastUnmasteredRatio` 计算；`gradePhoneme` 改即时计分；新增 `settleIfNeeded` 并在轮次结束 / 启动时调用 |
| `Words/src/main/ets/data/AppStore.ets` | `updateUserSettings` 少一个参数；`soundsComplete` 改用新表；`reviewWordTotal` 调用点换实现 |
| `Words/src/main/ets/logic/Scheduler.ets` | `allPhonemesMastered` 语义失效（音标不再有"掌握"态），需按新判据重写，否则"只学音标"模式永远解锁不了单词（见 T9） |

### 9.3 视图

| 文件 | 改动 |
| --- | --- |
| `view/StudyView.ets` | L190 的 `gradeStudy(Grade.GOOD)` 换成 `advanceCard()` |
| `view/PracticeView.ets` | 新增"待结算"浅色态；题型通过格展示 |
| `view/SettingsView.ets` | 删除"未掌握比例过高时暂停加新词"开关（L888-892）及对应 i18n 键 |
| `view/ReportView.ets` | `masteredCount` → 毕业词数；新增题型通过进度 |
| `view/LibraryDetailView.ets` | `masteredCount` 口径改毕业 |
| `view/ChartView.ets` | **14 天到期预测图语义消失**，需换口径（见待确认 T5） |
| `view/RecordsView.ets` | 弱项列表口径跟随 `Records.ets` |
| `common/I18n.ets` | 删除暂停加新词文案；新增箱名、抽查、降级文案（中英双语） |

### 9.4 测试

| 文件 | 影响 |
| --- | --- |
| `Words/src/test/Scheduler.test.ets` | 45 个用例，42 行引用将被删除的符号，需按新语义重写 |
| `Words/src/test/Records.test.ets` | 11 个用例，5 行构造 `ReviewState` 需改 |
| `Words/src/test/CardData.test.ets` | 10 个用例，6 行构造 `ReviewState` 需改 |

---

## 10. 实施阶段

| 阶段 | 内容 | 验收 |
| --- | --- | --- |
| P0 | 本文档 + ADR + `CONTEXT.md` | 术语与现实一致，无 `Mastered` 残留 |
| P1 | `Models` + `AppDatabase` + `StateNormalize` + `BackupStore` | 空库能建表、能读写、能备份恢复；`review` 表不再被引用 |
| P2 | 新建 `logic/Score.ets`（结算、题型通过、N/A）与 `logic/Graduation.ets`（阶梯、抽查、重学、降级），纯函数 + 单测先行 | 两个模块单测全绿，不依赖 ArkUI |
| P3 | `Scheduler.ets` 按第 7、8 节重写 | 排程相关单测全绿 |
| P4 | `LearningStore` / `AppStore` 接线 | 一轮完整流程（学习 → 练习 → 结算 → 毕业）可在日志中走通 |
| P5 | 视图逐个改造 | IDE 构建通过 + 真机走查 |
| P6 | 清理：删死符号、删设置项、删 i18n 键 | `run-tests.ps1` 全绿，`check-i18n.ps1` 通过 |

**P2 必须先于 P3**：`Scheduler` 依赖毕业与结算的判定结果，先把纯逻辑钉死再接线，否则改了逻辑要连带重测排程。

---

## 11. 单测清单（P2 / P3 落地时逐条建用例）

**结算**
1. 一次答对 → `net = 2`，`pass = true`
2. 错一次再答对 → `net = 1`，`pass = true`
3. 错两次再答对 → `net = 0`，`pass = false`
4. 一次答错 → `net = -1`，`score` 变负
5. 同一天重复结算 → 幂等，`score` 不重复累加
6. 跨天的同名（词条，题型）分别结算，互不影响
7. `settled_days` 每天只加 1，同一天多条题型不重复加

**毕业**
8. 5 题型通过但 `settled_days = 2` → 不毕业
9. 5 题型通过且 `settled_days = 3` → 毕业，`stage = 0`，`next_check_at = +7 天`
10. 只有 4 个题型通过、`settled_days = 10` → 不毕业
11. 毕业时 `type_score` 行被清空

**抽查**
12. `stage = 0` 通过 → `stage = 1`，间隔 30 天
13. `stage = 5` 通过 → `stage = 6`，不再出现在候选池
14. 未到期不进候选池
15. 每天超过 5 个到期时只返回 5 个，且逾期久的优先

**重学**
16. 首次失败 → `relearn_deadline = +3 天`，`fail_count = 1`，其余 4 个题型继承通过
17. 期限内重新通过被清零题型 → 留在原 `stage`，`next_check_at = +LADDER[stage]`
18. 期限届满、`stage = 3` → `stage = 2`，间隔 60 天
19. 期限届满、`stage = 0` → 回未毕业箱，全部清空

**降级**
20. 第二次失败 → 直接回未毕业箱，`fail_count` 保留为 2
21. 降级后 5 个 `type_score` 均为零值，`settled_days = 0`

**音标**
22. 分数夹在 `[0, 5]`
23. `score = 5` 不出现在常规权重池
24. 当日配额 N 在跨轮次之间保持不变
25. `N = 1` 时第一轮拿 1 个，后续轮次为 0

**排程**
26. 重学词优先于待满日词
27. 待满日词每天只出 1 次
28. 未毕业词按最低分题型升序
29. 出题题型 = 该词最低分的未通过题型
30. 积压 > `3 × base` 时不出新词
31. 积压回落到 `2 × base` 以下时恢复投新词（滞回）

---

## 12. 待确认

| # | 问题 | 建议默认值 |
| --- | --- | --- |
| T1 | 抽查每天 5 个上限是跨轮分散还是集中在第一轮 | 分散，每轮不超过 2 |
| T2 | 音标积分是否也走日终结算 | 不走，即时生效（单题型没有多轮累计的意义） |
| T3 | 重学词是否计入新词闸门的积压量 | 不计入（它不是"还没学会"，是"学过又忘了"） |
| T4 | `reviewBumpRatio`（单轮扩张 30%）保留否 | 删。名额由优先级决定，不再按到期量扩张 |
| T5 | `ChartView` 的 14 天到期预测图改成什么 | 改为"未来 14 天抽查计划"（毕业词按档位的到期分布） |
| T6 | 抽查选题型是否有"近期没考过的优先"偏好 | 纯随机。加偏好会让题型分布可预测 |
| T7 | 毕业词被降级后，`round_log` 里的历史是否保留 | 保留。记录页是"发生过什么"，不是"当前状态" |
| T8 | 降级后 `fail_count` 是否归零 | **归零**（历史记录保留在抽查历史里）。不归零的话，二次毕业后第一次抽查失败就被立即降级，惩罚终身累积 |
| T9 | `allPhonemesMastered` 的新判据是什么 | 48 个音标全部 `score = 5`。音标没有毕业态，但"只学音标"模式需要一扇解锁单词的门 |

这 9 条不影响 P1/P2 开工（表结构和纯逻辑都不依赖它们），可以并行确认。
