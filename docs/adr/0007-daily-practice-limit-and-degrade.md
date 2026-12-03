# 轮口径考查、天数占比进度与断档退化

## Status

accepted（2026-12-03）。取代 [0006](0006-round-plan-and-graduation-spec.md) 的「学习天数衰减」与「进度加权公式」，其余口径仍按 0006。
同日第一版曾以「每天每词 3 次练习」为单位，本轮改成「轮」为单位：次数口径会被同轮重试污染，且巩固、记录页练习能绕过轮次。

## 背景

0006 的规则里有三处与实际学习节奏冲突：

1. **题型「通过」太松**：某一轮净分为正就永久算通过，之后错再多也不撤销，一个词可以靠运气凑满六个题型。
2. **进度条只有台阶**：题型先凑满就能到 75%，界面上看着「快毕业了」，实际还差两天；「每天 3 次」又让同一个词一天里反复出现。
3. **退化靠扣天数**，今天先打开 App 就会把当天的 +1 抵掉。

本次把三件事收进同一条时间轴：**一轮算一次考查，一天算一次成功，N 天毕业**。

## 一、题型通过

| 项 | 规则 |
|---|---|
| 判定 | 该（词，题型）**累计**答对次数 > 答错次数 |
| 落点 | `type_score.score` 语义改为 `答对 − 答错`；`score > 0` 即通过 |
| 粘性 | 通过后不撤销，只有退化为新词时清零 |
| 旧数据 | `pass_day` 保留不重算；旧 `score`（`2×对 − 错`）量级偏大，只影响「取最低分题型」的排序 |

出题优先级仍按 `score` 升序取未通过题型里最低的那个。

## 二、一轮 = 一次考查

| 项 | 规则 |
|---|---|
| 单位 | 一个词在某轮出现过（并作答）一次 = 一次考查 |
| 轮胜负 | 该轮该词 答对 > 答错 → 成功轮，否则失败轮 |
| 每天常态轮数 | 2 轮（`ROUNDS_PER_WORD_PER_DAY`） |
| 答对即收工 | 当天已净胜（成功轮 > 失败轮）的词不再进新轮 |
| 补考 | 上一轮失败且当天轮数 < 2 的词，下一轮优先出场（每轮最多 2 个） |
| 放宽准入 | 当天已用满 2 轮且仍未净胜的词，只在卡位填不满时按「进度降序 + 同进度随机」回填 |
| 不计轮 | 巩固、弱项、记录页一键练习：占「总练习 ≤ 3 次」，但**不算轮、不算当天胜负**，只影响题型 |
| 每天轮次设置 | 不阻断新轮（取消「今日额度已满」），只作为抽查额度的预算基准 |

字段：`item_state.day_round_day` / `day_round_count` / `day_rounds_won` / `day_rounds_lost` / `day_last_round_failed`；
音标侧同构（`phoneme_state.day_round_day` / `day_round_count`）。跨天由 `day_round_day` 判定后整体归零。
词的写入点是 `recordRoundOutcome`，音标的写入点是轮末 `recordPhonemeRounds`。

## 三、当天固定学习池

`DayState.poolWords` / `poolPhonemes` / `poolReady`。第一次进入当天（`beginDay`）生成一次，当天不再变。

```
容量 = 每轮词数 × 10（默认 12 × 10 = 120），词与音标合起来算
顺序 = 今日新词名额 → 补考词 → 今日到期抽查 → 未毕业旧词（按难度） → 仍不满：继续引新词
```

- 池子只装「能被练到」的项：未到期、也不是补考的毕业词不当成员，只在卡位不足时补位。
- 新词候选由池子自己从词库取（`newWordCandidates`），与入口无关：复习轮进当天也会把今日新词装进池子。
- 「不够的用新词补满」的副作用：词库小的时候，每天实际引入的新词会多于「每天新词数」设置。

轮次只从池里取：

| 顺序 | 内容 |
|---|---|
| 1 | 补考（抽查失败挂起的毕业词） |
| 2 | 池内还没引入的新词（第一轮一定会引入） |
| 3 | 上一轮失败的词，每轮最多 2 个 |
| 4 | 今天 0 轮的词：待满日优先，其次按难度 |
| 5 | 抽查：用预留卡位，单轮最多 2 个且受当日额度约束 |
| 6 | 兜底：轮数用完但未净胜的词，按进度倒序回填 |
| 7 | 池子不够就同轮重复，保证卡位数 |

- 音标：只从 `poolPhonemes` 取；前三轮至少 1 个；**同一音标一天最多 2 轮**。
- 池内每一项都至少练过一次之后，后续轮次改为「未毕业词全随机」（继续练，不再受池子约束）。

## 四、一天的判定与毕业

```
当天该词 成功轮数 > 失败轮数  →  pass_days += 1（同一自然日只加一次）
pass_days >= 要求天数 且 当天已净胜  →  当场毕业
```

2 轮的日子里 1 胜 1 负是平局，不算成功天；不放宽成 `>=`，否则两轮各错一次也算一天。

## 五、首页「真实进度」（可选开关）

设置里勾选后，首页状态框中央的「未开始 / 已完成」换成圆环 + 百分比：

```
分母 = 当天固定池的大小（poolWords + poolPhonemes，去重）
分子 = 池内今天练过的项：词看今天有没有作答，毕业词看当天抽查/补考，音标看当天作答
```

- 分母与词库总量无关，也不会随当天进度收缩：池子建好就固定。
- 分子只看「练没练过」，不看成败；普通轮、巩固、记录页一键练习、弱项练习都算（共用 `day_practice_*`）。
- 池子没建好或为空（分母 0）时不画环，仍显示「未开始」。

## 六、毕业进度

```
typePart = 已通过题型 / 必修题型
dayPart  = min(1, (成功天数 + (当天已净胜且未满天数 ? 0.9 : 0)) / 要求天数)
progress = floor(min(typePart, dayPart) × 100) / 100
```

- 取两个条件的**短板**而不是相乘：题型没齐时不能把条子撑到 100%（旧乘法式在「4 天 + 只过 5/6 题型」时会显示 100%）。
- 当天预支只在「当天已净胜」时放 0.9 天：赢下当天条子立刻向前，但取不到下一个整格，结算后才归位；只增不减，不会因为答错往回缩。
- 向下取整到整百分点：2/3 显示 66%，不允许四舍五入成 67%。
- 记录页在条子右侧补「x/N 天」，题型没齐时再补「题型 k/m」。

## 七、退化为新词

两条触发条件，命中任一即回炉：

1. 连续 `DEGRADE_IDLE_DAYS`（5）天没有练成功——当天没净胜、或当天完全没练都算没练。
2. 从 `learn_start_day` 起满 `DEGRADE_MAX_LEARN_DAYS`（15）天仍未毕业。

- `noPassStreak` 记「连续没练成功的天数」，不再用于扣天数；0006 的 `decayStudyDays` 与宽容一天机制整体删除。
- `learn_start_day` 是新列：`materializeWord` 写入首日，退化时清空，由下次练习重新起算。**不能直接用 `created_day` 算年龄**，否则回炉后的词天天都会被判「已学满 15 天」，永远学不动。
- `created_day` 保留：它承担「是否占用当天新词定额」的记账。

## 八、数据迁移

`item_state` 新增 `day_practice_day/count/mark`、`learn_start_day`、`day_round_day/count`、`day_rounds_won/lost`、`day_last_round_failed`；
`phoneme_state` 新增 `day_round_day` / `day_round_count`；`day` 新增 `pool_words` / `pool_phonemes` / `pool_ready`；
`DB_VERSION` 7 → 9。旧库按 `addMissingColumns` 补列，`StateNormalize` 对内存旧存档补齐同样的默认值。
`learn_start_day` 为空表示「本轮学习起点未知」，此时只按断档 5 天退化；`day_round_day` 为空表示当天还没有轮记录。

## 九、测试

- `Score.test.ets`：题型通过 = 累计对>错（`wrong_then_correct_is_not_enough`）、轮胜负推天数、`tied_day_does_not_count`。
- `Graduation.test.ets`：`day_counts_only_when_won_rounds_beat_lost_rounds`、退化三条（断档 5 天 / 学满 15 天 / 回炉后重新起算）。
- `RoundPlanner.test.ets`：`failed_round_word_gets_priority`、`won_today_word_stays_out_of_new_round`、
  `exhausted_word_fills_leftover_slots_by_progress`、`daily_practice_limit_skips_word_in_new_round`。
- `TodayPool.test.ets`：`progress_never_exceeds_day_share`、`daily_practice_limit_skips_word_in_new_round` 之外的进度与分布用例按短板公式重算。
- `Consolidation.test.ets`：巩固作答进结算、影响题型，但不推天数。
- `DirtyMarking.test.ets`：`mixed_practice_counts_toward_daily_limit`、补结算历史日期带轮胜局。

## 十、已知副作用

- **节奏变慢**：2 轮/天 + 当天净胜才 +1 天，N=3 实际要 3 个净胜天，中间任何一天 1 负就白练一天；15 天攒不够会退化。
- **题型门槛变严**：累计对>错，反复错的题型可能永远过不了，只能等 15 天退化回收。
- **巩固不推天数**：在巩固里把题型刷全过，进度条也只动题型那一半。
- **每天轮次设置退化成预算**：调小不再卡住新轮，只会少抽几只老词。
- 「待毕业阈值」在 3 天要求下只对满分边界的词有意义（题型全过且天数将满）。
