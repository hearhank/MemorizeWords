# 语音引擎失败后必须能自愈，且失败要可见

## 背景

单词卡、学习卡偶发完全不发声，手动点喇叭也没反应；音标卡却一直正常。

日志给出两条互斥的事实：

- 真机（Mate 70）`createEngine` 成功：`result_code 0 / init success`，随后 `m1…m4` 全部
  `speak complete`，音频侧有 `not slient 27frames`，说明确实出声了
- 模拟器 `createEngine` 失败：`1002300005 HyVoiceSynthesizer error: Invalid relative path`
  （`result_code 50008`），因为没装英语语音包

失败之后 `TtsService` 的行为是问题所在：

| 位置 | 旧行为 |
|---|---|
| `ensure()` | `unavailable` 为真时直接 return，再也不重建 |
| `speak()` | 冷却期内（30s）直接 `releaseAll(); return`，**连 `audioBusy` 都不置**，按钮看起来正常 |
| 创建失败 | `autoTried` 一旦置真，再失败就 `abandon()`，本进程从此静音 |
| 界面 | 没有任何提示，用户只能重启 App |

也就是「失败一次 = 本次进程永久静音 + 用户看不见原因」。

## 决策

### 一、`speak(text, force)` 返回是否发出

- 返回 `false` = 这次根本没发出去（静音/不可用），调用方可以据此提示
- `force=true` 用于用户主动点喇叭：撕掉 `unavailable` 封条、重置 `autoTried`，
  若引擎为空且没有创建中的任务就立即 `ensure()`

### 二、失败可见

`abandon()` 写 `AppStorage.ttsUnavailable = true`，引擎就绪或重试成功时写回 `false`。
单词卡与学习卡据此显示一行小字：语音引擎不可用，请安装英语语音包。

### 三、自愈路径

新增 `TtsService.rearm()`：清掉冷却、`autoTried`、递增 `createAttempt` 让迟到的结果失效，
然后 `ensure()`。三条触发路径：

1. 用户点喇叭（`speak(force=true)`）
2. 回到前台（`Index.onPageShow`）
3. 失败后 30 秒定时重试（`abandon()` 里挂的一次性定时器）

## 代价

- 设备确实没有语音包时，每 30 秒会尝试一次 `createEngine`（失败日志走消息中心去重，不会刷屏）
- `AudioFacade.speak` 的返回类型从 `void` 变成 `boolean`，现有调用方忽略返回值，无需改动
