# 开发计划执行状态

依据：[DEVELOPMENT_PLAN_2026-11-24.md](DEVELOPMENT_PLAN_2026-11-24.md)
执行规则：每个任务完成编码与验证后，交由独立评审 agent 审查；**最多 3 轮**，通过则接受并进入下一任务；3 轮未通过则回滚该任务的全部改动，并在本文件记录原因。

## 状态总表

| 任务 | 里程碑 | 状态 | 评审轮次 | 提交 | 备注 |
|---|---|---|---|---|---|
| D1.1 音频锁持有者计数 | M1 | 已通过 | 1/3 | 5bf1e13 | 评审 PASS；2 条建议转入 D1.2/D1.3 |
| D1.2 TTS watchdog | M1 | 已回滚 | 3/3 | 8545fad | 三轮评审未通过，代码已回滚；拆分为 D1.2a/D1.2b |
| D1.2a TTS 按请求 token 持锁 | M1 | 已通过 | 1/3 | 4886e1f | 依赖 D1.1；评审 PASS |
| D1.2b TTS 队列感知 watchdog | M1 | 已通过 | 2/3 | 3c3d8d5 | 依赖 D1.2a；含创建超时与代次保护 |
| D1.3 音标兜底与 fd 修复 | M1 | 已通过 | 1/3 | 464d663 | 依赖 D1.1；评审 PASS |
| D2.1 脏标记时机 | M1 | 已通过 | 1/3 | 103d718 | 评审 PASS |
| D2.2 重试与降级 | M1 | 已通过 | 1/3 | 484aa88 | 依赖 D2.1；指数退避上限 5 次后切文件存档 |
| D2.3 persist() 落盘 | M1 | 已通过 | 1/3 | 2f6d6bd | 依赖 D2.1；关键路径改 await 真实落盘 |
| D2.4 降级会话恢复 | M1 | 已通过 | 3/3 | 48a021b | 依赖 D2.2；读库失败不自动合并，JSON/DB 按时间戳取舍 |
| D3 数据层测试 | M1 | 已通过 | 1/3 | 889f37c | 依赖 D2.1；抽取 RowDiff/DictRow 纯函数并补单测 |
| D4 词典索引与防抖 | M2 | 已通过 | 1/3 | 9d1cf5d | 共享索引 + 200ms 防抖；分类走首字母桶 |
| D5 缺口词条查询 | M2 | 已通过 | 1/3 | 3ec8667 | 依赖 D4；Set 去重 + 索引命中 |
| D6 启动与内存 | M2 | 已通过 | 1/3 | 13e59bd | 依赖 D4；指纹跳过解析、批量写库、卡片按需推送 |
| D7 表结构与级联 | M2 | 已通过 | 1/3 | f1561ec | 依赖 D2/D3；索引独立建表后补建，删除用户显式级联 |
| D8 提醒配置 | M2 | 已通过 | 1/3 | c0c0540 | 包名取应用信息；发布失败写入消息中心 |
| D9 i18n 清理 | M3 | 已通过 | 2/3 | c202842 | 5 个视图 + Index/CardConfig/查词弹窗；新增自检脚本 |
| D10 查词安全 | M3 | 已通过 | 2/3 | 2239c8e | https + 域名白名单（内置有道/用户登记）、512 KB 上限、设置页即时校验 |
| D11 代码清理 | M3 | 已通过 | 1/3 | eff3dc1 | 删除 WordsView；去掉无用 revision；switchUser 不再整页重建 |
| D12 异常可观测 | M3 | 已通过 | 2/3 | 68651a8 | 依赖 D2.2；db/media/reminder 统一上报消息中心 |
| D13.1 消息中心抽取 | M3 | 已通过 | 2/3 | 3eea129 | 依赖 D12；MessageCenter 纯函数 + 单测 |
| D13.2 词典合并抽取 | M3 | 已通过 | 2/3 | 3eea129 | 依赖 D4/D5；DictionaryMerge 纯函数 + 单测 |
| D13.3 AppStore 拆分 | M3 | 已通过 | - | c1645e3 | 2584→760 行，按域拆为 9 个子模块，外部调用点零改动 |
| D13.3a 状态规整与文件工具 | M3 | 已通过 | 1/3 | 13395ac | normalizeState、StateFiles；AppStore 2637 行 |
| D13.3b 词典域抽取 | M3 | 已通过 | 1/3 | d0f099f | DictionaryStore + StoreHost；AppStore 2376 行 |
| D13.3c 词库域抽取 | M3 | 已通过 | 1/3 | 6e5caf5 | LibraryStore + 导入解析；AppStore 2063 行 |
| D13.3d 学习/练习域抽取 | M3 | 已通过 | 2/3 | 892a2f1 | LearningStore；AppStore 1367 行 |
| D13.3e 用户/消息/卡片域 | M3 | 已通过 | 1/3 | f7dce41 | UserStore/MessageStore/CardStore；AppStore 1113 行 |
| D13.3f 备份域抽取 | M3 | 已通过 | 1/3 | c04cbfb | BackupStore；AppStore 987 行 |
| D13.3g 持久化域抽取 | M3 | 已通过 | 1/3 | c1645e3 | PersistenceStore；AppStore 760 行 |
| D14 回归与构建 | M4 | 已完成（自动化） | 1/3 | 30814b1 | 构建/单测/i18n 通过；无设备，手工回归清单待用户执行 |
| D14.1 会话内容恢复 | M4 | 已通过 | 3/3 | 8c4458a | 退出后 30 分钟内只恢复内容、进度从头；新增 Today 待练入口 |
| D14.2 单测结果脚本 | M4 | 已通过 | 1/3 | - | `scripts/run-tests.ps1`：以 Tests run 汇总与失败用例为准，失败返回非零 |
| D14.3 复审问题修复 | M4 | 已通过 | 2/3 | a6a5287 | 单元入口不再串轮；新开轮次清待练；练习关闭即结算；快照校验与脚本路径 |
| D14.4 最后一题即时结算 | M4 | 已通过 | 1/3 | c7c7fa4 | 最后一题处理完立即写轮次并落盘；落盘前被杀则下次重练 |
| D14.5 遗留 P1 修复 | M4 | 已通过 | 2/3 | 9de2026 | 提醒失败保留旧提醒；结算/续学纯函数与单测；消除重复结算 |
| D14.6 桌面卡片本地化 | M3 | 已通过 | 2/3 | 2892542 | 快照携带 uiLanguage；4 张卡片文案双语；i18n 自检覆盖 widget |
| D14.7 P3 小问题修复 | M3 | 已通过 | 1/3 | 5d1c597 | 查词字符提示；同类提醒去重；去掉冗余索引；读取失败文案；allDone 注释 |
| D1.4 音频兜底收口 | M1 | 已通过 | - | - | 157 项单测 + 11 项真机验证全部通过 |
| D15.1 路由纯函数抽取 | M5 | 已通过 | - | - | `NavState`/`resolveBack` + 11 条用例；Index 未动 |
| D15.2 路由接线 | M5 | 代码完成，待真机 | - | - | 8 个 backRoute 字段收敛为页面栈；需 17 条返回路径回归 |
| D15.3 设置分区逐层返回 | M5 | 代码完成，待真机 | - | - | `initialSection` 恢复分区；改 1 个视图 + Index 4 处 |
| D15.4 词条管理中间层 | M5 | 代码完成，待真机 | - | - | 词条管理升为 L2 分区（浏览/规范两入口）；词条规范页去掉“返回全部词条” |
| D15.5 移除 mainKey 重建 | M5 | 代码完成，待真机 | - | - | 去掉同帧二次重建；Tabs 常驻化未做 |
| D15.6 主界面常驻挂载 | M5 | 代码完成，待真机 | - | - | main 常驻 + 显隐切换；TabsController 保证返回页签 |
| D15.7 返回后标签错位 | M5 | 代码完成，待真机 | - | - | `selectTab` 同步 tab 与导航栈；副带保住音标列表滚动位置 |
| D16.1 记录页排序与去重纯函数 | M6 | 已通过 | - | - | `logic/Records.ets` + 8 条用例；列表与卡片组共用同一顺序 |
| D16.2 round_log 建表与落库 | M6 | 代码完成，待真机 | - | - | 新增表/索引/快照/级联；结算时写入，每人上限 200 轮 |
| D16.3 记录页与卡片滑动 | M6 | 代码完成，待真机 | - | - | `RecordsView` 三列表 + tab 替换；卡片左右滑；一键生成混合练习 |
| D16.4 收藏支持音标 | M6 | 代码完成，待真机 | - | - | 收藏编码向后兼容，无需 schema 迁移；卡片页加收藏星标 |
| D16.5 学习记录列表与分页 | M6 | 代码完成，待真机 | - | - | 扁平列表：值 + 音标/例词 + 发声；每页 50 条 |
| B0 行形状与列守卫 | M6 | 代码完成，待真机 | - | aca7d6f / 7f2edac / 83cd909 | 除 app_meta 外 18 张表接入 RowShape；RowConsistency 用例 322→336 |
| B1 落盘成本显式标脏 | M6 | 代码完成，待真机 | - | 2af642e…7d5c1de / d86b70d / 59026e9 | 6 个大表域改为显式标脏；新增脏标记探针用例 |
| B3 数据边界 | M6 | 代码完成，待真机 | - | 8b84b83 / 39891cc | settings() 返回副本；TodayView 补 onChange |
| B4 杂项清理 | M6 | 代码完成，待真机 | - | 5059c95 / 7a44371 | 常量与文案收敛、ReminderContext、demo 守卫、日期统计下沉 |
| B5 主线程与门面 | M6 | 代码完成，待真机 | - | 915da87 / 591f49e | 记录页可见性门控与缓存；提醒重排收敛为单入口 |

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

#### D1.2 TTS watchdog（已回滚）

- 目标：TTS 按请求 token 持锁、朗读超时强制解锁、引擎创建 8 秒超时，修复"按钮永久置灰"。
- 改动（均已回滚）：`TtsService.ets` 增加 `active/estimates/deadlines` 与看门狗、`createAttempt` 代次保护、`listVoices` 超时；新增 `AudioTiming.ets` 与单测；`AudioState` 移除 `AUDIO_OWNER_TTS` 常量。
- 评审记录（3 轮，均 FAIL）：
  1. 第 1 轮：固定 6 秒重排导致长句被短句截断；计时从 `speak()` 起算包含引擎创建耗时；无创建代次保护；空引擎分支漏释放。
  2. 第 2 轮：`listVoices` 分支无超时，挂死时 `creating` 永真、看门狗每 3 秒自延长；deadline 仍按提交时刻起算，引擎串行播放时第二句会被提前截断；`listVoices` 迟到 resolve 会作废用户指定音色。
  3. 第 3 轮：排队短句的宽松兜底 `estimate×2+5000` 与"前方长句剩余时长"无关——先点长句（估算 13 秒以上）再点短词，短词的 13 秒兜底先到期，触发 `stop()` 把长句截断并提前解锁。
- 处理：按规则（最多 3 轮）回滚全部改动，`git checkout` 恢复 `TtsService.ets`/`AudioState.ets`/`List.test.ets`，删除新增的 `AudioTiming.ets` 与测试；回滚后 `assembleHap` BUILD SUCCESSFUL。
- 复盘/下次设计要点：
  - 看门狗必须**队列感知**：排队请求的 deadline = 前方所有在播/排队请求的估算时长之和 + 自身估算 + 余量，而不是自身估算的倍数；
  - 或改为"只对已收到 `onStart` 的请求计时"，未开口的请求只由创建/提交超时兜底，且超时只释放自身 token；
  - `listVoices` 与 `createEngine` 共用同一套代次与超时；
  - 建议拆成两个更小的任务（先"按请求持锁 + 无 watchdog"，再"队列感知 watchdog"），降低单任务复杂度。
- 结论：回滚完成，B1 的看门狗部分仍待解决；D1.3（音标兜底与 fd 修复）不受影响，按计划继续。

#### D1.3 音标兜底与 fd 修复（已通过）

- 目标：失败/打断路径必定释放播放器与忙碌状态；`getRawFd` 与 `closeRawFd` 成对；释放幂等；并发 `play()` 串行化。
- 改动（仅 `service/PhonemeAudio.ets`）：
  - 新增 `PlaySession`（seq/player/resMgr/file/released）与播放序号 `seq`，最新请求独占忙碌状态。
  - `play()` 同步 `markAudioBusy(true)` 后再异步创建，避免连点时锁闪烁；只在 `seq === this.seq` 时解锁（`abort`）。
  - `prepare`/`play` 的 catch 与 `error` 事件统一走 `finish()`：清引用 → `abort` → `releaseSession`。
  - 每个 `await` 之后复检 seq，被抢占的请求自行释放播放器与 fd 且不解锁新请求。
  - `releaseSession` 以 `released` 标志保证幂等；`releasePlayer` 判 `state !== 'released'`；新增 `closeRawFd(resMgr, file)` 与 `getRawFd` 成对。
- 验证：`assembleHap` BUILD SUCCESSFUL（6.4 s）；仅保留原有 media 设备能力提示警告，无新增警告。
- 评审：第 1 轮 **PASS**。确认 5 条验收点（失败释放、fd 成对、幂等、并发串行化、无越界改动）全部满足；非阻塞建议 2 条见下。
- 采纳建议：移除 `PlaySession.raw` 未使用字段（非逻辑改动，移除后重新构建通过）。
- 遗留建议（转后续任务）：
  - 音标播放器未处理 `paused/stopped`（被其他应用打断时可能不复位忙碌状态）→ 并入 D1.2b 的"播放中断兜底"一起设计；
  - `D1.1` 遗留的"TTS 同 owner 多句叠加提前解锁"由 D1.2a 处理。
- 结论：接受，进入 D1.2a。

#### D1.2a TTS 按请求 token 持锁（已通过）

- 目标：同一时刻多个朗读请求各自持锁，先完成的一句不得解除后一句的锁；被放弃的请求必须释放自己的 token。
- 改动：
  - `service/TtsService.ets`：新增 `SpeechRequest`、`active: Set<string>`；`speak()` 时生成 `m<N>` 并 `hold()`（owner 为 `tts:m<N>`），`onComplete/onStop/onError` 按回调的 requestId `release()`；`release` 用 `Set.delete` 保证重复释放无副作用。
  - 队列满（>4 句）、引擎确认不可用、`speak()` 抛异常无法重建时释放对应 token；新增 `abandon()` 统一"不可用 + 清队列 + 释放全部"。
  - `speakNow` 在 engine 为空/抛异常时重新入队（原实现会静默丢弃并泄漏锁），入队前统一走 `enqueue()` 判上限。
  - `src/test/AudioLock.test.ets`：新增"两个请求各自持锁，先完成的一句不解锁后一句"用例。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.5 s），TtsService 无新增警告；无设备，单测无法真机执行（用例为纯逻辑，随代码审查确认）。
- 评审：第 1 轮 **PASS**。确认 token 独立、放弃路径释放、无提前解锁、无 watchdog、原有行为（队列 4、音色回退、自动安装）未变、无越界改动。
- 未阻塞建议（并入 D1.2b 处理）：
  1. `speakNow` 抛异常时未先 `stop()` 旧引擎，若连续重建失败，`abandon()` 的 `releaseAll` 可能解掉旧引擎仍在播的锁；
  2. `onStart` 里按引擎回传 id 再 `hold()`，若与 `m<N>` 不一致会泄漏自身 token（该保护无效）；
  3. `setListener` 失败仅告警，无回调会让 token 永久持有；
  4. `configure()` 依赖 `stop()` 的 onStop 回传释放旧 token，否则泄漏。
- 结论：接受，进入 D1.2b（上述 4 条与音标 `paused/stopped` 一并处理）。

#### D1.2b TTS 队列感知 watchdog（已通过）

- 目标：朗读卡死时锁能自动复位；排队短句不得被自己的估算提前判超时；创建/提交超时只释放自身，且旧引擎不得影响新引擎。
- 改动：
  - 新增 `common/DeadlineQueue.ets`（纯逻辑）：按提交顺序分配截止时间 `now + 前面估算之和 + 自身估算 + 余量`；`remove` 后按当前时刻整体重算；`restartFrom` 供真正开口时重新计时。
  - `service/TtsService.ets`：
    - 看门狗只盯队首，超时只释放队首自身；队首确属当前引擎代次时才 `stop()` 引擎。
    - `submitted: Map<requestId, engineGen>` + `engineGen` 代次，旧引擎的请求超时不会去停新引擎。
    - `onStart` 时 `restartFrom`，把引擎创建耗时排除在朗读超时之外。
    - 新增 `ENGINE_CREATE_TIMEOUT_MS = 8000`（覆盖 listVoices + createEngine）与 `createAttempt` 代次：超时置 `creating=false`，指定音色退回自动重试一次，否则 `abandon()`；迟到引擎 `shutdown()`，迟到 listVoices 结果被代次丢弃。
    - `speakNow` 抛异常时先停旧引擎再重建；`setListener` 失败 `shutdown + abandon`；`configure()` 换音色时清队列并 `releaseAll()`，不依赖 onStop 回传。
  - `service/PhonemeAudio.ets`：`completed/stopped/paused` 统一走 `finish()`，处理来电/被其他应用抢占。
  - `src/test/DeadlineQueue.test.ets`（4 个用例）+ `List.test.ets` 注册。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.7 s），无新增警告（仅 PhonemeAudio 原有 media 设备能力提示）。
- 评审：
  - 第 1 轮 **FAIL**：①createEngine/listVoices 无超时，`creating` 永真；②watchdog 对当前新引擎 `stop()`，会截断新长句（旧引擎请求超时误停新引擎）；③deadline 从 `speak()` 起算包含创建耗时，短句可能未开口就被释放。
  - 第 2 轮 **PASS**：三点均已修复并给出行号证据；无锁泄漏、无重复定时器、无代次误判；单测数值与实现一致；无越界改动。
- 遗留建议（非阻塞，转 D14 回归时复核）：
  1. 最短请求的 watchdog 截止约 7.2 s，与 8 s 创建超时窗重叠，创建极慢时短句可能被提前丢弃（不会截断他句、不会永久置灰）；可考虑"未提交引擎的请求不进看门狗"。
  2. `abandon()` 未自增 `createAttempt`，超时后迟到的创建结果仍可能"复活"引擎（无锁泄漏）。
  3. `installEnglishVoice` 的 `listVoices/downloadVoice` 无独立超时，但此时锁由看门狗兜底释放。
- 结论：D1 全部子任务（D1.1/D1.2a/D1.2b/D1.3）完成，B1、M2 关闭；进入 M1 的数据层任务 D2.1。

#### D2.1 脏标记时机（已通过）

- 目标：写库期间的修改不被提前清脏；失败后按域回填重试；避免并发 flush 互相覆盖。
- 改动：
  - 新增 `data/DirtyFlags.ets`：`DirtyFlags`/`emptyDirty`/`allDirty`/`copyDirty`/`mergeDirty` 纯函数（从 `AppDatabase` 抽出，字段与默认值完全不变）。
  - `data/AppStore.ets`：
    - `flushState()` 改为取脏域**副本**并清空实时标记，写库期间的新修改保留在 `this.dirty`；成功后若有待写修改立即补排（并清除多余 saveTimer）；失败时 `mergeDirty(this.dirty, dirty)` 回填后重试。
    - 新增 `flushing` 标志：写库事务进行中再次 flush 只登记 `pendingFlush`，不再叠加事务快照。
    - `flushNow()` 与 `rebuildDatabase()` 在等待写链后再等待补排的事务，避免退后台时漏写。
    - 删除只覆盖 3 张大表的 `markAllDirty()`。
  - `data/AppDatabase.ets`：改为引用 `DirtyFlags` 模块，其余逻辑不变。
  - `src/test/DirtyFlags.test.ets`（3 个用例）+ `List.test.ets` 注册。
- 验证：`assembleHap` BUILD SUCCESSFUL（6.8 s）；AppDatabase 的"可能抛异常"警告在改动前已存在，无新增警告；无真机，单测无法执行。
- 评审：第 1 轮 **PASS**。确认副本隔离、失败回填、flushing 复位成对、`while (this.flushing)` 不会死循环、标脏点均有 save 兜底、模块抽取等价、单测与实现一致、无越界改动。
- 采纳建议：修正 `merge` 用例中恒真断言，并补充"回填不改写来源副本"断言（非逻辑改动）。
- 遗留建议（转后续任务）：
  1. `rebuildDatabase()` 的 `db.importAll()` 未纳入写链，导入期间若 save 定时器触发会与 `db.sync` 并发写同一 store（改动前已存在）→ 并入 D2.3；
  2. 事务永久挂死时 `flushing` 会一直为真，后续 flush 只登记不写 → 由 D2.2 的重试上限/降级兜底。
- 结论：接受，进入 D2.2。

#### D2.2 重试与降级（已通过）

- 目标：写库失败按指数退避重试、超过上限切文件存档并提示一次，不再每 400ms 无限全表重扫。
- 改动：
  - 新增 `data/SaveRetry.ets`：`SAVE_RETRY_LIMIT=5`、`retryDelayMs()`（400/800/1600/3200，封顶 3200）。
  - `data/AppStore.ets`：
    - 新增 `flushFailures`/`degradedToFile`；失败时回填脏域后按 `retryDelayMs` 调度，成功清零计数。
    - 第 5 次失败进入 `degradeToFileArchive()`：本次会话 `flushState` 短路到 `flushStateFile()`，停止 `db.sync` 与逐表比对；`logMessage('error', ...)` 提示（内容去重，只出现一次）。
    - `flushStateFile()` 改为返回是否写入成功；降级时仅在 JSON 写成功后才清脏域，失败保留 `pendingFlush` 供退后台重试。
    - `rebuildDatabase()` 在整库导入成功后清零计数、退出文件降级并清理残留退避定时器。
    - 抽出 `scheduleFlush(delay)` 供节流与退避共用；已有定时器不重置，避免退避被用户操作打断。
  - `src/test/SaveRetry.test.ets`（3 个用例）+ `List.test.ets` 注册。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.9 s / 修复后 6.7 s），AppStore、SaveRetry 无新增警告；无设备，纯逻辑用例无法真机执行。
- 评审：第 1 轮 **PASS**。确认退避序列与降级时机正确（第 5 次失败即降级，无第 6 次重试）、降级后确实停止 DB 重试、JSON 兜底为全量状态、`logMessage` 链路无递归/死循环、失败期间修改仍会写入。
- 采纳建议（非阻塞）：①`flushStateFile` 返回成功与否，JSON 失败时不清脏；②`rebuildDatabase` 成功后清零计数并退出降级；③修正 `SaveRetry` 注释。
- 遗留说明：降级后本次会话不再回写数据库，下次启动的 JSON/DB 新旧合并由 D2.4 处理。
- 结论：接受，进入 D2.3。

#### D2.3 persist() 真实落盘（已通过）

- 目标：提供等待真实写盘结果的 API，关键节点不再只做 400ms 节流；整库导入纳入写链。
- 改动：
  - `data/AppStore.ets`：
    - 新增 `lastFlushFailed`，`flushState` 的 DB 成功/失败与文件兜底分支都维护该标志。
    - 新增 `async persist(): Promise<boolean>`：取消防抖定时器 → `flushState()` → 等 `writeChain` → 等写库期间的补写，返回是否成功。
    - 22 处 `await this.save()` 改为 `await this.persist()`；`switchUser/createUser/renameUser/deleteUser`、`gradeStudy/finalizeStudy/recordQuizAttempt/answerChoice/answerSpelling/finalizeQuiz/continueQuizReview/nextQuestion/ensureRoundCompleted` 改为 async 并在写入后返回；`markBackupExported/applyImport` 由 `saveNow` 改为 `await persist`。
    - `rebuildDatabase()` 的 `db.importAll` 挂到 `writeChain` 并复用 `flushing`：导入期间不再有并发 `db.sync`；成功后补写导入期间的新修改，失败时整库标脏并排一次增量写，错误仍向调用方抛出。
  - `view/StudyView.ets`：`advance()` 改 async 并 `await gradeStudy`。
  - `view/PracticeView.ets`：`continueReview()` 改 async 并 `await continueQuizReview`；答题/下一题保持不 await（状态在首个 await 前已更新，写盘同步启动）。

#### B0 行形状与列守卫（代码完成，待真机）

- 目标：让「表有列、代码要读」的漂移在单测阶段暴露，而不是落盘时静默丢字段。
- 改动（分 4 组）：
  - B0-1：`user` / `type_score` / `day_score` 接入 `RowShape`；`putUser`、`insertUsers`、两个 `sync*` 与两个 `insert*` 共 6 处手写 bucket 收敛。
  - B0-2：`pinned` / `library` / `unit` / `unit_word` 接入；`syncUsers`/`insertUsers` 与 `rewriteLibrary`/`insertLibraries` 的 8 处重复 bucket 收敛。
  - B0-3：`round_log` / `cursor` / `cleanup_done` / `milestone` / `message` 接入；10 处 bucket 收敛；`roundSignature` 的 `|` 分隔符改为 `SEP`。
  - B0-4：`user_word` / `dict_edit` 补 `DICT_COLUMNS` 与 DDL 常量，`DictRow` 纳入一致性校验（无逻辑改动）。
  - 全部 DDL 从 `AppDatabase.SCHEMA` 内联搬到 `data/TableDdl.ets`；除 `app_meta` 外 18 张表都由常量建表。
- 关键决策：
  - `pause_new_ratio`（移除暂停新词后的孤儿列）保留列并恒写 0，不删列；删除需 `DB_VERSION` 迁移，留后。
  - 列内主键（`id TEXT PRIMARY KEY`）统一改末尾 `PRIMARY KEY (id)`，让测试的 DDL 列解析无需特例；存量库由 `CREATE TABLE IF NOT EXISTS` 保证不受影响，全新安装已验证建表正常。
  - 签名与落库值同源，顺带修掉 `user` 表「undefined 字段签名不一致导致每次启动重写该行」的隐性问题。
- 验证：`run-tests.ps1` 322 → 336 全绿；`check-i18n.ps1` 通过；真机已验证设置修改与用户切换持久化、词库/单元/固定错词结构、全新安装建库。`round_log`/`cursor`/`message`/`milestone`/`cleanup_done` 的真机回归待补。
- 遗留：`app_meta` 为纯 key/value 表，不纳入 RowShape；`library.ord` 与 `user.pause_new_ratio` 为历史遗留无用列，留待统一清账。

#### 提醒接入系统通知权限（代码完成，待真机）

- 目标：提醒不再假设通知权限已开。开启提醒时主动申请系统授权，提醒的展现形式（横幅/锁屏/声音）交系统决定，应用不强制。
- 改动：
  - `service/ReminderContext.ets`：接口新增 `notificationEnabled(): Promise<boolean>`。
  - `data/AppStore.ets`：新增 `notificationEnabled()`（查询，异常返回 false）与 `requestNotificationPermission()`（未开时调 `requestEnableNotification(context)`，返回最终开关状态）；`updateSettings` 在「提醒由关到开」时先申请权限，再走原有 `refreshReminder()` 重排。
  - `service/ReminderService.ets`：发布前查 `store.notificationEnabled()`，未开时记一条 `reminder/permission` 错误并返回，不再反复尝试发布；`ReminderRequestAlarm` 显式指定 `slotType = SERVICE_INFORMATION`，提醒方式交给系统通知设置。
- 取舍：`slotType` 用服务提醒槽位（`SERVICE_INFORMATION`），因为每日提醒属于信息服务而非社交通信，系统会按该槽位的用户设置决定是否横幅/响铃。
- 验证：`run-tests.ps1` 362 全绿；`check-i18n.ps1` 通过；`AppStore.ets` 无 IDE 诊断。真机待验：开启提醒弹授权框、授权后提醒可达、拒权后只留一条 permission 错误、已授权改时间替换旧提醒。
- 遗留：权限被用户在系统设置里关闭时不会二次弹框，仅记一条错误（系统授权框每应用只弹有限次，静默失败更可控）。

#### 巩固改为整轮全量回归（代码完成，待真机）

- 目标：「短时巩固」的语义是把上一轮内容整体再练一遍，抽样 N 个与之矛盾，且 `consolidationSize` 从未在设置页暴露，用户改不了。取消抽样概念。
- 改动：
  - `logic/Consolidation.ets`：`sampleConsolidation(candidates, newWordKeys, size, singleRoundDay, random)` 改为 `consolidationPack(candidates, newWordKeys, singleRoundDay, random)`——去重后全量返回，删除 `size`/`limit`；`startConsolidation` 同步去掉 `size` 参数。
  - `logic/Scheduler.ets`：`DailySettings` 删 `consolidationSize`，`dailySettings` 删 `clampSetting(..., 4, 12)`，`effectiveSettings` 对象字面量删该键，`startConsolidationAfterRound` 不再读 `cfg`。
  - `model/Models.ets`：`Settings` 删字段，`defaultSettings`/`copySettings` 同步；`logic/StateNormalize.ets` 删补默认值。
  - `view/TodayView.ets`：巩固条文案改为「把上一轮的卡片全部再练一遍」。
  - 注释同步：`LearningStore.roundCardsOf`、`Index.startConsolidation`。
- 取舍：
  - 两次巩固用的是同一条 `chain.pack`，即同一批题连着考两遍，这是「短时重复覆盖全部内容」的代价，已与 Han 确认接受。
  - 题量由「一轮 12 词 + 3 音标 + 抽样 6 ×2」变为「一轮 15 + 15 ×2」；负担控制交给每轮词数（8–16）与音标数（0–6）。
  - 存档兼容：`settings` 存在 `app_meta` 的 JSON blob 里，旧档多出的 `consolidationSize` 键被忽略，不动 `STATE_VERSION`；已生成的 6 项旧包随当天跨日作废，不做数据订正。
- 验证：`run-tests.ps1` 362 → 364 全绿；新增 `consolidation_pack_covers_every_card_in_round`（14 词 + 1 音标全部入包）与 `pack_keeps_every_candidate_and_drops_duplicates`；变异验证（临时改成 `slice(0, 6)`）仅全量用例变红，其余不受影响，已恢复。`check-i18n.ps1` 通过。
- 文档：`docs/daily-learning-plan.md` 规则基线/1.6 节/5.2 节/第 9 节同步；ADR 0005 在「巩固包每次全量出」条目下记录 2026-11-29 改判。

#### 巩固范围可设置 + 记录列表术语与进度条（代码完成，待真机）

- 需求：
  1. 巩固改成「完全复习 / 抽查 N 个」两态，放在设置里由用户选；
  2. 记录页 tab `学习池 → 学习列表`，过滤 `出错 → 薄弱项`；
  3. 列表里的音标行改成与单词行同一排列，音标在前并着色；
  4. 每条显示完成度进度条（单词 = 毕业进度，音标 = 掌握程度）。
- 改动：
  - `logic/Consolidation.ets`：新增 `CONSOLIDATION_FULL`/`CONSOLIDATION_SAMPLE`；`consolidationPack` 加回 `size`（`<= 0` 不截断，`> 0` 取前 N）；`startConsolidation` 同步加回 `size`。
  - `model/Models.ets`：`Settings` 加回 `consolidationSize` 并新增 `consolidationMode`，默认 `full` / `6`；`copySettings` 同步。`logic/StateNormalize.ets` 为旧存档补默认。
  - `logic/Scheduler.ets`：`effectiveSettings`/`DailySettings`/`dailySettings` 透传两个字段（size 夹在 4–12）；`startConsolidationAfterRound` 仅在 sample 时把数量传给链，full 传 0。
  - `view/SettingsView.ets`：学习偏好里新增「短时巩固」块：两个 Chip（完全复习 / 抽查）+ 抽查时显数量 stepper（4–12）+ 预估题量文案。
  - `logic/TodayPool.ets`：`PoolEntry` 新增 `progress`（0–1）；`poolEntries` 新增可选的 `disabled` 参数并先按词分组 `typeScores`（Map），避免逐条 filter 全表。
  - `view/RecordsView.ets`：tab/过滤/空文案换词；音标行主体用 `Palette.primary` 着色并把例词提到第一行；第二行改为固定 120vp 进度条 + 原有来源/毕业时间标签；`ForEach` key 加入 `progress`。
  - `data/store/LibraryStore.ets`：`parseImport` 的去重范围从「该用户全部词库」缩到「同一次导入文件内部」，跨词库已有词不再被跳过；`duplicates` 语义随之变为「文件内重复数」。
- 关键口径：
  - 单词进度 = `(已通过题型数 + 通过天数) / (需通过题型数 + 3)`。分母用 `requiredTypes` 实时算，禁用与 N/A 题型会退出分母，不写死 `/5` 或 `/6`。
  - 音标进度 = `score / 5`（`PHONEME_MAX_SCORE`）；毕业行（含当天毕业、抽查、待补考）恒为 1。
  - 巩固范围放在全局 `Settings` 而不是每用户：每用户字段需要改 `user` 表结构与 `DB_VERSION`，代价远大于收益；设置页已明写「对所有学习者生效」。
  - 音标与单词共享同一份进度：`item_state`/`type_score` 按 `wordKey` 索引，跨词库重复的词不会学两遍。
- 验证：`run-tests.ps1` 364 → 369 全绿；新增 `sample_size_truncates_pack`、`chain_uses_sample_size`、`sample_mode_limits_pack_from_settings`（设置值真的限制包长）、`progress_is_zero_for_new_words_and_full_for_graduates`、`word_progress_counts_passed_types_and_days`；`check-i18n.ps1` 通过。
- 遗留：
  - 巩固范围为全局设置，若以后要按学习者区分需动 `user` 表迁移。
  - `parseImport` 不再跨库去重后，同一词可能出现在多个词库；`libraryWordCount` 已用 Set 去重，统计值不受影响。

#### 薄弱项改用错误/答对比值判定（代码完成，待真机）

- 起因：真机截图里 nose（6 题型全通过、待满日 2/3）在「薄弱项」里显示约 90% 进度。进度本身没错——它确实快毕业；错在同一行里既说"你离毕业只差一天"又说"你是薄弱项"。
- 修改：`logic/TodayPool.ets` 新增 `isWeak(entry)` 与 `WEAK_ERROR_RATIO = 1`：`errorCount >= 1 × correctCount` 才算薄弱；`correctCount = 0` 且 `errorCount > 0` 视为最薄弱；当天毕业行永不算薄弱。
- 关键约束：`POOL_OTHER` 是 `POOL_ERROR` 的互补条件，两处必须共用 `isWeak`，否则条目会从两个过滤里同时消失（架构文档里的「互斥完备」）。
- 效果：错 1 次但答对 5 次的词（如 nose）不再进薄弱项；错与对持平的词仍然进。
- 验证：`run-tests.ps1` 369 → 370 全绿，新增 `weak_needs_errors_at_least_matching_corrects`（同时断言互斥完备性）；变异验证（临时改回 `errorCount > 0`）仅该用例变红，已恢复。
- 遗留：进度公式仍是单调量（已通过题型数与通过天数只增不减），进度条只表达"离毕业多远"，不表达"掌握得牢不牢"。若要反映掌握度需另做掌握度口径，不要改这个公式的含义。

#### 学习列表下限与抽查覆盖率（代码完成，待真机）

- 需求：
  1. 记录页薄弱项与毕业两个过滤加数量角标；
  2. 定义学习列表下限 = 可用单词上限的 50%（只算单词，音标不学则为 0）；低于下限时提高抽查覆盖率；
  3. 新词来源限定在当前词库，只在单元间自动往后走，不跨词库；逐轮重复练作为兜底。
- 改动：
  - `logic/Queue.ets`：新增 `minWordPoolSize()`（`wordPoolCap / 2`）与 `roundSpotLimit()`（列表偏薄时名额放宽到本轮一半卡位）；`buildRound` 把 `items`/`wordCap`/`minCap` 的计算提到抽查之前，列表偏薄时绕过当日抽查额度、用 `spotLimit` 作为单轮上限。
  - `logic/Scheduler.ets`：`newWordCandidates` 从“当前单元 → 全部词库”改为“当前单元 → **当前词库其他单元**”；无游标时退到用户第一个词库，避免完全取不到新词。
  - `view/RecordsView.ets`：`weakTotal`/`gradTotal` 两个 `@State`，`refresh()` 里用全量 entries 算（不能读 `poolCache`，它已经是过滤后的子集）；`modeChip` 改为 Row + 数量角标，只在数量 > 0 时显示；切用户时归零。
- 取舍：
  - 列表偏薄时抽查名额上限取 `max(2, 卡位/2)`，不直接给满轮：否则已毕业词会占满整轮，未毕业词一个也练不到。
  - 抽查绕过的是**当日额度**，不是“毕业满 7 天、距上次抽查满 7 天”这两个资格条件——资格是抽查的语义基础，放宽它就变成随机重练了。
  - “加更多抽查”不能提高学习列表数量（抽查不写 `item_state`），它只能提高每轮里已毕业词的曝光；列表数量本身受词库词量硬上限约束。
- 验证：`run-tests.ps1` 370 → 374 全绿；新增 `thin_pool_raises_spot_limit`、`full_pool_keeps_spot_limit_at_two`、`limits_derive_from_pool_cap`、`new_word_candidates_stay_in_current_library`；两个原“每轮最多 2 个抽查”用例的种子词从 12 改到 60（现在只有列表不低于下限时才走额度规则）。
- 变异验证过程中的真问题：`thin_pool_raises_spot_limit` 最初用「本轮出现过几个抽查词」断言，**被打红失败却仍然通过**——因为第 7 步毕业词补位也会把同样的词拉进本轮。改成断言「本轮前 5 个卡位都是抽查词」（抽查排在最前）后才能真的捕捉变异。

#### 音标跨音节误合并与全库字符清理（代码完成，待真机）

- 现象：`bedroom` 被归入含 `/dr/` 的词。根因是 `ipaPhonemes` 纯贪婪字符串匹配，只有重音符号与空格能打断合并，**音节边界不在数据里**。
- 全库摸底（10000 条）：多符号辅音簇命中 `/tʃ/` 311、`/dʒ/` 528、`/tr/` 372、`/dr/` 73、`/ts/` 34、`/dz/` 21；元音类 13 个多符号音标结构上无法跨音节误合（短语带空格、复合词后半多为辅音开头）。
- 新增 `logic/PhonemeSplit.ets`：`phonemesForWord` / `wordHasPhoneme`，先分词再按词素边界拆簇。
  - A 复合词切分：把拼写切成若干词典已有词，**只有切出的音标序列与整词完全一致**才认边界，宁可漏拆也不误拆。
  - B 弱读音节：词尾 `-tery/-tory/-tary/-tury/-tsy` 时簇后只剩一个元音则拆开，`-try` 不拆（`geometry` 的 `tr` 是真 onset）。
  - 两条护栏：`KEEP_CLUSTER`（`cartridge`/`portray`/`wardrobe`，拼写能切但音节不是那回事）、`FORCE_SPLIT`（`switzerland`）。
- 接入点：`Scheduler.buildSoundQuestion`（正确选项候选）、`LearningStore.phonemeExamples`（音标页例词）。干扰项排除仍用旧的纯音标判定——多排除一个词只是少个选项，不会出错题。
- 数据清理：`pep_dictionary.json` 修 64 行——西里尔 `є`→`e`（46）、希腊 `ε`→`e`（1）、编码损坏的 `^`→`ɡ`（14）、音标里的多余 `?`（4）。内置词条每次启动从 rawfile 重建，存量用户同样生效。
- 验证：全库 A/B 对比（开/关新规则）共 **14 个词改变、0 个误伤**：`/tr/` 9（battery、courtroom、dormitory、laboratory、mystery、outrage、outright、restroom、secretary）、`/dr/` 2（bedroom、handwriting）、`/ts/` 3（curtsy、outset、Switzerland）；`tʃ`/`dʒ`/`dz` 0 改动。单测 374 → 387 全绿。
- 遗留：`footstep`、`sightseeing`、`whatsoever` 仍误判，原因分别是词典音标用了裸 `u`、缺 `seeing` 词条、`what` 与整词 `hw` 写法不一致；已记入 `docs/TODO.md`。

#### 词条搜索列表居中与搜索上下文丢失（代码完成，待真机）

- 现象一：词条列表不满一屏时内容垂直居中。根因是 `Scroll` 未设 `.align()`，默认内容对齐居中；补 `.align(Alignment.TopStart)`。已修 `DictionaryView` 词条列表与 `LibraryDetailView` 详情页。
- 现象二：点开单词信息返回后，搜索词与过滤结果丢失。根因是 `onOpenWord` 走 `startCard` 切换路由，`DictionaryView` / `LibraryDetailView` 被销毁重建，`@State` 全部重置。
- 改法：`query`/`category`/`page` 改 `@StorageLink`（`dictQuery`/`dictCategory`/`dictPage`），`LibraryDetailView` 的 `query` 用 `libraryQuery`；在 `Index` 的菜单入口（浏览词条 / 词条规范 / 词库详情 / 补词）主动清零，保证新一次进入是干净的。
- 验证：`run-tests.ps1` 387 全绿；`DictionaryView`、`LibraryDetailView`、`Index` 无 IDE 诊断。

#### 练习卡答完后可跳对应学习卡（代码完成，待真机）

- 需求：不论选择题还是拼写题，答完都要能跳到对应卡片：单词→单词学习卡，音标→音标例词卡。
- 现状与缺口：结果弹层（错满时才出现）原本点了结果词能进单词卡；**音标题没有任何例词入口**，`onOpenPhoneme` 在练习页里从未被调用；答题中内联区（选择/拼词/拼写）与复习层都没有链接。
- 改动（`view/PracticeView.ets`）：
  - 新增作答快照 `ansPhoneme`：音标题取 `qKey`，单词的 sound 题取 `qPhoneme`。跳卡不再读会随题号变化的活值。
  - 统一入口 `openAnswerCard()`：有音标进例词卡，否则进单词卡；**不推进题目**——作答后会自动朗读并上 400ms 输入锁，`resultNext` 会被挡住，点了没反应比多留一步更糟。返回后仍停在已答的那一步，直接点「下一个」。
  - 选择、拼词、拼写三个内联区在答完后多一行「查看学习卡片 / 查看音标例词」；结果弹层把音标符号做成可点色块；复习层（三次用完那张）词与音标也可点，且不推进题目。
  - `view/SoundPracticeView.ets`：音标练习答完后除原来的下划线，补一行「查看音标例词」明示入口。
- 验证：`run-tests.ps1` 387 全绿；`check-i18n.ps1` 通过；两个视图无 IDE 诊断。

#### 跳卡入口改挂在词/音标本体上（代码完成，待真机）

- 反馈：不要单独一行可点的文字链接，入口要长在单词或音标上；标题位置只允许一行灰字提示。
- 规则落地：
  - 标题本身就是单词（audio / listen-spell / listen-word）：答完后点标题单词进卡片，下方一行灰字「点击单词查看卡片」。
  - 标题本身就是音标（音标题、sound 题）：答完后点音标色块进例词卡，下方一行灰字「点击音标查看例词」。
  - 标题是释义（meaning 类）：入口挂在单词选项上，答完后选项加下划线、点击进该词的卡。
  - 标题是释义、答案是拼写结果：入口挂在拼出来的单词上（`revealSlot`）；答对显示单词本身（绿色），答错显示「正确答案：X」（红色），都带下划线。
  - 复习层与结果弹层：去掉可点文字，词/音标本体可点 + 一行灰字提示。
  - 音标练习页：去掉可点文字，音标本身（已有下划线）可点，提示改为「点击音标查看例词」。
- 实现细节：`openPhonemeCard()` / `openWordCard()` / `openWordCardByOption()` 三个入口分开，不再用“有音标就优先音标”的统一分支——否则在同时展示音标与单词的弹层里，点单词也会跑到音标卡。
- 验证：`run-tests.ps1` 387 全绿；`check-i18n.ps1` 通过；两个视图无 IDE 诊断。

#### 从卡片返回保持作答状态（代码完成，待真机）

- 现象：从链接卡片返回后，选项颜色还在（来自 `store.quiz`），但揭示行变空、拼写框空白、已填字母消失。
- 根因：`PracticeView` 在路由切换时被销毁重建，`ansKey/ansOptions/ansPhoneme/typed/fillSlots` 这些只在组件内的 `@State` 全部回到初值。
- 改法：`sync()` 末尾新增 `restoreAnsweredState()`，在 `quiz.answered` 为真时按 store 恢复：
  - 作答快照为空时用 `snapshotAnswer(quiz.picked, quiz.typed)` 重建（只补空值，不覆盖正常流程刚拍下的快照）；
  - 拼写框为空时回填 `quiz.typed`；
  - 字母填空通过 `restoreFillAnswer()` 把已提交的答案重新摆回空位；池子里凑不齐字母就保持空白，不造假。
- 已核实：`useTile` / `unsetSlot` / `answer` / `checkFill` / `checkSpelling` 都有 `qAnswered` 守卫，恢复出来的已答状态是只读的，不会被改掉。
- 验证：`run-tests.ps1` 387 全绿；`PracticeView` 无 IDE 诊断。

#### B1 落盘成本显式标脏（代码完成，待真机）

- 目标：`flushState()` 原先无条件把 13 个域置脏，每次落盘都要对全表重建签名；改为按修改点标脏。
- 改动（6 批 + 1 批测试基建）：
  - B1-1 `day_score`、B1-2 `phoneme_state`、B1-3 `type_score`、B1-4 `graduated_word`、B1-5 `item_state`、B1-6 `library/unit/unit_word`
  - `StoreHost` 增加对应 `markXxxDirty`；因写入逻辑多在 logic 层纯函数内，标脏落在调用方
  - `logic/Score` 的 `recordFallback`/`resetFallback` 改为返回「是否真的变化」，否则出题热路径每张卡都会标脏、等于没优化
  - `libraries` 的失效信号复用 `markLibrariesDirty`，同时供记录页缓存判定
  - `days` 未纳入：每人每天一行，比对成本可忽略，写点分散在惰性建行/轮次累加/音标结算/每日重选，漏标会丢当天轮次
- 收益：每次落盘参与比对的范围从 13 张表（含 day_score/type_score/item_state/libraries 等万行级）降到 7 张小表（user/day/cursor/message/cleanup_done/milestone/meta）
- 测试：新增 `DirtyMarking.test`（15 条）。DomainProbe 记录标脏调用，逐域指纹差分断言「实际变化的域 ⊆ 标脏的域」。**用例有效性用变异测试验证**：分别删除 `parseImport`/`settleToday`/`startRound`/`applyStatCount` 的标脏后对应用例全部失败，恢复后回到全绿。第一版结算用例曾因答题未命中原解而空转，正是变异测试暴露的。

#### B3 数据边界（代码完成，待真机）

- B3-1 `settings()` 返回副本：原先直接返回 `state.settings`，视图「取一份 → 改 → 提交」实际是「先改活状态再提交」。只改这一处，`SettingsView` 十处调用因此自动正确。
- B3-2 `TodayView` 补 `onChange` 通道：原先 `aboutToAppear` 里 `beginDay()` 物化当天音标集合后无人通知，记录页可能读到旧 `day.phonemes`。定时器内的巩固链刷新不通知（每分钟一次，会让记录页全量重算）。

#### B4 杂项清理（代码完成，待真机）

- P2-1 `WORD_QUIZ_TYPES` 去重；题型显示名收敛到 `Score` 的 `quizTypeLabelEn/Zh`，报表页与设置页共用（可见变化：报表页改用长文案）。
- P2-7 新增 `ReminderContext` 窄接口，`service` 层不再 import `AppStore`。
- P2-4 `DictionaryStore` 四个写方法与 `CardView.addOnlineWord` 补 demo 守卫，并新增用例验证 demo 下写库不发生。
- P2-3 `weekSessions/monthSessions` 下沉为 `logic/Records` 的 `weekRounds/monthRounds`（+3 条用例）；删除重复的旧版收藏 API（`pinId` 对 WORD 与旧格式同值，数据兼容）。
- 放弃项：P2-5 路由常量（唯一一次漂移 P1-4 已修，替换几十处字符串还要逐条回归返回路径，宜与 P1-1 合并）；P2-3 的 `init()` 迁移编排（当前无缺陷，风险最高）。

#### B5 主线程与门面（部分完成）

- B5-1 记录页：新增 `active` 门控（不可见时不算池子，切回时无条件刷新）+ 库内顺序缓存（键为 userId 与词库版本号）。
- B5-2 提醒重排收敛：`AppStore.refreshReminder()` 成为唯一入口，触发点八处，视图层不再 import `ReminderService`。删除用户/重置进度/清空数据三处为新增行为（原先提醒仍指向旧数据）。
- 未做：`AudioFacade`（音频涉及播放时序与音频锁，D1.x 已踩坑，收益不抵风险）；P1-1 `Index` 拆分待定。
- 验证：`assembleHap` BUILD SUCCESSFUL（8.3 s / 修复后 7.3 s），无新增警告；现有单测不引用 AppStore，API 变更不影响编译；无设备，手工"杀进程重启不丢"待 D14 回归。
- 评审：第 1 轮 **PASS**。确认关键路径覆盖齐全、UI 时序未变、`rebuildDatabase` 写链化后 `flushing` 成对、`writeChain` 不会变为 rejected、导入失败可由调用方感知。
- 采纳建议（非阻塞）：导入失败时补 `allDirty()` 并排一次增量写，避免内存新状态等不到下次 flush。
- 遗留观察：
  1. `gradePhoneme`（音标跟读）仍走 400ms 节流，非计划列举节点，D14 回归时评估；
  2. 文件降级模式下 `persist` 首次可能保守返回 false（实际随后写成功）；
  3. `init` 在数据库打开失败分支的 persist 早于内置词典合并，仅下次保存补齐（罕见路径）。
- 结论：接受，进入 D2.4。

#### D2.4 降级会话恢复（已通过，3 轮）

- 目标：文件降级或读库失败后，下次启动按时间戳判断 JSON 存档与数据库哪份更新，取较新一方并清理标记。
- 改动：
  - `model/Models.ets`：`AppState` 新增 `lastSavedAt`，`createEmptyState` 默认 0。
  - `data/AppDatabase.ets`：`metaOf` 写入 `last_saved_at`，`loadStateInner` 读取；旧库缺该键按 0 处理。
  - `data/AppStore.ets`：
    - 新增 `stateMergeable`、标记文件 `${statePath}.pending-merge` 的读写/清除，以及 `discardStateFile()`。
    - `flushStateFile()` 仅在 `stateMergeable` 时推进 `lastSavedAt` 并写标记；不可信会话沿用文件原时间戳。
    - DB `sync` 成功、整库导入成功、迁移导入成功后均置 `stateMergeable=true` 并清标记；数据库胜出/合并成功后删除残留 JSON 与 `.bak`。
    - `applyPendingMerge()`：启动时若有标记，用 `readLegacyState()` 取文件存档，`lastSavedAt` 更大则 `importAll` 覆盖；覆盖失败置 `degradedToFile` 并返回文件状态（保留标记与 JSON，下次重试）。
    - 读库失败/开库失败分支：有存档时保留标记但不新增、不推进时间戳；无存档时才清标记，避免空状态在下次启动覆盖数据库。
- 验证：`assembleHap` BUILD SUCCESSFUL（多轮 6.8–9.5 s），无新增警告（仅 AppDatabase 原有 "Function may throw exceptions"）。无设备，故障注入场景待 D14 手工回归。
- 评审：
  - 第 1 轮 **FAIL**：读库失败会话把空/旧 JSON 标成最新，重启后会覆盖完好数据库；`applyPendingMerge` 导入失败后标记被随后的 flush 清掉；标记文件 fd 泄漏。
  - 第 2 轮 **FAIL**：读库失败会话无条件清标记，导致“降级→读失败→恢复”链路中唯一 JSON 副本在第三次启动被删。
  - 第 3 轮 **PASS**：链路闭合，空/旧存档不再覆盖数据库，marker 生命周期无错误窗口。
- 采纳建议：合并读取改用 `readLegacyState()`（主档损坏时可用 `.bak`）；补充不可信会话冻结时间戳的注释。
- 与计划的差异：原计划“读库失败即写 pending-merge 标记”，评审确认该做法会让不可信状态反向覆盖数据库；改为仅“状态可信（来自成功读库/迁移）”时才写标记，读库失败会话保留既有标记、不再新增。
- 结论：接受，进入 D3。

#### D3 数据层测试（已通过）

- 目标：把词典同步的差异算法与行编解码抽成纯函数，使持久化层可在无设备环境验证，并补数据层用例。
- 改动：
  - 新增 `data/RowDiff.ets`：`RowDiff{upsertKeys, deleteKeys}` + `diffRows(previous, next)`（key→签名的通用差异，纯函数）。
  - 新增 `data/DictRow.ets`：`DictRow` 行结构、`dictRowOf`、`dictEntryOf`、`dictSignature`（从 AppDatabase 迁出）。
  - `data/AppDatabase.ets`：`syncDictionary` 先构建签名表再走 `diffRows`，仅按结果执行 upsert/delete；`putDictionary` 用 `dictRowOf`，`loadDictionary` 用 `dictEntryOf`；删除原私有 `dictSignature`。
  - 新增 `src/test/RowDiff.test.ets`（5 例：新增/修改/未变/删除/重命名/空集）与 `src/test/DictRow.test.ets`（4 例：完整往返、稀疏词条、空 origin+buildin=0、key 归一化），注册进 `List.test.ets`。
- 验证：`assembleHap` BUILD SUCCESSFUL（6.7 s / 1.0 s 增量），无新增警告（AppDatabase 原有 "Function may throw exceptions" 不新增）；纯函数用例可在本地单测执行，设备相关场景无真机。
- 评审：第 1 轮 **PASS**。确认抽取前后 upsert/delete 判定、key 归一化、写入顺序、快照更新等价；`dictEntryOf(dictRowOf(e))` 与原加载逻辑等价（origin/builtin/缺列）；`dict_edit` 分支未受影响；用例真实覆盖差异语义。
- 未覆盖项（设备/文件系统限制）：事务失败回滚、旧 JSON 迁移幂等、降级标记覆盖，留待 D14 手工回归；评审建议后续可把 `applyPendingMerge` 的覆盖判定抽为纯函数补测。
- 结论：M1 全部任务（D1、D2、D3）完成，进入 M2 的 D4。

#### D4 词典索引与搜索防抖（已通过）

- 目标：`findEntry` 不再线性扫描 1 万条词典；搜索输入防抖，搜索提示每次查询只算一次；分类浏览走首字母桶。
- 改动：
  - 新增 `logic/DictionaryIndex.ets`：`DictionaryIndex`（`Map<normalizedWord, DictEntry>` + 首字母桶，重复拼写保留首条、桶保留全部条目）、`initialOf()`；模块级共享索引 `dictionaryIndexFor(entries)`（数组引用+长度自动失效）与 `markDictionaryIndexDirty()`。
  - `logic/Scheduler.ets`：`findEntry` 改为 `dictionaryIndexFor(state.dictionary).find(spelling)`，O(1)。
  - `data/AppStore.ets`：`mergeBundledDictionary()` 与 `updateWord()` 自建词条原地改写后标记索引失效；新增/导入/删除/整体替换由引用或长度变化自动失效。
  - `view/DictionaryView.ets`：搜索输入 200ms 防抖（`scheduleSearch/cancelSearch`，`aboutToDisappear` 清理）；`matchHint/suggestWord/hintQuery` 状态化，每次防抖后只算一次，`hintQuery` 与当前查询不一致时不展示建议；`suggestedBase()` 改用 `findEntry` 常数次命中；无搜索词且非词条规范模式时，分类浏览直接取首字母桶（保持自建在前、内置在后的顺序）。
  - 新增 `src/test/DictionaryIndex.test.ets`（5 例：归一化查找、重复保留首条、首字母桶与顺序、跨数组切换、原地改名需显式失效）并注册 `List.test.ets`。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.8 s，采纳建议后 7.5 s），新增/修改文件无 ArkTS 警告；无真机，1 万词条输入帧率与单测执行留待 D14 复核。
- 评审：第 1 轮 **PASS**。确认所有改变 `state.dictionary` 的路径都会让索引更新（无「引用/长度不变且内容变化」的漏失效路径）、`findEntry` 与原实现语义等价、防抖无丢失输入或定时器泄漏、桶路径顺序与内容与原分类结果一致、无越界改动。
- 采纳建议：①首字母桶保留全部条目（含重复拼写），避免分类页与「全部」行数不一致；②新增 `hintQuery`，防抖窗口内不展示上一条查询的建议，避免点击打开旧词；③补充跨数组切换与桶内顺序用例；删除未使用的 `findByKey`。
- 遗留建议（转 D5/D6）：批量导入/备份合并时每次 `push` 都会触发一次索引重建（O(n×m)），可在批量流程内改用局部 key 集合、末尾只标脏一次。
- 结论：接受，进入 D5 缺口词条查询优化。

#### D5 缺口词条查询优化（已通过）

- 目标：缺口词条查询不再有 O(n²) 去重，复用 D4 的常数时间词典索引。
- 改动：`data/AppStore.ets` 的 `missingWordsFor(libraryId)` 将 `missing.some((m) => normWord(m) === normWord(spelling))` 改为 `Set<string>` 记录已处理键；`findEntry` 已由 D4 走共享索引，单库查询降为 O(n)。`missingWordsForAllLibraries()` 原本已用 Set，未改动。
- 验证：`assembleHap` BUILD SUCCESSFUL（6.9 s），无新增警告；无真机，500 词词库耗时对比留待 D14 复核（静态分析为 O(n)）。
- 评审：第 1 轮 **PASS**。确认两处均以 `normWord` 为键、返回集合/顺序/原始拼写与原实现等价；先查后去重改为先去重后查不影响结果（同一规范化键的 `findEntry` 结果必然相同）；范围内无遗留线性扫描或 `some()`，无越界改动。
- 遗留建议（非阻塞）：两个方法主体重复，后续 D13 拆分 AppStore 时可抽 `collectMissing(libraries)` 复用。
- 结论：接受，进入 D6 启动与内存。

#### D6 启动与内存（已通过）

- 目标：随包词典不在启动时常驻、二次启动不解析 3 MB JSON；整词典更新时批量写库；退后台不再无条件重建卡片快照。
- 改动：
  - `model/Models.ets`：`AppState` 新增 `dictionaryFingerprint`（随包词典指纹），`createEmptyState` 默认 ''。
  - `data/AppDatabase.ets`：`app_meta.dict_fingerprint` 读写；`syncDictionary` 先收集差异行、按 500 条一批 `batchInsert`（SDK 默认 ON_CONFLICT_REPLACE），随后逐 key 删除；新增 `dictBucket()` 与插入路径共用，删除已无引用的 `putDictionary`。
  - `data/AppStore.ets`：
    - 新增 `bundledFingerprint()`（读原始字节求 `${长度}:${哈希}`，不解析 JSON）与 `bundledEntries()`（懒加载）：指纹一致时启动完全跳过随包词典解析与合并；合并后立即释放 `bundledDictionary`，只有编辑内置词条/恢复备份时才按需加载。
    - `mergeBundledDictionary()`、`deleteWord()` 副本恢复、`applyBackup()` 改用 `bundledEntries()`；恢复备份后重算指纹。
    - 新增 `cardDirty` 与 `markCardDirty()`：用户/设置/词库/单元/焦点单元/复习/词典修改点置位，`publishCard()` 成功后清零；`flushNow()` 仅在 `cardDirty` 或日期变化（跨零点到期数变化）时推送。
    - `normalizeState` 为旧状态补指纹默认值。
- 验证：`assembleHap` BUILD SUCCESSFUL（9.5 s，采纳建议后 9.1 s）；AppDatabase 仍为既有 "Function may throw exceptions" 提示，无其他新增；无真机，冷启动耗时/内存峰值与二次启动实测留待 D14。
- 评审：第 1 轮 **PASS**。确认首次启动、读库失败、旧 JSON 迁移、`pendingImportAll`、降级、备份整体替换、随包更新、文件缺失等分支均能正确合并或跳过，不存在“写了指纹没写词条”的中间态；懒加载语义与编辑/删副本恢复一致；批量 upsert 字段与旧实现等价、先 upsert 后删除、失败回滚清快照；卡片置位覆盖主要修改点。
- 采纳建议：删除已无引用的 `putDictionary`；`flushNow` 增加“日期变化”条件，避免跨零点后到期数长期不刷新。
- 遗留说明/建议：
  - `bundledEntries()` 的懒加载结果在本次会话内缓存，未在每次使用后释放——以少量常驻内存换取编辑/恢复备份时不重复解析 3 MB，属于对“合并后释放”的折中，已记录。
  - 启动在指纹命中时仍会执行一次全量行 diff（只省 JSON 解析）；可后续按指纹跳过置脏。
  - `applyBackup` 非替换分支不重新合并随包词典，为改动前既有行为，未在本次扩大范围。
- 结论：接受，进入 D7 表结构与级联删除。

#### D7 表结构与级联删除（已通过）

- 目标：为高频查询补索引；删除用户时显式清理其词库/单元/词/复习等行，避免残留。
- 改动（仅 `data/AppDatabase.ets`）：
  - `SCHEMA` 保持建表语句不变；新增 `INDEXES` 常量（`idx_review_user`、`idx_unit_library`，均 `IF NOT EXISTS`）。`open()` 建表成功后单独 try 逐条补建索引，索引失败不影响整库可用性。
  - `deleteUserRows()` 在原有 user/pinned/review/day/cursor 删除前，显式按 `user_id` 清理 `unit_word → unit → library`，子查询用 `?` 绑定 userId。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.0 s，采纳建议后 6.7 s），无新增警告之外的问题；无真机，行数与升级行为留待 D14。
- 评审：第 1 轮 **PASS**。确认索引 DDL 对旧库/新库安全、不触碰数据即可完成升级；子查询 DELETE 语法合法、参数绑定无注入；删除顺序满足引用关系，无遗漏表；与 `syncLibraries→removeLibrary` 的重复删除幂等。
- 采纳建议：索引创建移出建表 try，失败仅忽略；`deleteUserRows` 增加“调用方需同步移除 state.libraries”的约束注释。
- 遗留建议：
  - `review` 主键 `(user_id, kind, item_key)` 的自动索引已覆盖 `user_id` 前缀，`idx_review_user` 可能冗余、带来少量写放大；按计划保留，待 Profiler 证伪后再删。
  - 升级后行数不变、删除用户后 8 表残留为 0 尚无自动化/真机断言，列入 D14 回归。
- 结论：接受，进入 D8 提醒配置。

#### D8 提醒配置与失败可见（已通过）

- 目标：提醒不再硬编码包名；发布失败不再静默，用户可在消息中心看到原因。
- 改动：
  - `data/AppStore.ets`：新增 `bundleName()`（取自 `context.applicationInfo.name`，context 为空返回 ''）。
  - `service/ReminderService.ets`：删除 `BUNDLE_NAME` 硬编码，`wantAgent.pkgName` 改取 `store.bundleName()`；`publishReminder` 失败时 `setReminderId(0)` 后按界面语言写入 `logMessage('error', '提醒发布失败', '请检查通知权限…')`。
- 验证：`assembleHap` BUILD SUCCESSFUL（8.0 s，修正注释后 6.7 s）；无真机，改包名/关权限场景留待 D14。
- 评审：第 1 轮 **PASS**。确认 `applicationInfo.name` 即 bundleName；`module.json5` 中 ability 名与 `ABILITY_NAME` 常量一致、提醒可拉起应用；失败提示与 `save()` 无递归（reschedule 只由页面显式调用）、24 小时去重不会刷屏；`zh` 作用域覆盖 catch；无硬编码残留与越界改动。
- 采纳建议：修正被新方法隔断的 `logMessage` 注释位置。
- 遗留建议：包名为空时提示语应区分“应用信息异常”与“通知权限”；失败消息仍走 400ms 防抖落盘；发布前后顺序为先取消旧提醒，失败时当天无提醒（超出 D8 范围）。
- 结论：M2（D4–D8）全部完成，进入 M3 的 D9 i18n 清理。

#### D9 i18n 清理（已通过）

- 目标：App 页面在中文模式下不再出现英文按钮/提示；提供可重复执行的残留自检。
- 改动：
  - `pages/Index.ets`：`Add a user first`（8 处）、`Failed to load local data`、导出备份的 3 个 toast 本地化。
  - `view/StudyView.ets`：新增 `t()`（此前缺失），本地化页面全部英文文案（标题、按钮、提示）。
  - `view/PracticeView.ets`：本地化全部英文文案；`promptTitle()` 8 条题干、结果页计数/入口链接改为双语；快捷复习保留下划线转义提示。
  - `view/CardView.ets`：新增 `t()`；`statusText()/statusColor()` 拆为 `statusKind()` + 文案映射（颜色不再依赖译文）；例句占位、复习行文案、`Root`（首张）本地化。
  - `view/SoundPracticeView.ets`：新增 `t()`，本地化 13 处文案与得分行。
  - `view/CardConfigView.ets`（计划外同属 App 页面）：新增 `t()`，本地化卡片设置页 10 处。
  - `view/WordLookupDialog.ets`：`Word` 占位符本地化。
  - 新增 `scripts/check-i18n.ps1`：整文件正则检查中英分支缺失/相同、`Text('EN')`、模板字符串、`label/placeholder/toast` 英文；白名单为品牌、词性缩写、词典示例、输入确认词与语言名；跳过 `widget/pages`。
- 验证：自检脚本退出码 0；`assembleHap` BUILD SUCCESSFUL（7.8 s / 修复后 7.4 s），无新增警告。
- 评审：
  - 第 1 轮 **FAIL**：`promptTitle()` 题干、结果页模板串、`SoundPracticeView` 得分行、`CardView` 状态文案与例句/复习行、`Index` 导出 toast 仍为英文；`CardView` 颜色判断依赖英文状态值；自检脚本不支持跨行/模板/toast，给出错误的安全感。
  - 第 2 轮 **PASS**：上述阻塞项全部关闭；`statusKind` 与原行为等价；脚本支持跨行与模板双语检查；未发现新语法问题。
- 遗留建议（转 D11/D14）：
  - 自检脚本仍不覆盖双引号字符串、三元 `Text('A':'B')`、自定义 Builder 参数与含 `\'` 的字符串，属工具局限，源码当前无残留。
  - 桌面卡片组件 `widget/pages/*` 有 12 处英文，组件无 store/语言上下文，需在快照中携带语言后再处理，单列后续任务；本次验收口径为“App 页面零残留”。
  - `Index` 新建用户默认名 `User` 在中文下仍为英文（数据默认值，非界面文案）。
- 结论：接受，进入 D10 在线查词安全收口。

#### D10 在线查词安全收口（已通过）

- 目标：在线查词只允许 https 与白名单域名；响应体限制 512 KB；非法地址在设置页即时提示。
- 改动：
  - `logic/DictionaryLookup.ets`：新增 `DEFAULT_LOOKUP_HOST`、`LOOKUP_MAX_BYTES`、`hostOf()` 与 `lookupUrlError(template, extraHosts)`；仅接受 https，剥离 userinfo/端口，权威段含反斜杠/空白/控制字符直接拒绝；白名单 = 内置有道 + 用户逗号分隔域名（支持 `*.` 通配子域，不匹配根域）。
  - `service/LookupService.ets`：请求前做白名单校验，非法直接失败；`maxLimit: 512 KB`、`maxRedirects: 0`（不跟随重定向），响应文本再兜底检查长度。
  - `model/Models.ets`：`Settings` 新增 `lookupHosts`，默认 ''；`Scheduler.effectiveSettings` 透传；`AppStore.normalizeState` 补默认值。
  - `view/SettingsView.ets`：新增自建域名输入框与错误状态，两个输入框 onChange 即时校验，非法时显示提示并阻止保存。
  - `view/WordLookupDialog.ets`：调用时传入 `settings.lookupHosts`。
  - `src/test/DictionaryLookup.test.ets`：新增 http/ftp、未登记域名、端口、通配、大小写、后缀伪装、反斜杠/空白、userinfo 绕过等断言。
- 验证：`assembleHap` BUILD SUCCESSFUL（9.7 s / 修复后 7.0 s）；i18n 自检退出码 0；无真机，在线查词与 DNS 行为留待 D14。
- 评审：
  - 第 1 轮 **FAIL**：①数据库加载路径不经过 `normalizeState`，旧库 `settings.lookupHosts` 为 undefined，`split()` 会崩；②反斜杠可被解析成分隔符，绕过白名单。
  - 第 2 轮 **PASS**：①init 的 DB 分支改为 `normalizeState(merged)`，全项目仅此一处 `db.loadState()`，`false/0` 字段不被覆盖；②权威段过滤反斜杠/空白/控制字符，重新排查未发现绕过路径；测试断言与实现一致。
- 采纳建议：`maxRedirects: 0`；补充后缀伪装/通配根域/反斜杠/空白用例。
- 遗留建议：反斜杠与空白被归类为 `scheme`，提示文案略笼统；结尾点号/IDNA 域名会被拒绝（失败关闭）；自建域若服务端 302 会查词失败，设置页未说明；IPv6 自建域暂不支持。
- 结论：接受，进入 D11 代码清理。

#### D11 代码清理（已通过）

- 目标：清除未引用视图与无用属性，明确重建计数器职责，切换用户不再整页重建。
- 改动：
  - 删除 `view/WordsView.ets`（源码与配置零引用）。
  - `view/StudyView.ets`、`view/PracticeView.ets`：删除未使用的 `@Prop revision`；`pages/Index.ets` 对应调用去掉传参。
  - `pages/Index.ets`：`switchUser()` 移除 `mainKey += 1`，仅 `bump()` 让依赖当前用户的子树刷新；`revision/mainKey/themeKey` 三个状态补充职责注释。
  - `common/Ui.ets`：`Palette` 上方注明“applyTheme 原地改写、页面靠 themeKey 重建读取；Dialog/Toast 不参与 themeKey 重建”的约束。
- 验证：`assembleHap` BUILD SUCCESSFUL（8.3 s / 注释修正后 7.1 s），改动文件无未使用告警；全文无 `WordsView` 引用；切换用户闪动需真机回归（D14）。
- 评审：第 1 轮 **PASS**。确认 `WordsView` 无残留引用；Sounds/Today/Chart 均通过 `@Prop revision` 刷新（Today 另有 `@Watch`），无只靠 `mainKey` 才能更新的缓存；`StudyView/PracticeView` 删除 `revision` 后无内部依赖；三处注释与实际行为一致；无死代码/越界改动。
- 采纳建议：`revision` 注释从“写操作后 +1”改为“写操作或导航后 +1”。
- 遗留建议：`mainKey` 在多数 `goMain` 场景页面本就重建，后续可评估移除；`switchUser` 与调用方 `onSwitch` 各 bump 一次（无害）；切换用户无闪动需 D14 真机确认。
- 结论：接受，进入 D12 异常可观测性。

#### D12 异常可观测性（已通过）

- 目标：数据库、媒体、提醒三类异常不再静默；统一入口写入 24 小时去重的消息中心，控制台只保留 error 级。
- 改动：
  - 新增 `common/ErrorReporter.ets`：`reportError(scope, code, detail)` 先 `console.error`，再交给注入的 sink；sink 注入前的错误进入上限 20 条的待报队列，`setErrorSink` 注入后补报（`null` 会清空队列）。
  - `data/AppStore.ets`：新增 `reportError()`，按 scope 生成中英文可读标题/正文并调用 `logMessage`；init 末尾注入 sink；`degradeToFileArchive` 改用统一入口。
  - `data/AppDatabase.ets`：open/load/import/sync 的 catch 上报 `db` 对应阶段。
  - `service/TtsService.ets`：引擎创建失败与播放错误上报 `media/tts-*`；`service/PhonemeAudio.ets` 初始化失败与播放错误上报 `media/phoneme-*`。
  - `service/ReminderService.ets`：发布失败改用模块级 `reportError('reminder','publish')`。
- 验证：`assembleHap` BUILD SUCCESSFUL（8.3 s / 6.9 s / 6.4 s），警告均为既有类别；无真机，消息中心实测留待 D14。
- 评审：
  - 第 1 轮 **PASS**（无阻塞）：确认 `logMessage` 先查重再 `save()`，`sync` 与降级文案一致可去重，无递归；媒体四类合并为一条；三类覆盖完整。
  - 第 2 轮 **PASS**：队列补报在 init 末尾同步触发，但 `save()` 只排定时器且有去重，无递归；4 处 db code 与阶段对应；接口字面量合法。
- 采纳建议：启动阶段异常补报队列；importAll 的 code 从 `sync` 纠正为 `import`；reminder 改走模块级 `reportError`；`setErrorSink(null)` 清空待报队列。
- 遗留建议：open/load 失败文案沿用“数据保存失败”，略不准确；已知 scope 的 `code/detail` 只进控制台；媒体同次失败仍有 hilog.warn + console.error 两份日志；切换语言后 24 小时内可能出现第二条同义消息。
- 结论：接受，进入 D13 AppStore 渐进拆分。

#### D13 AppStore 渐进拆分（分批，D13.1/D13.2 通过）

- 目标：把 AppStore 的职责按域拆出，尽量逼近 < 800 行，且不改变外部行为。
- 本批改动（提交 `3eea129`，6 files / +300 / −123）：
  - 新增 `data/MessageCenter.ets`：`MESSAGE_TTL_MS`、`pruneMessages`、`appendMessage`（按标题+正文 24 小时去重）、`upsertNotice`、`sortedMessages`、`unreadCount`。
  - 新增 `logic/DictionaryMerge.ets`：`editOriginOf`、`copyAsEdit`、`mergeDictionaryEntries`（原位覆盖内置词条、自建词条追加、副本保留、按规范化拼写去重）。
  - `data/AppStore.ets`：`logMessage/syncNotices/pruneMessages/unreadMessageCount` 委托消息中心；`mergeBundledDictionary` 委托 `mergeDictionaryEntries`；删除私有 `copyEntry`，`editOrigin` 保留为 `editOriginOf` 委托。
  - 新增 `src/test/MessageCenter.test.ets`（4 例）、`src/test/DictionaryMerge.test.ets`（4 例）并注册进 `List.test.ets`。
- 验证：`assembleHap` BUILD SUCCESSFUL（8.6 s），无新增警告；纯逻辑用例无法在无设备环境执行，随评审确认。
- 评审：
  - 第 1 轮 **FAIL**：`DictionaryMerge.test.ets` 的追加用例期望长度 3，实际含 4 条（apple/banana/zebra/yak），断言与实现不符。
  - 第 2 轮 **PASS**：断言修正为 4 且校验末位为 yak；委托前后行为等价（消息去重/排序/未读、合并覆盖与追加顺序）；无越界改动。
- 范围偏差：AppStore 仍为 2584 行，未达 < 800 行目标。剩余批次（LearningSession 会话状态、词典仓库的编辑/CSV/删除、词库与单元管理、备份与设置）彼此耦合较紧，需连带迁移 `persist/publishCard/syncNotices` 等副作用，属于 L 级重构，本轮不扩大范围，记为 D13.3 遗留。
- 结论：D13.1/D13.2 接受；D13.3 未开始，转入 D14 回归与发布。

#### D14 回归清单与验证（自动化通过，手工待回归）

- 构建：`assembleHap`（debug）BUILD SUCCESSFUL，无新增 ArkTS 警告（仅既有 `Function may throw exceptions` 与 media 设备能力提示）。
- 单测：本地单测任务可执行（此前误以为无设备不可跑），首次运行 139 例、1 例失败：
  - `Scheduler.test.ets` 的 `first_round_does_not_fill_with_old_words`。追溯：断言自 `0b0a6cf` 引入后未更新；`086b690` 有意把“旧词补足”扩展到第 0 轮（`buildStudyPlan` 现有注释“每天第 0 轮同样适用”），属测试过期。
  - 处理：用例改名 `first_round_fills_short_plan_with_old_words`，断言改为“dog 为已选词首项、未到期旧词 cat 作为补足被包含”（提交 `30814b1`）；重跑 **139/139 通过**。
  - 注意：`hvigorw test` 在用例失败时仍返回 BUILD SUCCESSFUL，验收需读取 `Words/.test/default/intermediates/test/coverage_data/test_result.txt`。
- i18n：`scripts/check-i18n.ps1` 退出码 0（无缺失中文分支或硬编码英文 UI）。
- 评审：第 1 轮 **PASS**（评审 agent 核对 `buildStudyPlan` 顺序与 `oldLearnedWordCards` 过滤条件、断言非恒真、`086b690` 产品意图一致；实测 139/139）。
- 采纳建议（未实施，留作后续）：①`allDone` 分支与“全部学过且未到期”注释表述不一致，建议补用例或修正注释；②补“新词已满额时不混入旧词”反例。
- 手工回归：`hdc list targets` 返回 `[Empty]`，无可用设备，以下清单未能执行，交由用户真机确认：
  1. 朗读中切卡/下一步禁用与恢复；音标连点 10 次、飞行模式下点喇叭；
  2. 练习答错重试、弱项学习退出、设置二级页返回；
  3. 词条规范大列表滚动 + 搜索；
  4. 备份导出 → 清数据 → 导入 → 重启；
  5. 删除用户/词库后重启无残留；
  6. 系统提醒开关切换后下次提醒时间正确；
  7. 关键路径提交后立即杀进程，重启进度不丢（D2.3 验收）。
- 结论：D14 自动化部分通过；M4 手工回归与 D13.3 拆分遗留，见文末待办。

#### D14.1 会话内容恢复（已通过，3 轮）

- 需求（用户真机回归后明确）：学习/练习中途退出，30 分钟内重新进入，**只恢复内容、不恢复进度**；恢复后从第 1 张/第 1 题重来，已评分卡片允许再评一次；练习题型可重新随机；学完未练退出，30 分钟内再练仍是同一批词；轮次仍只在整轮完成时 +1。
- 改动：
  - 新增 `logic/SessionResume.ets`：内容快照 `StudyContent`（cards/words/sounds）、`QuizContent`（仅 kind+key）、`PracticeSeed`（学完待练内容）；`SESSION_RESUME_MS=30min`；三组 text/parse，校验 userId、key、数组元素类型。
  - `model/Models.ets`：`AppState` 新增 `sessionSnapshot/quizSnapshot/practiceSnapshot`；`QuizSession.resumable` 标记主练习。
  - `data/AppDatabase.ets`：三个快照写入/读取 `app_meta`。
  - `data/AppStore.ets`：`resumeStudy` 重建 `Session`（index=0/results=[]/revealed=false）；`resumeQuiz` 按 key 重建题目（随机题型）并清零作答；新学习轮次清旧练习快照；`practiceSnapshot` 只在整轮学完时写入，`startPractice` 优先使用；弱项/快捷复习不写快照；删除/重置/导入备份清对应快照。
  - `view/TodayView.ets` + `pages/Index.ets`：存在待练内容时显示“去练习”入口，避免学完退出后无练习入口。
  - 新增 `src/test/SessionResume.test.ets`（5 例）并注册。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.8–9.6 s）；单测 `Tests run: 144, Failure: 0, Pass: 144`；i18n 自检退出码 0。
- 评审：
  1. 第 1 轮 **FAIL**：①新学习轮次未清旧练习快照，会练到上一轮内容；②学完未练缺少练习入口。
  2. 第 2 轮 **FAIL**：`saveStudySnapshot` 在开始学习时就写待练内容，学习途中退出也能进练习，违背“学完未练”前提。
  3. 第 3 轮 **PASS**：两处阻塞关闭，轮次计数与快照生命周期正确。
- 遗留（非阻塞，已记录）：①Today 入口无定时重建，30 分钟过期后需页面刷新才消失；过期点击会回落正常出题；②练习进行中不刷新待练 `savedAt`，窗口仍以学习完成时间为准（练习本身有独立快照兜底）。

#### D14.2 单测结果脚本（已通过）

- 问题：`hvigorw ... test` 有用例失败时仍返回 BUILD SUCCESSFUL，人工容易误判“全绿”。
- 改动：新增 `scripts/run-tests.ps1`。运行前删除旧 `test_result.txt`；运行测试后解析 `test=` / `result=Failure` 找出失败用例，读取最后一行 `Tests run:`；仅当 `Failure: 0, Error: 0`、无失败用例且 hvigor 退出码为 0 时 exit 0，否则 exit 1；hvigorw 缺失 exit 2。
- 验证：脚本输出 `Tests run: 144, Failure: 0, Error: 0, Pass: 144` 与 `TESTS PASSED`，退出码 0。
- 评审：第 1 轮 **PASS**。确认 `Pop-Location` 在 finally、失败解析只影响展示、编译失败由退出码兜住；已采纳“运行前清理旧结果文件”的建议。

#### D14.3 复审问题修复（已通过）

- 来源：对 `8c4458a`、`4691a9a` 的独立复审（PASS，6 条非阻塞）。
- 修复：
  1. `startStudy` 增加 `allowResume`，从单元进入（`backRoute === 'unit'`）跳过恢复，并当场作废旧学习快照，避免与 `focusUnit` 串轮。
  2. `startStudy/startReview/startWeakStudy` 新开一轮时同时清空 `practiceSnapshot`，避免 Today 显示上一轮“刚学完”。
  3. 练习作答时 `touchPracticeSeed` 续期待练内容；Today 增加 60 秒定时器同步入口可见性，过期后自动隐藏。
  4. `ensureRoundCompleted` 认可“最后一题已答且所有题 resolved”的关闭场景；`PracticeView.finish()` 先结算再清会话，避免轮次丢失或整轮重来。
  5. `run-tests.ps1` 支持 `DEVECO_HOME` 覆盖，路径用 `Join-Path` 拼接。
  6. 快照校验补 `kind` 合法值与卡片字段类型；单测补非法 kind、缺字段用例。
- 验证：`assembleHap` BUILD SUCCESSFUL；单测 144/144；i18n 通过。
- 评审：第 1 轮 PASS（确认无竞态、不会提前结算、seed 不会误清）；补充修改单元入口快照清理后第 2 轮 PASS。
- 遗留（已记录）：答完最后一题后直接杀进程仍不结算，下次进入整轮重来，属体验问题；练习期间会持续续期待练窗口。

#### D14.4 最后一题即时结算（已通过）

- 需求：答完最后一题就应立即改状态；状态改到了（已落盘）就算完成，随后退出/杀进程不回退；落盘前被关掉则下次重练这一轮。
- 改动：`recordQuizAttempt` 在答对与“第三次答错”两条分支 `persist` 后都调用 `ensureRoundCompleted()`；`ensureRoundCompleted` 在未走到末尾时，改为“所有题都已 resolved”即结算（不再要求 `answered`）。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.67 s）；单测 144/144、退出码 0。
- 评审：第 1 轮 **PASS**。确认未 resolved 或处于答错学习卡时不会提前结算；重复结算受 `roundDone` 保护；并发点击被 `answered/reviewing` 挡住；结算前被杀则本轮不计、下次重练。
- 遗留（非阻塞）：点“下一题”时会对已结算的 quiz 再走一次 `finalizeQuiz`（只多一次 persist/publishCard，不重复计轮）；现有单测未覆盖 AppStore 集成路径。

#### D14.5 遗留 P1 修复（已通过）

- 提醒替换顺序：`ReminderService.reschedule` 不再开头无条件取消；仅在“关闭提醒”“当天无需提醒”两个分支 cancel 并置 0；正常路径改为“新提醒发布成功 → 取消旧提醒 → 写入新 id”，发布失败只上报并保留旧提醒与旧 id。
- 可测纯函数：`SessionResume` 新增 `sessionFromContent`（恢复即 index=0/results=[]/revealed=false）与 `allQuizItemsResolved`（空列表 false）；`AppStore.resumeStudy/ensureRoundCompleted` 改用；单测新增 2 例，总数 146。
- 消除重复结算：`finalizeQuiz` 在 `roundDone` 时提前返回，小结与即时结算不会重复写盘/推卡片。
- 验证：`assembleHap` BUILD SUCCESSFUL（7.05–7.8 s）；单测 146/146、退出码 0。
- 评审：第 1 轮 FAIL（漏删开头无条件 cancel，发布失败仍会先取消旧提醒）→ 修复；第 2 轮 PASS。
- 遗留（非阻塞）：`cancel` 仍静默吞错，取消失败可能残留一条旧提醒（固定 notificationId 4201，通常只显示一条）；`ensureRoundCompleted` 对空练习的语义仍依赖“不会创建空 quiz”。

#### D14.6 桌面卡片本地化（已通过）

- 目标：消除 `widget/pages` 的英文残留；卡片进程拿不到 AppStore，界面语言需随快照下发。
- 改动：
  - `logic/CardData.ets`：`CardSnapshot` 新增 `uiLanguage`；`emptyCardSnapshot(language = 'en')`；`buildCardSnapshotFor` 有用户取 `effectiveSettings().uiLanguage`，无用户取 `state.settings.uiLanguage`。
  - `service/CardService.ets`：`cardData()` 下发 `uiLanguage`；`normalize()` 对旧快照（无该字段）兜底 `'en'`。
  - 4 个卡片页（Today/TodayWide/DueChart/Word）：新增 `@LocalStorageProp('uiLanguage')` 与 `tr(en, zh)`，标题、状态、按钮、指标、图表轴、轮次/连续天数等可见文案全部双语。
  - `data/AppStore.ets`：`publishedLanguage` 纳入卡片配置指纹，切换语言后立即重推卡片。
  - `scripts/check-i18n.ps1`：不再排除 `widget/pages`，卡片文案纳入自检。
  - `src/test/CardData.test.ets`：新增 2 例（快照携带语言、无用户时保留设置语言），总数 148。
- 验证：`assembleHap` BUILD SUCCESSFUL（8.97 s）；`Tests run: 148, Failure: 0, Error: 0`；i18n 自检退出码 0。
- 评审：第 1 轮 PASS（语言链路完整、旧快照安全、四页无残留英文、无越界）；按建议补“语言变化立即重推”后第 2 轮 PASS（不会重复发布）。
- 说明：卡片语言为全局设置，绑定其他用户的卡片同样跟随；自检脚本只覆盖 `Text('…')` 与 `tr(...)` 形态，`return 'English'` 式硬编码需靠评审兜底。

#### D14.7 P3 小问题修复（已通过）

- 查词地址提示：`lookupUrlError` 拆出 `chars`（含反斜杠/空白/控制字符）与 `host`（域名不在白名单）；空 host 归为 `host`。设置页按 `chars`/`scheme`/`host` 显示三种提示，不再把字符问题误报成“只允许 https”。单测两处期望由 `scheme` 改为 `chars`。
- 消息去重：`upsertNotice` 不再只更新第一条同 kind 记录，改为保留首条并删除历史重复项，`changed` 随之返回，保证清理结果被持久化；新增 `keeps_one_notice_per_kind` 用例，总数 149。
- 冗余索引：`review` 主键为 `(user_id, kind, item_key)`，`idx_review_user(user_id)` 属主键前缀冗余，已从建索引列表移除；`unit(library_id)` 保留。
- DB 失败文案：`reportError` 对 `open`/`load` 使用“数据读取失败 / 无法读取本地数据库”，`import`/`sync` 等仍用“数据保存失败”。
- 注释纠偏：`allDone` 注明判定标准是“所有单元都已掌握”；补旧卡处不再写“全部学过且都未到期”。
- 验证：`assembleHap` BUILD SUCCESSFUL（10.0 s）；`Tests run: 149, Failure: 0, Error: 0`；i18n 自检退出码 0。
- 评审：第 1 轮 PASS（三态提示与取值一致、去重不影响其他 kind、删索引不影响查询、db code 覆盖完整、无越界）；已按建议补 `lookupError` 注释中的 `chars`。
- 遗留（非阻塞）：去重保留最早一条的 `createdAt`；旧库不会主动 `DROP` 已移除的冗余索引。

#### D13.3a 状态规整与存档文件工具抽取（已通过）

- 目标：AppStore 减重第一步，只搬代码不改行为。
- 改动：
  - 新增 `logic/StateNormalize.ets`：`normalizeState` 与 `STATE_VERSION` 原样迁出。
  - 新增 `data/StateFiles.ets`：`readStateFile`、`readLegacyState`、`hasPendingMerge`、`markPendingMerge`、`clearPendingMerge`、`discardStateFile`、`archiveLegacyState`，路径由调用方传入。
  - `data/AppStore.ets` 删除对应私有方法，调用点改为模块函数；`archiveLegacyState` 传入 `statePath` 与 `context.filesDir`。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；`Tests run: 149, Failure: 0, Error: 0`；AppStore 2895→2637 行。
- 评审：第 1 轮 PASS（函数体逐行等价、调用点齐全、无越界）；采纳“收窄内部符号可见性”建议。
- 后续：D13.3b 词典域、D13.3c 词库域、D13.3d 学习/练习域、D13.3e 其余域。

#### D13.3b 词典域抽取（已通过）

- 目标：把随包词典与词条增删改从 AppStore 移出，外部 API 不变。
- 改动：
  - 新增 `data/store/StoreHost.ets`：子域共享的宿主接口（state/context/persist/mark*）。
  - 新增 `data/store/DictionaryStore.ets`：随包词典加载合并、addWord/addDerivedWord、CSV 导入导出、updateWord/deleteWord、清理标记。
  - `AppStore` 实现 StoreHost，`context` 与 `mark*Dirty` 改为 public；词典方法改为转发；删除 bundled 缓存字段与相关 import。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；`Tests run: 149, Failure: 0, Error: 0`；AppStore 2637→2376 行。
- 评审：第 1 轮 PASS（逐行等价、init/applyBackup 链路正确、无循环依赖、无残留）；采纳“移除 StoreHost 冗余 markCardDirty”建议。
- 后续：D13.3c 词库/单元/导入解析、D13.3d 学习/练习域、D13.3e 其余域。

#### D13.3c 词库域抽取（已通过）

- 目标：词库/单元增删改、缺口词、词表导入解析从 AppStore 移出，外部 API 不变。
- 改动：
  - 新增 `data/store/LibraryStore.ets`：15 个词库方法与 `parseImport`/`applyImport`，`isSpellingLine`/`fileBaseName` 随之迁入。
  - `AppStore` 保留同名转发；`ImportReport` 改为 `LibraryImportReport` 的类型别名，Index 调用点零改动。
  - `StoreHost` 增加 `publishCard`/`markCardDirty`，`AppStore.publishCard` 改为 public。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；`Tests run: 149, Failure: 0, Error: 0`；AppStore 2376→2063 行。
- 评审：第 1 轮 PASS（逐行等价、导入解析一致、类型别名可编译、无循环依赖、无未用 import）。
- 后续：D13.3d 学习/练习域、D13.3e 其余域与最终压缩。

#### D13.3d 学习/练习域抽取（已通过）

- 目标：会话与练习状态机整体移出 AppStore，入口调用不变。
- 改动：
  - 新增 `data/store/LearningStore.ets`：学习/练习快照与恢复、startStudy/startReview/startWeakStudy、gradeStudy/finalizeStudy、练习出题与作答、结算、音标复习与示例。
  - `StoreHost` 增加 session/quiz/lastStudy* 与 save/syncNotices/logMessage；对应字段改 public。
  - `AppStore` 保留同名转发并删除重复的 logProgress、shuffleQuiz 与未用 import。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；`Tests run: 149, Failure: 0, Error: 0`；AppStore 2063→1367 行。
- 评审：第 1 轮 FAIL（残留无调用 logProgress、字段同行、注释重复），修复后第 2 轮 PASS（语义逐方法等价、调用点齐全、无循环依赖）。
- 后续：D13.3e 用户/设置/消息/卡片域，D13.3f 备份域与最终压缩到 <800 行。

#### D13.3e 用户/消息/卡片域抽取（已通过）

- 目标：用户档案与设置、应用内消息/提醒、桌面卡片三域移出 AppStore。
- 改动：
  - 新增 `UserStore`（含 sanitizeName/USER_COLORS）、`MessageStore`（含统一异常上报）、`CardStore`（published*/cardDirty 字段迁入，新增 needsPush）。
  - `StoreHost` 增加 createStarterLibrary/dropSnapshotsOf/cardConfigChanged；AppStore 保留转发，init 异常上报与退后台推送改走子模块。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；149/149；AppStore 1259→1113 行。
- 评审：第 1 轮 PASS（逐方法等价、needsPush 条件一致、无残留字段/import、无循环依赖）。
- 后续：D13.3f 备份域、D13.3g 持久化域与最终 <800 行。

#### D13.3f 备份域抽取（已通过）

- 目标：备份预览、导入（替换/合并）、导出 JSON 移出 AppStore。
- 改动：新增 `BackupStore`（构造注入 DictionaryStore）；`BackupPreview` 改为 `BackupStorePreview` 的类型别名；`StoreHost` 增加 `rebuildDatabase`，AppStore 改为 public 并保留转发。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；149/149；AppStore 1113→987 行。
- 评审：第 1 轮 PASS（replace/merge 两分支、userMap/去重、fingerprint 求值顺序、导入后清快照与重建顺序均等价）。

#### D13.3g 持久化域抽取（已通过）

- 目标：节流写库、脏域、失败退避/文件降级、启动合并与整库重建移出 AppStore，达成 <800 行。
- 改动：新增 `PersistenceStore`（与 AppStore 共享同一 AppDatabase 实例）；字段与 13 个方法迁入；init 改用 configure/path/applyPendingMerge/markMergeable/isDegraded/待导入标记等 API；flushNow 通过 hasPendingWork/needsPush 组合；`StoreHost` 增加 reportError。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；149/149；`check-i18n.ps1` 通过；AppStore 987→760 行，外部视图/入口文件零改动。
- 评审：第 1 轮 PASS（init 分支、flushState/失败回调、rebuildDatabase、persist 等待语义均 token 级等价；db 引用一致；无残留字段/import）。

#### D1.4 音频兜底收口（已通过，自动化）

- 目标：关闭音标播放无超时（B1 残留路径）、TTS 首启丢音、引擎不可用静默、watchdog 被续命与旧引擎残留。
- 改动：
  - `service/PhonemeAudio.ets`：新增 `armGuard/clearGuard`，创建 3 s、播放 15 s 上限；超时按 seq 判定后释放会话与持有者，`abort` 统一清计时。
  - `service/TtsService.ets`：新增 `suspended`，创建引擎/下载语音包期间暂停 watchdog（由 8 s 创建定时器与 15 s 下载超时兜底），就绪后 `resumeWatchdog` 按当前时刻重新起算；`unavailable` 首次上报消息中心；`autoTried` 随 `markAvailable` 复位；watchdog 停引擎后置空引擎并清 `submitted`；`englishVoices` 失败上报。
  - `common/DeadlineQueue.ets`：`add` 只追加，不再重算已有请求的截止时间。
  - `wordsability/WordsAbility.ets`：`onDestroy` 调用 `resetAudioBusy()`，接入此前的死代码作为进程退出兜底。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；157/157（新增 DeadlineQueue 追加语义用例）；改动文件无新增告警。
- 待办：`PhonemeAudio` 超时依赖 MediaKit，无法进本地单测。
- 真机（2026-11-25）：`TODO.md` 音频清单 11 项全部通过；终态回调能正常写 `AppStorage`，watchdog 的主线程假设成立，无需改 `runScopedTask`。

#### D15.1 路由纯函数抽取（已通过）

- 目标：把返回规则从 Index 的手写 if 链搬到可单测的纯函数。
- 改动：新增 `logic/NavState.ets`（`BackKind`/`resolveBack`/`NavState` 页面栈）与 `src/test/NavState.test.ets`（11 条用例）；`List.test.ets` 注册。
- 验证：`run-tests.ps1` BUILD SUCCESSFUL；168/168。`pages/Index.ets` 零改动。

#### D15.2 路由接线（代码完成，待真机回归）

- 目标：把 8 个并行的 backRoute 字段收敛为单一页面栈，返回规则只保留一份。
- 改动：`pages/Index.ets`：
  - 移除 `libraryBackRoute`/`dictBackRoute`/`reportBackRoute`/`studyBackRoute`/`practiceBackRoute`/`practiceReturnTab`/`weakBackRoute`/`cardReturnRoute`，改由 `NavState` 记录回退目标与返回 tab。
  - `onBackPress` 改为 `resolveBack` + `applyBack`；新增 `popOr`（弹栈校验 + 脱节落位）与 `back()`（页面返回按钮复用同一规则）。
  - 视图 `onBack` 统一走返回规则；学习页直接进练习用 `replace`，不叠返回记录。
  - `route` 仍为 `@State` 镜像，`pageView` 渲染分支与全部子视图 props 不变。
- 影响面：仅 `Index.ets`；`view/*`、`data/*`、`service/*` 零改动。
- 验证：`run-tests.ps1` 168/168；改动文件无诊断错误；17 条返回路径待真机（见 `TODO.md`）。

#### D15.3 设置分区逐层返回（代码完成，待真机）

- 问题：设置分区（L2）进入子页（L3）后返回，`SettingsView` 重建时 `aboutToAppear` 强制 `section = ''`，落回一级列表。
- 归属：D15.2 之前即存在，不是路由重构引入。
- 改动：`view/SettingsView.ets` 新增 `initialSection` 并用它初始化 `section`，挂载时不再通知清空；`pages/Index.ets` 在进入设置的三处（主界面设置按钮、卡片快捷、PIN 解锁完成）与 `goMain` 中清空 `settingsSection`。
- 层级规则：L3 → L2 恢复分区，L2 → L1 收回列表，L1 → 主界面；系统返回与页面返回按钮一致。
- 验证：`run-tests.ps1` 168/168；改动文件无诊断错误；真机待验（见 `TODO.md` 第 3、18 项）。

#### D15.4 词条管理中间层（代码完成，待真机）

- 问题：`词条管理` 原为一级入口行，直接进词典，没有 L2 层，返回会跳过一层落回设置列表。
- 改动：
  - `view/SettingsView.ets`：删除 `entryManageRow`，改用 `menuRow(..., 'terms')` 升为分区；新增 `terms` 分区页（浏览词条 / 词条规范）与 `actionRow` 通用行；`sectionTitle` 补 `terms`；新增 `onOpenDictionarySpec` 回调。
  - `view/DictionaryView.ets`：去掉“返回全部词条”切换，规范模式内该行改为不可点的状态标签；普通模式仍保留进入规范模式的入口。
  - `pages/Index.ets`：接 `onOpenDictionarySpec`（`dictSpecMode = true` 后进词典）。
- 层级：设置列表 → 词条管理 → 词条规范；返回逐层回退。
- 标题：词典页标题改为跟随进入它的菜单项（`titleText`）：浏览词条 → 「浏览词条」，规范 → 「词条规范」，从卡片/词库补词进入仍为「词条管理」。
- 验证：`run-tests.ps1` 168/168；`check-i18n.ps1` 通过；改动文件无诊断错误。

#### D15.5 移除 mainKey 全子树重建（代码完成，待真机）

- 背景：`D11` 遗留建议已指出 `mainKey` 在多数 `goMain` 场景页面本就重建，可评估移除。
- 核对：`TodayView`/`ChartView` 均以 `@Prop @Watch('revision')` 刷新本地镜像（pinned/待练/消息条），其余数字在 `build` 中现算；`SoundsView` 数据静态。因此去掉重建不会读到旧数据。
- 改动：`pages/Index.ets` 删除 `@State mainKey` 与 `goMain` 中的 `mainKey += 1`；`mainView()` 不再用 `ForEach([mainKey])` 包一层。
- 效果边界：路由从子页回 `main` 时 `pageView` 分支切换本身就会重建 Tabs，`mainKey` 只额外造成同帧二次重建、以及“已在 main 时再重建一次”；真正的 3 个 Tab 重建成本仍在，需改成 main 常驻 + 显隐切换才能消除。
- 验证：`run-tests.ps1` 168/168；`check-i18n.ps1` 通过；改动文件无诊断错误。

#### D15.6 主界面常驻挂载（代码完成，待真机）

- 目标：消除“回主界面必然重建 3 个 Tab”的成本（P2.5）。
- 改动：`pages/Index.ets`
  - `pageView` 去掉 `route === 'main'` 分支：`ready && 有用户 && 非 onboarding` 时常驻 `mainView()`，用 `Visibility` 切换。
  - `mainView` 外层加 `Column` 承载 `visibility`（`@Builder` 调用不能直接挂属性）。
  - 新增 `TabsController`，`goMain(tab)` 调 `changeIndex`，避免常驻后 `index` 参数不驱动页签切换。
- 收益与代价：返回主界面不再销毁重建 Sounds/Today/Chart，滚动位置与内部状态（如图表周期）保留；代价是子页期间主界面保持挂载，TodayView 的 60 s 待练定时器全程运行（原本在 main 时也在跑）。
- 约束：覆盖层必须全屏不透明（各视图根节点已设 100% + `Palette.bg`），否则会透出主界面。
- 验证：`run-tests.ps1` 168/168；`check-i18n.ps1` 通过；诊断无错误；真机见 `TODO.md` 第 22–25 项。

#### D15.7 返回后标签错位（代码完成，待真机）

- 问题：音标/字母卡返回后落在 Today。原因：`nav` 的 main 条目只在 `goMain`/`reset` 时写入 tab，用户手动切标签不会写栈，`popOr` 按旧值恢复到 1。
- 改动：`logic/NavState.ets` 新增 `setTab`；`pages/Index.ets` 新增 `selectTab(index)`（`tab` 与导航栈同步），用于 Tabs `onChange`、音标/字母卡入口、图表快捷入口、卡片快捷路由、切换用户。
- 副带效果：返回时标签未变，`Tabs` 不会切走并销毁 `SoundsView`，音标列表的滚动位置随之保留。
- 验证：`run-tests.ps1` 169/169（新增 NavState 标签跟踪用例）；改动文件无诊断错误。

#### D16.1 记录页排序与去重纯函数（已通过）

- 需求：图表标签页改为「记录」，含学习记录 / 弱项 / 收藏三个列表；点击任意项进卡组，卡片顺序与列表一致；弱项与收藏支持从指定卡片往后一键生成练习任务。
- 本轮（S1）：新增 `logic/Records.ets`
  - `orderRounds`：轮次时间倒排，同一项只保留最近一次（后覆盖前），被完全覆盖的轮次不展示；去重键含 kind，音标与同名单词不互相覆盖。
  - `flattenRounds`：卡片组与列表共用同一顺序。
  - `weakItems`：按 `weakScore` 降序、同分按 `lapses` 降序，含音标条目。
  - `favoriteItems`：后收藏的在前。
  - `sliceFrom`：从指定位置往后取 N 个，越界截断。
  - `wordItemsOnly` / `phonemeItemsOnly`：练习生成按 kind 拆分。
- 验证：`run-tests.ps1` 169 → 177，全绿；未改动任何现有文件（仅新增 2 个 + `List.test.ets` 注册）。
- 后续：S2 建 `round_log` 表并落库；S3 `RecordsView` 与卡片左右滑动；S4 收藏加 kind、弱项含音标、练习生成串接音标练习。

#### D16.2 round_log 建表与落库（代码完成，待真机）

- 目标：记录页需按轮次回看“每一轮学了哪些条目”；现有库只有 `review.lastAt` 与 `day` 计数，无轮次条目。
- 数据层：
  - `model/Models.ets`：新增 `RoundLog{id,userId,startedAt,items:CardTarget[]}`、`AppState.roundLogs`，`createEmptyState` 初始化。
  - `data/DirtyFlags.ets`：新增 `rounds` 域（空/全/复制/合并四处）。
  - `data/AppDatabase.ets`：新增 `round_log` 表与 `idx_round_user` 索引；快照 `snapRound`、`roundSignature`、`syncRounds`、`loadRounds`、`insertRounds`、`parseItems`；接入 `loadStateInner`/`importAll`/`sync`/`invalidateSnapshots`/`rebuildSnapshots`；`deleteUserRows` 级联删除。
  - `PersistenceStore`/`StoreHost`/`AppStore`：新增 `markRoundsDirty`（不触发卡片刷新）。
  - `LearningStore.finalizeQuiz`：非临时轮次结算时写入一条 `RoundLog`（按 `kind|key` 去重、保留 quiz 顺序），每人最多保留 200 轮。
  - `UserStore`：删用户 / 重置进度 / 清空数据时过滤 `roundLogs` 并标脏。
  - `BackupStore`：合并导入按 `userId|startedAt` 去重补入轮次。
  - `logic/StateNormalize.ets`：旧存档补 `roundLogs: []`，并过滤已删除用户的轮次。
- 兼容：`round_log` 走 `CREATE TABLE IF NOT EXISTS`，旧库启动自动补建，无需迁移脚本；旧 JSON 存档经 `normalizeState` 补默认值。
- 验证：`run-tests.ps1` 180/180；`check-i18n.ps1` 通过。
- 待真机：写入 / 重启保留 / 删除用户级联三件事需 S3 界面才能目视验证。

#### D16.3 记录页与卡片滑动（代码完成，待真机）

- 目标：右侧图表标签改为「记录」，含学习记录 / 弱项 / 收藏三个列表；点击进卡组、可左右滑；弱项与收藏支持从指定卡片往后一键生成练习。
- 改动：
  - 新增 `view/RecordsView.ets`：三个标签、行点击、行内「练习」；列表在每次重绘时从 `store` 现算，不缓存。
  - `pages/Index.ets`：tab 2 由 `ChartView` 换成 `RecordsView`；新增 `openCardList`（整份列表作为卡组，定位到点击位置）、`stepCard`、`practiceFromCards`；删除随图表页下线的 `reviewDay` / `startWeakStudy` 与 ChartView 引用。
  - `view/CardView.ets`：新增 `onStep`，`PanGesture(Horizontal)` 左/右滑切上一张、下一张（越界不动）。
  - `data/store/LearningStore.ets` + `AppStore`：新增 `startMixedPractice`，用 `buildMixedQuiz` 生成单词 + 音标混合队列，保留传入顺序，按临时队列处理（不计每日轮次）。
- 决策：一键练习直接进练习队列，不再先插一轮学习卡（列表本身已提供卡片浏览）；若需“先学后练”，改一行即可。
- 验证：`run-tests.ps1` 180/180；`check-i18n.ps1` 通过；三个改动文件诊断无错误。

#### D16.4 收藏支持音标（代码完成，待真机）

- 背景：`pinned` 表只有 `word` 列，`user.pinnedWords` 是纯拼写数组，音标无法收藏。
- 取舍：不做 `ALTER TABLE` 迁移，改用向后兼容编码——单词仍存原拼写，音标存 `phoneme|符号`。旧数据零改动，同名字符串（如单词 `aɪ` 与音标 `aɪ`）不会互相覆盖。
- 改动：
  - 新增 `logic/Pins.ets`：`pinId` / `parsePin` / `canPin` / `pinTargets`（字母卡不可收藏）。
  - `AppStore`：新增 `pinnedItems` / `isPinnedItem` / `togglePinnedItem`，原 `pinnedWords` / `isPinned` / `togglePinned` 保留供旧调用点。
  - `view/CardView.ets`：标题栏加★/☆收藏按钮，单词卡与音标卡各自独立；字母卡不显示。
  - `view/RecordsView.ets`：收藏标签改读 `pinnedItems`，音标条目可见。
- 验证：`run-tests.ps1` 180 → 185（新增 5 条 Pins 用例）；`check-i18n.ps1` 通过。
- 遗留：用户页的「收藏夹」（`FavoritesView`）仍只展示单词收藏，需下一轮适配。

#### D16.5 学习记录列表与分页（代码完成，待真机）

- 需求：学习记录改成列表——左侧值（单词/音标/短语），右侧发声按钮；单词后紧跟音标，音标给两个例词；超出数量分页。
- 改动：`view/RecordsView.ets`
  - 学习记录由“按轮次分组”改为**扁平列表**（数据仍是 `flattenRounds(orderRounds(...))`，与卡片组顺序一致）。
  - 行内：单词后跟 IPA（按用户口音），音标卡显示两个 `fallback` 例词；右侧 `SpeakerButton`（单词走 TTS，音标走录音，`audioBusy` 时置灰）。
  - 每页 50 条，底部 `‹ x / y ›` 分页；切换标签或 revision 变化时回到第一页。
  - 弱项/收藏行同步补上音标与时值展示，卡片组顺序不变。
- 验证：`run-tests.ps1` 185/185；`check-i18n.ps1` 通过；诊断无错误。

#### D16.6 自动发声开关与练习结果层（代码完成，待真机）

- 需求：自动发声做成设置开关（默认开）；练习结果层要显示正确项与所选项（含音标）并可打开对应学习卡。
- 改动：
  - `model/Models.ets` + `logic/StateNormalize.ets` + `logic/Scheduler.effectiveSettings`：新增 `Settings.autoSpeakOnCard`，默认 true，旧存档补默认值。
  - `view/SettingsView.ets`：学习偏好新增「卡片自动发声」开关，写回设置。
  - `view/CardView.ets`：`autoSpeak` 先检查开关；关闭后打开/切卡不自动发声。
  - `view/PracticeView.ets`：新增 `qPicked`/`qTyped` 镜像；结果层失败时对照展示「正确 / 你的选择」（含音标），并分别提供「打开单词卡片」与「打开所选卡片」；拼写类题目展示用户输入内容。
- 验证：`run-tests.ps1` 185/185；`check-i18n.ps1` 通过；诊断无错误。

#### D16.7 每轮内容保留 1 天（代码完成，待真机）

- 需求：每轮开始前生成内容，整轮完成后失效；中途退出后下次仍是同一批内容（顺序可不同），只有超过 1 天才重新生成。
- 现状：内容快照（`sessionSnapshot`/`quizSnapshot`/`practiceSnapshot`）已有，但过期窗口为 `SESSION_RESUME_MS = 30 min`。
- 改动：`logic/SessionResume.ets` 把窗口改为 `CONTENT_TTL_MS = 24 h`，`canResumeSnapshot` 同时拒绝 0 时间戳与超过 1 小时的时钟回拨；`SESSION_RESUME_MS` 删除。
  - 失效时机：整轮完成结算、超过 1 天、从单元显式进入（`allowResume=false`）、切用户/删用户、导入备份。
  - 副带：Today 的“去练习”入口同用该判定，学完退出后一天内仍可续练同一批词。
- 单测：`SessionResume.test.ets` 用例改为“1 小时内/23 小时内/刚好 1 天可恢复，1 天零 1 毫秒不可恢复”。
- 验证：`run-tests.ps1` 185/185。

#### D16.8 记录页两 tab + 四过滤（代码完成，待真机）

- 需求：记录页显示学习池全部内容（含当天毕业），过滤 出错 / 毕业 / 其它；出错按计数倒序、毕业按毕业时间倒序、其它按学练时间倒序；收藏列表保留但只作为当天内容的标记。
- 改动：`logic/TodayPool.ets` 的 `poolEntries` 扩为"记录页全集"（并入当天毕业，新增 `POOL_SOURCE_GRAD_TODAY`，`PoolEntry` 增 `graduatedAt`），删除 `graduatedToday`；`filterEntries` 四模式互斥完备（"其它"写成互补条件）；`sortEntries` 四分支，库内顺序折成 `Map`，去掉比较器内的 `indexOf`（原复杂度 O(n log n × 词库词数)）。
- 视图：`view/RecordsView.ets` 三 tab → 两 tab（学习池 / 收藏）；卡片组与练习的目标数组在 `refresh()` 预算，练习集剔除当天毕业的词并按下标映射；两个 tab 的星标都是开关且不重算缓存 —— 取消后行不立即消失（给反悔窗口，原位再点即恢复），否则行上移会让连点误删邻项。
- 数据：零 DDL、零 `DB_VERSION` 变更。
- 单测：`TodayPool.test.ets` 10 → 14 条（删 1 改写 1 增 5），总数 307 → 311。
- 验证：`run-tests.ps1` 311/311；`check-i18n.ps1` 通过；`assembleHap`（debug）BUILD SUCCESSFUL；改动文件诊断无错误告警。
- 计划与评审：`docs/records-two-tabs-plan.md`（一审 P1–P5 必改 + S1–S8 建议全部落入）。

#### D16.9 练习卡稳态布局与命名体系（代码完成，待真机）

- 需求：作答前后所有元素大小位置固定；音标练习卡去掉对错图标；练习卡统一 `音形义` 两字别名 + 名称 + 功能说明。
- 布局：`view/PracticeView.ets` 听音类题干改成两个文案常驻、只切 `visibility`（`Hidden` 仍参与测量，`Stack` 取较高者）；选择区 Next 常驻但 `visibility` + `isEnabled` 双保险；填空/拼写题的正确答案两行常驻；头部徽标改固定 `constraintSize({minWidth:46})` 槽位（原先在补考降级瞬间会消失，导致右上角横跳）；题干与喇叭点击统一走 `tapSpeak()`，350ms 去重（`audioBusy` 是 `@StorageProp`，同帧读旧值挡不住父子双触发）。
- 音标练习卡：`view/SoundPracticeView.ets` 删 `answerBadge` 与 46×46 占位块，符号与喇叭居中；顺手删已无调用的 `pickedIsCorrect()`。
- 命名：`logic/CardDemo.ets` 的 `DemoCardInfo` 增 `aliasEn`/`aliasZh`，卡片示例 9 → 11，分组为 学习卡 2 / 练习卡 6 / 卡片 3；中英文名称对齐到 `SettingsView.typeLabel` 那套；`SettingsView.demoRow` 增别名入参，首行 `别名-名称` 并补 `maxLines(1)`，三处切片 2/7/7 → 2/8/8。
- 卡片分组：`单词信息卡`（CardView 单词形态，描述去掉已不存在的收藏）、`音标例词卡`（CardView 音标形态：美式写法 + 可筛选拼写 + 例词）、`音标预练习卡`（原音形-音标听音选词，去掉 `音形` 别名）。最后一个不计轮次、不写 `day_score` / `type_score`，不是正式题型，所以从练习卡组移回卡片组。
- 音标例词卡示例：`Index` 的 demo 路由按 `demoType` 取 `cardKind`（WORD / PHONEME）与 `cardTotal`，音标形态取 `demoPhonemeSymbols(1)` 的符号且不参与翻页；`CardView` 新增 `demo` 开关，示例态不渲染「练习这个音标」（点了也不会计分）。
- 明确不改：填空槽 `constraintSize` 保留原样（一审证明默认字号下槽宽本就恒定，改硬宽会在字体放大时裁字）。
- 数据：零 DDL、零 `DB_VERSION` 变更。
- 单测：`CardDemo.test.ets` 补别名断言与 `listen-word` 映射，总数 311 → 312。
- 验证：`run-tests.ps1` 312/312；`check-i18n.ps1` 通过；`assembleHap`（debug）BUILD SUCCESSFUL；改动文件诊断无错误告警。
- 计划与评审：`docs/practice-card-polish-plan.md`（一审 P1–P7 必改 + S1–S5 建议全部落入）。

#### D16.10 词语搜索与发音配置（代码完成，待真机）

- 需求：记录页上方加词语搜索（用户库 → 系统库 → 在线）；TTS 增加更多配置。
- 搜索：新增 `logic/WordSearch.ets`（纯函数）与 `view/WordSearchDialog.ets`（弹层）。先扫本地：用户自建词在前、系统词条在后（`isSystemEntry` = `builtin || origin`，内置词的修改副本算系统），各自按 完全匹配 > 前缀 > 包含；本地命中即不联网，未命中才调 `LookupService`。结果行带来源标签 / 音标 / 释义 / 扫伊；缺音标或缺释义时给「补全」；在线结果带「加入词库」，不满足「至少一个音标 + 至少一种释义」时转 `WordLookupDialog`。「是否已在本地」用 `findEntry`（含变形词回退）。弹层在 `aboutToDisappear` 关闭。
- 发音：`TtsVoice` 扩为 `person/gender/description/installed`，`englishVoices()` 按 `status === 'INSTALLED'` 标已装；新增 `installVoice(person)`（`downloadVoice`），旧 `installEnglishVoice()` 保留为 `installVoice(0)`。设置 › 发音新增速度滑块与音色 chips（标签本地化 + 需下载 + `description`）与试听，状态在 `refreshLists()` 同步；`common/Ui.ets` 的 `Chip` 增 `note` 副标题。用户页的朗读速度/声音区块移除，改为一行指向提示。
- SDK 硬限制（已核实）：TTS 无质量/模型参数（`online` 仅 0/1 且 0 不支持）；`VoiceInfo` 无年龄字段，因此不做「儿童男/儿童女」硬编码，设备报了 `description` 则原样展示。
- 数据：零 DDL（`tts_rate` / `tts_person` 早已存在）。
- 单测：新增 `WordSearch.test.ets`（8）与 `VoiceOrder.test.ets`（2），总数 312 → 322。
- 验证：`run-tests.ps1` 322/322；`check-i18n.ps1` 通过；`assembleHap`（debug）BUILD SUCCESSFUL；改动文件诊断无错误告警。
- 计划与评审：`docs/word-search-and-tts-plan.md`（一审 P1–P12 必改 + S1–S8 建议均已处置）。

#### D16.11 架构优化 B2：图表路由修正 + 死代码清理（代码完成）

- 背景：按 `docs/architecture/architecture-review.md` 的 P1-4 与 P2-2 处置。
- 图表路由：桌面卡片 `memorize_route:'chart'` 原本走到 `goMain(2)`（记录页），而真正的图表在 `ReportView`。改为 `selectTab(1) + nav.enter('report') + route='report'`，与 `settings` 分支同构。
- 孤儿页：`view/ChartView.ets`（250 行）全库零引用，已删除；它原本是「抽查负载」页，内容在报告页的「抽查次数分布」里已有覆盖。
- 死代码：`PracticeView` 的 `showWrongPair` / `wrongPairOverlay()` / `pairRow` / `openPairCard` / `pairCorrectWord` / `pairCorrectIpa` / `pairWrongText` / `pairWrongIpa` / `pairIpa` 全部删除（`pairOpenable` 仍被 `resultOverlay` 使用，保留）；`resources/base/media/ic_answer_wrong.svg` 零引用，删除。
- 验证：`run-tests.ps1` 322/322；`assembleHap`（debug）BUILD SUCCESSFUL；改动文件诊断无错误告警。

#### 设置页分区重构与文案修订（代码完成，待真机）

- 需求：成人向定位下重排设置分区，核对区分标准与小字描述；判断哪些设置适合放到用户信息页。
- 诊断：一级页同时混用三套维度（作用域 / 功能域 / 使用频率）。`study` 的 6 个区块只有「每日学习节奏」按用户，其余 5 个是全局；「以下设置仅对 X 生效」与同区块内的全局开关自相矛盾；菜单摘要「英式音标 · 在线查词」里的音标口音其实不在该分区。
- 分区（按对象，不再按作用域）：`users` 账号与词库 / `study` 学习安排（节奏[按用户] + 题型 + 短时巩固）/ `general` 显示与发音（新）/ `lookup` 在线查词（新）/ `data` 数据与工具 / `pin` 家长密码；每日提醒仍内联在 `section === ''`。「卡片示例」「词条管理」两个一级项下沉进 `data`，一级页 8 → 6 项。
- `view/SettingsView.ets`：
  - 新增 `general` 分区：语言、卡片释义显示中文（从「每日学习节奏」Column 内摘出，原先是全局项嵌在按用户区块里）、音标口音、卡片自动发声、发音（速度/音色）；分区顶部一行小字枚举作用域（朗读类仅对当前学习者，其余对所有学习者）。
  - 新增 `lookup` 分区：查词地址与白名单、在线添加词条（原 `voice` 分区拆解，`voice` key 废弃）。
  - 题型并入 `study` 并补「这个选择对所有学习者生效」；`terms`/`cards` key 并入 `data`；`sectionTitle`/`menuSubtitle` 同步增删分支。
  - 文案：页脚删除硬编码 `Memorize 1.0`（`app.json5` 实为 `0.1.3`，且下版已排 0.1.4，写死必然漂移）；查词提示「下方」→「上方」（输入框在提示之上）；卡片中文释义补前提「仅在界面语言为中文时显示中文」；音标重选提示改为「调整『每天音标』后…」；朗读语速说明从「朗读声音」标题下移到语速滑杆下；删掉与 SectionTitle 重复的「每日提醒」行内标题；`enabledTypeCount` 随菜单摘要改版删除。
- `view/UserView.ets` + `pages/Index.ets`：用户页那行「朗读速度与朗读声音已移到设置」改为可点击（`onOpenSettings`），跳「设置 › 显示与发音」。**不搬家**：`UserView` 是主页顶部与设置并列的 chip，不是「我的」tab；且不受家长 PIN 保护，把语速/中文释义搬过去等于给孩子开后门。闭眼回想保持原位。
- 明确不做：「卡片显示中文意思」「卡片自动发声」改按用户。`cardShowsChinese` 有 8 处调用横跨 4 层，`Scheduler.wordQuestionOfType` 只收 `state`，改签名要穿透约 13 处；学习卡释义在生成时已冻结进 `SessionCard.meaning`，改开关会出现「旧卡旧语言、新题新语言」，`CardStore` 的配置指纹也未含该字段；加 `UserProfile` 列还要 `DB_VERSION` 4→5。产品侧同一开关在不同用户下值不同也会让家长困惑。
- 验证：`run-tests.ps1` 387 全绿；`check-i18n.ps1` 通过；三个改动文件无 IDE 诊断。真机待验：一级页 6 项顺序、四个分区中英双语走查、用户页回链落点（PIN 开启时先解锁、解锁后落到设置首页）。
- 计划与评审：`docs/settings-reorg-plan.md`（技术评审指出 `showMeaningCn` 的调用面、快照冻结与 `DB_VERSION` 约束；产品评审主张砍掉搬家与按用户化，均已落入）。

#### 架构评审收尾：路由常量 / 卡片栈 / 发声门面（代码完成，待真机）

承接上一轮盘点：S1（PIN 加固）由 Han 决定不做，其余按优先级执行。

**P2-5 路由常量（已完成）**
- 新增 `logic/Routes.ets`：22 个 `ROUTE_*` + 5 个 `CARD_LINK_*`。两套命名空间故意分开：`CARD_LINK_*` 是桌面卡片深链参数（`AppStorage cardRoute` / want `memorize_route`）的取值，与本模块路由值部分同字（`settings`/`card-config`/`study`）但语义不同，合并常量会让以后改一处误伤另一处。
- 全量替换：`pages/Index.ets`（脚本 115 + 35 处，另有卡片深链块与两处 PIN 分支手工改）、`logic/NavState.ets` 35 处、`widget/pages/DueChartCard.ets` 1 处、`wordsability/WordsAbility.ets` 1 处；`consumeCardRoute`（Index 的卡片深链块）手工改，因为那一段是深链命名空间。
- 新增 `src/test/Routes.test.ets`（4 条）：`main`/`study`/`settings`/`pin` 与 5 个卡片深链值的“线路契约”钉死（旧版本卡片可能带着旧字符串进来），加 id 唯一性（撞值会让 `resolveBack` 的分支顺序决定行为）与小写非空。
- 环境意外：`widget/pages/*` 原本零 import，验证过可以 import `logic/Routes`，表单目标构建正常。

**P1-1 Index 拆分（部分完成）**
- 新增 `logic/CardStack.ets`：`CARD_STACK_LIMIT` / `CardStackState` / `singleCardStack` / `pushCardStack` / `cardListStack` / `cardAt` / `cardKindName`。把“50 张上限 + 回退后丢弃前进历史 + 下标越界夹紧”这三条不变量从 `Index` 里挖出来。
- `Index` 的 `startCard/pushCard/closeCard/openCardList/currentCardKind/currentCardKey` 改为调纯函数，`@State cardStack/cardIndex` 仍由 `Index` 持有（渲染依赖它们，不能藏进类）。
- 新增 `src/test/CardStack.test.ets`（9 条）。**首次跑就抓到自己的算术错**：1 张 + 50 次推入 = 51，封顶后只挤掉 1 张（断言写了 `w2`，实际 `w1`），证明用例真的在算。
- **未完成**：`Index` 1471 → 1472 行，体量没降。评审要求的 `CardStackHost`（含卡片栈状态）与 `IndexActions`（媒体/业务动作）需要 `RouteHost` 回调接口穿过 40+ 个调用点，当前无 UI 自动化能接住回归，不宜在收尾批次里动。下一步建议：先抽 `IndexActions`（普通类 + `navigate/bump/toast` 三个回调），一次只搬一类动作（导入导出 → 学习入口 → 设置入口）。

**P1-5 发声门面（已完成 TTS/音标部分）**
- 新增 `service/AudioFacade.ets`（49 行）：`ensure/configure/speak/playPhoneme/installVoice/installEnglishVoice/englishVoices/previewVoice`。
- 迁移 34 个调用点、10 个文件：`Index`、`CardView`、`PracticeView`、`SettingsView`、`SoundPracticeView`、`StudyView`、`UnitDetailView`、`WordSearchDialog`、`RecordsView`、`DictionaryView`。`pages` 与 `view` 现在零 `TtsService`/`PhonemeAudio` 引用。
- 边界：门面**只做转发 + 空串守卫**，不碰时序。音频锁、watchdog、`audioBusy` 的判定仍在原处——D1.x 已验过那套时序，搬进来到门面只会造第二套时序。`canPlayPhoneme`/`audioBusy` 留在视图，那是 UI 状态。
- `ReminderFacade` 早在 B4/B5 已做（`ReminderContext` 窄接口 + `AppStore.refreshReminder` 唯一入口），本批未动。

**验证**：`run-tests.ps1` 387 → 400 全绿（+4 Routes，+9 CardStack）；`check-i18n.ps1` 通过；`assembleHap`（debug）BUILD SUCCESSFUL 11.1 s；全项目 IDE 诊断零错误。

**未做**（已确认）：S1 PIN 明文（Han 决定不做）；一级页「在线查词」并入「数据与工具」——收益只有 6→5 项，代价是在 2017 行的 `SettingsView` 里搬 60 行代码并重排分区顺序，风险不匹配，留到下次动设置页时顺手做。

#### 记录页左滑操作与本地过滤（代码完成，待真机）

- 需求：① 学习列表每行只留播放，收藏/取消收藏与练习收进左滑，同一时间只允许一行展开；② 搜索框右侧加搜索按钮，输入框默认只过滤当前列表，点按钮才进跨来源搜索。
- `view/RecordsView.ets`：
  - 列表容器 `Scroll + Column + ForEach` 改为 `List + ListItem`（`swipeAction` 只能挂在 ListItem 上）。
  - 行内只剩 `SpeakerButton`；`PinButton` 与「练习」移入 `swipeAction.end`；当天毕业的行不给练习（原本也不在练习集里）。
  - 互斥：`onStateChange(SwipeActionState.EXPANDED)` 记录 `openRowKey`，上一行用 `getFrameNodeById` + `ListItemSwipeActionManager.collapse` 按节点收起。⚠️ 踩坑：`onStateChange` 属于 `SwipeActionItem` 而不是 `SwipeActionOptions`，必须写成 `end: { builder, onStateChange }`；写在外层报「Object literal may only specify known properties」。
  - 展开态是 ListItem 的内部状态，`@State` 改不动：切 tab / 换过滤 / 翻页 / 搜索时推进 `rowGen`（拼进 ForEach key），让旧行按收起态重建。
  - 点击规则：已有行展开时，点内容区先收起不跳卡。
  - 搜索：`TextInput` 本地过滤 + 右侧「搜索」按钮开原 `WordSearchDialog`；过滤作用于当前列表（学习列表与收藏都过滤，否则会出现「在某些 tab 上输入框没任何反应」）。
  - `poolCache`/`favoriteCache` 保持已排序全量（重扫库仍由 `refresh()` 负责），新增 `visiblePool`/`visibleFavorites` 只做子串过滤；点卡片与练习用的目标数组改为从可见列表构建，否则过滤后下标会错位到别的词。
- `logic/TodayPool.ets` 新增 `matchesQuery` / `filterByQuery` / `filterTargetsByQuery`（空查询直接返回原数组引用，避免每次 refresh 复制万级列表）。
- 单测：`TodayPool.test.ets` +4（大小写不敏感、空查询恒真、只保留匹配项、空查询同引用）。
- 验证：`run-tests` 400 → 404 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；`RecordsView` 无诊断。
- 真机待验：① 单行展开与互斥（尤其快速连刷两行）；② 展开后点内容区先收起；③ 切 tab / 翻页后旧行必须收起；④ 折叠态左滑手感与按钮宽度；⑤ 收藏入口变隐蔽后的可发现性（如果真机上确实难找，可在首屏加一次性提示）。

#### 记录页搜索带入与词条编辑入口（代码完成，待真机）

- 需求：① 点搜索时把输入框内容带进查询，非空直接出结果；查不到时在列表位置给提示；② 查询结果行加「编辑」，但要过家长密码才能进词条编辑界面。
- `view/WordSearchDialog.ets`：
  - 新增 `initialQuery`：`aboutToAppear` 里非空则直接 `search()`；同时**不再抢焦点**（否则键盘弹起盖住结果，与“直接进结果页”矛盾）。
  - 无结果不再弹 toast，改为列表位置的一行提示，并补上“如果应该能查到，请检查设置里的查词地址”——在线失败与确实查不到在 `LookupService` 返回值上区分不开，两者共用一个位置的提示比弹两次更诚实。
  - 结果行新增「编辑」：仅在 `alreadyLocal(word)` 时显示（在线未入库的结果走右侧「+」，没有东西可编）。
  - 家长密码内联在弹层内（列表下方），样式对齐 `SettingsView.pinGate()`；验过一次后同一次打开里再编辑不再重复问。
- `view/RecordsView.ets`：`openSearch()` 传入 `initialQuery: this.query`；新增 `openEditWord()`——**先关搜索弹层再开表单**，两个 `customStyle` 弹层叠在一起时关闭顺序无法控制；编辑保存后 `refresh()`。
- `view/WordLookupDialog.ets`：`showForm + initialWord` 时新增 `fillFromExisting()`，把词条现值填进表单。**顺手修的既有缺口**：以前从“补全”进来遇到已存在的词，给的是空白表单，必须再点一次「查询」才能拿到内容。
- 验证：`run-tests` 404 全绿（本次无逻辑层新增，未加用例）；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；三个改动文件无诊断。
- 真机待验：① 输入内容→点搜索→结果直出且不弹键盘；② 查不到时列表位置的提示不遮挡按钮；③ 编辑按钮的密码栏在窄屏不与结果行挤在一起；④ 密码错误提示；⑤ 编辑保存后词条真的改掉（内置词会生成修改副本）；⑥ 关闭编辑表单后回到记录页而不悬空。

#### 记录页过滤顺序/角标与行首收藏星标（代码完成，待真机）

- 需求：① 过滤项改为「全部 / 正常项 / 薄弱项 / 毕业」，四项都显示数量；② 行首左上角显示黄色收藏星，未收藏不显示但保留占位；左滑里的收藏按钮改成文字。
- `view/RecordsView.ets`：
  - `modeRow` 顺序调整；`MODE_OTHER` 标签「其它」→「正常项」（EN: `Other` → `Normal`）。
  - 「全部」芯片删除：三个过滤变成开关，一个也不选就是全部（再点当前选中的项即取消）。`MODE_ALL` 保留为内部“无筛选”值，`allTotal` 随之删除。
  - 新增 `allTotal` / `otherTotal`，`refresh()` 里与 weak/grad 一起用全量 `entries` 算——不能用 `poolCache`，它已经是当前过滤后的子集。
  - 四个角标顺带变成互斥完备性的自检：正常项 + 薄弱项 + 毕业 应等于全部（`filterEntries` 三子集互斥且完备）。
  - 行首加 `Image(ic_star)`：`fillColor(Palette.star)` + `opacity(pinned ? 1 : 0)` + `alignSelf(ItemAlign.Start)`。**用 opacity 而不是 visibility/if**，否则未收藏的行不占位，点收藏时整行会横跳。
  - 星标位置再调：从行首移到左侧内容末尾（`×n` / `✓n` 计数后面、发声按钮之前），不再占行内左侧槽位。
  - 左滑动作区的 `PinButton` 换成文字按钮（收藏 / 取消收藏），星标状态改由行首承担；`PinButton` 导入随之移除。
- `common/Ui.ets`：新增 `Palette.star`（浅色 `#F5A623` / 深色 `#FFC24D`）。**不复用 `warning`**：那个橙色在同一个列表里已经是「出错次数」的语义，混在一起会被误读。
- 验证：`run-tests` 404 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；`RecordsView` / `Ui.ets` 无诊断。
- 真机待验：① 四个角标相加是否等于全部；② 星标位置与行首留白；③ 未收藏行的占位会不会让标题显得左缩进过多（如果拥挤，改成星标叠放在卡片左上角而不占行内空间）；④ 左滑文字按钮宽度是否够点；⑤ 深色模式下星标对比度。

#### P1-1 批次①：导入导出编排移出 Index（代码完成，待真机）

- 目标：`Index` 只留弹层与导航；文件 IO、解析、落盘、文案组织移入普通类。
- 新增 `pages/IndexActions.ets`：
  - `ActionOutcome`：动作层的结果（`message` / `record` / `report` / `changed`），怎么显示由视图决定——弹层依赖组件上下文，搬不走。
  - `BackupPrompt`：“跳过已有 / 覆盖”三选一的文案，由动作层按当前语言生成。
  - `IndexActions.importFromFile / importFromPasted / exportBackup / importBackup`；`importBackup` 用回调 `ask(prompt)` 把“问用户”交回视图。
- `pages/Index.ets`：6 个方法收敛为 4 个薄包装 + `applyOutcome()` + `askBackupMode()`；`FileService`/`SaveResult`/`serializeBackup` 的 import 移除；**1472 → 1385 行**。
- 顺带：备份三选一弹窗的按钮颜色从硬编码 `#6B7590`/`#4F7CFF`/`#E5484D` 改为 `Palette.sub`/`primary`/`danger`，深色模式下终于对得上。
- 新增 `logic/ImportName.ets` + `test/ImportName.test.ets`（4 条）：把“粘贴内容用首个 ### 标题当词库名”这条纯规则从视图里挖出来，补上原本零覆盖的分支。
- 验证：404 → 408 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目诊断零错误。
- 真机待验：① 导入 txt（含缺词→结果层）；② 粘贴导入（词库名取 ### 标题）；③ 导出备份；④ 导入备份三选一（取消/跳过/覆盖）。
- 未做：批次②（学习入口）、批次③（设置与词典入口），以及 `revision` 迁 `AppStorage`。

#### 粘贴导入弹窗被长文本顶出屏幕（已修，待真机）

- 现象：粘贴一整个单元的单词（真实截图里 40+ 行）后，「导入 / 取消」被顶到屏幕外，无法完成导入。
- 根因：`view/PasteImportDialog.ets` 的 `TextArea` 只写了 `constraintSize({ minHeight: 220 })`，**没有上限**；TextArea 默认高度随内容长，而 `@CustomDialog` 的 `customStyle` 弹窗按内容撑开，于是整个弹窗超过一屏。
- 改法：`TextArea` 改为 `.constraintSize({ minHeight: 200, maxHeight: 300 })` + `.width('100%')`；超出部分由 TextArea 内部滚动。弹窗总高回到约 540vp，按钮常驻可见。
- 验证：`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；文件无诊断。
- 同类风险：其他 `@CustomDialog` 里如果有“随内容长的文本控件”也会出同样问题。已逐个核过：`WordLookupDialog`（表单字段数固定）、`WordSearchDialog`（结果列表高 320）、`ImportResultDialog`（缺词列表截断到 10 条）都不会无限长高，不用改。

#### P1-1 批次②：学习/练习入口移出 Index（代码完成，待真机）

- 目标：`Index` 不再自己算“能不能开、开到哪里”，只执行跳转意图。
- `ActionOutcome` 扩四项：`route` / `backTo` / `tab` / `replace`，另加 `leaveOnFailure`（弱项练习开不起来时视图要离开该页）。
- `IndexActions` 新增：`reasonText`（开不了的原因转人话，原来在 Index）、`learn` / `review` / `practice` / `consolidation` / `mixedPractice` / `quickReview` / `pinnedStudy` / `pinnedPractice`。
  - `practice(backRoute, fromStudy)`：`nav.route() === ROUTE_STUDY` 的判断留在 Index 传入，动作层只置 `replace`。
- `Index`：8 个方法（共约 130 行）变成一行包装（`this.applyOutcome(this.actions.xxx(...))`）；`applyOutcome` 扩成“toast → 结果层 → 导航 → bump”四步；**1385 → 1259 行**。
- 视图态留在视图：`pinnedStudyKeys` / `weakPracticeAfter` 由 Index 根据 `outcome.route` 自己写，没塞进动作层。
- 删除 Index 不再用的导入：`PlanResult`、6 个 `REASON_*`、`sliceFrom`。
- 行为对齐（逐条对照原实现）：失败/无用户路径的 bump 差异、practice 的 `replace` 条件、tab 参数（practice/consolidation/quickReview/pinnedPractice = 1，mixedPractice = 2）、`leaveOnFailure` 只在原因失败时置位。
- 验证：408 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目诊断零错误。
- 真机待验：学习/练习/短时巩固/消息中心补练/弱项一键练习/首页错词重练/收藏夹点词学习→练完接练习，七条入口的跳转与返回路径。
- 未做：批次③（设置与词典入口），`revision` 迁 `AppStorage`。

#### P1-1 批次③：设置与词典入口去重（代码完成，待真机）

- 目标：「进设置」「进词典」在 `Index` 里各有 3–4 份重复实现，收敛成一条规则 + 一个切口。
- `logic/Routes.ets` 新增 `settingsEntryRoute(pinEnabled)`：家长密码开着先进解锁页。这行三元原先在 Index 里被抄了三份（卡片深链 / 设置按钮 / 用户页回链），配 1 条用例。
- `Index` 新增 `openSettings(section)`：三处调用收敛；顺带修了入口不一致——以前只有用户页那条能指向分区，另两条把 `settingsSection` 写死成空。
- `Index` 新增 `openDictionary(specMode, title, backRoute, addWord)`：词典页的「模式 + 标题 + 清搜索上下文」四份重复实现收敛。`openMissingDictionary` 保留不清搜索上下文的原行为（从导入结果进来属于冷启动，语义不同，没有顺手改）。
- `IndexActions.openDictionary(backRoute)`：返回目标为空时回设置。
- `Index.ets` 1259 → 1235 行（累计 1472 → 1235，−237）。
- 验证：408 → 409 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目诊断零错误。
- 真机待验：卡片深链进设置（有/无密码）、用户页回链落在「显示与发音」、设置菜单三个词典入口、导入结果页的「缺词清单」入口。
- 战略备注：批次③的收益明显小于① ②——剩下的都是“设 route + 写视图态”，没有可搬的业务逻辑。`Index` 再往下降只能拆 `build()` 里的 20 个路由分支（属于组件化改造，不是搬方法能解决的），不建议为凑行数硬拆。

#### P1-2 中期：revision 迁到全局状态计数（代码完成，待真机）

- 背景：`revision` 一直靠「谁改状态谁记得调 `Index.bump()`」。漏调就停在旧数据——`TodayView` 就出过一次（B3-2 只能算短期止血：给它补了一份 `onChange`）。
- 新增 `common/StateRevision.ets`：
  - `bumpStateRevision()`：**合并通知**——一个宏任务内只推一次。一次答题会连标 2–3 个脏域，逐个通知会让记录页这类重页面重复全量重算。
  - `ensureStateRevision()`：必须在组件挂载前建键，否则 `@StorageProp` 可能订阅不上。入口在 `WordsAbility.onCreate`，`Index.aboutToAppear` 再确认一次。
- `PersistenceStore` 的 9 个 `mark*Dirty` 统一调 `touched()` → 推版本号。**标脏 = 数据真变了 = 视图必须重算**，这条约束从此由数据层自己保证，调用方不需要知道有这个计数器。
- 18 个视图：`@Prop revision` → `@StorageProp('stateRev')`（8 个带 `@Watch` 的、10 个只靠 prop 变化重渲染的）。
- `Index`：删掉 `@State revision` 与 23 处 `revision: this.revision` 传参；`bump()` 末尾改调 `bumpStateRevision()`（它仍负责语言/用户变更的 `pageGen`）。
- 覆盖范围（诚实说明，没有一次性包圆）：
  - 数据写入（item / score / graduated / phoneme / dayScore / round / dictionary / library）→ 自动通知 ✓
  - 导航 + 设置/用户/PIN/消息写入 → 仍走 `Index.bump()`。这些域没有细粒度标脏（每次 flush 都无条件置脏），行为与改动前一致，没有变差。
  - 定时器里的 `save()` 不标脏 → 不通知（与改动前一致；否则记录页会被每分钟一次的全量重算拖死）。
- 收益：一次操作里的多次通知被合并成一次；数据层写入不再依赖调用方记得 bump。
- 验证：409 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；18 个视图 + `PersistenceStore` + `Index` 诊断零错误。
- 真机待验：【重点】① 答题后回记录页数字是否变；② 切用户/切语言后整页文案与数据；③ 收藏星标点完立刻变；④ 设置改完返回不丢；⑤ 词典增删改后列表刷新；⑥ 导入完成后的列表；⑦ 连续快速答题时录屏看是否有掉帧（合并通知应比原来更少重算）。

#### 收藏不同步 / 星标不亮：示例模式泄漏（已修，待真机）

- 现象（真机）：① 在「正常项」列表收藏 3 个词，它们没出现在「收藏」 tab；② 收藏 tab 里已有两项不显示黄色星标。用户未做过取消收藏。
- 根因：**卡片示例的 `demo` 标志泄漏**。`isPinnedItem` / `togglePinnedItem` 在 demo 为 true 时读写内存 `demoPins`，而 `pinnedItems`（收藏列表的数据源）没有 demo 分支，读的是真实 `pinnedWords`。两个来源一旦不一致，就同时出现“星标亮但列表没有”和“列表里有但星标不亮”。而 `endDemo()` 原先只在系统返回的 POP 分支调用。
- 三条修复（层次不同，互相兵底）：
  1. `AppStore.pinnedItems` 补 demo 分支：读写必须同源，否则演示期间两套数据会各说一套。
  2. `RecordsView.togglePin` 在学习列表收藏后立即重建 `favoriteCache/visibleFavorites`（不再等下一次 refresh）；在收藏 tab 里仍保持“先不消失”的反悔窗口。
  3. `Index` 的 `goMain` / `popOr`（目标不是 card-demo）/ `selectTab` 都调 `endDemo()`：任何一次“离开示例子树”的导航都会自愈，不再靠某一条分支。
- 影响面：示例态残留时，收藏与在线加词只会写内存，重启即丢——这不只是刷新问题，是数据丢失。
- 验证：409 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；改动文件无诊断。
- 真机待验：① 进卡片示例逛一圈再退出来，在正常项收藏 3 个 → 收藏 tab 立即有 3 个且都亮星；② 重启后仍在；③ 收藏 tab 取消收藏后星标立刻灭、行不消失（反悔窗口）；④ 示例里点星标 → 收藏 tab（若仍可见）与星标同步，但退出示例后这些临时收藏消失。
- 遗留观察：用户页的「收藏夹」（`FavoritesView`）仍只读 `pinnedWords`（单词，不含音标），与记录页的收藏 tab 是两套展示口径，本次未动。

#### 收藏列表仍然不同步：缓存而非 demo（已修，待真机）

- 反馈：上一轮修后仍然不正确——① 学习列表收藏的项进不了收藏 tab；② 在收藏 tab 取消收藏只灭星，行不消失。
- 真正的根因：收藏 tab 的内容来自 `favoriteCache`/`visibleFavorites` 两个 `@State` 缓存，而它们只在 `refresh()` 里重算。“取消后不消失”最初还是有意为之的“反悔窗口”，但它把“列表内容不跟着 store 走”写成了常态，学习列表里的收藏也就滞后。上一轮的 `endDemo` 修复是真缺陷但不是这个现象的原因。
- 改法：**收藏列表不再缓存**。`favoritesNow()` 每次渲染直接 `store.pinnedItems()` + 查询过滤；删除 `favoriteCache` / `visibleFavorites` 两个状态。`togglePin` 只推进 `pinTick`，重渲染自然读到新数据。
- 行为变更（Han 确认）：在收藏 tab 取消收藏，行**立即消失**，不再保留“先不消失可反悔”的窗口；学习列表里收藏后切过去立即能看到。
- 代价：每次渲染重新拼一次收藏数组；收藏量级是几十条，远小于记录页每次 refresh 扫的全量词库池，可忽略。
- 验证：409 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；`RecordsView` 无诊断。
- 真机待验：① 学习列表收藏 3 个 → 切收藏 tab 立即有 3 个且都亮星；② 收藏 tab 取消一个 → 行立即消失；③ 重启后仍在；④ 收藏 tab 分页/搜索过滤仍正常。

#### 误读复盘后的收尾（代码完成，待真机）

Han 确认上一轮的“收藏不显示”是把**毕业**误当**收藏**。代码本身没有功能性 bug，但遗留三处要收拾：

- **`Index` 的 `endDemo()` 从三处收回到一处**：只保留 `goMain`（语义最明确：回主界面 = 离开示例），删掉 `popOr` / `selectTab` 里那两条——它们防的是没被证实的泄漏路径，把副作用塞进通用导航路径不划算。系统返回的 POP 分支仍保留原有的 `endDemo()`。
- **`FavoritesView` 统一到 `pinnedItems`**：原来只读 `pinnedWords`（单词、不含音标），与记录页的收藏 tab 是两套口径。现在两边同源，音标行按“主体 + 两个例词”渲染，星标改用 `Palette.star` 与记录页一致。
  - 学习入口仍是单词限定：`startFrom` 只收 `ItemKind.WORD`（`startPinnedStudy` 会构建单词学习会话），点音标行会从它后面的单词开始。
- 注释纠偏：`pinnedItems`、`favoritesNow`、`goMain` 三处把“真机上出现过”“demo 是根源”这类错误归因改成事实描述（示例态残留的后果是写入只落内存，与列表刷新无关）。

- 保持现状（Han 确认）：搜索框继续同时过滤学习列表与收藏 tab；收藏 tab 取消后立即移除行。
- 验证：409 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；改动文件无诊断。
- 待定：「已毕业」标签未做（Han 未确认）。建议给当天毕业行加一个与「抽查」「补考」并列的灰底标签，因为成排列表里“毕业”目前只有一个灰色时间，确实容易和收藏混淆。

#### 搜索弹框关不掉（已修，待真机）

- 现象：记录页点搜索开出的弹层，点 ✕ 与「关闭」都没反应。
- 根因：`WordSearchDialog` 是唯一依赖 **@CustomDialog 注入的 `this.controller`** 关闭的弹层。这套工程的其他弹窗（`PasteImportDialog` / `WordLookupDialog`）都刻意改成“父组件持有 controller + `onClosed` 回调”，注释写的就是“避免注入的 controller 不可用”——搜索弹层漏了这一改，`controller.close()` 静默失败。
- 改法：`WordSearchDialog` 新增 `onClosed` 回调，✕ 与「关闭」按钮都走它；`RecordsView` 新增 `closeSearch()`，把原来三处重复的 try/catch 关层代码收敛成一处。
- 验证：409 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；诊断零错误。
- 真机待验：① ✕ 关闭；② 「关闭」按钮；③ 点遮罩关闭（`autoCancel`）；④ 关闭后再次打开能重新输入并再搜。

#### 朗读设置搬到用户页（代码完成，待真机）

- 需求：把「显示与发音」里的朗读设置（速度 + 音色）搬到用户信息页；用户可切换音色，但**不提供安装/下载入口**。
- `view/UserView.ets`：
  - 新增「朗读速度」滑杆（`MIN_TTS_RATE`–`MAX_TTS_RATE`，步长 0.1，拖动只改本地显示，松手/点轨道才写库）与「朗读声音」chips + 试听按钮，样式沿用本页闭眼回想的 chips 与记录页的语速块。
  - 音色只列 `installed === true` 的项（`installedVoices()`）；`aboutToAppear` 拉一次 `AudioFacade.englishVoices()`，`stateRev` 变更时重新同步当前用户的速度/音色值。
  - 列表为空/系统只有默认音色时，下方一行小字说明「只列系统已安装音色，如需更多请在系统设置 › 无障碍 › 文字转语音中添加」——这是设备侧的事实，不是 App 能补的。
  - 写入路径与设置页一致：`store.updateTtsSettings(userId, rate, person)` → `AudioFacade.configure(rate, person)` → `onChange()`。
- `view/SettingsView.ets`：删除「发音」整块（速度滑杆、音色 chips、试听、测试英文发音、安装英文语音）及 `ttsRateValue`/`ttsPersonValue`/`ttsVoices`/`voiceBusy`/`audioBusy` 状态、`installVoice`/`setTtsRate`/`onSpeedChange`/`setTtsVoice`/`previewVoice`/`fetchVoice`/`voiceLabel`/`voiceNote` 方法与 `englishVoices()` 那次 IPC；`general` 分区顶部说明改为「以下显示与语言选项对这台设备上的所有学习者生效」。
- `pages/Index.ets`：去掉 `UserView` 的 `onOpenSettings` 回链（用户页不再有指向设置 › 显示与发音的入口）。
- 权限边界变化（需知晓）：`UserView` 是主页顶部与「设置」并列的 chip，不受家长 PIN 保护，所以**孩子现在可以自行改朗读速度和音色**。这是按 Han 的明确要求做的搬迁，与 D16.10 笔记里“不搬家”的旧结论相反，旧结论作废。
- 验证：409 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；改动文件无诊断。
- 真机待验：① 用户页改速度后返回卡片立即生效；② 切到另一用户后速度/音色跟着变；③ 系统只装 1 个英文音色时 chips 只有「自动」+ 1 个；④ 系统设置里下载第二个英文音色后重进用户页能看到并切换；⑤ 试听按钮在朗读进行中置灰。

#### 首页状态栏：待毕业进度分布 + 「将毕业」指标（代码完成，待真机）

- 需求：① 首页状态栏内部上面部分显示待毕业词的进度分布，四档 0～25 / 25～50 / 50～75 / 75～100，左闭右开，横轴 + 数字百分比；② 「待满日」指标改成「毕业进度大于 90%」，名称改「将毕业」。
- `logic/TodayPool.ets`：
  - 抽出 `groupScoresByWord` / `scoresOfWord`，`poolEntries` 与新函数共用一次分组（避免逐条扫 `typeScores` 全表）。
  - 新增 `progressBucketIndex`（左闭右开，NaN/负值归第一档，>1 归最后一档）与 `pendingProgressSpread`（一次扫描同时给出四档计数与 `nearing`），口径复用 `wordProgress`，与记录页进度条完全一致。
  - 分布最后一档**右端闭合**：进度恰好 100% 但当天尚未结算的词不能从图里消失，否则四档之和会小于「未毕业」，同一张卡上两个数字互相矛盾。
  - `nearing` 的判定不是拿百分比比：`item.passDays >= GRADUATE_PASS_DAYS - 1 && allRequiredPassed(...)`，即「只差最后一个自然日」。理由见下面「数据合理性」。
- `data/AppStore.ets`：`waitingFullDayTotal` → `progressSpread(userId)`（传入 `disabledQuizTypes`）；`waitingFullDayCount` 仍保留给桌面图表卡，本页不再用。
- `view/TodayView.ets`：`@State spread` 在 `aboutToAppear` / `onRevisionChanged` 刷新；新增 `spreadChart()` 柱状分布（柱顶百分比 + 横轴 + 刻度标签），柱高按占比缩放、空档留 2vp 细边；指标行第二项改「将毕业 / Nearly done」。布局权重从统计卡 1 : 状态框 2 改为 2 : 3，给分布图腾出高度（`height('100%')` 非滚动容器，超了会被裁）。
- 单测：`TodayPool.test.ets` +4（分档边界、四档计数与总和等于未毕业数、将毕业只认「题型全过 + 只差一天」、跨用户隔离），409 → 413 全绿。
- 数据合理性（**结论：字面的「>90%」在当前公式下恒为 0**）：
  - 进度公式 `(已过题型数 + 已过自然日) / (题型数 + 3)`，题型最多 6 个。第 3 天到账即毕业并删 `item_state`，所以未毕业词能到的最高进度是 `(R+2)/(R+3)`，R≤6 → 上限 **8/9 = 88.9%**，永远碰不到 90%。
  - 若按字面实现，这个指标会长期显示 0，比原来的「待满日」更没用。所以按语义落地：「将毕业」= 必修题型全过且 `passDays >= 2`（只差最后一天），即进度条上不毕业能到的最高档。它与「>90%」在「把正在进行的这一天算进去」的口径下等价。
  - 与旧「待满日」的差异：旧的算 `graduated_word.graduated === 0`（题型全过、等待 0/1/2 天）；新的只留 `passDays = 2` 那一段。数值会明显变小，这是预期的。
  - 遗留不一致：桌面图表卡仍是「未毕业 / 待满日 / 已毕业」三段（`CardData` 直接用 `waitingFullDayCount`），本次未动，两处口径暂时不同。
- 验证：413 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；改动文件无诊断。
- 真机待验：① 卡片不被裁（窄屏/大字号）；② 四档百分比之和 ≈ 100%（四舍五入各差 1）；③ 学一个新词后分布立即更新；④ 「将毕业」与记录页进度条 75–100 档的语义对得上。

#### 首页分布图放大、词库页补「当前单元」（代码完成，待真机）

- 取词：分布图标题从「待毕业进度分布」改为「进度分布」（EN `Progress`）；柱高上限 22 → 34vp、柱区 40 → 58vp，分区 padding 上边距 10 → 14，柱间距 8 → 10；统计卡与今日状态框的权重从 1:2 → 2:3 → **3:2**，即图表区变高、底部「未开始/已完成」状态框相应变矮。
  - 仍是非滚动容器，权重比保证：卡内容约 150vp，3/5 份额在常见屏上均大于该值；状态框最小内容约 114vp（60vp 字 + 上下 padding + 底部轮次行），2/5 份额也有余。
- `view/UserLibrariesView.ets`：当前词库的卡片在「N 个单元 · M 个词」下面补一行「当前单元 · <标题>」。光标每个用户只有一份（`cursors` 按 userId 唯一），所以只有当前词库有当前单元，其它词库不显示这行。
- `view/LibraryDetailView.ets`：`currentUnitId()` 原来只按 `userId` 找光标，现在同时比对 `libraryId`。单元 id 全局唯一，两者行为一致，但这层过滤让语义自洽（光标属于哪个词库，才在哪个词库里标「当前」）。
- 验证：413 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；三个改动文件无诊断。
- 真机待验：① 窄屏下统计卡不裁、状态框不挤；② 词库列表里当前词库能看到「当前单元」，切单元后跟着变；③ 打开非当前词库时不该出现「当前」标签。

#### 短时巩固改为消息提醒、不再过期（代码完成，待真机）

- 反馈：真机上「短时提醒」没显示。
- 根因：首页那块提示条靠 `TodayView` 的 5 秒定时器 `consolidationPrompt()` 轮询；它只在页面存活时生效，而 `revision` 变化时只重算 `consolidationDue`，不重算提示的可见时机。一旦延时窗口过了而页面没重进，提示永远不出现；超时后又直接作废。
- 改法（按 Han 要求）：
  - **删掉首页那块提示条**（`@State consolidationDue` + 5 秒定时器 + `consolidationPrompt()` + `onConsolidation` 回调），改为消息：`MessageStore.syncNotices()` 新增 `consolidation` 通知（到点就有一条，完成后自动置已完成并标读）。首页因此不再多占一屏。
  - 为了不靠用户操作才能看到消息，`TodayView` 新增 30 秒 `noticeTimer` 只调 `syncNotices()`：内容无变化时不写盘，也不 bump。
  - **提示不再过期**：删除 `FIRST_PROMPT_EXPIRE_MS` / `SECOND_PROMPT_EXPIRE_MS` 与 `refreshStage()`（它只干超时作废这一件事）；`firstPromptDue` / `secondPromptDue` 改成纯判定，不靠修改 state。
  - **第二段依赖第一段保留**：`secondPromptDue` 仍要求 `stage === WAITING30 && firstDoneAt > 0`，而 `WAITING30` 只能由 `completeFirst` 写入。
  - 跨日仍作废（`expireIfStaleDay`）：昨天的巩固包今天点开也是 `REASON_NO_CARDS`，留着提示只会变成死按钮。这是唯一保留的「失效」。
  - 状态区新增 `短时复习 · N`（N = 今日已完成的短时巩固次数，读 `countedRounds` 里 `#consolidation#done` 计数键；链每轮会被替换，直接数链会归零）。`AppStore.consolidationDoneToday()` 对外。
  - 消息中心：`consolidation` 与 `consolidation-missed` 都可点击——前者走新增的 `onStartConsolidation`（`replay = false`，算正式完成），后者仍是「补练不记轮次」（`replay = true`）。
  - 顺手删掉已经没人用的 `AppStore.consolidationPromptDue` / `LearningStore.consolidationPromptDue`。
- 单测：`Consolidation.test.ets` 新增 `first_prompt_never_expires`、`second_prompt_never_expires_and_waits_for_first`（含首段未完成时再久也不提示第二段）、`done_count_reads_todays_counted_keys`；删除两个断言超时作废的旧用例。413 全绿。
- 真机待验：① 学完一轮等 5 分钟（不离开首页）消息条自己出现；② 点消息能直接开始巩固且计入轮次；③ 放着不管十几分钟，提示仍在；④ 状态区数字随完成次数增长；⑤ 跨天后旧的巩固消息不可点。

#### 首页空白词库卡、分布图精简（代码完成，待真机）

- 反馈（真机截图）：① 首页词库/单元卡片是一个空白框；② 进度分布的标题不要；③ 分布图要更省空间。
- 空白卡的根因：`currentLibraryFor` / `currentUnitFor` 直接读光标，`ensureCursor` 只在学习流程里调。光标缺失或指向已删的库/单元时（恢复备份、删库、导库后），两个取数都返回 `undefined`，卡片就只剩 `padding(20)` 的空框。
  - 改法：两个 getter 读之前先 `ensureCursor` 自愈；自愈不出结果时退回用户的第一个词库 / 第一个单元。
  - 影响面：`Index.requestOpenUnit` 的「跨词库跳转要确认」与词库列表的「当前」标签也跟着变准（光标缺失时不再全部不标）。
- 分布图：去掉标题；柱状图换成 **一条堆叠横条 + 一行刻度标签**（`0-25 · 7%` …），高度从约 100vp 降到约 41vp。布局改回「统计卡按内容高度，剩余高度全给今日状态框」；指标行不能再挂 `layoutWeight`（父卡改成自动高度后权重会把它压成 0 高，数字会消失）。
- 验证：413 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；改动文件无诊断。
- 真机待验：① 空白卡片是否恢复成「词库名 + 单元名」；② 堆叠横条各段比例与百分比一致；③ 窄屏下四个刻度标签不折行。

#### 分布条分段配色加重（代码完成，待真机）

- 反馈：堆叠横条四段颜色差异太小，看不出各档占比。
- 根因：四段共用 `Palette.primary` 只靠 `opacity` 0.35/0.55/0.75/0.95 区分；在浅底上高透明度端被背景洗淡，相邻档几乎同色。
- 改法：`common/Ui.ets` 新增 `Palette.spread: string[]`（浅色 `#C3CDE0 / #94AEF0 / #4F7CFF / #1F3A8A`，深色 `#33415C / #4D6FC4 / #7C9BFF / #C3D3FF`），随 `applyTheme` 整体替换；标签行每项前加一个同色圆点，把“哪段对应哪个区间”接起来。深浅两套都是逐级加重/提亮，避免暗色端沉进背景。
- 验证：413 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；无诊断。

#### 分布图改为分槽填充（代码完成，待真机）

- 反馈：分段颜色仍看不清占比，改成「每档背景色不同 + 档间留隔 + 进度色统一」。
- 改法：`Palette.spread` 换成 `Palette.spreadTrack`（四档底槽色：灰蓝 / 蓝 / 紫 / 青绿，深色主题各一档暗版）；`TodayView.spreadChart()` 从「一条按占比堆叠的横条」改为「四个等宽底槽（`Row({ space: 6 })` 留缝）+ 槽内 `Stack` 左对齐填充，填充全部 `Palette.primary`，宽度 = 该档占比」。
- 附带效果：标签行与底槽都是等宽分栏，标签现在正好落在自己那一档下面；空档仍能看到底槽颜色，不再是零宽不可见。
- 验证：413 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；无诊断。
- 真机待验：① 四个底槽色在浅色主题下能否一眼区分；② 填充与底槽的圆角接缝是否干净（靠 `clip(true)`）；③ 占比为 0 的档位是否只剩底槽。

#### 分布图配色改为蓝底槽 + 绿填充（代码完成，待真机）

- 反馈：底槽要成四种不同的蓝，进度色统一成绿色（或类似、在所有蓝上都清楚的色）。
- 改法：`Palette.spreadTrack` 浅色改 `#E6EDFB / #D3E1FA / #BFD3F7 / #A9C3F2`（同色相四阶蓝），深色改 `#232E45 / #26364F / #293F5E / #2C486E`；填充从 `Palette.primary` 改为 `Palette.success`（浅色 `#2FB380`、深色 `#4CD4A0`）。
- 验证：413 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；无诊断。

#### 分布图底槽改为不同色相（代码完成，待真机）

- 反馈：四阶蓝还是分不开；分不开就换成各不相同的底色。
- 结论：四档同色相只靠明度阶差（相邻档约 5%）在 12vp 高的条上不可靠，尤其阳光/低亮度屏。
- 改法：`Palette.spreadTrack` 浅色改 `#EDEFF5` 灰 / `#D7E4FF` 蓝 / `#E4DBFF` 紫 / `#FFDCE5` 粉，深色改 `#2A2F3D` / `#24344F` / `#302A4A` / `#43283A`。四个色相拉开，且全部避开绿色，不跟统一绿色的进度填充捣。
- 验证：413 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；无诊断。
- 真机待验：① 四档底槽能否一眼分开；② 绿填充在粉色槽（对比最强）与灰色槽上是否都清楚；③ 深色主题下四档是否仍可分。

#### 主界面返回改为回 Today + 双击退出（代码完成，待真机）

- 需求：在记录/音标标签内按返回回到 Today；Today 上第一次返回只提示「再返回一次就回到桌面」，2 秒内再按才真正退出。
- 现状：`resolveBack('main')` 返回 `NONE` → `applyBack` 返回 `false` → 系统直接退到桌面；三个标签内都是这个行为。
- 改法（策略仍留在纯函数层，Index 只执行副作用）：
  - `logic/NavState.ets`：新增 `BackKind.SWITCH_TAB / CONFIRM_LEAVE / LEAVE_APP` 与 `EXIT_DOUBLE_PRESS_MS = 2000`；新增 `resolveMainBack(tab, todayTab, lastPressedAt, now)`：非 Today 标签 → `SWITCH_TAB(todayTab)`；Today 且上一次按键在窗口内 → `LEAVE_APP`；否则 → `CONFIRM_LEAVE`。
  - `pages/Index.ets`：`onBackPress()` 在 `resolveBack` 返回 `NONE` 且当前是主界面时改用 `resolveMainBack`（`TODAY_TAB = 1`）；`applyBack` 三个分支：切 tab、写 `lastBackAt` + toast、`return false` 交系统。
  - 切 tab 与退出都会清空 `lastBackAt`，避免旧时间戳让下一次误退出。
- 单测：`NavState.test.ets` +4（其它标签回 Today、首次只提示、窗口内退出含边界、超窗口重新提示），413 → 417 全绿。
- 真机待验：① 记录/音标页按返回落到 Today；② Today 首次出现 toast；③ 2 秒内再按回桌面；④ 超过 2 秒再按仍是提示。

#### 分布条换为固定四色底槽 + 亮绿填充（代码完成，待真机）

- 指定色值：底槽 蓝 `#1A4AC2` / 蓝紫 `#6A2AC2` / 紫 `#8A1A9A` / 紫红 `#A21A7A`（按「毕业进度大 → 小」），进度填充 绿 `#00E676`。
- 实现：`Palette.spreadTrack` 数组下标 0 = 0-25 档，所以数组写作 `['#A21A7A', '#8A1A9A', '#6A2AC2', '#1A4AC2']`（色序反过来）；新增 `Palette.spreadFill = '#00E676'`，深浅主题同值（这四色本身够暗，不依赖主题切换）。
- 验证：417 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；无诊断。
- 真机待验：① 绿填充在四个饱和底槽上是否都清楚（指定对比度约 4.3–4.7:1）；② 占比为 0 的档位只剩饱和底色，会不会误读成“已满”；③ 深色主题下四条底槽与卡片背景是否仍能分开。

#### 架构图重新交付（文档完成，待浏览）

- 需求：架构图要能看到所有功能模块及关系，并能看出一个词从词库到毕业的全过程。
- 重新 `deliver` 四张图（均为 9/9 artifact checks、0 error、0 warning）：
  - `memorize-architecture`：logic 模块 25 → 29；补「发音不直连 TtsService」「返回键裁决在 NavState」两条分层事实。
  - `memorize-feature-map`：新增「消息中心」节点（engine → 消息中心：提醒与巩固）；卡片补上巩固不过期、首页分布、「将毕业」、朗读设置搬到用户页。
  - `memorize-word-lifecycle`：起点补「词库导入后成为候选」；新增第四张卡片「短时巩固」；进度卡改写为「上限 8/9 ≈ 88.9%，所以 >90% 是空集，将毕业改按『只差最后一天』判定」。
  - `memorize-settings-map`：发音块已不在设置页，节点改名「音标与显示」，卡片里明写朗读速度/音色在用户页且不可下载。
  - `memorize-round-flow` 未改动：取词与计分链路本轮无变化。
- `docs/architecture/README.md`：事实来源表补四档分布/将毕业、返回键策略两行；校验状态改为四张图已重新交付。
- 视觉审核：`visual-check` 三张均因本机无 Chrome 返回 exit 2（receipt 记为 skipped），**未做像素级验收**。

#### 练习卡作答时不再跳版（代码完成，待真机）

- 需求：练习卡答题前后不得出现尺寸/位置变化，所有元素预先占位，只做显示与隐藏。
- 仍有跳版的三处（其余早就改成了占位 + visibility）：
  - `view/PracticeView.ets` 音标题：「点击音标查看例词」原本是 `if (qAnswered)` 条件渲染 → 作答瞬间题干卡长高约 28vp，下方选项整体下跑。
  - 同文件 `sound` 题型：同一行提示，同一个毛病。
  - `view/SoundPracticeView.ets`：音标练习卡的同一行提示，同上。
- 改法：三处都改为常驻 `Text` + `.visibility(qAnswered ? Visible : Hidden)`（Hidden 仍参与测量），并补 `.maxLines(1)` 锁行高。
- 顺手：`PracticeView` 的填空/拼写两个区域把「检查」/「下一个」两个不同节点合并成**同一个 AppButton**，只切 label、isEnabled 与 onTap，作答前后不重建节点。
- 审视结论（不改）：选项行的音标占位、揭晓行两行占位、选项后的「下一个」占位、顶部徒标最小宽度、聆听块的 Stack 双文案——都已提前占位，已是最终形态。
- 验证：417 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；两个视图零诊断。
- 真机待验：① 音标题/听音选词作答前后整块高度是否恒定；② 填空/拼写作答时按钮不产生位移；③ 音标练习卡作答瞬间选项不动。

#### 短时巩固：改 30 分钟、彻底不过期、不再有未完成提醒（代码完成，待真机）

- 需求：① 第一次提醒仍在轮次完成后 5 分钟，第二次改为「首次重练完成后 30 分钟」；② 巩固完全走消息，被其他消息顶开后也能在消息列表里点开去练；③ 不再产生「未完成/过期」提醒。
- `logic/Consolidation.ets`：`SECOND_PROMPT_DELAY_MS` 25 → **30 分钟**；删除 `expireIfStaleDay`（跨日作废也一并去掉，现在只剩「完成」与「换轮替换」会让链消失）；`STAGE_EXPIRED` 常量保留，只为兼容旧存档里已作废的链。
- `data/store/LearningStore.ets`：删除 `refreshConsolidation`（它只做跨日作废与未完成记账）与 `closeUnfinishedChain`；`logConsolidation` 只记完成，消息 kind 改为 **`consolidation-done`**（之前和提醒共用 `consolidation`，`upsertNotice` 会把完成记录当成提醒覆盖——这是个真 bug，一并修了）；`startConsolidationQuiz` 去掉 `replay` 与按天判断，链还在就能练；`canResumeConsolidation` 改看阶段而不看日期。
- `data/AppStore.ets`：同步删除 `refreshConsolidation` 与 `startConsolidationQuiz` 的 `replay` 参数。
- `data/store/MessageStore.ets`：提醒条件去掉 `chain.day === today`，跨天仍然提醒。
- `view/MessagesView.ets` / `pages/Index.ets` / `pages/IndexActions.ets`：删除「补练不记轮次」那条路径（`onConsolidation`、`replay`），只留「点开直接完成这一次」；`consolidation-done` 只作记录不可点。
- 单测：`Consolidation.test.ets` 删除 `expires_across_days`，第二段提示全部改为 30 分钟（含「首次完成晚也不影响」的用例）→ 417 → **416 全绿**。
- 遗留：旧存档里已经写入的 `consolidation-missed` 消息会在 24 小时内自然消失，期间在列表里会显示为普通「结果」标签且不可点。
- 真机待验：① 完成一轮后 5 分钟消息条出现；② 完成首次重练后 30 分钟第二次提醒；③ 放着不管一天后再打开，提醒仍在且能点开练；④ 消息列表里被其他消息顶开后仍能点开；⑤ 不再出现任何「未完成」条目。

#### 揭晓单词行固定高度（代码完成，待真机）

- 现象（真机截图）：填空/拼写题作答后，Check 按钮上方那行链接单词一出现，整块内容变高、按钮被顶下去。
- 根因：`revealSlot()` 的单词行只写了 `visibility(Hidden)`，没写固定高度。而 `revealText()` 未作答时返回空串，**空串 Text 测量为 0 高**：`Hidden` 能保留位置，却保不住一个高度为 0 的盒子；作答后有了文字，这行凭空长出约 20vp。
- 改法：该行加 `.height(22)`（与下方 16vp 的音标行一起构成固定的 40vp）。同块内其他占位行逐行核过：选项音标行 `.height(16)`、字母槽 `constraintSize({minHeight:44})`、提示文案是常量不为空——只有这一行漏了。
- 验证：416 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；`PracticeView` 无诊断。
- 真机待验：填空与拼写两种题作答瞬间，Check / 下一个按钮位置是否零位移。

#### 巩固提醒不出现 + 丢一条轮次消息（已修，待真机）

- 现象：完成一轮后等不到短时巩固提醒；消息列表里「完成第 9 轮」凭空不见（计数 12 轮，消息只有 11 条）。
- 根因 1（提醒不出现）：`MessageCenter.upsertNotice` 把提醒收成一条长期行。它第一次被解除时会把 `read` 置 true，而**重新生效时从不把 `read` 改回 false**。首页消息条只轮播未读消息，所以第二轮以后的巩固提醒再也进不了消息条——列表里那条行还在（时间也是最早那次的），用户只会觉得“提醒没发生”。
  - 改法：`upsertNotice` 新增 `unreadWhenActivated`，内容变化且重新生效时把 `read` 置回 false 并把 `createdAt` 刷新为本次触发时刻；`MessageStore` 的巩固提醒传 `true`，并把**轮次与第几次**写进标题（「第 12 轮 · 该做短时巩固了」），使每次新提示的文案必然不同。复习/备份提醒不传该参数，保持原行为（避免计数变化就重新刷未读）。
- 根因 2（丢一条记录）：`appendMessage` 原本对所有 kind 按「kind + 标题 + 正文」去重。进度消息的标题按天重复（「完成第 9 轮」），只要 24 小时内存在一模一样的旧消息（隔天同一轮次，或多学习者撞同一轮次），今天的真记录就被静默吞掉——计数正常推进、消息没有。
  - 改法：去重只保留给 `error`（自动上报的同一错误会反复触发）。
- 证据链：截图里「完成第 10 轮」存在、而 9 缺失 → 第 10 轮开始时 `study_rounds` 已为 9，说明第 9 轮确实被计数了，所以丢的是消息而非轮次。
- 单测：`MessageCenter.test.ets` 新增 2 条（progress 不按内容去重；提醒重新到期时重新未读、刷新时间且不反复刷）→ 416 → **418 全绿**。
- 真机待验：① 完成一轮后 5 分钟消息条真的滚出提醒；② 做一次巩固后 30 分钟第二次提醒也能滚出来；③ 连续两天做同样轮次，两条「完成第 N 轮」都在；④ 多学习者交替完成任务时消息不互相吞。

#### 巩固完成后删掉提醒行（代码完成，待真机）

- 现象（真机截图）：18:50 一条「短时巩固已完成」，18:51 又一条「第14轮 · 巩固练习1完成」，同一件事记两遍。
- 根因：`upsertNotice` 在提醒解除时会把提醒行**原地改成完成文案**（复习/备份提醒的通用设计，让列表保留一个“已解决”状态）。但巩固已经有一条独立的完成记录，两者就重复了。
- 改法：`MessageCenter.upsertNotice` 新增 `removeWhenResolved`，为 `true` 时解决后直接删掉该 kind 的行（不再写完成文案）；巩固提醒传 `true`，复习/备份保持原行为。
  - 副作用是正向的：提醒行每次都是新建的，`createdAt` 也就是本次触发时刻，不再出现“18:50 的行显示 07:03”这种时间错位。
- 单测：`MessageCenter.test.ets` 新增「解决后删行且不反复算变化、其它提醒仍保留完成行」→ 418 → **419 全绿**。
- 真机待验：完成一次巩固后，消息列表里只留一条「第 N 轮 · 巩固练习 X 完成」，不再有「短时巩固已完成」。

#### 学习节奏上限放宽（代码完成，待真机）

- 需求：每天轮数上限放宽到 100；除音标外其它也适当放宽。
- 两处边界必须同时改，否则界面能调、实际被静默夹回去：
  - `logic/Scheduler.ets` `dailySettings`（真正生效的 clamp）：每轮词数 8–16 → **6–30**；每天轮数 1–20 → **1–100**；每天新词 0–12 → **0–30**；巩固抽查 4–12 → **3–20**；音标 0–6 **不变**。
  - `view/SettingsView.ets` `stepValue`：同步为同一组边界，并加注释指向 `dailySettings`。
- 影响面核过：
  - `learningPoolSize = 每轮词数 × 10`，30 词 → 池 300；`wordPoolCap` 仍先扣音标预留。
  - 抽查额度 `min(2 × 轮数, ceil(20% × 每轮词 × 轮数))`：100 轮 × 12 词 = min(200, 240)，且候选数还受「毕业满 7 天」约束，不会失控。
  - `roundPhonemeQuota` 按剩余轮次均摊、单轮仍封顶 2，轮数变多只会把音标额度摊得更薄。
  - `newWordsPerDay` 受 `newWordCandidates`（当前词库未学词）与每轮卡位双重约束，设再大也不会凭空多学。
- 单测：`SchedulerFlow.test.ets` 新增「上限放宽后仍夹住越界值，音标保持 0–6」→ 419 → **420 全绿**。
- 已知体验问题（未做）：轮数从 20 调到 100 要点 80 次「+」。可选方案是长按加速或增加二级步长，等你确认要不要做。
- 真机待验：① 每天轮数能调到 100 且首页显示「第 N/100 轮」；② 每轮 30 词的一轮能正常出题、不卡；③ 抽查改为 20 时巩固包确实是 20 张。

#### 消息提醒全量清理（代码完成，待真机）

- 需求：删除「学完一轮，可以练习了」（与短时巩固提醒重复）；并全量检查消息的遗漏与错误。
- 删除：`LearningStore.logPracticeReady` 及其调用（学完一轮后那条 progress）。代价如实记下：这原本是「学完→去练习」的入口提示，删后只能自己从记录页进；按 Han 的要求以巩固提醒为准。
- 补遗漏 1：里程碑（连续 N 天 / 已毕业 N 个）原本只弹 2.2 秒 toast，`takeMilestones` 已标记已提示，错过就永久丢失。改为 `AppStore.takeMilestones` 同时写一条 `progress` 消息（toast 保留）。
- 补遗漏 2：补考再错导致「降级重学」时没有任何消息，进度凭空归零看起来像丢数据。改为 `LearningStore.logDowngrade` 写一条 `progress` 消息。
- 修正：`MessageStore.logMessage` 的注释还写着「同样内容 24 小时内不重复添加」，实际已改成只对 error 去重。
- 消息清单（清理后）：
  | kind | 触发 | 可点 |
  |---|---|---|
  | `review` | 有未毕业词/待抽查（持续态） | 开始复习 |
  | `backup` | 超过备份周期（持续态） | 导出备份 |
  | `consolidation` | 轮次后 5 分钟 / 首次巩固后 30 分钟 | 开始巩固（完成后删行） |
  | `consolidation-done` | 每次完成巩固 | — |
  | `progress` | 完成第 N 轮 / 里程碑 / 降级清零 | 学习报告 |
  | `result` | 导入导出与备份导入的结果 | — |
  | `error` | db / media / reminder / 未知异常与导入失败 | — |
- 仍存在的已知限制（未改，需决策）：`error`（如 Reminder failed）不可点，无法一键跳到系统通知权限页。
- 验证：420 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；改动文件无诊断。

#### 抽查比例可调（代码完成，待真机）

- 需求：后台（设置页）加一个选项，能适时调整抽查比例。
- 模型：`Settings` 新增 `spotRatio`（百分比，默认 20）；`defaultSettings` / `copySettings` / `StateNormalize`（旧存档补 20）同步。设置整体是 JSON 存在 app_meta 里，**无需改表结构**。
- 算法：`Graduation.dailySpotQuota(w, rounds, ratioPercent = 20)` → `min(2 × 轮数, ceil(percent × 每轮卡位 × 轮数 / 100))`，比例夹在 5–60。
  - 参差：原来用 `0.2 × w × r` 浮点，`0.2×6×10 = 12.000000000000002` 会让 `ceil` 多进一位；改成整数百分比运算，同时修了旧的隐式浮点误差。
- 串联：`DailySettings` 与 `RoundContext` 都新增 `spotRatio`，`spotQuotaLeft`、`Queue.buildRound` 均改用它；`effectiveSettings` 同步拷贝。
- 界面：设置 › 学习安排 › 新增「抽查比例」段（步长 5%，5–60%），下面一行把比例换算成实际额度：「按每轮 12 词 × 每天 20 轮计算，每天最多抽查 20 个。」并标注对所有学习者生效。
- 单测：`Graduation.test.ets` 新增「比例可调、越界夹紧、单轮硬顶仍生效」→ 420 → **421 全绿**。
- 真机待验：① 比例拉到 60 时首页「待抽查」增长是否合理；② 小屏下新段的值与提示不错行。

#### 巩固提醒时间线可测 + 学习清单改为当天有效（代码完成，待真机）

- 背景：Han 反馈「短时巩固提示又被修没了」，并重申完整规格。先查因：他当时跑的包是本轮修复之前的版本（列表里还挂着已删的「学完一轮，可以练习了」），旧包同时中两个缺陷（`read` 不回退 + kind 与完成记录撞车），现已修。
- 新增可测的时间线：`Consolidation.promptStateOf(chain, now)` 返回 `none / first / second`，MessageStore 只靠它决定文案与是否可点。单测 `prompt_timeline_first_then_thirty_minutes` 验证：轮次后 4:59 不提示 → 5:00 第一次 → 放 20 小时仍在 → 首次完成后 29:59 不提示 → 30:00 第二次 → 两次都完成后不再提示。
- 学习清单有效期：`SessionResume.canResumeSnapshot` 从「浮动 24 小时」改为**日历天**（同一天内有效，第二天零点起重新生成）。旧逻辑下昨晚 20:00 生成的清单今天 19:00 仍能续上，与「第二天才重置」相反。单测同步改为按日历天断言。
- 点击行为（复查后确认）：提醒消息标题带轮次（「第 14 轮 · 该做短时巩固了」），点开走 `startConsolidationQuiz`，用该轮冻结的 `chain.pack` 重建题：**词表与首练相同、顺序重洗**；题型也是冻结的那一个（不会再随机），比「可能不一样」更严格。
- 未做的部分（需 Han 确认）：同一天的多轮目前仍各自重新取词。若要「每轮都用当天同一份词表」，需要在 `DayState` 里存当天的词表并在第 2 轮起直接复用，改动面为非小：`buildRound` 取词、新词定额、抽查/补考插队都要重算。
- 验证：422 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；无诊断。
- 真机待验：① 完成一轮等 5 分钟，消息条是否出现「第 N 轮 · 该做短时巩固了」；② 点开是否考的是刚学那一轮的词；③ 做完第一次后再等 30 分钟出现第二次提醒；④ 前一天未完成的清单第二天不会继续沿用。

#### 放音期间禁用换题按钮 + 错误消息可点（代码完成，待真机）

- 需求：① 所有卡片在放音未完成时不允许点 Next 换卡；② `error` 消息可点。
- 按钮侧：
  - `PracticeView`：选择题的「下一个」及填空/拼写的「下一个」都改成 `isEnabled = qAnswered && !audioBusy`（未作答时仍按输入是否有内容判定）。
  - `SoundPracticeView`：每一步的「下一步」加 `isEnabled: !audioBusy`，`next()` 里也加 audioBusy 拦截。
- 故意**没动**学习卡 `CardView` 的左右滑动：它是「打开即自动朗读」，拿 audioBusy 拦滑动会让每张卡都滑不动。此条已写进注释，等 Han 确认是否也要拦。
- 错误消息：新增 `service/SystemSettings.ets` —— `openNotificationSettings(context)` 先试 `systemui_notification_settings`，失败退到 `application_info_entry`（带本包 bundleName），两者都失败返回 false。
  - `MessagesView`：`error` 的 `hasAction` 改为 true，点击走 `onOpenSystemSettings`；`Index.openSystemSettings()` 在拿不到 context 或跳转失败时给出手动路径的 toast。
- 风险如实记：按钮置灰依赖 `audioBusy` 能正常回落。若 TTS 终态回调丢了，按钮会一直灰——退路是右上角「关闭 / 返回」。之前的 watchdog 因误伤长句被回滚，本次未重启它。
- 验证：422 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；改动文件无诊断。
- 真机待验：① 朗读进行中点「下一个」是否置灰、读完是否恢复；② 填空/拼写答题后自动读词期间同理；③ 音标练习卡同理；④ 点「Reminder failed」能否跳系统通知设置，拿不到时是否有手动提示。

#### 巩固计数键粒度错误（已修，待真机）

- 现象：短时巩固做完后提醒消失、首页「短时复习」次数不涨、也没有完成消息。
- 根因：`finalizeQuiz` 给巩固轮用的计数键是 `step`（1 或 2），**没带学习轮次**。同一天第二轮的第一次巩固仍然用 `#1#consolidation#done`，`claimRoundCount` 直接判重返回 false；而 `completeFirst` 在该 if 之外照常执行 → 阶段进到 waiting30 → 提醒按 due=false 被删 → 用户看到「提醒没了、次数没涨、无完成消息」三个现象同时发生。
- 改法：计数序号改为 `学习轮次 × 10 + step`（`12` = 第 1 轮第 2 次，`21` = 第 2 轮第 1 次）。`step` 只会是 1/2，乘 10 后不会与其它轮次撞车；类型仍是数字，`roundCountKey` 不需改。
- 副作用确认：`dayState.rounds` 仍每步 +1（不进 `study_rounds`），首页「第 N/M 轮」不受影响；`consolidationDoneCount` 只数 `${userId}|${day}#…#consolidation#done`，新键格式照样命中。
- 单测：`done_count_reads_todays_counted_keys` 改为断言新键格式（同日 3 次、跨日/跨用户隔离）→ 422 全绿。
- **仍存在的设计限制（需 Han 定）**：巩固链每个用户只有一份，新一轮学习会**替换**旧链。若上一轮的第二次提醒还没到点（首次完成后 30 分钟内就开始下一轮），那条待发提醒会被静默丢弃。要保留每轮的两次提醒，得把链改成每轮一条（`chainOf` → 多条、提醒行也要按轮分 kind），属于模型改造。

#### 批次 4（全部完成，待真机）

**1. 毕业进度改 B 方案（题型 75% + 天数 25%）**

- `logic/TodayPool.ets`：`wordProgress` 从 `(已过题型 + 已过天数) / (题型数 + 3)` 改成 `0.75 × passed/R + 0.25 × min(1, passDays/3)`。
- 动机：旧公式未毕业上限 `(R+2)/(R+3)`，R≤6 时最高 88.9%，「进度 > 90%」是空集。新公式下**题型全过 + passDays=2 = 91.7%** 命中，差一天（passDays=1）= 83.3% 不命中，于是「>90%」恰好等价于「只差最后一个自然日」。
- `pendingProgressSpread` 的 `nearing` 改为按 `progress > 0.9` 判定（常量 `NEARING_PROGRESS`），不再依赖 `allRequiredPassed` 与 `passDays >= 2` 的联合条件；`allRequiredPassed` 的 import 一并去掉。
- 副作用（预期）：记录页进度条数值、首页四档分布的分档归属整体上移；题型全过但没天数 = 75%，题型差一个但天数满 = 75%。
- 单测：`word_progress_counts_passed_types_and_days` 改 3/9 → 0.3333；`spread_counts_pending_words_by_progress` 四档改 `[1,1,0,3]`；`nearing_needs_all_types_and_one_day_left` 断言值不变（仍只有 w8 命中），注释与用例名同步。

**2. 桌面图表卡与首页统一口径**

- `logic/CardData.ets`：三段计数第二项 `waitingFullDayCount` → `pendingProgressSpread(...).nearing`，import 相应替换；`buckets` 字段注释「待满日」→「将毕业」。
- `widget/pages/DueChartCard.ets`：图例文案「待满日」→「将毕业」，英文 key `Waiting` → `Nearly done`。
- 遗留：`logic/Scheduler.ets` 的 `waitingFullDayCount` 已无调用方（死代码），**未删**，等确认。

**3. 学习卡左右箭头 + 播放中禁止滑动切卡**

- 新增 `ic_chevron_left.svg` / `ic_chevron_right.svg`（24×24 实心 chevron，靠 `fillColor` 上色）。
- `view/CardView.ets`：`build()` 根节点改成 `Stack`，内容抽到 `@Builder cardBody()`，上层叠一条全屏 `Row`（`justifyContent: SpaceBetween`、`hitTestBehavior: HitTestMode.Transparent`）放左右箭头。
  - 用 `opacity` 控制而不是 `if`：不可滑 → 0；可滑但正在播音 → 0.2；可滑 → 0.5。占位恒定，不触发重排。
  - `Transparent` 是必须的：它让 `Scroll` 和父级的 `PanGesture` 照常拿到触摸，只有箭头自身的 `onClick` 被截获。
- 切卡统一走新方法 `step(delta)`：先查 `canPrev/canNext`，再查 `audioBusy`；**播放中直接拒绝并 toast「等朗读结束再换卡」**，不再走 `onStep`。
- 取舍说明：另一条路是「切卡即停声」（需要给 `TtsService` 新增公开 stop）。没选它，因为 Han 的原始要求是「没播完不许换」，且切卡后新卡会立刻自动朗读，停声方案会让两张卡的读音在时间上依然贴在一起。
- 死锁风险：`audioBusy` 若终态回调丢失会锁住滑动。兜底是 `TtsService` 的 watchdog（`WATCHDOG_MARGIN_MS`）会强制释放，不会永久锁死。
- `cardDemoView` 复用同一个组件：音标示例卡 `cardTotal = 1`，两侧箭头自动隐去。

**5. 练习卡 Check → Next 不刷新**

- 根因：`common/Ui.ets` 的 `AppButton.label` 是普通字段。`@Component` 的普通字段只在首次构建取值，父组件 `qAnswered` 变化后按钮文字不会重算。
- 改法：`label` 加 `@Prop`。同文件的 `Chip.label` 本来就是 `@Prop`（之前日志误写成「保持普通字段」，已纠正）；普通字段的是 `Tag.label`，它是纯静态标签，不需要改写。
- 影响面：`AppButton` 全部调用点都受益；`@Prop` 会带来一次子树重建，按钮只有一层 `Button`，代价可忽略。

- 验证：422 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；`CardView` 无诊断。
- 真机待验：① 学习卡左右箭头是否只在有邻卡时显示；② 播音中滑动是否被拒且出 toast；③ 读完再滑是否顺畅；④ 填空/拼写/选择题点 Check 后按钮是否当场变 Next；⑤ 首页与桌面卡「将毕业」数值是否一致。
- 第 4 项（巩固链每轮一条）见下一节。

#### 批次 4 第 4 项：巩固链改每轮一条（完成，待真机）

根因：`state.consolidation` 是数组，但 `chainOf(userId)` 只取第一条；`startConsolidation` 命中不同轮次就**原地替换**。上一轮的第二条提醒（首次完成后 30 分钟）如果还没到点就开始下一轮，会被静默丢弃。

- `logic/Consolidation.ets`
  - 新增 `chainsOf`（按轮次降序）、`chainForRound`（按轮次精确取）、`chainRoundOf`、`chainActionable`（只看 waiting5/waiting30）。
  - `startConsolidation` 改为 **push**，仅在「同轮次 + 同一天」时复用；同轮次跨天重学才原地替换。
  - `pruneFinishedChains`：新轮开始时清掉该用户 `done` / `expired` 的链。计数走 `countedRounds`、完成消息已单独入消息中心，这两类链没有任何读者，不删就是纯泄漏。
  - 新增 kind 编解码：`consolidationKindOf(round)` / `isConsolidationKind` / `roundOfConsolidationKind`。
  - 解析器是手写逐字符数字校验，没用 `Number()`：ArkTS 的 `Number('')`、`Number(' 3')` 都会返 0 或跳过空格，会让脏 kind 被当成合法轮次。
- `data/store/LearningStore.ets`
  - `finalizeQuiz` 巩固分支改 `chainForQuiz(quiz)`：优先 `chainForRound(quiz.roundIndex)`，老快照没有轮次时退化到最近一条。
  - `startConsolidationQuiz(userId, round = -1)`；`newQuizSession` 的轮次参数从硬编码 `1` 改为 `chainRoundOf(chain)`——**这才是串轮的真正隐患**：之前不论哪一轮的巩固都记成第 1 轮，完成结算与提醒行永远对不上。
  - `canResumeConsolidation(userId, round = -1)`：传轮次时精判那一条，不传时任意一条可练即可。
- `data/store/MessageStore.ets`：`syncNotices` 改为遍历 `chainsOf`，每条到点的链写一行 `consolidation-<round>`；随后扫 `state.messages`，把已无对应链的 `consolidation-*` 行删掉，避免留下点不动的僵尸行。
- `view/MessagesView.ets`：`hasAction` / `openMessage` 改用 `isConsolidationKind`，并从 kind 反解轮次传给回调（`onStartConsolidation(round)`）。
- `pages/Index.ets` / `pages/IndexActions.ets` / `data/AppStore.ets`：链上新增可选 `round` 参数，`< 0` 表示「最近一条可练的链」。

两个已避开的坑：

- `isConsolidationKind` **不能只看前缀 `consolidation-`**：完成记录用的是 `consolidation-done`，误判成提醒会被僵尸行清理逻辑直接删掉，用户就看不到完成消息了。当时改成「单数 kind 或剩余部分全是数字」；后续双轴审查又发现单靠轮次不够，现为 `consolidation|<day>|<round>`，归属人另存消息表的 `user_id` 列（见下一节）。
- 多轮并存后的数组增长：按 Han 判定，每轮一条 → 上限就是当日轮次数（乘以每轮两次提醒也只是常数倍），**不设人工上限**；只裁 `done` / `expired`，它们没有任何读者。

- 验证：426 全绿（从 422 新增 4 条：`finished_chains_are_pruned_on_next_round`、`consolidation_kind_roundtrips`、`actionable_covers_both_waiting_stages_only`、`two_rounds_keep_two_independent_prompts`；`every_round_creates_its_own_chain` 改写为 `every_round_keeps_its_own_chain`）；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 一天连做 3 轮，消息里是否同时存在多条「第 N 轮」巩固提醒；② 点第 1 轮的提醒是否考的是第 1 轮的词；③ 完成后是否只删除那一轮的行、其它轮照留；④ 完成消息里的轮次是否与提醒一致。

#### 双轴代码审查修复（代码完成，待真机）

对 `1ed5a50...728017c` 跑了 Standards / Spec 双轴并行审查，按结论全量修复（Han 拍板「一起改」）。

**P0 — 必现缺陷与数据风险**

1. `MessagesView.kindLabel` 只认单数 `consolidation`，而提醒行写的是 `consolidation-<round>`，每条巩固提醒的徐标都掉到兵底「结果」。现在先试 `CONSOLIDATION_KIND` / `consolidation-done`，再走 `parseConsolidationKind` 拼出「巩固 · 第 N 轮」。
2. **链身份补上 day**。`nextRoundIndex` 每天从 1 重来，`chainForRound` 只按 `userId + roundIndex` 匹配，所以昨天第 N 轮那条未到点的 30 分钟提醒，会在今天第 N 轮开局时被原地替掉——批次 4 要消灭的现象只是从「同一天内」挪到了「跨天」。现在身份是 `userId + day + roundIndex`。
3. **提醒归属人进表**：`AppMessage` 新增 `userId`，消息表加 `user_id` 列（`DB_VERSION` 4 → 5，靠已有的 `addMissingColumns` 补列，不动业务数据）。`format` 去重与清理从「按 kind」改为「按 kind + userId」，`appendMessage` / `upsertNotice` / 新增的 `dropNotice` 全部按人分。
   - 起因：消息表原本没有 `user_id`，两个学习者同轮次的提醒共用一行；僵尸行清理又会按当前用户的 `liveKinds` 删行，把另一个学习者还在等的提醒删掉。
   - 同时把 `upsertNotice` 的 8 个位置参数换成 `NoticeSpec` 对象，删除路径不再写 `upsertNotice(kind, false, '', '', '', '', true, true)` 这种六个空串加两个裸 `true`。
   - kind 随之退回 `consolidation|<day>|<round>`：归属人已经是一列，不再编进字符串。旧版单数 kind 与旧版带用户的 kind 都解析不出来，会被当成无处可去的行回收。
   - 列表也按人分：`messagesIn24h` / `unreadMessageCount` / `markMessagesRead` 只碰「自己的 + `userId` 为空的」，否则进一次消息中心会把另一个学习者的未读一并标读，让他的首页提醒直接消失。旧版迁移过来的行 `user_id` 为空串，归入「与账号无关」一档，靠 24 小时 TTL 自然回收。

**P1 — 结构、重复与可观测性**

4. `Consolidation.stepOf(chain)` 收敛三处 `stage → 1/2` 判断（`finalizeQuiz`、`startConsolidationQuiz`）。
5. `chainForQuiz` 不再兜底「最近一条」：精确命中但已 `done/expired` 时返回 undefined（本轮已结算过，不能换一条链凑数）；老快照没有轮次时，只在同一天恰好唯一一条可练的链时才认。日期取 `dayKeyOf(quiz.startedAt)`，跨零点完成不会算到今天的链上。
6. 设置项上下限收敛到 `logic/Scheduler`：`WORDS_PER_SESSION_MIN/MAX` 等一组常量，`dailySettings` 的 clamp 与设置页的加减按钮共用；抽查比例改用 `SPOT_RATIO_MIN/MAX/STEP`（`SettingsView` 原来写死的 `5 / 60 / 5` 已删）。
7. `SystemSettings.tryOpen` 的 `catch` 不再空吞：`hilog.warn` 记下是哪个 intent 失败。没走 `reportError`——那条会落到消息中心生成一条可点的 error 行，点它又回到通知设置，是个死循环。
8. 去重：`CardView` 的左右可滑判定抽成 `allows(forward)`；`PracticeView` 填词/拼写两段重复的 Check/Next 按钮抽成 `@Builder answerButton(canCheck, onCheck)`；`Ui.ets` 删掉 `applyTheme` 里两处与静态默认值完全相同的 `spreadTrack` 赋值。
9. 删死代码：`Scheduler.waitingFullDayCount`、`Graduation.SPOT_RATIO`（已被可调比例取代）、`Consolidation.chainOf / consolidationRoundKey / shouldCountRound / countConsolidationRound`（均只剩测试可达），以及它们的单测。
10. `Consolidation.ets` 里那条描述旧计数键格式的注释已随函数一起删除；`AppMessage.kind` 的取值清单补上巩固提醒格式。

**审查提出但我判定不改的两条**

- 「`canResumeSnapshot` 改日历天属于越界」：不成立。这是上一批按 Han「学习清单当天有效、第二天重置」的明确要求改的，日志里也写了原因（旧逻辑下昨晚 20:00 的清单今天 19:00 还能续）。副作用是 quiz / practice 快照跟着一起当天有效，属于同一语义（都是「一轮的内容快照」）。
- 「`CardView` 不是唯一可滑的卡，`StudyView` 才该加箭头」：不成立。`StudyView` 的滑动是**单向前进**（`advance()`），没有上一张可指，左右箭头无意义；它的「下一步」按钮与滑动早已带 `audioBusy` 守卫。可左右翻页的只有 `CardView`。

- 单测：426 全绿（新增 `cross_day_rounds_do_not_collide`；`consolidation_kind_roundtrips` 改为断言 `userId|day|round` 三段往返、跨用户不同 kind；`actionable_…` 补 `stepOf` 断言；删掉 `consolidation_round_counts_once…`）。
- 验证：`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 巩固提醒的徐标是否显示「巩固 · 第 N 轮」而不是「结果」；② 切到另一个学习者再切回，第一个学习者的提醒是否还在；③ 跨天后再学一轮，昨天的提醒是否还在。

#### 短时巩固未完成时消息条常滚（代码完成，待真机）

需求（Han）：「短时复习的提醒消息如果没有完成，就在消息框滚动提醒用户。」

- 现状：首页顶部消息条（`TodayView`）只滚**未读**消息，且 1 分钟后无条件停滚。于是①打开过消息中心（标为已读）就再也不滚；②停滚后即使提醒还在也只剩静态文字。两个都不符合「没完成就一直提醒」。
- 数据侧：`MessageStore.pendingConsolidationTexts()` ——只看链是否到点且未完成（`promptStateOf`），**不看已读状态**；标题与正文抽成 `consolidationPromptTitle` / `consolidationPromptBody`，与 `syncNotices` 写消息时共用同一份文案，不让两处跑偏。
- 视图侧 `TodayView`：
  - `feedItems(includeUnread)` 改成显式参数：常驻项（未完成的巩固）总是入列，未读消息只在 `tickerVisible` 时入列，备份提醒照旧常驻。
  - 停滚条件从「1 分钟到了」改成「1 分钟到了且没有未完成的巩固」。未读消息仍然 1 分钟收尾，这是原设计；巩固提醒会一直转，直到做完。
  - `onRevisionChanged` 改为「条目数变了就重开一轮」，既处理新增也处理完成后的让位。
- 一个已避开的自锁：`feedItems` 原本用 `tickerVisible` 做内部条件，而 `startTicker` 要先用它算长度再置可见——改成显式参数后没这个环。
- 边界：备份提醒**不**享受常滚（它会一直待着，常滚没有意义，也会改变既有的 1 分钟行为）；只有「第 N 轮 · 该做短时巩固了」这类未完成的才会。

- 验证：427 全绿（新增 `keeps_one_notice_per_kind_and_user`，验证同 kind 跨用户各存一行、`dropNotice` 只删指定用户）；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 做到一半放着不管，切到其它页再回首页，消息条是否还在转且内容是巩固提醒；② 进消息中心看一眼（标为已读）再回首页，是否仍然在转；③ 把这一步做完，是否立刻停下并让位。

#### 消息按人分：个人消息不跨用户（代码完成，待真机）

需求（Han）：「不同用户，消息信息完全相同；除系统信息外，其它信息应该和个人关联，不能通用。」

- 根因一：v4 之前的消息行没有归属人，迁移后 `user_id` 为空串；而可见性规则把空串当「与账号无关」放行，于是升级后每个学习者看到的都是同一份混合清单。
  - 改法：`DB_VERSION` 4 → 5 的迁移里，**只在确实刚补上 `user_id` 列时**清空 `message` 表。消息本身只保留 24 小时，猜归属比清空更危险。用「补列前是否已有 `user_id`」做闸门，避免以后每次启动误删新消息。
- 根因二：`reportError`（数据库/音频/提醒服务异常）原来记到「当时在用的那个学习者」名下，于是同一个全局故障只让一个人看到。
  - 改法：`logMessage(kind, title, body, shared = false)`；`reportError` 全部传 `shared = true` → `user_id` 写空串。
  - 定型后的规则很平：**`user_id` 为空 = 系统信息（所有人可见），非空 = 个人消息（只有本人可见）**。不靠 kind 判断，所以「用户操作失败」这类 error 仍然是个人消息。
- 已有行为（上一批已完成，此处一并说明）：`messagesIn24h` / `unreadMessageCount` / `markMessagesRead` 都按当前学习者过滤，避免进一次消息中心把别人的未读一并标读。

- 验证：427 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① A 学一轮、B 学一轮，各切回去看消息列表是否只剩自己的（加固提醒/复习提醒/进度）；② 升级安装后旧消息是否干净清空，而不是两人看到同一份；③ 人为触发一次系统异常（如断网播放音频），两个学习者是否都能看到且标记为系统信息。

#### 用户页加备份快捷入口（代码完成，待真机）

需求（Han）：「在个人用户页面添加一个跳转到备份的快捷方式。」

- 备份没有独立页面，它就是设置 › 数据与工具 里的两个按钮。所以这个「快捷方式」做成**直达分区**：用户页新增「数据与备份 ›」一行，点了进设置并直接展开 `data` 分区。
- `view/UserView.ets`：新行跟在「收藏夹 / 词库」下面，风格一致。右侧不写「已备份/未备份」而写**日期**（未备份时写「未备份」）——多久没备份才是要看的信息。
- `pages/Index.ets`：`onOpenBackup: () => this.openSettings('data')`，复用已有落点机制。
- 顺带修了一个会让这个快捷方式白指的问题：开了家长密码时，`openSettings` 把 `settingsSection` 清空、`PinView.onSuccess` 又清一次，于是解锁后落在设置首页而不是目标分区。现在分区意图保留到解锁之后。
  - 安全性未变：`ROUTE_PIN` 的返回规则不读 `sectionOpen`，在解锁页上没有任何分区能被绕过。
- 没加 `backRoute` 参数：`SettingsView.onBack` 是硬编码回主界面，从用户页进去也回不到用户页。加一个只有一处用的参数会让人误以为会原路返回，不如保持与其它入口一致。

- 验证：427 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 用户页是否有「数据与备份」行且右侧显示上次备份日期；② 点了是否直接落在「数据与工具」而不是设置首页；③ 开了家长密码时解锁后是否仍落在该分区。

#### 密码门禁：总开关 + 三态判定（代码完成，待真机）

需求（Han）：① 家长密码区加一个设置，打开后不用输密码；② 所有要密码的地方，不需要密码时弹操作确认框（确认/取消）；③ 有密码时，除了本来就带确认按钮的地方，其余弹一个带消息的密码框（确认/取消）。

-**三态判定收在一处**：新增 `logic/PinGate.ets` 的 `gateMode(scopeEnabled, masterDisabled)`：
  - 总开关开 → `GATE_NONE`，直接放行（连确认都不弹）；
  - 单项开 → `GATE_PIN`，要密码；
  - 单项关 → `GATE_CONFIRM`，弹一次操作确认。
- **新增设置项** `Settings.pinDisabled`（默认 false），“家长密码”区顶部一个开关「关闭密码保护 / Turn off PIN protection」，副标题写明「打开后程序里所有操作都不再询问密码」。它优先于下面三个单项。
  - 总开关打开时，下面三项显示的是**生效值**：全部置为「不需要」（`active = !this.pinDisabled && this.pinScopeValue(kind)`），存档值不动，关掉总开关后各自原来的设置原样回来。三项同时置淡且**不响应点击**：逐项设置这时已无意义，允许改只会让界面自相矛盾。提示文案也随之切换成「密码保护已关闭，上面三项不再生效」。
  - **踩的第二个坑（Han 报「总开关改时三项没刷新、重新进来还是不能调」）**：原来把 `pinDisabled` 与各 scope 的值作为**参数**传给 `@Builder pinScopeRow(label, kind, value, disabled)`。@Builder 的按值参数不参与状态订阅，参数变了子树不重渲染，所以三项永远停在首次构建时的样子（截图里总开关开着、「删除词库」却还显示「需要」），也永远是禁用态。现改为 builder 内直接读 `this.pinDisabled` / `this.pinScopeValue(kind)`。
    - 同文件 `stepper()` 早就有同样的注释与写法，本次只是对齐它。
    - 其余 `@Builder`（`menuRow` / `actionRow` / `demoRow` / `packRow` / `reminderTimeButton`）传的都是常量或 i18n 字符串，而语言切换会整页重建（`pageGen`），所以没有同类问题。
  - 没用「需要/不需要」两个 chip 做总开关——对总开关来说 Toggle 才是对的控件。
- **统一弹窗** `view/GateDialog.ets`：`needPin` 决定是不是带密码输入框；确认/取消两个按钮。每次打开都新建 `CustomDialogController`（用普通字段的话上一次的 message 会留下，与 `AppButton.label` 同一类坑）。
  - 已踩的坑（Han 报「关闭密码验证后，进入设置失效」）：一开始把构造封在模块级函数 `createGateDialog()` 里，`new CustomDialogController` 拿不到 `this`、也就拿不到 UI context，弹窗**静默不出来**，表现就是点「设置」没任何反应。全项目原有的六处 `new CustomDialogController` 全在组件方法里，只有这是例外。现已改回两个组件各自在方法内 new，`GateDialog` 结构本身仍共用。
- **三处入口接入**：
  - 打开设置（`Index.openSettings`）：总开关 → 直进；要密码 → 仍走 `PinView` 整页（它本来就有确认按钮，符合需求③的例外）；不要密码 → 确认框。
  - 删除词库 / 重置进度（`SettingsView.gateDeleteLibrary` / `gateReset`）：把原先内联展开的 `pinGate` 块换成同一个弹窗。
- **删掉的**：`PinView` 之外的旧内联门禁（`pinGateAction/Text/Error` 三个 state + `pinGate()` builder + 三处渲染点），以及被三态取代的 `Routes.settingsEntryRoute` 与其单测。

带来的行为变化（已告知 Han）：

- 「打开设置」在单项选「不需要」时，每次进设置会多一次确认框。这是需求②的字面结果，不是意外——防止小孩直接进后台。觉得太繁就只把总开关打开。
- `reset-all` 本来就有「输入 DELETE」的双重确认，现在密码关掉时再叠一层确认框。

- 单测：429 全绿（新增 `PinGate.test.ets` 3 条：总开关优先、单项开要密码、单项关退成确认；`SettingsCopy` 补 `pinDisabled`；删掉 `settingsEntryRoute` 的那条）。
- 验证：`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 总开关打开后，进设置/删词库/重置进度是否都不再弹任何窗；② 单项关掉、总开关关着时，是否弹确认框且取消真的不执行；③ 单项开着时，三个入口是否都是带消息的密码框，输错是否提示、取消是否不执行。

#### 短时巩固升级为系统通知（代码完成，待真机）

需求（Han）：「把短时复习的消息升级成操作系统的 APP 消息，在手机锁屏时，也可以给出提醒。」

之前的问题：短时巩固只有两种存在形式——消息中心里的一行、首页消息条里的轮播。两种都要先打开应用才看得到，学完就退出的人永远收不到。

- `service/ReminderService.ets`：新增 `scheduleOnce(ctx, title, content, at)`，用 `ReminderRequestCalendar`（绝对时间）发**一次性**提醒，`tapDismissed: true`，不指定 `notificationId`（让系统分配，避免多轮互相覆盖）。
  - 比当前时间近于 60 秒就不发：发布那一刻可能已过点，这种情况下应用内消息已经足够。
  - 通知权限没开时静默返回 0，**不再上报**——每日提醒已经承担那次 permission 上报，这里只是机会性补一条，重复报错只会刷屏。
  - 原来的 `cancel()` 从 private 改为 public。
- `model/Models.ets`：`ConsolidationChain` 新增 `firstReminderId` / `secondReminderId`（可选）。链本来就以 JSON 存在 meta 里，不需要改表结构。
- `logic/Consolidation.ets`：把提醒标题与正文抽成 `consolidationTitle(round, step, zh)` / `consolidationBody(zh)` / `promptTitleOf(chain, now, zh)`，消息中心与系统通知共用一份文案。
- `data/store/LearningStore.ets`：四个时序点
  - 新链创建（一轮练习结算）→ 排第一条（`roundEndAt + 5 分钟`）
  - 第一次完 → 取消第一条，排第二条（`now + 30 分钟`）
  - 第二次完 → 取消第二条
  - 点「开始巩固」→ 取消当前这一步的通知（人已经在做了，锁屏上再弹是噪音）
  - 链被裁掉（`startConsolidation` 会 prune `done`/`expired`）→ 结算前后比对 id，把孤立通知取消
- `data/store/StoreHost.ets` + `data/AppStore.ets`：窄接口加 `scheduleReminder` / `cancelReminder`，卡片示例模式下直接返回/忽略，不碰系统状态。

风险与边界（如实记）：

- 锁屏能不能看到，最终由系统对 `SERVICE_INFORMATION` 这个提醒槽位的用户设置决定，应用无法强制。这里与每日提醒保持一致，没有另造一个槽位。
- 系统对单应用的并发提醒数量有上限（具体值未在本机文档核实，置信度中）。当前每条链最多两条，完成即取消，正常不会累积；若长期不完成，最多等于未完成轮次 × 2。
- 设备重启或用户在系统里清掉提醒后，未触发的通知会丢。应用下次启动不会补排（补排需要把每条链的触发时间也持久化并做重算），这是本次未做的。

- 验证：429 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 完成一轮后立即锁屏退出应用，5 分钟时是否收到系统通知，点开是否回到应用；② 做完第一次后再等到 30 分钟，第二条是否到来；③ 在通知到达前点「开始巩固」，该条通知是否被取消；④ 做完两步后通知栏是否干净；⑤ 通知权限关闭时不发但也不重复报错。

#### @Builder 按值参数导致按钮/数值不刷新（已修，待真机）

现象（Han）：练习题的拼写题 Check 按钮始终不能点。

- 根因：上一轮把填词与拼写的按钮去重成 `@Builder answerButton(canCheck, onCheck)`，`canCheck` 由 `this.typed` / `this.assembledWord()` 算出来当参数传。@Builder 的**按值参数不参与状态订阅**，参数变了子树不重渲染，`isEnabled` 永远停在首次构建时的 `false`。
- 同源问题（本次一并修）：
  - `TodayView.metric(value, label, color, onTap)`：首页三个指标（未毕业/将毕业/待抽查）的数字一直是旧值。改为 `metric(kind)`，值、颜色、点击去向都在 builder 内读状态。
  - `CardConfigView.option(title, body, selected)`：“已选择”标签与描边不会跟着切换走。改为 `option(userId, title, body)`，选中态在 builder 内判定。
- 已排查确认无同类问题的：`RecordsView.tabChip/modeChip`、`SettingsView.typeRow/stepper/pinScopeRow`（均在 builder 内读 `this.`），以及所有 `ForEach` 条目型 builder（`poolRow` / `simpleRow` / `exampleRow` / `hitRow`）和只接收常量的 `menuRow` / `actionRow` / `demoRow` / `packRow` / `reminderTimeButton`。
- 判据（写下来给以后看）：**builder 的参数只能是常量或标识符**；任何从 `@State` 算出来的值（能不能点、选中没选中、数字多少）必须在 builder 内部读 `this.`，否则不会更新。同文件 `stepper()` 早就有这条注释。

- 验证：429 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 拼写题输一个字母，Check 是否立刻可点；② 填词题同理；③ 作答后按钮是否变 Next、放音中是否置灰；④ 首页三个指标做完一轮后是否跟着变；⑤ 卡片配置切换用户后“已选择”是否跟着走。

#### 卡片示例从「数据与工具」独立成「卡片」分区（代码完成，待真机）

需求（Han）：① 「数据与工具」里的卡片单独成为一个项，放到设置下面，叫「卡片」；② 里面原来叫「卡片」的分类改名为「其它卡片」。

- `view/SettingsView.ets`：
  - 设置一级页新增 `menuRow('Cards', '卡片')`，摘要写「学习卡、练习卡与其它卡片」，分区 key 为 `cards`。
  - 三个卡片示例分组（学习卡 / 练习卡 / 其它卡片）的可见性从 `shown('data')` 改为 `shown('cards')`。
  - 第三组标题 `Cards / 卡片` → `Other cards / 其它卡片`，与新分区名区分开，否则一级页会出现两个「卡片」。
  - 「数据与工具」的摘要去掉「卡片示例」：「备份、重置与词条管理」。
  - `sectionTitle()` 补 `cards` 分支，二级页标题显示「卡片」。
- 分区 key 与其它五个（`users` / `study` / `general` / `lookup` / `data` / `pin`）不冲突；返回逻辑是按 `section` 长度通用处理的，不用另改。

- 验证：429 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 设置一级页是否有「卡片」项，且「数据与工具」摘要不再提卡片；② 点进去是否三组都在、标题为学习卡/练习卡/其它卡片；③ 数据与工具里是否不再有卡片示例。

#### P1 收尾：错误消息点击去向与常量顺序（代码完成，待真机）

- **错误消息点击去向错了**（双轴审查 Standards 项）：原来 `MessagesView` 对所有 `kind === 'error'` 的行都把点击路由到系统通知设置。数据库保存失败、音频异常点一下也打开通知设置，毫无意义。
  - 改法：通知相关失败单独用 `error-notify`（`MessageStore.reportError` 的 `scope === 'reminder'` 分支），只有它可点并跳通知设置；普通 `error` 保留为纯告知，不可点。
  - 连带：`MessageCenter.appendMessage` 的去重从 `kind === 'error'` 改为 `kind.indexOf('error') === 0`，两种错误都按内容去重。
  - `kindLabel` / `kindColor` / `kindBg` 同样改成前缀判定，徐标仍显示「错误」。
- **`TodayPool.ets` 常量顺序**：`TYPE_WEIGHT` / `DAY_WEIGHT` / `NEARING_PROGRESS` 原来声明在 `wordProgress` 之后，已提到使用前。

- **备份提醒改为全局一条**（Han 决定：备份是整 APP 的，不分账户）：`syncNotices` 里 `backup` 这条的 `userId` 从当前学习者改为空串，两个学习者共用一行，读一次就算都看过。`review` / 巩固仍按人分。
- **短时巩固主动申请通知权限**：之前权限未开时 `scheduleOnce` 直接返回 0，而短时巩固没有单独的「开启提醒」开关，用户不会自己去系统设置里找——等于功能默默失效。现在权限未开时主动调一次 `requestNotificationPermission()`（`ReminderContext` 新增该能力），且每次启动只试一次（系统本来也只弹有限次）。
- **`CardView` 箭头缩窄**：26vp → 22vp、内边距 7 → 6，与卡片左右 20vp 内边距的重叠从 ~8vp 降到 ~4vp。

- 单测：430 全绿（新增 `dedupes_both_error_kinds_by_content`）。
- 验证：`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 关掉通知权限触发一次提醒发布失败，该条消息可点且跳通知设置；② 人为制造一个数据库/音频错误，该条不可点。
- 通知链真机待验（Han 明确要求「每日提醒和短时复习提醒都需要接通系统通知并验证」）：
  - 每日提醒：开启时弹授权框 → 授权后到点是否收到；拒权后是否只留一条可点的 `error-notify`；改时间是否替换旧提醒。
  - 短时复习：完成一轮后锁屏退出，5 分钟 / 首次完成后再 30 分钟是否各收到一条；通知权限未开时是否主动弹授权框；点通知是否回到应用；做完成后通知栏是否干净。

#### 设置新增「关于」与消息测试（代码完成，待真机）

需求（Han）：设置里加一个菜单叫「关于」，写点软件功能介绍；下面再加一个消息测试，点一下等 3 秒发一条测试通知，看系统会不会显示。

- `view/SettingsView.ets`：设置一级页新增 `menuRow('About', '关于')`（排在家长密码之后），`sectionTitle()` 补 `about` 分支。分区内容两块：
  - 功能简介：一句定位（「反复取回」而不是「看过」）+ 六条要点（卡片、毕业机制、练习与抽查、短时巩固、多学习者、本地数据与备份）。每条用 `aboutLine()`，参数只是常量字符串，不涉及状态。
  - 消息测试：说明文案 + 「发送测试通知」按钮。点了走 `store.scheduleTestNotification()`，根据结果给 toast：已排入 / 没有发出（提示去系统设置开通知）。
- `data/AppStore.ets`：新增 `scheduleTestNotification()`。它是**用户主动点击**，所以每次都先查权限、没开就调 `requestNotificationPermission()`，不靠「每次启动只试一次」那个限制；成功则用 `ReminderService.scheduleOnce(..., now + 3000, 0)` 排一条 3 秒后的一次性通知。
- `service/ReminderService.ets`：`scheduleOnce` 增加可选参数 `minLeadMs`（默认 `MIN_LEAD_MS` = 60 秒）。生产路径维持「太近的不发」，测试路径传 0 —— 否则 3 秒会被提前量挡住，永远测不出来。

- 验证：430 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 设置里是否有「关于」，内容是否完整；② 点「发送测试通知」是否弹授权框（首次），3 秒后是否收到；③ 锁屏状态下是否也能看到；④ 权限被拒时 toast 是否提示去系统设置。

#### 界面上所有 Memorize 改为 Words（代码完成，待真机）

需求（Han）：系统中所有叫 Memorize 的地方改成 Words。

- 已改（用户可见）：
  - 三处硬编码的启动/引导/主界面标题 `Text('Memorize')` → `Text('Words')`。
  - 通知权限相关的两条 toast（Index 与设置页消息测试）。
  - 导入备份时「这不是 Memorize 的备份文件」。
  - 关于页的第一句。
  - 导出默认文件名：`memorize-backup.json` → `words-backup.json`，`memorize-dictionary.csv` → `words-dictionary.csv`。
- 一并改的内部标识（不可见，但保持命名一致）：hilog TAG（`MemorizeTts` / `MemorizePhonemeAudio` / `MemorizeSystemSettings`）、TTS 的 `requestId`。
- `scripts/check-i18n.ps1` 的 `$allowed` 列表把 `Memorize` 换成 `Words`（品牌名两种语言相同，否则被当成硬编码英文报警）。
- **故意没改**（改了会丢数据或无法覆盖安装）：
  - `bundleName: com.chenhan.Memorize`（`AppScope/app.json5`）与 `SystemSettings.APP_BUNDLE`：包名是应用身份，一改就是另一个应用，旧数据全丢、无法覆盖升级。
  - `memorize.db` / `memorize-state.json`：数据库与降级存档文件名，重命名等于把现有数据判死刑。
  - 桌面卡片深链参数 `memorize_route` / `memorize_word`：卡片与 Ability 共同约定的内部协议，要改得四处同步，与用户感知无关。
  - `memorizeDark` 这类 AppStorage 键。
- 应用名本身已经是 Words：`app_name` 与 `WordsAbility_label` 都是 `Words`，桌面图标不需要动。

- 验证：430 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 启动页/引导页/主界面顶栏是否显示 Words；② 导出备份弹窗的默认文件名是否为 words-backup.json；③ 通知权限提示文案。

#### 品牌名定案：统一用 Memorize（已回滚上一轮改名）

Han 先要求全改 Words，随即改为「不改，统一用 Memorize」。结果：

- 上一轮改成 Words 的地方全部回滚：三处界面标题、通知权限 toast（Index 与消息测试）、导入备份提示、关于页首句。
- 导出默认文件名回滚为 `memorize-backup.json` / `memorize-dictionary.csv`。
- 内部标识回滚：hilog TAG、TTS `requestId`、`scripts/check-i18n.ps1` 的 `$allowed` 白名单。
- **应用名从 Words 改为 Memorize**：`AppScope/.../string.json` 的 `app_name` 与 `Words/.../string.json` 的 `WordsAbility_label`。桌面图标名与系统里显示的应用名以前叫 Words，与代码里的品牌名不一致，这次拉齐。
- 没动的两处非品牌用法：`DictionaryView` 的 `t('Words','单词')` 与 `LibraryManageView` 的 Hide/Words 切换，它们是「单词」的词义，不是品牌。
- 按用户说明保持不变的：`bundleName`、`memorize.db` / `memorize-state.json`、`memorize_route` / `memorize_word` 深链参数。现在它们与品牌名一致，不再有改名冲动。

- 验证：430 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 真机待验：① 桌面图标下方名称是否为 Memorize（需重装才刷新，参见下方风险）；② 启动页/引导页/主界面顶栏；③ 导出备份默认文件名。
- 风险如实记：`app_name` 改变后，部分 ROM 的桌面图标名需要重新安装或重启启动器才会刷新；应用身份（bundleName）没变，数据与升级安装不受影响。

#### 系统通知发不出去：先暴露原因，并给巩固通知加配额上限（代码完成，待真机）

现象（Han）：系统里已允许通知（允许通知、锁屏/横幅/角标、服务提醒均开），但消息测试仍提示「没有发出」。

排查依据（来自 SDK 声明 `@ohos.reminderAgentManager.d.ts`）：`publishReminder` 会抛 `201 Permission denied` / `401 invalid parameter` / **`1700001 Notification is not enabled`** / **`1700002 The number of reminders exceeds the limit`**。

- 原来失败被吞成一个 `false`，没法定位。现改：
  - `ReminderService.probe()`：依次试 `ReminderRequestCalendar` 与 `ReminderRequestTimer`（两者的限制条件不同），并把当前 `getValidReminders()` 的数量一并报出来。设置页把诊断原文直接摆到 toast 里（`没有发出：…`）。
  - `ReminderService` 拆出 `publishCalendar` / `publishTimer` / `publish`，`PublishOutcome { id, error }` 把错误码带上来。
- **同时修了一个会必然撞上 `1700002` 的设计缺陷**：短时巩固每轮最多排 2 条系统通知，链不完成就一直挂着；每天 10 轮、连着两三天不处理，就能把单应用配额耗尽，之后**所有**提醒（包括每日提醒和消息测试）全部静默失败。现在 `LearningStore.trimChainReminders()` 只给最近的 6 条留位（`MAX_CHAIN_REMINDERS`），超出时从最老的轮次开始取消。降级是优雅的：应用内消息与首页消息条不受影响。
- 另记一个自己踩的编译错：`MAX_CHAIN_REMINDERS` 一开始插在 import 之间，触发 `arkts-no-misplaced-imports`，已移到全部 import 之后。

- 验证：430 全绿；`check-i18n` 通过；`assembleHap` BUILD SUCCESSFUL；全项目无诊断。
- 待 Han 回传：重新安装后再点一次「发送测试通知」，把 toast 里的诊断原文发回来（形如 `calendar 1700002; timer 1700002; valid 30`），据此定下一步。

## 遗留待办

（D13.3 已完成，无 AppStore 拆分遗留。）
2. **D14 手工回归与性能实测**：见上节 7 条清单，仍需真机执行（2026-11-25 已有可用设备，音频与路由两轮已验；冷启动、词典搜索、答题写盘等性能项尚未实测）。
3. **单测执行方式**：`hvigorw ... test` 即使有用例失败也返回 BUILD SUCCESSFUL，后续以 `test_result.txt` 的 `Tests run` 行为准。
4. **测试补充建议**：可补“新词满额不混入旧词”反例（当前只有“名额不足用旧词补足”的用例）。
5. **既有遗留**（来自 D9/D10/D12/D6 的评审建议）：24 小时消息去重保留最早一条的时间戳；旧库不会主动删除已移除的冗余索引。
6. **D1.4 回调线程**（已关闭，2026-11-25）：真机清单第 11 项通过，TTS 终态回调在主线程可正常写 `AppStorage`，无需改成 `runScopedTask`。
