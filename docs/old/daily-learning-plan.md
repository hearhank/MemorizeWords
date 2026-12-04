# 每日学习流程 — 实施计划

配套 ADR：[`adr/0005-daily-rounds-and-appearance-review.md`](./adr/0005-daily-rounds-and-appearance-review.md)
取代：[`score-graduation-plan.md`](./score-graduation-plan.md)（旧版保留作历史，勿按旧文实施）
术语基线：[`CONTEXT.md`](./CONTEXT.md)

项目仍处测试阶段，**不做历史数据兼容**：`review` 表直接废弃，新表从空开始；但**旧库结构必须走显式迁移**，不能只改 `SCHEMA`。

---

## 1. 规则基线

| 项 | 默认值 | 范围 | 存放 |
| --- | --- | --- | --- |
| 每轮卡位 `wordsPerSession` | 12 | 8–16 | 用户设置 |
| 每天普通轮 `maxSessionsPerDay` | 10 | 1–20 | 用户设置 |
| 每天新词 `newWordsPerDay` | 6 | 0–12 | 用户设置 |
| 是否学音标 `phonemeEnabled` | 开 | — | 用户设置 |
| 每天音标 `phonemesPerDay` | 3 | 0–6 | 用户设置 |
| 学习池总量 | `wordsPerSession × 10` | — | 常量 |
| 音标预留 | 总池的 10% | — | 常量 |
| 抽查占比 | 20% | — | 常量 |
| 抽查单轮上限 | 2 | — | 常量 |
| 抽查资格 | 毕业满 7 天且距上次 ≥ 7 天 | — | 常量 |
| 毕业通过天数 | 3 个不同自然日 | — | 常量 |
| 巩固提示 | +5 分钟 / `max(+30 分钟, 首次完成 +10 分钟)` | — | 常量 |
| 巩固范围 `consolidationMode` | `full` 完全复习 | `full` / `sample` | 全局设置 |
| 抽查题数 `consolidationSize` | 6 | 4–12 | 全局设置（仅 sample） |

### 1.1 一轮的构成

```
本轮卡位 = wordsPerSession
本轮音标 = min(2, ceil(当天剩余音标额度 / 当天剩余普通轮数))
本轮单词位 = 本轮卡位 - 本轮音标
```

单词位按以下顺序填充，填满即止：

| 序 | 池 | 规则 |
| --- | --- | --- |
| 1 | 补考 | `graduated_word.pending_recheck = 1`，题型固定为 `last_check_type`；每轮至少 1 个 |
| 2 | 抽查 | 列表不低于下限时：当天剩余额度内、每轮最多 2 个；列表偏薄时：名额放宽到本轮一半卡位，不受当日额度限制 |
| 3 | 未毕业词 | `item_state` 中有行、未毕业的词（含今天第 1 轮与前几日），随机抽取 |
| 4 | 新词 | 任意轮次都可以补；只在当前词库内按单元顺序取，受学习池上限约束 |
| 5 | 已毕业补位 | 仍不足时随机用已毕业词补足，只练不重建 `item_state` |

- 每轮固定 `wordsPerSession` 个条目（单词 + 音标）；内容不足时允许同轮重复，第 1 轮无论如何都要满卡位。
- 学习卡与练习卡使用同一批词，不因关闭题型而跳过单词。
- 可用学习池总量 = `wordsPerSession × 10`（默认 120）；其中 10%（12 个）预留给音标，用户音标额度少于该值时，剩余名额由单词补足（默认 117 个词 + 3 个音标）。
- **学习列表下限 = 可用单词上限的 50%**（默认 117 × 50% → 58；不学音标时 120 × 50% = 60）。低于下限视为列表偏薄，触发抽查扩量，提高已毕业词的抽查覆盖率。
- 当天第 1 轮建立可用词列表，后续轮次都从该列表中随机抽取；有词毕业后，再按新词规则补入列表。
- 第 1 轮先按 `newWordsPerDay` 引入一批新词，卡位不足时继续补新词；后续轮次内容不足时也可补新词。
- 新词只在用户当前选中的词库内取：当前单元优先，用完后按该词库的单元顺序往后走，**不跳到其他词库**。

### 1.2 旧词顺序：随机

未毕业词按 `item_state.last_at`、`show_count` 随机抽取，不再按难度排序。补考与抽查仍优先。

- 词进入普通轮时 `show_count += 1`，一轮内学习卡 + 练习卡只加 1 次。
- **答错的词不加 `show_count`**，让它靠分数与未通过题型数往前排，而不是被累计次数推到队尾。
- 巩固包与抽查不增加 `show_count`；抽查用 `graduated_word.check_count` 单独计数。
- 音标每次进入普通轮 `phoneme_state.show_count += 1`，巩固不计。

### 1.3 题型选择与 N/A

- 已启用题型 = `WORD_QUIZ_TYPES` 减去管理模式关闭的题型。
- 出题题型 = 该词**已启用、非 N/A、未通过**的题型中 `score` 最低者；并列时按固定顺序 `audio, meaning, spelling, sound, listen-spell, listen-word`。
- 全部通过时（待满日、补考），取已启用、非 N/A 题型中 `score` 最低者。
- 素材不足触发降级时：`type_score.fallback_count += 1`；成功按目标题型出题时归零；累计 3 次记 N/A，不参与毕业判定。
- 隐藏题型与 N/A 都不累计 `fallback_count`。
- 若某词全部题型都 N/A，视为已通过并允许毕业，避免死锁（数据质量兜底）。

### 1.4 毕业

毕业判定在日终结算后执行：

```
required = 已启用且非 N/A 的词题型
毕业 = required 全部 pass_day 非空 且 item_state.pass_days >= 3
```

- `pass_days`：该词在某个自然日有任一题型结算 `net >= 1` 即 +1；同一天只算一次，写 `last_pass_day`。它取代旧 `settled_days`。
- required 刚齐：在 `graduated_word` 建行，`graduated = 0`、`five_types_done_at = now`。
- `pass_days` 达 3：`graduated = 1`、`graduated_at = now`，删除该词 `item_state` 行。
- 全部题型同一天通过不会死锁：待满日词每天保底 1 次，后续每次答对继续推进 `pass_days`。
- 毕业不清空 `type_score`。

### 1.5 抽查

```
候选 = graduated=1 && now - graduated_at >= 7d && now - last_check_at >= 7d
      && pending_recheck = 0
排序 = check_count asc, graduated_at asc, last_check_at asc
每天额度 = min(2 * 普通轮数, ceil(0.2 * wordsPerSession * maxSessionsPerDay))
```

| 结果 | 处理 |
| --- | --- |
| 答对 | `check_count += 1`，`last_check_at = now` |
| 答错 | `check_count += 1`，`fail_count += 1`，`pending_recheck = 1`，`last_check_type = type` |
| 补考答对 | `pending_recheck = 0`，`last_check_at = now`（`check_count` 不再加） |
| 补考答错 | 降级：清空全部 `pass_day` 与 `score`，`fallback_count = 0`，`pass_days = 0`，`last_pass_day = ''`，`show_count = 0`，重建 `item_state`；`graduated = 0`、`graduated_at = 0`、`five_types_done_at = 0`、`pending_recheck = 0`；`check_count` 与 `fail_count` 保留 |

没有永久态。降级词的 `created_day` 保留原值，所以不会占用当天新词定额。

#### 1.5.1 补考占抽查名额（2026-11-28）

```
今日已消耗名额 = 今日已完成抽查数 + 当前待补考数
今日剩余名额   = max(0, 每天额度 - 上述两项)
```

- `checksToday` 只统计 `graduated = 1 && pending_recheck = 0` 且 `last_check_at` 落在当天的词；待补考单独计数，不重复统计
- 待补考存量占满额度时，当天不再新增抽查；补考仍每轮优先排入，溢出顺延到下一轮（每轮卡位固定）
- 名额是"当前占用快照"：降级词释放名额后，当天可以补抽别的词
- 抽查答错时也刷新 `last_check_at`（仅用于排序与名额判定；`pending_recheck = 1` 已把它排除出抽查候选）

### 1.6 短时巩固

只对每天第 1 轮生效，链状态存 `app_meta` 的 `consolidation:<userId>`：

```ts
interface ConsolidationChain {
  userId: string;
  day: string;                 // YYYY-MM-DD
  roundEndAt: number;          // 第 1 轮完成时间
  stage: string;               // waiting5 | waiting30 | done | expired
  pack: ConsolidationItem[];   // 完成第 1 轮时冻结
  firstDoneAt: number;         // 第一次巩固完成时间，0 表示未完成
}
```

- 第 1 轮完成：`stage = waiting5`，把本轮全部单词与音标去重后入库，冻结 `type`/`roundKind`。
- 范围由设置决定：`consolidationMode = full` 时整轮全量；`= sample` 时按 `consolidationSize` 截断。
- 若当天只有 1 轮，当天新词排在包的前面，其余顺序打乱。
- 驱动点：应用进入前台、`Index` 切页/`onPageShow`、Today 页现有 60 秒定时器、轮次结束。只做时间比较，不依赖后台定时器。
- 判定：
  - `now >= roundEndAt + 5min` 且 `now < roundEndAt + 30min` 且 `stage = waiting5` → 显示第一条提示。
  - `now >= roundEndAt + 30min` 且 `stage = waiting5` → `expired`，不再提示。
- 点击提示 → 进入巩固会话：
  - 每个条目**直接出练习卡**；答错后展开学习卡（拼写 + 音标 + 释义），不追加作答。
  - 作答写 `day_score`，与普通练习一起日终结算。
  - 完成：`day.rounds += 1`（`study_rounds` 不变），`firstDoneAt = now`。
  - `stage = waiting30`，第二次提示时间 = `max(roundEndAt + 30min, firstDoneAt + 10min)`。
- 第二次完成：`stage = done`，`day.rounds += 1`。
- 第一次完成晚于 +30 分钟仍然发第二次；跨日作废。
- 点了提示但没完成：`stage` 停住，第二次提示不出现（符合"点了并完成才有第二轮"）。
- 完成次数用 `app_meta.countedRounds` 幂等（键 `day#consolidation#1|2`），恢复会话不重复加 `rounds`。

### 1.7 音标

- `phonemeEnabled = false` 或音标题型被隐藏 → 当天额度为 0，额度全部让给单词。
- 池：48 个音标全部可选，按 `show_count` 升序，同值随机；不再区分"新引入/复习"。
- 形态：`show_count = 0` 或 `last_result = 0`（上次答错）时先出学习卡，否则直接出练习卡。
- 计分：答对 +1、答错 −1，夹在 `[0,5]`，即时生效，不进日终结算。
- `allPhonemesMastered`：48 个音标 `score = 5`。

#### 1.7.1 按天轮转（2026-11-28）

```
day.phonemes      = 当天选中的音标集合，每天第一次 beginDay 时确定（集合为空时才选）
day.phonemes_shown = 当天实际排进普通轮的音标，markPhonemeShown 时并入（去重）
day.phonemes_settled = 该日是否已参与学习天数结算
选题排序 = study_days asc，同值随机（show_count 只作统计）
study_days += 1 后对 65536 取模
```

- 额度：`min(均摊额度, 当天集合内未展示的音标数)`；集合耗尽后额度自然让给单词，**不再回退到 48 全池**
- 当日名额统计范围限定为集合成员：从音标 tab 单独练的音标不占轮次名额
- 次日结算 `settlePhonemeDays`：遍历 `date < 今天 && phonemes_settled = 0 && userId 匹配` 的 day 行，对其 `phonemes_shown` 中 `error_count = 0` 的音标 `study_days += 1`，随后置 `phonemes_settled = 1`；跳过的天照常结算，且幂等
- 从音标 tab 单独练不计学习天数（只更新 `last_at`）
- 设置里改 `phonemesPerDay` / `phonemeEnabled`：立即重选当天集合，保留今天已展示的、只补差额；数量调小时不删已展示的

### 1.7.2 出错计数（2026-11-28）

```
error_count：答错 +1、答对 -1（不低于 0）
correct_streak：答对 +1、答错归零；达 3 时 error_count 与 correct_streak 同时清零
correct_count：答对 +1；**不因连对清零**；wrong_streak 达 3、毕业、降级、重置时清零
wrong_streak：答错 +1、答对归零；达 3 时清空 correct_count 并自行归零
宿主：item_state（未毕业词）/ graduated_word（抽查、补考、池内练习）/ phoneme_state（音标）
```

- 只按**首次作答**计数（`item.attempts === 1`），与抽查/补考的 `first_try` 口径一致，同一题重试不重复累计
- 不受 `quiz.noRound` 限制（记录页里的练习也要计入），只受演示模式限制
- 毕业、重置进度、删除用户：宿主行删除即归零；补考答错降级时显式清零
- 记录页"出错"过滤 = `error_count > 0` 且排除当天毕业的词，按计数倒序，同分按最后学练时间倒序

### 1.8 计数幂等

- 轮次快照冻结：`userId`、`roundIndex`、`roundKind`（normal/spot/recheck/consolidation）、每个条目的 `type`。恢复时不再随机重建题型。
- `app_meta.countedRounds` 存当天已计数的轮次键（`day#roundIndex#kind`），跨日清空。
- 快照创建时：键不存在才执行计数（普通轮的词 `show_count += 1`；巩固不计数），然后写键。快照过期重建不会重复计数。
- 新词定额不另设计数器：`COUNT(item_state WHERE created_day = today)`。
- 抽查额度不另设计数器：`COUNT(graduated_word WHERE graduated = 1 AND pending_recheck = 0 AND last_check_at 属于 today)`，待补考数另计并占同一份额度（见 1.5.1）。
- `day.new_introduced` 只在结算时按上述 COUNT 回填，供报告读取。

---

## 2. 数据模型

### 2.1 新表

```sql
CREATE TABLE IF NOT EXISTS item_state (
  user_id TEXT NOT NULL,
  word_key TEXT NOT NULL,
  pass_days INTEGER NOT NULL DEFAULT 0,
  last_pass_day TEXT NOT NULL DEFAULT '',
  show_count INTEGER NOT NULL DEFAULT 0,
  last_at INTEGER NOT NULL DEFAULT 0,
  created_day TEXT NOT NULL DEFAULT '',   -- 用于新词定额与"今日新词复现"
  PRIMARY KEY (user_id, word_key)
);

CREATE TABLE IF NOT EXISTS type_score (
  user_id TEXT NOT NULL,
  word_key TEXT NOT NULL,
  type TEXT NOT NULL,
  score REAL NOT NULL DEFAULT 0,
  pass_day TEXT NOT NULL DEFAULT '',
  pass_count INTEGER NOT NULL DEFAULT 0,
  fallback_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, word_key, type)
);

CREATE TABLE IF NOT EXISTS graduated_word (
  user_id TEXT NOT NULL,
  word_key TEXT NOT NULL,
  graduated INTEGER NOT NULL DEFAULT 0,
  five_types_done_at INTEGER NOT NULL DEFAULT 0,
  graduated_at INTEGER NOT NULL DEFAULT 0,
  check_count INTEGER NOT NULL DEFAULT 0,
  last_check_at INTEGER NOT NULL DEFAULT 0,
  last_check_type TEXT NOT NULL DEFAULT '',
  pending_recheck INTEGER NOT NULL DEFAULT 0,
  fail_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, word_key)
);

CREATE TABLE IF NOT EXISTS phoneme_state (
  user_id TEXT NOT NULL,
  symbol TEXT NOT NULL,
  score REAL NOT NULL DEFAULT 0,
  show_count INTEGER NOT NULL DEFAULT 0,
  last_at INTEGER NOT NULL DEFAULT 0,
  last_result INTEGER NOT NULL DEFAULT 0,   -- 1 对 / 0 错 / -1 未作答
  PRIMARY KEY (user_id, symbol)
);

CREATE TABLE IF NOT EXISTS day_score (
  user_id TEXT NOT NULL,
  day TEXT NOT NULL,
  kind TEXT NOT NULL,          -- word；音标即时生效，不落此表
  item_key TEXT NOT NULL,
  type TEXT NOT NULL,
  correct INTEGER NOT NULL DEFAULT 0,
  wrong INTEGER NOT NULL DEFAULT 0,
  settled INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, day, kind, item_key, type)
);
```

### 2.2 `day` 表与用户表

`day`：

- 新增 `study_rounds INTEGER NOT NULL DEFAULT 0`（受每日上限约束的普通轮）。
- `rounds` 改为"含巩固的总轮次"，仅统计。
- 保留 `sessions`（历史兼容）、`new_introduced`（结算时回填）。
- 删除 `last_unmastered_ratio`。

`user` 表新增三列，用 `-1` 表示"未设置"（`0` 是合法值，不能用 0 当哨兵）：

```sql
ALTER TABLE user ADD COLUMN new_words_per_day INTEGER NOT NULL DEFAULT -1;
ALTER TABLE user ADD COLUMN phoneme_enabled INTEGER NOT NULL DEFAULT -1;
ALTER TABLE user ADD COLUMN phonemes_per_day INTEGER NOT NULL DEFAULT -1;
```

### 2.3 `app_meta` 新增键

| key | 含义 |
| --- | --- |
| `disabledQuizTypes` | 逗号分隔的隐藏题型，如 `audio,spelling` |
| `consolidation:<userId>` | 巩固链 JSON（见 1.6），按用户隔离 |
| `countedRounds` | 当天已计数轮次键数组，跨日清空 |
| `schemaVersion` | 迁移版本，配合 `PRAGMA user_version` |

### 2.4 迁移

1. `SCHEMA` 删除 `review` 的 DDL，新增五张表 DDL。
2. `TABLES` 删除 `review`，加入五张新表；`importAll` 的 `DELETE FROM` 跟着换。
3. `LEGACY_COLUMN_TABLES` 删除 `review` 与 `day` 的旧列项。
4. 版本迁移：
   - `DROP TABLE IF EXISTS review`；
   - `day` 表重建：`ALTER TABLE day RENAME TO day_old` → 建新 `day` → `INSERT INTO day(user_id,date,sessions,rounds,new_introduced) SELECT ...` → `DROP TABLE day_old`；
   - `user` 表三列 `ALTER`；
   - 写 `PRAGMA user_version`。
5. `deleteUserRows`、`DirtyFlags`、`PersistenceStore` 快照、`BackupStore` 导入导出、备份预览与合并全部覆盖五张新表；旧备份的 `reviews` 段落丢弃。

> **实施注记（P1a 已落地）**：五张新表、`user` 三列、`day.study_rounds` 重建与 `PRAGMA user_version` 迁移已完成，`last_unmastered_ratio` 已从 `day` 表移除。`review` 表及其读写暂留，等 P4 接线完成、P6 清理旧符号时再 `DROP`——否则 P1a→P3 期间旧排程会因缺表写库失败。`LEGACY_COLUMN_TABLES` 中 `day` 的 `child_id` 迁移项保留，作为重建前的兜底。

### 2.5 索引与留存

```sql
CREATE INDEX IF NOT EXISTS idx_item_day ON item_state(user_id, created_day);
CREATE INDEX IF NOT EXISTS idx_grad_due ON graduated_word(user_id, graduated, last_check_at);
CREATE INDEX IF NOT EXISTS idx_grad_grad ON graduated_word(user_id, graduated, graduated_at);
CREATE INDEX IF NOT EXISTS idx_score_settled ON day_score(user_id, settled, day);
```

`day_score` 已结算行保留 180 天，启动时清理更早的数据；备份只导出未结算行与最近 30 天。

### 2.6 物化

- 词首次被排进学习：写 1 行 `item_state`（`created_day = today`）+ **全部 5 个词题型**各 1 行 `type_score`。隐藏题型也写行，判定时跳过。
- 音标首次被排进学习：写 1 行 `phoneme_state`。
- 隐藏题型重新启用时无需补行。

---

## 3. 结算

### 3.1 逐次作答

| 结果 | 暂记 |
| --- | --- |
| 答对 | `correct += 1` |
| 答错 | `wrong += 1` |

同一轮同一（词，题型）最多 3 次作答；跨轮与巩固的作答继续累计到同一行。

### 3.2 日终结算

```
net = 2 * correct - wrong
pass = net >= 1
```

对每条 `settled = 0` 的 `day_score` 行：

1. `type_score.score += net`；
2. `pass = true` 且该行 `pass_day = ''` → 写 `pass_day`、`pass_count += 1`；
3. `pass = true` 且已有 `pass_day` → `pass_count += 1`；
4. 该词当天首条结算 → 若 `last_pass_day != day` 且任一行 `pass = true`，`pass_days += 1`、`last_pass_day = day`；
5. 行标记 `settled = 1`。

触发点：当天普通轮用完、应用启动、切换用户、跨日、完成一轮、完成巩固。结算必须幂等，以 `day_score.settled` 为唯一依据；同一 (user, day, word) 用一个事务完成。

音标不走结算，答完即写 `phoneme_state`。

---

## 4. 设置项

### 4.1 用户设置（设置页 → 每日学习节奏）

| 控件 | 字段 | 默认 | 范围 | 未设置 |
| --- | --- | --- | --- | --- |
| 每轮词数 | `wordsPerSession` | 12 | 8–16 | 0（旧语义） |
| 每天轮数 | `maxSessionsPerDay` | 10 | 1–20 | 0（旧语义） |
| 每天新词 | `newWordsPerDay` | 6 | 0–12 | -1 |
| 学习音标 | `phonemeEnabled` | 开 | 开关 | -1 |
| 每天音标 | `phonemesPerDay` | 3 | 0–6 | -1 |

- 删除"未掌握比例过高时暂停加新词"整块与"单轮最多增加 30%"说明。
- `effectiveSettings` 合并时按 `>= 0` 判断"已设置"，`0` 是合法值。
- `updateUserSettings` 写库时把 `undefined` 写成 `-1`。

### 4.2 管理模式（全局）

- "练习题型"分组：5 个词题型 + 音标辨词，各一个开关。
- 至少保留 1 个词题型；全部关闭时回退为全开并提示。
- 隐藏的题型不出现在练习、进度格、报告与毕业判定中。

---

## 5. 影响面清单

### 5.1 模型与存储

| 文件 | 改动 |
| --- | --- |
| `model/Models.ets` | 删 `ReviewState`、`Grade`；新增 `ItemState` / `TypeScore` / `GraduatedWord` / `PhonemeState` / `DayScore` / `ConsolidationChain`；`UserProfile` 加 `newWordsPerDay` / `phonemeEnabled` / `phonemesPerDay`；`Settings` 删 `pauseNewRatio` / `reviewBumpRatio` 并加新默认值；`DayState` 加 `studyRounds`、删 `lastUnmasteredRatio`；`AppState` 换数组并加 `consolidation` |
| `data/AppDatabase.ets` | `SCHEMA`（删 review、加五表）、`TABLES`、`LEGACY_COLUMN_TABLES`、`LEGACY_USER_COLUMNS`、`importAll`、`deleteUserRows`、`loadDays`、`dayBucket`、`rebuildSnapshots` / `invalidateSnapshots`、索引与留存清理、`PRAGMA user_version` 迁移 |
| `logic/StateNormalize.ets` | 新字段默认值；删旧设置默认值 |
| `data/DirtyFlags.ets` | 新增五个脏域 |
| `data/store/PersistenceStore.ets` | 快照序列化与反序列化覆盖新数组 |
| `data/store/BackupStore.ets` | 导入导出、预览、合并适配五张新表；旧备份 `reviews` 丢弃 |

### 5.2 逻辑

| 文件 | 改动 |
| --- | --- |
| `logic/Score.ets`（新） | 结算、`pass_days`、题型通过、N/A 判定、题型选择 |
| `logic/Queue.ets`（新） | 轮次构成：补考 → 今日新词复现 → 待满日 → 抽查 → 旧词 → 新词；音标额度均摊；新词闸门 |
| `logic/Graduation.ets`（新） | 毕业判定、毕业表 upsert、抽查候选与排序、补考、降级 |
| `logic/Consolidation.ets`（新） | 巩固链状态机与时间判定、整轮全量入库、幂等键 |
| `logic/PhonemePlan.ets`（新） | 音标池、排序、额度分配、卡片形态 |
| `logic/Scheduler.ets` | 删除 `ensureReview` / `applyGrade` / `dueWordKeys` / `weakWordKeys` / `reviewWordTotal` / `oldLearnedWordCards` / `newPhonemeSymbol` / `dueWordBuckets` / `masteredCount` 等旧实现；改为调用纯逻辑；保留 `random` 注入 |
| `logic/Records.ets` | 弱项改为"负分（词条，题型）按绝对值排序" |
| `logic/CardData.ets` | 轮次快照改用新队列；进度桶换"未毕业 / 待满日 / 毕业"口径；读 `studyRounds` 而非 `rounds` |
| `logic/SessionResume.ets` | `QuizItemSeed` 增加 `type` / `roundKind` / `userId`，恢复时不再随机重建 |

### 5.3 存储与视图

| 文件 | 改动 |
| --- | --- |
| `data/store/LearningStore.ets` | `gradeStudy` → `advanceCard`；`recordQuizAttempt` 写 `day_score`；音标即时计分；新增 `settleIfNeeded`、`startConsolidation`；轮次上限读 `studyRounds` |
| `data/store/CardStore.ets` | 发布配置增加新词数、音标开关、题型开关指纹；轮次上限读 `studyRounds` |
| `data/store/UserStore.ets` | `updateUserSettings` 新字段与 `-1` 哨兵；`resetUserProgress` / `resetAllData` 清五张新表 |
| `data/AppStore.ets` | `todayRounds` / `weekSessions` / `monthSessions` / `completedDays` / `reviewUrgency` 口径；新增前台/切页/跨日驱动巩固链 |
| `service/ReminderService.ets` | 去掉"音标到期"口径，改为未毕业与待抽查计数 |
| `pages/Index.ets` | 全局巩固提示层；`onPageShow` 驱动时间判定 |
| `view/TodayView.ets` | 巩固提示条；指标改为"未毕业 / 待满日 / 待抽查"；读 `studyRounds` |
| `view/StudyView.ets` | 去掉 `Grade.GOOD`，改 `advanceCard()` |
| `view/PracticeView.ets` | 待结算浅色态；抽查/补考标识；题型通过格按启用题型渲染；读 `studyRounds` |
| `view/SettingsView.ets` | 每日学习节奏改造（见 4.1）；管理模式加题型开关 |
| `view/ReportView.ets` | 毕业词数、抽查次数分布、题型通过进度（按启用题型） |
| `view/ChartView.ets` | 删除 14 天到期预测，改为抽查负载（毕业总数、今日待抽、按 `check_count` 分桶） |
| `view/LibraryDetailView.ets` | `masteredCount` → 毕业词数 |
| `view/RecordsView.ets` | 弱项口径跟随 `Records.ets` |
| `view/CardView.ets` / `view/SoundsView.ets` / `view/SoundPracticeView.ets` | 音标进度与复习入口改用 `phoneme_state`；去掉"到期"语义 |
| `data/store/DictionaryStore.ets` | 音标相关读取改用新表 |
| 各 view 内的 `this.t(...)` | 新增文案直接写在视图；`common/I18n.ets` 只有 `tr`，不要往里加文案 |

### 5.4 测试

| 文件 | 影响 |
| --- | --- |
| `Words/src/test/Scheduler.test.ets` | 大量引用旧符号，按新语义重写 |
| `Words/src/test/Records.test.ets` / `CardData.test.ets` | 构造 `ReviewState` 改为新模型 |
| `Words/src/test/Score.test.ets` / `Queue.test.ets` / `Graduation.test.ets` / `Consolidation.test.ets` / `PhonemePlan.test.ets`（新） | 纯逻辑单测，注入 `now` / `random` |
| `Words/src/test/Persistence.test.ets`（补） | 旧库迁移、备份往返、计数幂等 |

---

## 6. 实施阶段

| 阶段 | 内容 | 验收 |
| --- | --- | --- |
| P0 | 本文 + ADR 0005 + `CONTEXT.md` 术语同步 | 文档无"阶梯/永久/重学"残留 |
| P1a | `SCHEMA` / `TABLES` / 迁移 / 索引 / `day` 重建 / `user` 新列 | 旧库升级不丢数据，空库建表正常 |
| P1b | `DirtyFlags` / `PersistenceStore` / `BackupStore` / `deleteUserRows` | 备份导出导入往返一致，删用户级联干净 |
| P2 | `Score` / `Queue` / `Graduation` / `Consolidation` / `PhonemePlan` 纯函数 + 单测 | 五个模块单测全绿，不依赖 ArkUI |
| P3 | `Scheduler` 按第 1 节重写 | 队列单测全绿 |
| P4 | `LearningStore` / `CardStore` / `UserStore` / `AppStore` 接线 | 一轮完整流程（学习 → 练习 → 结算 → 毕业 → 抽查 → 补考 → 降级 → 巩固）日志可走通 |
| P5 | 视图逐个改造 | IDE 构建通过；`run-tests.ps1`、`check-i18n.ps1` 通过；真机走查 |
| P6 | 清理死符号、旧设置项、旧文案 | 全仓无 `stage` / `nextCheckAt` / `relearn` / `settled_days` 残留 |

**P1a 必须先于 P4**，**P2 必须先于 P3**。

---

## 7. 单测清单

**迁移与持久化**
1. 旧库（含 `review`、旧 `day` 列）升级后五张新表存在，`review` 已删除
2. `day` 重建后 `sessions` / `rounds` / `new_introduced` 保留
3. 用户表新列默认 `-1`，写入 `0` 后读回仍是 `0`
4. 备份导出 → 清库 → 导入，五张新表逐行一致
5. 删除用户级联清空五张新表
6. `countedRounds` 同键重复调用不重复计数

**结算**
7. 一次答对 → `net = 2`，通过
8. 错一次再答对 → `net = 1`，通过
9. 错两次再答对 → `net = 0`，不通过
10. 同一天重复结算 → 幂等
11. 跨天同名（词，题型）分别结算
12. `pass_days` 每天最多 +1，同一天多题型通过不重复加
13. 同一轮同（词，题型）第 4 次作答被拒绝

**排序与队列**
14. 未通过题型数多的词优先
15. 最低分更低的词优先
16. 同难度同时，`show_count` 少的优先
17. 答错不增加 `show_count`，但 `last_at` 更新，不会连续霸占
18. 新词只出现在第 1 轮，数量不超过 `newWordsPerDay`
19. 第 2 轮必含当天全部新词各 1 次，且不消耗新词定额
20. 未毕业积压 > `3 × wordsPerSession` 时停投新词，回落到 `2 ×` 以下恢复
21. 一轮内不重复同一个词
22. 待满日词每天只出 1 次
23. 补考排在待满日与抽查之前
24. 抽查每轮 ≤2，全天不超过额度
25. 音标额度按剩余轮次均摊，单轮 ≤2
26. 音标关闭时额度全部让给单词

**题型与毕业**
27. 出题题型 = 分数最低的未通过已启用题型
28. 隐藏题型不出题、不计入 required
29. 重新启用隐藏题型后，已通过记录直接生效
30. 连续降级 3 次记 N/A；成功出题后计数归零
31. required 全部通过但 `pass_days = 2` → 不毕业，`graduated = 0`
32. `pass_days = 3` → 毕业，删除 `item_state`
33. 全部题型第 1 天通过 → 待满日，后续两天各答对一次 → 毕业（无死锁）
34. 全部题型都 N/A → 允许毕业
35. 毕业不清空 `type_score`

**抽查**
36. 毕业不满 7 天不进候选
37. 距上次抽查不满 7 天不进候选
38. 排序：次数少 → 毕业早 → 上次抽查早
39. 答错 → `pending_recheck = 1`，`fail_count += 1`，冻结题型
40. 补考答对 → 恢复，`check_count` 不变
41. 补考答错 → 降级：`pass_day` 全清、`pass_days = 0`、`show_count = 0`、`graduated = 0`，`check_count` 保留
42. 降级词不占当天新词定额

**巩固**
43. 第 1 轮完成 → 生成 `waiting5`
44. 第 2、3 轮完成 → 不生成链
45. 超过 +30 分钟未点击 → `expired`，无第二次
46. 点击并完成 → `waiting30`，第二次在 `max(+30, 完成 +10)`
47. 第一次完成晚于 +30 分钟 → 仍发第二次
48. 第二次完成 → `done`
49. 巩固不增加 `show_count`
50. 巩固 `rounds += 1`、`study_rounds` 不变
51. 巩固作答参与当日结算
52. 只有 1 轮/天时，巩固包优先包含当天新词
53. 答案错误后展开学习卡，不追加作答

**音标**
54. 首次练习出学习卡，之后直接出题
55. 答错后下一次回到学习卡
56. 分数夹在 `[0,5]`
57. 选择按练习次数升序
58. 48 个全部 5 分时 `allPhonemesMastered = true`

---

## 8. 评审处理结果

| 来源 | 意见 | 处理 |
| --- | --- | --- |
| 教学 | 3×12 实际时长超标，建议 2×10 | **未采纳**：保留已定的 3×12，靠"每轮 8–16、每天 2–6"自行缩短 |
| 教学 | 新词当天无复现 | 采纳：第 2 轮强制复现 1 次，不占定额 |
| 教学 | 只按展现次数排序会推迟难词 | 采纳：改为难度优先、次数兜底；答错不加 `show_count` |
| 教学 | 毕业可"打卡"通过 | 采纳：改用 `pass_days ≥ 3`，同一天多题型通过只算一天 |
| 教学 | 音标 48 个全池违背教学顺序 | **未采纳**：与已定"全池、按次数"冲突，记录为后续可选项 |
| 教学 | 抽查固定 7 天覆盖稀 | **未采纳**：与已定"抽查不分阶段"冲突，记录为后续可选项 |
| 教学 | 降级清空全部进度过重 | 部分采纳：保留降级后重新毕业的闭环，`check_count` 保留；清空范围不变，便于口径统一 |
| 教学 | 5 分钟巩固不该先看学习卡 | 采纳：直接出练习卡，答错再展开学习卡 |
| 教学 | §1.5 时间边界自相矛盾 | 采纳：第二次 = `max(+30, 首次完成 +10)`，晚完成也发 |
| 工程 | 迁移链路不完整 | 采纳：P1a 显式迁移 |
| 工程 | 计数不幂等 | 采纳：快照冻结 + `countedRounds` |
| 工程 | `rounds` 拆分漏读点 | 采纳：影响面清单逐文件标注 |
| 工程 | 0 值设置存不住 | 采纳：新字段用 `-1` 哨兵 |
| 工程 | 巩固链串用户、无驱动点 | 采纳：链带 `userId`，Index / 前台 / 定时器驱动 |
| 工程 | 新表未接持久化、备份、级联 | 采纳：P1b |
| 工程 | N/A 规则无载体 | 采纳：定义 `fallback_count` 递增与归零 |
| 工程 | 结算口径含糊 | 采纳：3.1/3.2 明确定义 |
| 工程 | `day.score` 无留存与索引 | 采纳：2.5 |
| 工程 | I18n 路径写错 | 采纳：文案在各 view |

---

## 9. 仍需你确认的只剩一处

`consolidationSize`（巩固抽样数）已删除：巩固改为整轮全量回归，不再有抽样上限（见 ADR 0005 的改判记录）。
