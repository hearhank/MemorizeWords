# 0010 · 分数制毕业与降级

## Status

accepted（2026-12-05）。取代 [0006](0006-round-plan-and-graduation-spec.md) 的「毕业判定」与 [0007](0007-daily-practice-limit-and-degrade.md) 的「进度=天数占比」部分；0006 的抽卡顺序、0007 的池口径与断档退化仍然有效。

本文件描述的是**代码现状**，不是提案。裁决依据：`logic/Score.ets`、`logic/Graduation.ets`。

## 背景

0005 → 0006 → 0007 三版毕业判定都以「学习天数」为核心：`pass_days` 累加，够天数且当天净胜即毕业。代码在 2026-12-04 之后改成**分数制**，但没有任何文档记录这次切换，导致 `CONTEXT.md`、`adr/0006`、`adr/0007` 与实现互相矛盾。

## 决策

### 1. 单次作答的分值

每个题型自己一个有分值，用户可在设置里按题型调到 **1–99**（`Score.clampQuizPoints`）；未设置时用默认值：

| 题型 | 默认分值（答对 / 答错） |
|---|---|
| `audio`（听音选义）、`meaning`（看义选词）、`listen-word`（听音选词） | +40 / −40 |
| `spelling`（看义拼词）、`listen-spell`（听音拼词） | +60 / −60 |
| `sound`（音标辩词） | 不参与 |

毕业进度以 100 为分母，所以分值直接决定一次答对推进多少；上限 99 保证至少需要两次答对才能毕业。已存的 `graduation_score` 不因改分值而重算，只影响之后的增减。

**每次作答都计分**，不限于首答（`LearningStore.answerChoice`）。

### 2. 分数的边界

`graduationScore` 夹在 `[SCORE_MIN, SCORE_MAX] = [-100, 100]`（`Score.ets:12-15`）。

**贴边的分数不再变化**：到 100 不再加，到 −100 不再减（`nextGraduationScore`，`Score.ets:26-37`）。

### 3. 毕业

唯一条件：`graduationScore >= 100`（`Graduation.ets:69-73`）。兜底：全部已启用题型都记为 N/A 时也视为毕业，避免永远毕不了业。

毕业时（`Graduation.ets:66-92`）：

- 写 `graduated_word`：`graduated = 1`、`graduateCount = 2`、`graduationScore = 0`、`checkCount = 0`、`lastCheckAt = 0`
- 把当天已累计的练习次数从 `item_state` 搬到毕业行，然后**删除**该 `item_state` 行

毕业后分数归 0，进入「0 → 100」的抽查循环：首次毕业立即可被抽，答对加分、答错扣分，分数满 100 算一次重新毕业。

`pass_days` 仍在 `settleDay` 累加（`Score.ets:550-563`），但**不再参与毕业判定**，只作统计。

### 4. 抽查循环与降级

**（a）毕业词重新毕业 / 掉级**（`Graduation.ets:262-300`）

- 分数满 `SCORE_MAX` → **重新毕业**：`graduateCount += 1`、分数归零、`lastCheckAt = now`（之后 7 天不再抽到）、`checkCount = graduateCount - 2`
- 分数跌到 `<= SCORE_MIN` → **掉一级**：分数归零，`graduateCount -= 1`；归零是为了防止同一天连续掉级
- `graduateCount` 减到 0 → `downgradeToNewWord(..., asNewWord=false)` 退回**旧词**（`is_new = 0`），不是新词
- `graduateCount` 升到 `SPOT_RETIRE_LEVEL = 5` → 退役，不再抽查，之后分数不再关心

`graduateCount` 的语义：首次毕业置 2；每次重新毕业 +1、掉级 −1。抽查次数（`checkCount`）恒等于 `graduateCount - 2`。首次毕业与重新毕业后的 7 天冷却只看 `lastCheckAt`，不再看 `graduatedAt`。

**（b）未毕业词断档**（`Graduation.ets:167-211`）

- 连续 `DEGRADE_IDLE_DAYS = 5` 天没有练成功，或 `learnStartDay` 起超过 `DEGRADE_MAX_LEARN_DAYS = 15` 天仍未毕业
- 处理：分数归零、清空题型通过记录，回到未毕业状态重学；`created_day` 保留，不重占新词定额

（b）与（a）不是同一套状态，但都叫「降级」。界面文案要区分。

### 5. 「即将毕业」阈值与毕业分圆环

固定阈值 `NEARING_SCORE = 60`（`Score.ets`）已废弃：全仓只有定义、没有任何界面或逻辑读它。现行口径是**每用户可调的「即将毕业阈值」**（`nearingProgress`，默认 80，范围 50–99，设置 › 抽查与补位）：`Score.nearingProgressOf` 提供默认值与夹取规则，`Models.nearingProgressOfUser` 读取用户值并在未设置时回退设备级默认。

毕业分 ≥ 阈值即进入「即将毕业」的优先回收范围：组卡时第一轮以外每轮最多优先回收 2 个，分数高的先。这个阈值只控制组卡优先级与圆环显隐，**不改变毕业分 ≥ 100 才毕业的判定**。

学习卡（`StudyView`）与练习卡（`PracticeView`）的右上角都可显示**毕业分圆环**：仅单词卡 / 单词题且当前毕业分达到阈值时显示，音标不显示；圆环中心数字是当前毕业分，练习卡作答后会刷新。首页的今日进度三环仍按当日练次统计，不是毕业分圆环，也不另设独立的「将毕业」文字提示。

## 后果

- 题型通过（`type_score.score > 0`）仍然决定**单个题型**是否算过，但不再决定毕业；毕业只看总分。两者关系：题型分进 `type_score`，总分进 `item_state.graduation_score`。
- 用户感受：连续答对 2 次拼写题（+120，夹到 100）就能毕业，不需要跨自然日。这是刻意的取舍——旧的天数制会让「一天学会的词」卡在第二天才能毕业。
- 代价：短时间内可以靠运气连对毕业。抽查循环（首次毕业立即可抽、重新毕业后再练满 100、每次重新毕业冷却 7 天、累计 3 次退役）承担质量兜底。

## 与其他文档的关系

| 文档 | 关系 |
|---|---|
| `docs/CONTEXT.md` 的 Graduated / Demotion / Unfinished Word 三条 | 已按本文件改写 |
| `adr/0006` §三 毕业判定、§六 进度公式 | 被本文件取代 |
| `adr/0007` §进度、§毕业天数 | 被本文件取代；§池口径、§断档退化仍有效 |
| `adr/0004`、`adr/0005` | 早已 superseded，仅作历史 |
