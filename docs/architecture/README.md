# 架构与流程可视化

每张图都是 archify 的 JSON 规格 + 自包含 HTML。改图只改 JSON，然后重新交付：

```bash
node "C:/Users/Hank/.agents/skills/archify/bin/archify.mjs" deliver <type> <json> <html> --quality showcase --json
```

| 文件 | 回答什么问题 | 类型 |
|---|---|---|
| `memorize-architecture.html` | 系统分几层、谁依赖谁、数据落到哪 | architecture |
| `memorize-feature-map.html` | 有哪些功能，它们怎么串起来 | architecture |
| `memorize-round-flow.html` | 点「开始一轮」后发生了什么，词从哪来，错了怎么办，怎么加强记忆 | workflow |
| `memorize-word-lifecycle.html` | 一个词怎么从生词走到毕业，毕业后抽查、出错、降级怎么走 | lifecycle |
| `memorize-settings-map.html` | 有哪些配置项，各自影响什么 | architecture |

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
| 薄弱项判定 | `logic/TodayPool.ets` `isWeak` |
| 路由与返回键策略 | `logic/NavState.ets` `resolveBack` / `resolveMainBack` |

## 校验状态

2026-11-30 更新：`memorize-architecture` / `memorize-feature-map` / `memorize-word-lifecycle` / `memorize-settings-map` 四张图重新 `deliver`，全部 9/9 artifact checks、0 error、0 warning。`memorize-round-flow` 本轮未改动（取词与计分链路无变化）。

> 注：图中模块数与词库规模为 2026-11-30 快照，仅示意。当前代码为 logic 35 / view 32 / store 9、19 张表、7892 条词库；以 `implementation-reference.md` 与代码为准。

桌面截图证据缺失：`visual-check` 需要本机 Chrome/Chromium，当前环境不可用（exit 2，receipt 记为 skipped）。容器宽度与可读性未做像素级实测。
