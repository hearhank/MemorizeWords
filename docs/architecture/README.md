# 架构与流程可视化

架构图由 `architecture-diagram` 技能生成，单个自包含 HTML，内联 SVG，无外部图片依赖。

| 文件 | 回答什么问题 |
|---|---|
| `memorize-architecture-v2.html` | 系统分几层、谁依赖谁、数据落到哪，以及一轮学习主流程、词生命周期 |

图内包含三部分：

1. **分层架构**：UI → AppStore/域 Store → logic → model/data，含系统能力边界。
2. **一轮学习主流程**：建池、抽卡优先级、学习、闭眼回想、练习与答错复习、结算、短时巩固、退出恢复；毕业只看分数满 100，不检查跨自然日。
3. **词生命周期**：新词、未毕业、毕业、抽查（按毕业等级排序，每轮上限 = 当天抽查词 ÷ 一半轮数，至少 1；同一天同一个词只抽查一次，累计满 3 次退役）、补考（上一轮失败，每轮 ≤2，占卡位之外的额外名额）、降级、断档。

改图直接编辑 `memorize-architecture-v2.html` 中的 SVG 与卡片文案，不需要额外的 JSON 规格。

## 代码事实来源

图上的数字与规则都不写死在图里猜，取自这些位置：

| 事实 | 位置 |
|---|---|
| 学习列表上限与下限 | `logic/RoundPlanner.ets` `learningPoolSize` / `poolMultiplierOf` |
| 取词优先级与抽查额度 | `logic/RoundPlanner.ets` `buildRound`、`logic/Graduation.ets` `dailySpotQuota` |
| 毕业条件、抽查间隔、补考与降级 | `logic/Graduation.ets` |
| 题型与通过判定 | `logic/Score.ets` `WORD_QUIZ_TYPES` / `requiredTypes` |
| 巩固时机与范围 | `logic/Consolidation.ets`（提示不过期，只保留跨日作废） |
| 配置项字段与范围 | `model/Models.ets` `Settings` / `UserProfile`，`logic/Scheduler.ets` `dailySettings` |
| 进度条、四档分布与「将毕业」 | `logic/TodayPool.ets` `wordProgress` / `progressBucketIndex` / `pendingProgressSpread` |
| 首页真实进度圆环与中心百分比 | `logic/TodayPool.ets` `realProgressOf`（三圈累计 + 120%/60%/40% 加权、封顶 200%） |
| 音标口音与多读音 | `model/Models.ets` `ipaAccentOf` / `ipaFor` / `ipaReadings`，`view/IpaLine.ets` |
| 薄弱项判定 | `logic/TodayPool.ets` `isWeak` |
| 路由与返回键策略 | `logic/NavState.ets` `resolveBack` / `resolveMainBack` |

## 校验状态

2026-12-06 重新绘制 `memorize-architecture-v2.html` 并通过浏览器实测：三张 SVG 完整渲染、模块框无重叠、文字无溢出、图例与导出工具栏正常。

> 注：图中模块数为当前代码快照（logic 36 / view 35 / store 9、19 张表、7892 条词库），绘图时点以 `implementation-reference.md` 与代码为准。
