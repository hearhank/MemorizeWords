# 开发计划执行状态

依据：[DEVELOPMENT_PLAN_2026-11-24.md](DEVELOPMENT_PLAN_2026-11-24.md)
执行规则：每个任务完成编码与验证后，交由独立评审 agent 审查；**最多 3 轮**，通过则接受并进入下一任务；3 轮未通过则回滚该任务的全部改动，并在本文件记录原因。

## 状态总表

| 任务 | 里程碑 | 状态 | 评审轮次 | 提交 | 备注 |
|---|---|---|---|---|---|
| D1.1 音频锁持有者计数 | M1 | 已通过 | 1/3 | 待提交 | 评审 PASS；2 条建议转入 D1.2/D1.3 |
| D1.2 TTS watchdog | M1 | 未开始 | - | - | 依赖 D1.1 |
| D1.3 音标兜底与 fd 修复 | M1 | 未开始 | - | - | 依赖 D1.1 |
| D2.1 脏标记时机 | M1 | 未开始 | - | - | - |
| D2.2 重试与降级 | M1 | 未开始 | - | - | 依赖 D2.1 |
| D2.3 persist() 落盘 | M1 | 未开始 | - | - | 依赖 D2.1 |
| D2.4 降级会话恢复 | M1 | 未开始 | - | - | 依赖 D2.2 |
| D3 数据层测试 | M1 | 未开始 | - | - | 依赖 D2.1 |
| D4 词典索引与防抖 | M2 | 未开始 | - | - | - |
| D5 缺口词条查询 | M2 | 未开始 | - | - | 依赖 D4 |
| D6 启动与内存 | M2 | 未开始 | - | - | 依赖 D4 |
| D7 表结构与级联 | M2 | 未开始 | - | - | 依赖 D2/D3 |
| D8 提醒配置 | M2 | 未开始 | - | - | - |
| D9 i18n 清理 | M3 | 未开始 | - | - | - |
| D10 查词安全 | M3 | 未开始 | - | - | - |
| D11 代码清理 | M3 | 未开始 | - | - | - |
| D12 异常可观测 | M3 | 未开始 | - | - | 依赖 D2.2 |
| D13 AppStore 拆分 | M3 | 未开始 | - | - | 最后执行 |
| D14 回归与构建 | M4 | 未开始 | - | - | 持续执行 |

## 执行日志

### 2026-11-24

#### D1.1 音频锁持有者计数（进行中）

- 改动：
  - 新增 `common/AudioLock.ets`：`Set<string>` 持有者计数，`mark/reset/isBusy/holdersOf`。
  - `common/AudioState.ets`：`markAudioBusy(owner, busy)`，新增 `resetAudioBusy()` 与两个 owner 常量；对外 `audioBusy` 键名保持不变。
  - `service/TtsService.ets`、`service/PhonemeAudio.ets`：全部调用点补 owner。
  - 新增 `src/test/AudioLock.test.ets`（3 个用例）并注册进 `List.test.ets`。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.5 s），改动文件无新增警告。
- 评审：
  - 第 1 轮：**PASS**。确认全仓 22 处 `markAudioBusy` 均为新签名、计数语义正确、`audioBusy` 键名未变、无越界改动；单测覆盖并发/重复 mark/未知 owner/reset。
  - 转入后续任务：①TTS 同一 owner 多句叠加时首句完成会提前解锁 → D1.2 改为按请求 token 计数；②音标并发 `play()` 可能误解锁 → D1.3 串行化播放；③`resetAudioBusy` 留给 D1.2 watchdog 使用。
- 结论：接受，进入 D1.2。
