# 每日练次上限、天数占比进度与断档退化

## Status

accepted（2026-12-03）。取代 [0006](0006-round-plan-and-graduation-spec.md) 的 §学习天数衰减 与 §进度加权公式，其余口径仍按 0006。

## 背景

0006 的规则里有两处与实际学习节奏冲突：

1. **没有单日练次上限**：同一个词可以在一天里被反复抽到，连续多轮都能凑够题型通过，把「天数」压成「一次会话」。
2. **进度条按 75% 题型 + 25% 天数加权**：题型先凑满就能到 75%，界面上看起来「快毕业了」，实际还差两天；退化的「连续两天没答对扣一天」也很容易在今天打开 App 的瞬间把当天的 +1 抵掉。

本次把三件事改成同一条时间轴：**每天占 1/N**。

## 一、每日每词练次上限

| 项 | 规则 |
|---|---|
| 上限 | 每词每自然日 3 次（`DAILY_PRACTICE_LIMIT`） |
| 计次单位 | 一次练习 = 一个会话里该词出现一次；同一会话内重试、答错重出只算一次 |
| 计入范围 | 普通轮、巩固、弱项、记录页一键练习（`noRound`）全部计入 |
| 生效点 | 组卡时跳过 `practiceCountToday(item, day) >= 3` 的词；超限的词只是不再进**新**的轮次，已生成的会话照常做完 |
| 不计次 | 已毕业词（抽查、补考走毕业表，不写 `item_state`） |

字段：`item_state.day_practice_day` / `day_practice_count` / `day_practice_mark`。
`day_practice_mark` 存本次练习的唯一标记（`QuizSession.practiceMark` = `startedAt × 1000 + 会话序号`），
跨天全部归零。`noRound` 会话不走日结算，所以计次从 `tallyDayScore` 挪到 `recordQuizAttempt` 的统一入口。

## 二、毕业进度：题型通过率 × 天数占比

```
progress = floor( (已通过题型 / 必修题型) × min(1, pass_days / 要求天数) × 100 ) / 100
```

| 要求天数 | 成功 1 天 | 成功 2 天 | 成功 3 天 + 题型全过 |
|---|---|---|---|
| 3 | 33% | 66% | 100% |

- 向下取整到整百分点：2/3 显示 66%，不允许四舍五入成 67%。
- 毕业判定：`pass_days >= 要求天数` **且** 当天答对次数 > 答错次数（`succeededToday`）。原来的「轮次成功 > 失败」优势判定删除。
- `pass_days` 累计口径：`settleDay` 按**全天**聚合该词的 correct / wrong，净胜才 `+1`，同一天只加一次。

## 三、退化为新词

两条触发条件，命中任一即回炉：

1. 连续 `DEGRADE_IDLE_DAYS`（5）天没有练成功——当天答对不多于答错、或当天完全没练都算没练。
2. 从 `learn_start_day` 起满 `DEGRADE_MAX_LEARN_DAYS`（15）天仍未毕业。

- `noPassStreak` 改为「连续没练成功的天数」，不再用于扣天数；0006 的 `decayStudyDays` 与宽容一天机制整体删除。
- `learn_start_day` 是新列：`materializeWord` 写入首日，退化时清空，由下次练习重新起算。**不能直接用 `created_day` 算年龄**，否则回炉后的词天天都会被判「已学满 15 天」，永远学不动。
- `created_day` 仍然保留：它承担「是否占用当天新词定额」的记账，清掉会让老词重新抢新词名额。

## 四、待满日抽样口径

进度百分数在最后一天之前到不了 85%，原来的「将毕业」阈值（`nearingPercent`）不能再当作抽卡优先级的判据。
`buildRound` 的待满日层改用 `awaitingDaysOf`：**必修题型全过**的词优先出场，保证天数能推进。
`nearingGraduation`（进度 > 阈值）保留给首页指标与薄弱项互斥口径。

## 五、数据迁移

`item_state` 新增 `day_practice_day` / `day_practice_count` / `day_practice_mark` / `learn_start_day`，
默认 `''` / `0` / `-1` / `''`。旧库按 `addMissingColumns` 补列；`StateNormalize` 对内存旧存档补齐同样的默认值。
`learn_start_day` 为空表示「本轮学习起点未知」，此时只按断档 5 天退化，等下次练习写入起点后再启用 15 天规则。

## 六、测试

- `Graduation.test.ets`：`idle_days_degrade_to_new_word`、`old_word_degrades_after_the_learn_day_limit`、
  `degraded_word_restarts_its_learn_clock`、`successful_day_resets_idle_streak`、`wrong_days_count_as_idle`、
  `day_counts_only_when_correct_beats_wrong`、`graduation_needs_success_today`、`degrade_clears_practice_data`。
- `TodayPool.test.ets`：`progress_never_exceeds_day_share`（33/66/100）、四档分布与阈值用例按新公式重算。
- `RoundPlanner.test.ets`：`daily_practice_limit_skips_word_in_new_round`（含跨天重置）。
- `DirtyMarking.test.ets`：`mixed_practice_counts_toward_daily_limit`（不计轮次的练习也计次）。

## 七、已知副作用

- 设置里的「待毕业阈值」在 3 天要求下只有最后一天（100%）才可能高于 85%，调节空间实际只剩「1 天毕业」模式。要不要保留这个设置项待定。
- 每词每天 3 次意味着「一轮 + 一轮巩固 + 再一轮」就会用满额度，巩固较多的词当天不会在新轮里再出现。
