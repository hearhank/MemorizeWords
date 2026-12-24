# 实现参考（以代码为准）

> 本文从代码反推，记录**当前实现**，不描述意图。口径与 `Words/src/main/ets` 一致。
> 与旧文档冲突时以本文与代码为准；算法决策背景见 `docs/adr/`（尤其 [0010](../adr/0010-score-based-graduation.md)）。

## 1. 分层与依赖

```
wordsability/WordsAbility            UIAbility：建窗 + 深链
  └─ pages/Index.ets                 单入口，路由字符串状态机（NavState）+ 动作分发（IndexActions）
       └─ data/AppStore.ets          单例门面，实现 StoreHost
            ├─ data/store/*.ets      9 个域 Store：单域写入 + 落盘
            │    ├─ logic/*          纯函数逻辑，读写 AppState
            │    └─ data/AppDatabase RDB 行级增量同步
            └─ logic/*, data/*（表结构、行映射、随包数据）
```

依赖严格单向：`ability → pages → data(store) → logic → model`。`logic/` 只 import `model/` 与 `data/PhonemeData`、`data/IpaUsReview` 这类纯数据表，不 import `data/store`。

## 2. 模块职责

### 2.1 `logic/`（36 个文件，按职责分组）

| 主题 | 文件 | 关键导出 |
|---|---|---|
| 评分与结算 | `Score` | `WORD_QUIZ_TYPES`、`UNAVAILABLE_TYPE`、`nextGraduationScore`、`settleDay`、`recordRoundOutcome`、`balancedTypes`、`dayTypeCounts` |
| 毕业与抽查 | `Graduation` | `syncGraduation`、`spotCandidates`、`settleAndGraduate`、`downgradeToNewWord` |
| 抽卡与学习池 | `RoundPlanner` | `ensureDailyPool`、`buildRound`、`buildRoundPlan`、`learningPoolSize`、`markRoundWords`、`ensureRoundRows` |
| 首页与记录统计 | `TodayPool` | `poolEntries`、`statusCountsOf`、`pendingProgressSpread`、`realProgressOf`、`weakWordKeys` |
| 排程与出题 | `Scheduler` | `findEntry`、`getDayState`、`dailySettings`、`buildWordQuestion`、`buildWordQuestionOfType`、`buildSoundQuestion`、`claimRoundCount`、`newWordCandidates` |
| 练习队列 | `QuizQueue` | `awaitsRetry`、`requeueAfterWrong`、`spaceShadowQuestions` |
| 巩固链 | `Consolidation` | `startConsolidation`、`chainForRound`、`promptStateOf`、`completeFirst/Second` |
| 音标 | `PhonemePlan`、`PhonemeIndex`、`PhonemeSplit`、`PhonemeAlign` | `ensureDailyPhonemes`、`applyPhonemeResult`、`wordsForSymbol`、`exampleMatchesUs/Uk`、`phonemesForWord`、`wordPieces` |
| 跟读评分 | `Score`、`ShadowScore` | `shadowRatio/shadowDelta/shadowCorrect`、`parseWavPcm`、`analyzeShadow`、`expectedSpeechMs` |
| 词典 | `DictionaryIndex`、`DictionaryMerge`、`DictionaryCsv`、`DictionaryCleanup`、`DictionaryLookup`、`WordForms`、`WordSearch`、`SpecQueue` | `dictionaryIndexFor`、`mergeDictionaryEntries`、`toCsv/parseCsv`、`cleanupReason`、`parseYoudaoJson`、`resolveBaseForm`、`localSearch`、`queueWord/unqueueWord/queueDesc` |
| 统计与记录 | `Records`、`ErrorStats`、`CardData` | `weekRounds`、`buildMixedQuiz`、`applyToItemState`、`buildCardSnapshotFor` |
| 会话与路由 | `SessionResume`、`NavState`、`Routes`、`CardStack` | `parse*Snapshot`、`canResumeSnapshot`、`resolveBack`、`ROUTE_*` |
| 其他 | `Pins`、`PinGate`、`SpecMark`、`StateNormalize`、`LibraryPacks`、`ImportName`、`VoiceOrder`、`CardDemo` | `pinId`、`gateMode`、`frozenKeys`、`normalizeState`、`packFileName`、`sortVoices` |

### 2.2 `data/`

| 文件 | 职责 |
|---|---|
| `AppStore` | 单例门面：初始化、`persist`、脏标记、视图查询、设置/用户转发 |
| `store/LearningStore` | 学习/练习状态机、快照恢复、计分与结算、巩固链落地 |
| `store/LibraryStore` | 词库/单元 CRUD、内置词库包加载、文本导入 |
| `store/DictionaryStore` | 随包词典合并、词条增删改、CSV 导入导出 |
| `store/BackupStore` / `UserStore` / `MessageStore` / `CardStore` / `PersistenceStore` | 备份、用户、消息与通知、桌面卡片、落盘 |
| `AppDatabase` / `RowShape` / `TableDdl` / `DirtyFlags` / `StateFiles` | 19 张表的 DDL、行映射、脏域、JSON 降级存档 |
| `PhonemeData` | 音标定义（符号/美式写法/例词/配色/音频映射）；内部分组按 julebu 48 表排 10 组，同时保留美式 ɚ 与英式 ɒ，按设置口音只展示对应 48 个音位（ɚ/ɒ 互不展示且各自独立卡片/进度/录音）；音标标签页与整表卡片流按当前口音过滤，其它页面跨口音出现 ɚ/ɒ 时仍显示自身符号并标 `US/UK`，例词按所属口音严格筛选（只取真含该音标的词，ɚ 在英式下也查美式例词）；美式字段裸 ɔ 按 ɔː 归一识别（draw /drɔ/ 正常显示，不再误判为不可用/待规范）；IPA 分词前按分号截断多读音 |
| `PhonemeTipData` / `PhonemeTipImages` | 由 `scripts/fetch-phoneme-tips.py` 生成的 ipachart.app 发音技巧表与口腔示意图映射；仅音标卡问号弹层通过 `phonemeCardTip` / `phonemeTipImage` 使用，未收录的 `tr/dr/ts/dz` 回退 `PHONEME_TIPS`，ɚ 有文案无图 |
| `AudioState` / `AudioFocus` | 全局音频持有者计数；有短音播放（TTS、音标/词音录音、跟读回放）时以 `CONCURRENCY_MIX_WITH_OTHERS` 激活 `AudioSessionManager`，全部结束后释放，不抢占后台音乐/听书焦点；AVPlayer 首次起播前显式设 `SHARE_MODE` |
| `PhonicsWords` / `Phonics` / `PhonicsScore` | 自然拼读 Dolch 220 词表与 C/V 结构筛选；独立 `phonicsScores` 进度（-100~100，不参与毕业/今日池）；开始练习取当前筛选下未满 100 的词，学习卡（`StudyView`）后进入听音选词/听音拼词练习，按设置里对应题型分值加减 |
| `DictRow` / `SeedData` / `WordAudioFiles` / `MessageCenter` | 词典行签名、兜底词库、单词录音清单、消息纯函数 |

### 2.3 `view/`（35 个）

只读 `store.state` + 调 `AppStore` API。主要入口：`TodayView`（首页三档/四档/真实进度圆环/轮次）、`StudyView`（学习卡）、`PracticeView`（练习卡）、`RecordsView`（学习列表/收藏）、`ReportView`（学习报告）、`DictionaryView`（词条规范）、`CalibrateView`（词典校准流水线，内测功能）、`SettingsView`（设置全集）、`SoundsView`/`SoundPracticeView`（音标）。

音标展示统一走 `IpaLine`：同一口音字段里用分号并列多个读音时，注脚显示 `US 1/2`，点击注脚循环切换，折叠与打散两种形态都生效。`CalibrateView` 的已校准/已跳过列表每页 20 条，进入列表不自动发音、不发起在线查询，左滑「重新校准」由 `@Builder` 提供。

DevEco 预览约定：仅纯展示组件标注 `@Preview`（`ScoreRing`、`WordKindTag`、`IpaLine`、`WordLine`、`PrivacyPolicyContent`），`view/PreviewSamples.ets` 提供假数据预览包装；依赖 `AppStore`、SQLite、音频/通知 Kit 的页面不加 `@Preview`，避免 Previewer 无 AbilityContext 时白屏或报错。

学习卡与词卡的「编辑此词条」由设置 `editEntrySearch` 决定：默认关闭时只把词排进 `state.specQueue`（meta 键 `spec_queue`），由「词条规范」页按加入时间倒序展示并标「手动待处理」，保存即出队；已在队列里的词链接置灰，再点一次刷新时间上浮到最前；打开时维持原来的 PIN 门 + 在线搜索弹窗。

启动时还会把构建期机翻清单 `rawfile/meaning_review.json` 并入同一个队列（`source='auto'`，标「机翻待润色」）：`state.specSeed` 记住已并入的清单版本（meta 键 `spec_seed`），润色完出队后不会被重新塞回来；清单重生成后需要同步提高 `MEANING_SEED_VERSION`。

## 3. 核心算法要点

| 主题 | 结论 | 位置 |
|---|---|---|
| 毕业 | 分数制：每个题型分值可在设置里调到 1–99（默认选择 40 / 拼写 60），夹在 [−100,100]，**≥100 即毕业，不再检查跨自然日**；毕业时分数归 0，进入抽查循环；启用题型只决定出题素材与进度展示，不构成毕业门槛；全部启用题型 N/A 时直接放行 | `Score.ets:17-52`、`Graduation.ets:69-90` |
| 降级 / 重新毕业 | 抽查循环内分数满 100 → 重新毕业（`graduateCount+1`、分数归零、开始 7 天冷却）；跌到 −100 → 归零 + `graduateCount−1`；减到 0 退回旧词；升到 5 退役，不再抽查 | `Graduation.ets:262-300` |
| 断档 | 连续 5 天未练成功，或学习起点起 15 天未毕业 → 归零重学 | `Graduation.ets:167-211` |
| 重置当日 | 设置页「重置当日学习计划」（`pinReset` 门禁）：未毕业词（含待满日）的毕业分、题型分、通过天数、出场与当日练次全部清 0，`item_state` 保留（`createdDay` 不变，不重新占新词定额）；待满日毕业行删除，已毕业词仅清当日练次（毕业状态与抽查记录不动）；音标清当日轮次与练次；当天的轮次、作答记录、轮次回看、巩固链与计数键全部还原，`poolReady=0` 下次按条件重新建池；历史日期与其他用户不受影响 | `DailyReset.ets`、`UserStore.resetTodayPlan`、`SettingsView.gateReset('reset-today')` |
| 学习池 | 容量 `wordsPerSession × poolMultiplier`（默认 12×10=120），词与音标共用，只是上限；池 = 当天允许进入轮次的词的全集，当天不变 | `RoundPlanner.ets` `learningPoolSize` / `ensureDailyPool` |
| 池填充顺序 | ① 未毕业词先占容量（按难度），**装满就挤掉新词与抽查**；② 新词保底 `newWordsPerDay`；③ 抽查保底 `dailySpotQuota = min(2×轮数, ceil(20%×卡位×轮数))`；④ 剩余空位按「新词:抽查」分配，优先方七成（`refillPreference`），新词总量 ≤ 剩余空位 50%；⑤ 一侧候选不足就留空，不挪用；⑥ 当天毕业词与缺词不进池 | `RoundPlanner.ets` `ensureDailyPool` |
| 抽卡 | 补考（上一轮失败未毕业词，≤2，不占卡位）→ 第一轮新词 → 抽查（上限 `ceil(当日抽查词数 ÷ 半轮数)`，至少 1）→ 即将毕业 ≤2 → 负分词 ≤2 → 按当日练次升序 → 6.5 放宽练次到 5 → 6.6 池内未毕业词全进（不受配额与练次限制）→ 7.5 音标补位 → 7.6 池内抽查词填满 → 同轮重复（每词 ≤2 份）。**不再从池外取词**；池内排不出卡时返回 `REASON_DAY_DONE` | `RoundPlanner.ets` `buildRound` |
| 题型 | 单词 7 个题型（含单词跟读）、音标 2 个题型（辨音 / 跟读）；整轮一次性分配（`Score.pickRoundType`）：本词 `passCount` 最少 → 分数最低 → 本轮已用次数最少 → 随机。素材不足只在已启用题型内降级（降级按本轮已用次数少的题型优先），全都不可用给 `unavailable` 说明卡 | `Score.ets` `pickRoundType`、`LearningStore.practiceTypes` |
| 抽查 | 到期口径唯一：`spotDue`——首次毕业（等级 2）**次日起**可抽，当天毕业当天不抽；二次毕业起（等级 ≥ 3）距上次完成 0→100 循环满 7 天；等级 5 退役。满 100 → 等级 +1、**分数保留满格**、写入 `lastCheckAt` 并进入 7 天冷却；下次被抽进池时（`resetSpotCycleScores`）才清零。排序：等级 → 抽查次数 → 毕业时间 → 上次抽查时间 | `Graduation.ets` `spotDue` / `spotCandidates` / `settleGraduatedWord` / `resetSpotCycleScores` |
| 补考 | 只针对未毕业词：取上一轮失败（`dayLastRoundFailed`）的词，每轮最多 2 个，第一轮没有补考，不占卡位。毕业词不再补考，答错只扣分 | `RoundPlanner.ets` `buildRound` |
| 题型均衡 | 单卡选型优先级：`passCount` 最少 → 分数最低 → 本轮已用次数最少 → 随机；学习轮、练习轮、巩固链与旧快照补分配共用 `pickRoundType` | `Score.ets` `pickRoundType`、`Scheduler.ets` `startConsolidationAfterRound`、`LearningStore.practiceTypes` |
| 每词每日上限 | 3 次练习；尾局（未毕业词 ≤ 卡位）放宽到 5 次，否则剩下的词当天毕不了业 | `Score.ets:712-716` |
| 巩固 | **每一轮普通练习结束都会建一条链（不是仅第一轮）**：轮结束 +5 分钟发首次提示；**首次巩固完成后再过 30 分钟发第二次提示**；抽样后在包内整链均衡分配并冻结题型（不影响已有链）；链不过期，未完成就一直提醒（跨天也保留），开屏到点即出应用内消息；系统提醒上限 = 当日轮数 × 2，不写死常量 | `Consolidation.ets:15-20, 194-264`、`LearningStore.ets:1474-1523` |
| 答错重练 | 选择题与拼写题答错后**不自动展开学习卡**，结果层给轻提示与可手动点击的词链接；推进时把错题随机插回当轮后续队列，同一题累计最多作答 3 次（首次 + 最多 2 次重试），重试沿用原题型并重洗选项，第 3 次仍错则结题。计分轮内逐次作答都计分，首答对错只记录一次；跟读评级后直接结题，不重排 | `QuizQueue.ets:4-21`、`LearningStore.ets:1397-1429, 1629-1729, 2254-2320` |
| 应用内消息 | 不按时间清除：只在解决时删（`removeWhenResolved`），另留 500 条保底 | `MessageCenter.pruneMessages`、`MESSAGE_KEEP_LIMIT` |
| 一次性提醒 | 到点已过也发（换算成立即），不再因提前量不足静默丢弃；配额自愈只取消「已无链引用」的提醒（`staleReminderIds`） | `ReminderService.scheduleOnce / recoverQuota` |
| 音标 | 每天 3 个集合，每轮最多 1 个，同一音标每天最多 2 轮；分数 −100..100，100 掌握、负分薄弱，不毕业；旧 0–5 分迁移时 ×20 | `PhonemePlan.ets`、`RoundPlanner.ets:259-268, 403-420`、`StateNormalize.ets` |
| 跟读 | 单词跟读与音标跟读：本地录音回放，四级自评 优 100% / 良 80% / 中 60% / 差 0%，按题型分值折算；总开关关闭则两个题型一起失效；学习卡/词卡入口只做不计分自练 | `ShadowCardView.ets`、`LearningStore.answerShadow`、`Score.shadowDelta` |
| 首页三档 | 池内：已毕业→不计入任何一档；未引入→待学习；分数<0→薄弱；今日已练→待复习。**含池内音标** | `TodayPool.ets:400-470` |
| 进度四档 | 同池口径，未引入与未练音标记 0%；池内毕业词不进分布 | `TodayPool.ets:346-389` |
| 真实进度圆环 | 三圈按当日练次累计：至少 1 次 / 至少 2 次 / 至少 3 次；中心百分比 = 至少 1 次占比 × 120% + 至少 2 次占比 × 60% + 至少 3 次占比 × 40%，封顶 200% | `TodayPool.ets:304-342`、`TodayView.ets:567-595` |
| 音标多读音 | `ipaFor` 默认取分号前第一份；`ipaReadings` 拆出全部读音供卡片 1/2 切换；分号不是音标字符，不能因此判美式不可用 | `Models.ets:87-127`、`view/IpaLine.ets` |

## 4. 底层数据

### 4.1 随包资产（`Words/src/main/resources/rawfile/`）

| 文件 | 内容 | 读取方 |
|---|---|---|
| `pep_dictionary.json` | 内置词典 7892 条（4.11 MB）：初中 1603 / 高中 2123 / 四级 1635 / 六级 1755 / 常用短语 776（柯林斯星级 ≥ 1），含 `level`/`tags`/`phoneticRaw`/`exchange`；全部条目都有英文释义（779 条只有中文释义的由机器翻译补齐） | `DictionaryStore.ets:11,43-71` |
| `library_packs.json` | 9 个词库包元数据（level-01..09：初中×2 / 高中×2 / 四级×2 / 六级×2 / 短语×1） | `LibraryPacks.ets:28`、`LibraryStore.ets:106-117` |
| `library_01.json` … `library_09.json` | 单元 + 拼写清单；单级 > 1200 词才切分，切完每库 700–1200 词 | `LibraryStore.ets:119-137` |
| `meaning_review.json` | 机翻英文释义待润色清单（238 条 `{word, reason}`）；首次启动并入「词条规范」，标「机翻待润色」 | `DictionaryStore.ets:seedMeaningReview` |
| `phoneme_index.json` | 音标 → 例词索引（38 KB，version 2）：英式 ∪ 美式双来源候选，48 个音标都有词 | `AppStore.ets:216-235`、`PhonemeIndex.parsePhonemeIndexAsset` |
| `audio/phoneme-*.aac` | 48 个音标示范录音（47 段 julebu 静态单音 + `ɚ` 一段原 mp3） | `PhonemeData.phonemeAudioFile` |
| `phoneme_tips/*.webp` | 44 张 ipachart.app 口腔截面示意图（328×246 白底 webp，站点无图的是 `ɚ`） | `data/PhonemeTipImages.ets`（音标卡问号弹层） |
| `words/*.mp3` + `audio-words.json` | 单词真人录音清单 | `WordAudioFiles.ets` |
| `wordart/*.png` | 289 张单词简笔画 | `common/WordArt.ets` |

按音标取词**不用**随包静态索引：`logic/PhonemeIndex.wordsForSymbol(state.dictionary, symbol)` 基于合并后的有效词典（含用户修改副本与自建词）建索引并缓存，比构建期快照更准确。

生成链路（均不联网，联网只在抓翻译时）：`scripts/build-graded-dictionary.mjs <ecdict.csv>` → `pep_dictionary.json` + `dictionary_cleanup/ipa_review.csv`；`scripts/gen-libraries.mjs` → `library_NN.json` + `library_packs.json`。英文释义的机器翻译缓存在 `dictionary_cleanup/zh_en_cache.json`，由 `scripts/fetch-english-meanings.mjs` 通过 MyMemory 补齐（新增只有中文释义的词条时才需要重跑）。

发音技巧联网生成：`python scripts/fetch-phoneme-tips.py [--force] [--ip <address>]` 抓取 ipachart.app 中英文 45 个详情页（缺少 `tr/dr/ts/dz`，ɚ 无示意图），输出 `rawfile/phoneme_tips/*.webp` 与 `data/PhonemeTipData.ets`、`data/PhonemeTipImages.ets`；站点文案按英/美口音分层，问号弹层只影响音标例词卡，`SoundPracticeView` 详情仍走手写 `phonemeTip`。

### 4.2 数据库

19 张表：`app_meta, user, pinned, user_word, dict_edit, library, unit, unit_word, item_state, type_score, graduated_word, phoneme_state, day_score, day, round_log, cursor, cleanup_done, milestone, message`。

- 迁移不依赖 `user_version`：每次 `open` 幂等执行补列（`addMissingColumns`）、重建 `day` 表、旧表改名（`child→user`、`dict_entry→user_word`）。`DB_VERSION = 11` 只是标记。
- 落盘是行级增量：按脏域比对内存签名，只 upsert 变化行；失败累计 5 次降级为整份 `memorize-state.json`。
- 行映射在 `RowShape`：**加列必须同时改 `*_COLUMNS`**，否则每次落盘会把新列重置为默认值。

### 4.3 导入导出与快照

- 词典 CSV 表头：`word,ipa,ipaUs,pos,meaning,meaningCn,example`，UTF-8 BOM + CRLF。
- 词库文本导入：`### 单元标题` 分单元，其余合法拼写行为词。
- 备份：整份 `AppState` 序列化为 JSON。
- 三个快照：`sessionSnapshot`（同日有效）、`quizSnapshot`（普通练习同日；巩固跟随链）、`practiceSnapshot`（同日且轮次必须一致）。

## 5. 关键接口

| 签名 | 语义 |
|---|---|
| `AppStore.get()` / `init(context)` / `persist()` | 单例、启动装配、强制落盘 |
| `AppStore.beginDay(userId)` | 幂等日初始化：音标天数结算 + 定当天音标集合 + 建池 |
| `AppStore.updateQuizPoints(type, value)` | 设置题型单次分值（1–99），写 `app_meta.quiz_points` |
| `LearningStore.startStudy(userId, allowResume)` → `PlanResult` | 开学习轮或恢复快照 |
| `LearningStore.startPractice(userId)` → `string` | 练刚学完那一轮（种子优先） |
| `LearningStore.answerChoice(i)` / `answerSpelling(text)` / `answerShadow(grade)` | 作答入口；跟读按自评比例推进分数 |
| `LearningStore.nextQuestion()` | 推进 / 重排错题；末题触发结算 |
| `RoundPlanner.ensureDailyPool(state, userId, day, now, disabled, override?)` → `DailyPool` | 建/读当天池 |
| `RoundPlanner.buildRoundPlan(state, userId, now, roundIndex, candidates, disabled, phonemes, random?, newIntroduced?)` → `RoundPlan` | 抽卡唯一入口 |
| `Graduation.settleAndGraduate(state, userId, day, now, disabled)` → `SettleOutcome` | 结算 + 毕业 + 断档降级 |
| `Score.nextGraduationScore(cur, type, correct)` | ±40/±60，夹 [−100,100] |
| `TodayPool.statusCountsOf(state, userId, day)` → `WordStatusCounts` | 首页三档 |
| `Scheduler.findEntry(state, spelling)` → `DictEntry \| undefined` | 查词 + 词形还原 + 派生词条 |
| `Scheduler.claimRoundCount(state, userId, day, roundIndex, kind, phase)` | 轮次计数幂等闸门 |
