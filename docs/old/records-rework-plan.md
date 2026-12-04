# 记录页重构 + 出错计数 + 音标按天轮转（实施计划 v4）

> 目标版本：0.1.3　基线：commit `eb723b7`
> v1 一审：PASS_WITH_REQUIRED_CHANGES（F1–F5 / I1–I9）
> v2 二审：PASS_WITH_REQUIRED_CHANGES（R1–R8）
> v3 三审：PASS_WITH_REQUIRED_CHANGES（M1–M3 + 2 处一句话）
> v4 已落入 M1–M3 与两处修正，三审声明“改完即可开工” → 评审通过，落盘为 `docs/records-rework-plan.md`。
> 记录页 tab 与过滤口径已被 `docs/records-two-tabs-plan.md` 取代（0.1.4：两 tab + 四过滤）。

## 0. 评审处置记录

### 一审（v1 → v2）

| 编号 | 问题 | 处置 |
| --- | --- | --- |
| F1 | 结算无幂等依据、跳过一天漏结算 | `day.phonemes_settled` + 遍历未结算的过去行（v3 进一步改为按 `phonemes_shown` 判定，见 R1） |
| F2 | "补考不截断"与现有截断相反、与"≤20"矛盾 | 卡位固定，补考优先占位、溢出顺延 |
| F3 | `checksToday` 口径导致双重扣减/漏扣 | 加 `graduated=1 && pendingRecheck=0` 过滤 |
| F4 | `weakItems` 是活代码 | 保留代码，仅删视图消费 |
| F5 | 五个写入点漏一个就静默清零 | 写入点清单 + 护栏测试（v3 改为 RowShape 同源，见 R8） |
| I1–I9 | 测试登记、`buildRoundPlan` 链路、额度裁剪、首次作答、备份兜底、回滚声明、分页、首轮前音标为空 | 全部落入 v2/v3 |

### 二审（v2 → v3）

| 编号 | 问题 | 处置 |
| --- | --- | --- |
| R1 | 跨天补结算依赖单值 `lastAt`，会丢历史天；结算循环缺 `userId` 过滤 | 新增 `day.phonemes_shown`，`markPhonemeShown` 时并入；结算只读该列；循环加 `userId` 过滤 |
| R2 | merge 导入给已存在 day 行补 `phonemes` 时未复位 `phonemes_settled` | 填集合的同时置 0，允许重新结算 |
| R3 | `quiz.noRound` 会挡住池 tab 练习的计数 | 计数移出 `noRound` 门，只保留 `!demo` 门 |
| R4 | `tallyAnswer` 二合一，音标分支整体门控会打坏掌握分与学习卡/练习卡判定 | 拆成 `tallyDayScore`（每次）与 `applyAttempt`（仅首次）；音标始终调 `applyPhonemeResult` |
| R5 | `ensureDailyPhonemes` 先于结算跑，用未加分的 `studyDays` 选集合 | 抽 `beginDay()` = 结算 + 选集合，两处调用；调用后 `save()` |
| R6 | 渲染路径改 `@State` 违反 ArkUI | 改派生 `pageIndex()` getter |
| R7 | 未定义 `plan.phonemes` 取几个 | `available.slice(0, quota)` + 满卡等式断言 |
| R8 | 护栏测试拿不到私有 bucket、signature 无字段名 | 抽 `data/RowShape.ets` + `data/TableDdl.ets`，签名与 bucket 同源 |

### 三审（v3 → v4）

| 编号 | 问题 | 处置 |
| --- | --- | --- |
| M1 | 毕业词会被计两次：`applyAttemptByFirstTry` 与 `applySpotResult`/`applyRecheckResult` 各调一次 | 把 `applyAttempt` 收敛成唯一写入口 `applyAttemptByFirstTry`；`Graduation` 只保留降级时的 `clearAttempts` |
| M2 | §5.4 代码块把音标额度命名为 `quota`，与抽查的 `spotRemaining` 同作用域 → 抽查恒为 0 | 改名 `phonemeQuota`；`spotRemaining` 显式用 `dailySpotQuota(...)` 计算 |
| M3 | `ensureDailyPhonemes` 未受 `phonemeEnabled` 约束，关闭音标仍会选 3 个 | `beginDay` 内 `count = phonemeEnabled ? phonemesPerDay : 0`，并加 `demo` 短路 |
| M4 | `text(row[c])` 类型不匹配（`text()` 只收 `string \| undefined`） | 改 `row[c] === undefined ? '' : String(row[c])` |
| M5 | `markPhonemeShownInDay` 未去重，同一符号会让 `study_days` +2 | 并入时 `includes` 判重 |

## 1. 背景与目标

现有"记录"页三个 tab（学习记录 / 弱项 / 收藏）：学习记录来自 `round_log` 按轮次去重摊平，弱项来自 `type_score` 负分。改为"当前学习集合 + 当天毕业 + 收藏"，并用跨天出错计数取代弱项 tab。

## 2. 最终行为

### 2.1 三个 tab

| tab | 内容 | 排序 |
| --- | --- | --- |
| 学习池 | ① `item_state` 未毕业词（稳态 ≤ `wordPoolCap`，默认 117）② `day.phonemes` 当天音标集合 ③ 今天抽查过的词（`graduated=1 && pendingRecheck=0 && lastCheckAt ∈ 今天`）④ 待补考词（`pendingRecheck=1`） | `lastAt` 倒序；`lastAt = 0` 排尾按词库顺序 |
| 当天毕业 | `graduatedAt ∈ 自然日今天` | `graduatedAt` 倒序 |
| 收藏 | 全量历史收藏 | 最后收藏的在最前（`favoriteItems`） |

- 池内 `(kind, key)` 唯一，重复取 `recheck > spot > phoneme > unfinished`
- 稳态上限 ≈ 117 + 3 + 20 ≈ **140**；`wordPoolCap` 是投放闸门而非修剪器，调小每轮词数后池子不会立即收缩
- `phonemeEnabled === false` 时 `beginDay` 的选中数量为 0，池内 ② 只保留今天已经展示过的音标（`repickDailyPhonemes(0)` 不删已展示）
- **池 tab 保留练习按钮**，作用于当前过滤后的完整列表；该按钮走 `noRound` 路径，因此 §2.3 的计数必须放在 `noRound` 门之外（R3）

### 2.2 池内过滤

- `全部`：并集
- `出错`：`errorCount > 0`，`errorCount` 倒序 → `lastAt` 倒序 → `key`
- `其它`：池内 `errorCount === 0`

### 2.3 出错计数

- 答错 `errorCount+1`、`correctStreak=0`；答对 `max(0,-1)`、`correctStreak+1`；streak 达 3 → 两者清零
- **计数门控（R3/R4）**：

  | 动作 | `applyAttempt`（出错计数） | `tallyDayScore`（`day_score`） | `applyPhonemeResult`（掌握分/`lastAt`/`lastResult`） |
  | --- | --- | --- | --- |
  | 普通轮练习（`noRound=false`） | 首次作答一次 | 每次作答 | 音标每次作答 |
  | 池 tab / 收藏练习（`noRound=true`） | **首次作答一次** | 不写 | 音标每次作答 |
  | 演示模式（`demo=true`） | 不写 | 不写 | 不写 |
  | 学习卡 `advance()` | 不参与 | — | — |

- 宿主选择：未毕业词 → `item_state`；已毕业词（含抽查/补考/池内练习）→ `graduated_word`；音标 → `phoneme_state`
- **唯一写入口（三审 M1）**：`applyAttempt` 只允许由 `applyAttemptByFirstTry` 调一次；`applySpotResult` / `applyRecheckResult` **不再**调它，否则普通轮里的抽查/补考词会被记两次
- 宿主缺失（池内练习时词条已被删）→ no-op，**不 `ensureItemState`、不断言**，避免凭空造出未毕业行
- “首次作答”= `item.attempts === 1`，与 `applyCheckOutcome` 的 `firstTry` 口径一致
- 毕业 / 重置进度 / 删用户：行删除即归零
- 补考答错降级：`clearAttempts(graduated_word)`，重建的 `item_state` 从 0 起

### 2.4 音标按天轮转

- `day.phonemes`：当天选中的集合（`ensureDailyPhonemes` 幂等写入）
- `day.phonemes_shown`：当天**实际被排进普通轮**的音标（`markPhonemeShown` 调用点并入，`claimRoundCount` 保证每轮只写一次）。从音标 tab 单独练的音标只更新 `phoneme_state.lastAt`，**不计入学习天数**（口径由此唯一确定）
- 选题依据 `study_days` 升序、同值随机；`show_count` 保留仅作统计
- 次日结算（`settlePhonemeDays`，R1）：遍历 `date < 今天 && phonemes_settled = 0 && userId === 当前用户` 的 day 行，对该行 `phonemes_shown` 中的每个符号，若当前 `errorCount === 0` 则 `study_days = (study_days + 1) % 65536`；随后把该行 `phonemes_settled` 置 1。**不依赖 `phoneme_state.lastAt`，跳过的天不会漏计**
- "某天错多于对则不计数"落地为：结算那一刻 `errorCount > 0` 就不计（`errorCount` 是跨天运行值）
- 改 `phonemesPerDay` / `phonemeEnabled`：`repickDailyPhonemes` 立即重选，保留今天已展示（`lastAt` 落在今天）的、只补差额、减小时不删
- 设置页"每天音标"下方加说明文字

### 2.5 抽查 / 补考的名额与卡位

```
今日已消耗名额 = checksToday + spotBacklog
今日剩余名额   = max(0, dailySpotQuota − 上述两项)
```

- `checksToday`（R3 一审修正）：`graduated === 1 && pendingRecheck === 0 && lastCheckAt ∈ 今天`
- `spotBacklog` = `pendingRecheck === 1` 的数量
- 守恒验算：抽查答对 +1/0；抽查答错 0/+1；补考答对 +1/−1；补考答错降级 0/0
- **名额是"当前占用快照"，不是预算**：降级词释放名额后当天可多抽一个别的词，这是策略而非偏差
- 抽查答错刷新 `lastCheckAt = now`（仅用于排序与名额判定；不影响 7 天窗口，`pendingRecheck === 1` 已排除出候选）
- 卡位：每轮固定 `wordsPerSession`，补考优先占 `wordSlots`、溢出顺延下一轮；历史遗留超额只暂停新增抽查，池内如实显示

## 3. 代码锚点（两审已核对）

| 事实 | 位置 |
| --- | --- |
| 学习池上限 = 每轮 × 10 | `logic/Queue.ets:13` |
| 音标预留 10%、额度小时回补 | `logic/Queue.ets:18` |
| 补考按 `wordSlots` 截断 | `logic/Queue.ets:180` |
| 抽查单轮 ≤2、按剩余额度取 | `logic/Queue.ets:196` |
| 音标额度均摊 | `logic/Queue.ets:92` |
| `phonemesShownToday` 统计全部 `lastAt` | `logic/Queue.ets:73` |
| 抽查额度公式 | `logic/Graduation.ets:124` |
| `checksToday` 只看 `lastCheckAt` | `logic/Graduation.ets:131` |
| 抽查答错不刷 `lastCheckAt` | `logic/Graduation.ets:162` |
| 补考答对刷 / 答错降级 | `logic/Graduation.ets:179` / `:184` |
| `pickPhonemes` 按 `showCount` | `logic/PhonemePlan.ets` |
| `applyPhonemeResult` 兼管掌握分/`lastAt`/`lastResult` | `logic/PhonemePlan.ets:98` |
| `displayModeFor` 依赖 `lastResult` | `logic/PhonemePlan.ets:78` |
| `tallyAnswer` 二合一 | `data/store/LearningStore.ets:846` |
| `noRound` 门控 | `data/store/LearningStore.ets:886`、`:862` |
| `noRound=true` 的入口 | `startMixedPractice` `:799`、`startQuickReview` `:788` |
| 音标单独练习 | `data/store/LearningStore.ets:1243` `gradePhoneme` |
| 每轮入口 | `data/store/LearningStore.ets:524` `startRound` |
| `RoundContext` 组装 | `logic/Scheduler.ets:1148` `buildRoundPlan` |
| 用户设置更新 | `data/store/UserStore.ets:124` |
| DDL 与签名 | `data/AppDatabase.ets:23-112`、`:223` |
| 结构迁移 | `data/AppDatabase.ets:410`，受 `DB_VERSION` 控制 |
| day 行唯一出口 | `data/AppDatabase.ets:2318` `dayBucket` |
| `syncDays` 逐行 REPLACE | `data/AppDatabase.ets:1155` |
| 备份合并 days | `data/store/BackupStore.ets:197` |
| `normalizeState` 只兜 day 字段 | `logic/StateNormalize.ets:184` |
| 记录页 `onRevisionChanged` 无条件归零 | `view/RecordsView.ets:37` |
| `weakItems` 的真实消费者 | `data/store/LearningStore.ets:442` |

## 4. 数据模型变更

### 4.1 新列

```sql
ALTER TABLE item_state      ADD COLUMN error_count      INTEGER NOT NULL DEFAULT 0;
ALTER TABLE item_state      ADD COLUMN correct_streak   INTEGER NOT NULL DEFAULT 0;
ALTER TABLE phoneme_state   ADD COLUMN error_count      INTEGER NOT NULL DEFAULT 0;
ALTER TABLE phoneme_state   ADD COLUMN correct_streak   INTEGER NOT NULL DEFAULT 0;
ALTER TABLE phoneme_state   ADD COLUMN study_days       INTEGER NOT NULL DEFAULT 0;
ALTER TABLE graduated_word  ADD COLUMN error_count      INTEGER NOT NULL DEFAULT 0;
ALTER TABLE graduated_word  ADD COLUMN correct_streak   INTEGER NOT NULL DEFAULT 0;
ALTER TABLE day             ADD COLUMN phonemes         TEXT    NOT NULL DEFAULT '';
ALTER TABLE day             ADD COLUMN phonemes_shown   TEXT    NOT NULL DEFAULT '';
ALTER TABLE day             ADD COLUMN phonemes_settled INTEGER NOT NULL DEFAULT 0;
```

- `DB_VERSION: 1 → 2`；`migrateExtraColumns(store)` 四张表逐个 `columnsOf()` 判缺再 `ALTER`，幂等
- `day.phonemes` 当天集合；`day.phonemes_shown` 当天实际进轮次的音标；`day.phonemes_settled` 是否已结算
- 迁移后所有历史 day 行 `settled=0`：首次 `beginDay` 会把它们一次性结算，因 `phonemes_shown` 为空而为空操作，只把 `settled` 置 1。**注意**：`daySignature` 纳入新字段后，所有历史行签名变化，首次 flush 会逐行 REPLACE 一次（`syncDays` 是逐行 `insert`），属预期行为，不是异常
- v1 库的 `day` 表不会走 `rebuildDayTable`（它在 `study_rounds` 存在时 return），必须靠 `migrateExtraColumns`

### 4.2 模型字段

| 接口 | 新增 |
| --- | --- |
| `ItemState` | `errorCount`、`correctStreak` |
| `PhonemeState` | `errorCount`、`correctStreak`、`studyDays` |
| `GraduatedWord` | `errorCount`、`correctStreak` |
| `DayState` | `phonemes: string[]`、`phonemesShown: string[]`、`phonemesSettled: number` |

### 4.3 行形状同源（R8，替代原护栏方案）

新增两个**纯模块**（不 import `@kit.ArkData`）：

- `data/TableDdl.ets`：把 `ITEM_STATE_DDL` / `PHONEME_STATE_DDL` / `GRADUATED_WORD_DDL` / `DAY_DDL` 等常量搬出 `AppDatabase`（纯字符串，`AppDatabase` 改为 import）
- `data/RowShape.ets`：

```ts
export const ITEM_STATE_COLUMNS: string[] = [
  'user_id', 'word_key', 'pass_days', 'last_pass_day', 'show_count', 'last_at', 'created_day',
  'error_count', 'correct_streak'
];
export function itemStateRow(s: ItemState): Record<string, string | number>;
// 其余三张表同构：PHONEME_STATE_COLUMNS / GRADUATED_WORD_COLUMNS / DAY_COLUMNS + 对应 *Row()
```

- `*Signature()` 改为 `COLUMNS.map((c) => row[c] === undefined ? '' : String(row[c])).join(SEP)` → **签名与 bucket 同源，不可能漂移**（`text()` 只接受 `string | undefined`，不能直接喂 `string | number`）
- 五个写入点改用 `*Row()`：`dayBucket`（`day` 的唯一出口）、`insertDays`、`syncDays`、`insertItemStates` / `syncItemStates`、以及 phoneme/graduated 的对应项
- 由此消除"漏列且编译器不报错"的整类风险

### 4.4 兜底

- `logic/StateNormalize.ets`：新增三段循环，为 `itemStates` / `phonemeStates` / `graduatedWords` 补计数默认 0；`days` 补 `phonemes: []`、`phonemesShown: []`、`phonemesSettled: 0`
- `BackupStore.applyBackup` 的 `days` 合并（`:197`）：行已存在且目标 `phonemes` 为空、来源非空时，填入 `phonemes` 并 **`phonemesSettled = 0`**（R2），使该天可重新结算；只影响 `study_days`，不动其他列
- `day.phonemes` / `day.phonemes_shown` 解码 try/catch，失败按 `[]` 并 `reportError`

## 5. 纯逻辑

### 5.1 新增 `logic/ErrorStats.ets`

```ts
export interface AttemptStat { errorCount: number; correctStreak: number; }
export const STREAK_CLEAR: number = 3;
export function applyAttempt(stat: AttemptStat, correct: boolean): void;
export function clearAttempts(stat: AttemptStat): void;
export function isErrored(stat: AttemptStat): boolean;
```

不变式：`errorCount >= 0`；`0 <= correctStreak < 3`；达 3 时两者为 0。

### 5.2 新增 `logic/TodayPool.ets`

```ts
export const POOL_ALL = 'all'; export const POOL_ERROR = 'error'; export const POOL_OTHER = 'other';
export type PoolSource = 'unfinished' | 'phoneme' | 'spot' | 'recheck';

export interface PoolEntry {
  kind: ItemKind; key: string; source: PoolSource; errorCount: number; lastAt: number;
}

export function poolEntries(state, userId, day, dayStart, dayEnd): PoolEntry[];
export function filterEntries(list: PoolEntry[], mode: string): PoolEntry[];
export function sortEntries(list: PoolEntry[], mode: string, libraryOrder: string[]): PoolEntry[];
export function graduatedToday(state, userId, dayStart, dayEnd): CardTarget[];
```

- `libraryOrder`：`userLibraries()` 依次摊开 `units[].words` 并 `normWord` 去重；缺失 key 排尾按 `localeCompare`
- `lastAt`：`item_state.lastAt` / `phoneme_state.lastAt` / `graduated_word.lastCheckAt > 0 ? lastCheckAt : graduatedAt`

### 5.3 改 `logic/PhonemePlan.ets`

```ts
export const STUDY_DAYS_WRAP: number = 65536;
export function dayRangeOf(dayText: string): { start: number; end: number };   // 本地日口径，与 todayKey() 一致
export function pickPhonemes(state, userId, count, random?): string[];         // 排序键 = studyDays
export function ensureDailyPhonemes(state, userId, day, count, random?): string[];
export function repickDailyPhonemes(state, userId, day, count, dayStart, dayEnd, random?): string[];
export function settlePhonemeDays(state, userId, today: string): number;       // 只读 phonemes_shown
export function markPhonemeShownInDay(day: DayState, symbols: string[]): void; // 去重后并入 phonemesShown
```

- `settlePhonemeDays` 遍历 `state.days` 中 `userId` 匹配、`date < today`、`phonemesSettled === 0` 的行，结算后置 1，**幂等**
- 新增 `beginDay(userId, now)`（放在 `LearningStore`）：`demo` 时直接返回；`settlePhonemeDays()` → `ensureDailyPhonemes(count)`（`count = cfg.phonemeEnabled ? cfg.phonemesPerDay : 0`）→ `save()`，作为唯一的日初始化入口（R5/M3）

### 5.4 改 `logic/Queue.ets` + `logic/Scheduler.ets`

```ts
// buildRound 内音标部分
const shownToday = phonemesShownToday(ctx);            // 统计范围限定为 ctx.dailyPhonemes 成员
const available = ctx.dailyPhonemes.filter((s) => !shownToday.has(s));
const phonemeQuota = Math.min(roundPhonemeQuota(roundIndex, maxSessionsPerDay, phonemesPerDay,
  shownToday.size, phonemeEnabled), available.length);
const wordSlots = Math.max(0, ctx.wordsPerSession - phonemeQuota);
const picked = available.slice(0, phonemeQuota);       // R7：显式取几个

// 抽查部分：不要复用 phonemeQuota（三审 M2）
const spotRemaining = Math.max(0,
  dailySpotQuota(ctx.wordsPerSession, ctx.maxSessionsPerDay)
  - checksToday(state, ctx.userId, ctx.dayStart, ctx.dayEnd)
  - spotBacklog(state, ctx.userId));
```

- 集合耗尽时额度自然让给单词（新增行为，原实现从 48 池永远挑得够）
- `RoundContext` 新增 `dailyPhonemes: string[]`；`Scheduler.buildRoundPlan` 新增同名参数并透传
- 新增 `spotBacklog(state, userId): number`；`spotRemaining` 按上式用 `dailySpotQuota(...)` 计算，**不得复用 `phonemeQuota`**（同名会让抽查恒为 0）
- `spotQuotaLeft`（`Scheduler.ets:1293`）按新口径同步，避免以后接 UI 时显示与实际不符

### 5.5 改 `logic/Graduation.ets`

- `checksToday` 加 `graduated === 1 && pendingRecheck === 0`
- `applySpotResult`：只在答错分支补 `lastCheckAt = now`，**不再调 `applyAttempt`**（计数由 `applyAttemptByFirstTry` 独占，三审 M1）
- `applyRecheckResult`：答对不计数；答错（降级）`clearAttempts(word)`（降级可能发生在 `attempts === 3`，与首次计数不同源，必须保留）

## 6. 写入点与调用链

| 位置 | 改动 |
| --- | --- |
| `LearningStore.recordQuizAttempt`（`:886`） | 拆两半：`if (!demo) applyAttemptByFirstTry(item, item.attempts === 1)`（**不受 `noRound` 限制**，R3）；`if (!demo && !quiz.noRound) tallyDayScore(...)` |
| `LearningStore.tallyAnswer` | 拆成 `tallyDayScore`（单词写 `day_score`；音标调 `applyPhonemeResult`，**每次**都调，R4）与宿主计数（仅首次，经 `applyAttemptByFirstTry`） |
| 新增 `applyAttemptByFirstTry` | 按宿主分派：`item_state` / `graduated_word` / `phoneme_state` |
| `LearningStore.gradePhoneme`（`:1243`） | 音标单独练习：`applyPhonemeResult` 每次都调；`applyAttempt` 每题一次 |
| `applyAttemptByFirstTry` | 唯一计数入口：按宿主分派 `item_state` / `graduated_word` / `phoneme_state`；宿主缺失 no-op；`demo` 不写 |
| `LearningStore.startRound`（`:524`） | 首行 `beginDay(userId, now)`；`dayState.phonemes` 传入 `buildRoundPlan` |
| `LearningStore.markPhonemeShown` 调用点（`:565`） | 追加 `markPhonemeShownInDay(dayState, plan.phonemes)` |
| `TodayView` / `RecordsView` 的 `aboutToAppear` | 调 `beginDay()`（结算 + 选集合 + save），保证首轮前记录页也有音标集合（R5/I9） |
| `UserStore.updateUserSettings`（`:124`） | `phonemesPerDay` / `phonemeEnabled` 变化 → `repickDailyPhonemes` → `save()` |
| 毕业 / 重置 / 删用户 | 无代码改动（行删除即清零） |

## 7. 视图

### 7.1 `view/RecordsView.ets`（重写）

- `TAB_POOL` / `TAB_GRADUATED` / `TAB_FAVORITE`；`POOL_MODES = [POOL_ALL, POOL_ERROR, POOL_OTHER]`；`PAGE_SIZE = 20`
- 状态：`tab`、`mode`、`page`、`pinTick`、`lastUserId`
- **分页夹取用派生 getter**（R6）：`private pageIndex(): number { return Math.min(this.page, Math.max(0, this.pages() - 1)); }`；取数、`pager()` 文案、`onOpenCards` 的绝对索引全部走 `pageIndex()`；只在翻页回调里夹取 `this.page`，**渲染路径不写 `@State`**
- `onRevisionChanged`：与 `lastUserId` 比较，仅用户变化时 `page = 0`
- 行：标题（单词 / `/ipa/`）+ IPA 或音标两例词；`×N` 用 `Palette.warning`；毕业行 `HH:mm`；`spot` / `recheck` 小标签；右侧收藏、喇叭、练习（仅池 tab）
- 点行：`onOpenCards(当前过滤后完整列表, index)`
- 空态文案按 tab / mode 区分

### 7.2 `view/SettingsView.ets`

- "每天音标"下方说明（inline `this.t(en, zh)`，无 key 体系）：
  中「修改后今天要学的音标会立即重新选择，已经学过的保留。」
  英 `Changing this re-picks today's sounds right away; sounds you already studied stay.`

## 8. 删除项

| 删 | 保留 |
| --- | --- |
| 弱项 tab、`weakList()`、弱项专用分支 | `logic/Records.ets` 的 `weakItems`（`LearningStore.weakWordKeysOf` 在用） |
| `orderRounds()` / `flattenRounds()` 及其单测 | `favoriteItems` / `sliceFrom` / `wordItemsOnly` / `phonemeItemsOnly` / `buildMixedQuiz` |
| — | `round_log` 写入与备份（仅移除展示层消费） |

`Index.ets` 的 `weak-study` 路由被收藏学习复用，不动。

## 9. 测试计划

新增（**每个文件都要登记到 `test/List.test.ets`**）：

| 文件 | 关键用例 |
| --- | --- |
| `ErrorStats.test.ets` | 错 +1 / 对 −1 / 不为负 / 连对 3 清零 / 错打断 streak / 清零后重新累计 |
| `ErrorStats` 不变式补充 | 一次作答只触发一次 `applyAttempt`：抽查词首次答对时 `errorCount` 只 −1、`correctStreak` 只 +1（三审 M1）；音标重答时 `errorCount` 只 +1 但掌握分照跌 |
| `PhonemeDay.test.ets` | `studyDays` 升序选题（可注入随机）/ 65535→0 回绕 / 结算只读 `phonemesShown` / 同一天两次 `beginDay` 只 +1 / 跳过一天仍结算 / 多用户不串行结算 / 重选保留已展示 / 减数量不删已展示 |
| `TodayPool.test.ets` | 四类来源并集与去重优先级 / `all` 排序（`lastAt=0` 排尾）/ `error` 排序 / `other` 过滤 / 毕业列表自然日首尾毫秒边界 |
| `RowConsistency.test.ets` | 四张表：`Object.keys(row()).sort()` 深度等于 `*_COLUMNS`；`*_COLUMNS.length` 等于 `parseColumns(*DDL)` 的列数（`Object.keys` 对 Record 可用，比较前必须 `sort()`） |
| `Queue` 补充 | `plan.phonemes = available.slice(0, quota)` 后 `words.length + phonemes.length === wordsPerSession`；`spotBacklog` 扣减名额 |

修改：

- `Queue.test.ets`：`RoundContext.dailyPhonemes`、音标来源改集合、补考仍受 `wordSlots` 截断
- `PhonemePlan.test.ets`：`picks_by_show_count_ascending` 改按 `studyDays`
- `RoundContent.test.ets` / `SchedulerFlow.test.ets`：`buildRoundPlan` 新参数
- `Records.test.ets`：删 `orderRounds` / `flattenRounds` 用例，保留 `weakItems` 用例
- `Graduation.test.ets`：`checksToday` 新口径、`applySpotResult` 刷新与计数、`applyRecheckResult` 降级清零
- `LearningStore` 相关（`RoundContent` / `CardData` 等）：补"`noRound` 练习仍计数""音标重答只 +1 但掌握分照跌"

## 10. 实施顺序（每阶段一个提交，独立验证）

1. **数据层**：模型字段 → `data/TableDdl.ets` + `data/RowShape.ets` 抽取 → DDL → `migrateExtraColumns` → 五个写入点改 `*Row()` → 签名同源 → `normalizeState` → `RowConsistency` 测试
   验证：`assembleHap` + `run-tests.ps1`（现有 268 + 新护栏全绿）
2. **纯逻辑**：`ErrorStats` / `TodayPool` / `PhonemePlan`（含 `dayRangeOf`、`settlePhonemeDays`）/ `Queue` 的 `available` 与 `spotBacklog` + 单测（不接线）
3. **接线**：`LearningStore`（`beginDay` / 拆 `tallyAnswer` / `noRound` 门调整 / `phonemesShown` 并入）/ `Scheduler.buildRoundPlan` / `Graduation` / `UserStore` + 既有测试修正
   验证：`run-tests.ps1` + `assembleHap`
4. **视图**：`RecordsView` 重写 + `SettingsView` 文案 + `TodayView`/`RecordsView` 的 `beginDay`
   验证：`assembleHap` + `check-i18n.ps1`
5. **清理与文档**：删视图弱项消费与 `orderRounds`/`flattenRounds`、更新 `docs/daily-learning-plan.md` 规则表与 `docs/TODO.md`、落盘本计划
   验证：全量三件套 + 诊断零告警

## 11. 风险与回滚

| 风险 | 缓解 |
| --- | --- |
| 音标调度换代 | 老用户 `study_days` 全 0，首次随机均匀；真机观察 2 天轮转 |
| `DB_VERSION` 2 迁移 | `ALTER ADD COLUMN` 不破坏数据；幂等；失败走既有 catch + `reportError`；首次 flush 会逐行重写历史 day 行（预期） |
| 抽查名额收紧 | 补考存量大会短期减少新抽查，属设计意图；真机确认 |
| 池子实时变化 | 今天毕业的词移出池子（已确认 Q13） |
| 数据量 | 稳态 ~140 条，20/页 |

**回滚说明**：回滚 = **新列数据丢弃**。旧代码的 `sync*` 用 `ON_CONFLICT_REPLACE` + 不含新列的 bucket，每次落盘会把 `error_count` / `study_days` / `phonemes*` 重置为默认值。因此回滚只适用于上线前，上线后需前向修复。

## 12. 真机回归清单

1. 覆盖安装：未毕业词 / 音标 / 收藏 / 毕业列表 / 自建词仍在；`phonemes` 为空的当天可正常开轮
2. 一轮学习：抽查答错 → 下一轮变补考 → 答对解除 / 答错降级（计数清零、`item_state` 重建）
3. 待补考攒满名额：当天不再新增抽查；池内如实显示；补考溢出顺延而非顶爆 12 卡位
4. **池 tab 点"练习"**：答错后 `×N` 增加（验证 `noRound` 门已放开）
5. 设置每天音标 3→5→2：集合立即变化，已展示的始终保留
6. 记录页：三 tab、三过滤排序与 `×N`；进卡片组返回后页码保持
7. 跨零点：毕业 tab 归零；昨天集合被结算且只 +1 一次
8. 备份导出 → 清空 → 导入：当天集合、`phonemesShown`、出错计数完整恢复

## 13. 决策日志

| 编号 | 结论 |
| --- | --- |
| Q6–Q24 | 见 v1/v2：三 tab、跨天出错计数、音标每日随机 + 学习天数轮转、抽查/补考进池并占抽查名额、卡位固定、毕业按自然日、池子实时视图 |
| V2-1 | 同题多次作答只计首次 |
| V2-2 | 卡位固定 12，多余补考顺延 |
| V2-3 | 挂载时幂等 `beginDay`，首轮前也有音标集合 |
| V2-4 | 池 tab 保留练习按钮 |
| V3-1 | 学习天数以 `day.phonemes_shown`（实际进轮次）为准，单独练音标不计 |
| V3-2 | 出错计数不受 `noRound` 限制，只受 `demo` 限制 |
| V3-3 | 签名与 bucket 由 `RowShape` 同源派生，砝绡漏列 |
| V4-1 | `applyAttempt` 唯一写入口为 `applyAttemptByFirstTry`，`Graduation` 只保留降级时的 `clearAttempts` |
| V4-2 | 音标额度锛 `phonemeQuota`，与抽查名额的 `spotRemaining` 严格分开计算 |
| V4-3 | 关闭音标时 `beginDay` 选中数为 0，池内只保留已展示的音标 |

## 14. 实施状态（2026-11-28 完成编码）

| 阶段 | 提交 | 内容 |
| --- | --- | --- |
| 1 | `2cf21b8` | 数据层十列、`RowShape`/`TableDdl` 同源、`DB_VERSION 2`、`RowConsistency` 护栏 |
| 2 | `f07e721` | `ErrorStats` / `TodayPool` / `PhonemePlan` 纯逻辑 + 3 个测试文件 |
| 3 | `afe1404` | 接线：`beginDay`、计数拆分、音标集合与抽查名额、设置重选 |
| 4 | `dbac9aa` | `RecordsView` 三 tab 重写、设置页说明、首页/记录页 `beginDay` |
| 5 | 本提交 | 删 `orderRounds`/`flattenRounds` 及其单测、文档同步 |

**实际落地与计划的差异**

1. `Queue` 的改动从阶段 2 挪到阶段 3：`RoundContext.dailyPhonemes` 与 `Scheduler.buildRoundPlan` 是同一个原子改动，拆开会让音标在中间态直接空转。
2. `ErrorStats` 从"传对象进去改字段"改成**值语义**：ArkTS 不支持结构化类型，`ItemState` 不能传给 `(stat: AttemptStat)`。
3. 计数入口实际命名为 `applyStatCount`（计划里叫 `applyAttemptByFirstTry`）。
4. `RecordsView` 的列表在 `refresh()` 里预计算并缓存（`@State poolCache` 等），而不是在渲染期现算 —— 词库上万词时 `libraryOrderOf` 的开销不适合每帧跑。
5. `phonemesShownToday()` 被 `shownInDailySet()` 取代后删除（无调用方）。

**验证**：`run-tests.ps1` 268 → 303 全绿；`assembleHap` BUILD SUCCESSFUL；`check-i18n.ps1` 通过；诊断零告警。

**待真机验收**：见 §12 的 8 条。
