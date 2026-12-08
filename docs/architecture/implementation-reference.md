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
| `PhonemeData` | 48 音标定义（符号/美式写法/例词/配色/音频映射）+ IPA 分词；分组按 julebu 48 表排 10 组，卷舌 ɚ 归入短元音（ADR 0013）；分词前按分号截断多读音，避免 `;` 被当成未识别字符 |
| `DictRow` / `SeedData` / `WordAudioFiles` / `MessageCenter` | 词典行签名、兜底词库、单词录音清单、消息纯函数 |

### 2.3 `view/`（35 个）

只读 `store.state` + 调 `AppStore` API。主要入口：`TodayView`（首页三档/四档/真实进度圆环/轮次）、`StudyView`（学习卡）、`PracticeView`（练习卡）、`RecordsView`（学习列表/收藏）、`ReportView`（学习报告）、`DictionaryView`（词条规范）、`CalibrateView`（词典校准流水线，内测功能）、`SettingsView`（设置全集）、`SoundsView`/`SoundPracticeView`（音标）。

音标展示统一走 `IpaLine`：同一口音字段里用分号并列多个读音时，注脚显示 `US 1/2`，点击注脚循环切换，折叠与打散两种形态都生效。`CalibrateView` 的已校准/已跳过列表每页 20 条，进入列表不自动发音、不发起在线查询，左滑「重新校准」由 `@Builder` 提供。

学习卡与词卡的「编辑此词条」由设置 `editEntrySearch` 决定：默认关闭时只把词排进 `state.specQueue`（meta 键 `spec_queue`），由「词条规范」页按加入时间倒序展示并标「手动待处理」，保存即出队；已在队列里的词链接置灰，再点一次刷新时间上浮到最前；打开时维持原来的 PIN 门 + 在线搜索弹窗。

启动时还会把构建期机翻清单 `rawfile/meaning_review.json` 并入同一个队列（`source='auto'`，标「机翻待润色」）：`state.specSeed` 记住已并入的清单版本（meta 键 `spec_seed`），润色完出队后不会被重新塞回来；清单重生成后需要同步提高 `MEANING_SEED_VERSION`。

## 3. 核心算法要点

| 主题 | 结论 | 位置 |
|---|---|---|
| 毕业 | 分数制：每个题型分值可在设置里调到 1–99（默认选择 40 / 拼写 60），夹在 [−100,100]，**≥100 即毕业，不再检查跨自然日**；启用题型只决定出题素材与进度展示，不构成毕业门槛；全部启用题型 N/A 时直接放行 | `Score.ets:17-52`、`Graduation.ets:69-90` |
| 降级 | 毕业词跌到 −100 → 归零 + `graduateCount−1`；减到 0 退回旧词 | `Graduation.ets:299-320` |
| 断档 | 连续 5 天未练成功，或学习起点起 15 天未毕业 → 归零重学 | `Graduation.ets:167-211` |
| 重置当日 | 设置页「重置当日学习计划」（`pinReset` 门禁）：未毕业词（含待满日）的毕业分、题型分、通过天数、出场与当日练次全部清 0，`item_state` 保留（`createdDay` 不变，不重新占新词定额）；待满日毕业行删除，已毕业词仅清当日练次（毕业状态与抽查记录不动）；音标清当日轮次与练次；当天的轮次、作答记录、轮次回看、巩固链与计数键全部还原，`poolReady=0` 下次按条件重新建池；历史日期与其他用户不受影响 | `DailyReset.ets`、`UserStore.resetTodayPlan`、`SettingsView.gateReset('reset-today')` |
| 学习池 | `wordsPerSession × poolMultiplier`（默认 12×10=120），词与音标共用容量 | `RoundPlanner.ets:19-36, 274-367` |
| 池填充顺序 | **按剩余空位**：① 未毕业旧词先占容量（按难度）；② 尚有余位才加今日新词（≤每天新词，哪怕只剩 1 个也加）→ 补考 → 到期抽查（每轮 1 个，池内抽查目标 = 轮数）→ 剩余空位按新词:抽查 3:7 补位（优先方七成，一侧不足另一侧补，都不够不排满）；旧词填满容量则当天不再加新词/抽查词；不再用「头天没毕业」作为停止条件 | `RoundPlanner.ets:274-440` |
| 抽卡 | 补考（上一轮失败的未毕业词，每轮 ≤2，第 1 轮无，占卡位之外的额外名额） → 第一轮新词 → 抽查（每轮上限 = `ceil(当天抽查词数 / (每天轮数 / 2))`，至少 1，0~上限随机） → 即将毕业 0~2（仅第一轮以外，分数 ≥ 设置阈值，默认 80） → 负分 0~2 → 按当日练次升序 → 毕业词补位（按设置决定新词/毕业词谁先） → 同轮重复兜底；「抽查 + 即将毕业 + 负分」合计不超过卡位一半；当天毕业的词不参与补位与重复；池内抽查词少于设置轮数时在卡位之外固定追加抽查词（不参与随机），与补考合计最多 3 个额外名额；停止引入的当天仍至少补 1 个固定抽查词（复习不占学习池名额），但不用池外毕业词补位；尾局（未毕业词总数 ≤ 卡位）不保护高分词，并把当日已练满的词放回来；同轮同词最多 2 份；单词填不满卡位时用当天还有额度（< 2 轮）的音标补位 | `RoundPlanner.ets:518-929` |
| 题型 | 单词 6 个题型（含单词跟读）、音标 2 个题型（辨音 / 跟读）；出题在「已启用题型」内按 `typeIndex` 轮转，所以答对题型随设置变化；设置页强制至少保留一个词题型与一个音标题型；音标题型开关对所有用户生效；素材不足只在已启用题型内降级，全都不可用给 `unavailable` 说明卡 | `Scheduler.ets:1029-1063`、`Score.ets:9-13, 246-265`、`SettingsView.ets:701-723` |
| 抽查 | 候选：毕业 2 级及以上需最近一次毕业满 7 天，1 级词（降过级）无毕业时间限制；距上次抽查均需满 7 天，且累计抽查 < 3 次；排序：毕业等级 `graduateCount` 升序 → 抽查次数 → 毕业时间 → 上次抽查时间；每轮上限 = `ceil(当天抽查词数 / (每天轮数 / 2))`，最少 1，取 0~上限随机但**每轮至少 1 个**（池内有可抽查词时不再随机到 0）；与将毕业、负分合计 ≤ 卡位一半；池内基础抽查额度 = `min(2×轮数, ceil(比例 × 每轮卡位 × 每天轮数))`（比例 5–60%，默认 20%），池子不满时再按新词:抽查 3:7 补位；池子严格不超过容量，**每轮至少 1 个抽查词**：本轮仍没有时从全部毕业词里卡位外保底（补考与固定抽查合计 ≤3 个额外名额），当天可抽查词用完才允许不抽；同一天同一个词只抽查一次，累计满 3 次后退役 | `Graduation.ets:7-146`、`RoundPlanner.ets:602-630`、`RoundPlanner.ets:893-921` |
| 补考 | 补考只取上一轮失败的未毕业词（`dayLastRoundFailed`），每轮最多 2 个，第一轮没有补考，且占卡位之外的额外名额（与固定抽查合计 ≤3）；抽查失败挂起的毕业词（`pendingRecheck`）不再优先，按抽查候选随机出现，出现时题型沿用最后一次抽查题型；答对恢复毕业，答错清零重学 | `Graduation.ets:392-449`、`RoundPlanner.ets:607-625` |
| 题型均衡 | 按当日该题型练次升序、同次数随机；一轮内本地递增 | `Score.ets:405-460` |
| 每词每日上限 | 3 次练习；尾局（未毕业词 ≤ 卡位）放宽到 5 次，否则剩下的词当天毕不了业 | `Score.ets:712-716` |
| 巩固 | **每一轮普通练习结束都会建一条链（不是仅第一轮）**：轮结束 +5 分钟发首次提示；**首次巩固完成后再过 30 分钟发第二次提示**；题型冻结；链不过期，未完成就一直提醒（跨天也保留），开屏到点即出应用内消息；系统提醒上限 = 当日轮数 × 2，不写死常量 | `Consolidation.ets:15-20, 194-264`、`LearningStore.ets:1474-1523` |
| 答错重练 | 当轮答错立即弹学习卡，随后把错题插回当轮剩余队列；同一题首次 + 最多再练 2 次（`MAX_ATTEMPTS_PER_ROUND=3`），重试沿用原题型并重洗选项；答错扣毕业分，负分即进入薄弱项 | `Score.ets:232-233`、`LearningStore.ets:1275-1290`、`Score.nextGraduationScore` |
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
| `words/*.mp3` + `audio-words.json` | 单词真人录音清单 | `WordAudioFiles.ets` |
| `wordart/*.png` | 289 张单词简笔画 | `common/WordArt.ets` |

按音标取词**不用**随包静态索引：`logic/PhonemeIndex.wordsForSymbol(state.dictionary, symbol)` 基于合并后的有效词典（含用户修改副本与自建词）建索引并缓存，比构建期快照更准确。

生成链路（均不联网，联网只在抓翻译时）：`scripts/build-graded-dictionary.mjs <ecdict.csv>` → `pep_dictionary.json` + `dictionary_cleanup/ipa_review.csv`；`scripts/gen-libraries.mjs` → `library_NN.json` + `library_packs.json`。英文释义的机器翻译缓存在 `dictionary_cleanup/zh_en_cache.json`，由 `scripts/fetch-english-meanings.mjs` 通过 MyMemory 补齐（新增只有中文释义的词条时才需要重跑）。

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
