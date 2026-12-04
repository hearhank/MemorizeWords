# Memorize 项目技术评审报告

- 评审对象：`Memorize`（HarmonyOS NEXT / ArkTS + ArkUI，模块 `Words`）
- 基线提交：`086b690 feat: 新增词条管理与词条规范，修复返回链、词典卡顿和朗读期间切卡问题`
- 评审日期：2026-11-24
- 评审方式：数据层、UI/导航层、业务与服务层三个审查小组并行静态审查，随后由主评审逐条比对源码复核；本报告只收录可在代码中定位并确证的问题。

---

## 1. 总体结论

**结论：功能完整度与分层意识明显高于同规模个人项目，但"数据可靠性"和"音频状态机"两处存在上线级风险，建议在下一个版本前修掉 3 个 P0。**

| 维度 | 评价 | 说明 |
|---|---|---|
| 架构分层 | 良好 | `model / data / logic / service / view / pages` 职责基本清晰，Scheduler 纯函数化，便于测试 |
| 数据可靠性 | **需整改** | 降级路径可能造成整段数据回滚；写盘为异步链，无失败上限与用户可见反馈 |
| 音频/状态机 | **需整改** | 全局布尔 `audioBusy` 与两个单例播放器组合，存在永久卡死与互相解锁 |
| 性能 | 一般 | 词典 O(n) 扫描仍在渲染路径上；启动解析 3 MB JSON；写库逐行 await |
| 安全隐私 | 良好 | 仅 2 个权限、备份 ability 未导出、日志无敏感数据；在线查词 URL 可配是主要暴露面 |
| 可维护性 | 一般 | `AppStore` 2203 行上帝对象；状态刷新依赖 `revision/mainKey/themeKey` 计数重建 |
| 测试 | 不足 | 纯逻辑单测 1285 行，但持久化层零覆盖，且未接入任何自动化流水线 |

问题分布：**Blocker 3 / Major 5 / Minor 9 / Suggestion 4**。

---

## 2. 工程基线

| 指标 | 数值 |
|---|---|
| 提交数 / 起始日期 | 29 / 2026-11-21 |
| ArkTS 源文件 | 46 个，17,028 行 |
| 最大文件 | `AppStore.ets` 2203 行、`Scheduler.ets` 1479 行、`AppDatabase.ets` 1317 行、`SettingsView.ets` 1299 行 |
| 资源体积 | 3.6 MB，其中 `pep_dictionary.json` 2.99 MB（约 1 万词条） |
| 单元测试 | 9 个文件 / 1285 行（`src/test`），覆盖 Scheduler、CardData、词典 CSV/查词/清洗、音标、词形 |
| 设备 | 本次评审时 `hdc list targets` 为空，无法执行真机用例 |
| 权限 | `ohos.permission.PUBLISH_AGENT_REMINDER`、`ohos.permission.INTERNET` |

---

## 3. 架构总览

```mermaid
flowchart TD
  A[Index.ets 单页路由中枢<br/>route 字符串状态机] --> B[view/* 页面组件]
  B --> C[AppStore 单例<br/>内存态 + 业务 CRUD]
  C --> D[Scheduler 纯函数<br/>排程/评分/出题]
  C --> E[AppDatabase<br/>relationalStore 增量同步]
  C --> F[FileService / CardService<br/>备份、导入、卡片快照]
  B --> G[TtsService / PhonemeAudio<br/>audioBusy 全局锁]
  C --> H[pep_dictionary.json<br/>内置词典合并]
  I[WordsAbility] --> C
  I --> J[WordsFormAbility / WordsBackupAbility]
```

数据流的关键设计：**内存 `AppState` 是唯一读缓存，SQLite 是写后的镜像**。视图直接读 `store.state.*`，修改后由 `Index.bump()` 增加 `revision` 触发子树重建。这个设计简单有效，但把"持久化正确性"和"状态可观测性"都压在了 `AppStore` 一处，是本项目最大的结构性风险来源。

---

## 4. 问题清单（按严重度）

### 4.1 Blocker（建议下个版本前必须修复）

#### B1. 音频播放失败时 `audioBusy` 可能永久为 true，整个卡片/练习的按钮永久置灰

- 证据：
  - [PhonemeAudio.ets#L50-L74](Words/src/main/ets/service/PhonemeAudio.ets#L50-L74)：进入播放即 `markAudioBusy(true)`，`prepare()` / `play()` 的失败分支**只打日志**，不释放锁；只有 `completed` 和 `error` 事件会解锁。
  - [TtsService.ets#L191-L210](Words/src/main/ets/service/TtsService.ets#L191-L210)：`speak()` 先 `markAudioBusy(true)`，若引擎为空则入队等待；[TtsService.ets#L148-L188](Words/src/main/ets/service/TtsService.ets#L148-L188) 的 `createEngine` 若既不 resolve 也不 reject（系统服务异常），没有任何超时兜底，锁不会释放。
  - 锁的消费方：[StudyView.ets#L390](Words/src/main/ets/view/StudyView.ets#L390)、[PracticeView.ets#L755](Words/src/main/ets/view/PracticeView.ets#L755)、[PracticeView.ets#L805](Words/src/main/ets/view/PracticeView.ets#L805)、[CardView.ets#L247](Words/src/main/ets/view/CardView.ets#L247)。
- 影响：用户表现为"声音读完了/没读，但下一步一直点不动"，只能杀进程。这与已修复的"朗读期间禁止切卡"是同一处机制，属于该机制的兜底缺失。
- 建议：
  1. 播放侧建立**状态机 + 超时**：`markAudioBusy(true)` 时启动（文本长度 × 语速估算）的 watchdog，超时强制复位并 `stop()`。
  2. `prepare/play` 的 catch 分支必须 `releasePlayer()`。
  3. `audioBusy` 从布尔改为**持有者集合**（`tts` / `phoneme`），谁持有谁释放，避免互相解锁（见 M3）。

#### B2. 数据库读取失败后进入"降级会话"，下次启动会被旧数据库整体覆盖

- 证据：[AppStore.ets#L336-L368](Words/src/main/ets/data/AppStore.ets#L336-L368) 在 `db.loadState()` 返回 `null` 且 `hadLoadError()` 为真时执行 `this.db.close()`，回退到 JSON 存档；此后 `flushState()` 走 [AppStore.ets#L665-L711](Words/src/main/ets/data/AppStore.ets#L665-L711) 的文件分支，只写 `memorize-state.json`。
- 影响：下一次启动时数据库能正常打开且 `initialized=1`，`loadState()` 返回**旧数据库状态**（非 null），JSON 里的新数据被完全忽略 → 用户在降级会话里创建的档案、答题记录、词库修改被静默回滚。属于低频但后果严重的数据丢失路径。
- 建议：
  1. 降级时写一个"脏会话标记"（meta 或独立文件），下次启动若发现标记，优先按**较新的 JSON** 覆盖导入，而不是直接采用 DB。
  2. 或者降级时立即把 JSON 重命名为 `pending-merge.json`，启动时检测并执行合并/覆盖。

#### B3. 数据层核心结论：写盘语义不可靠（无上限重试、`await save()` 不等待落盘、后台不保证写完）

- 证据：
  - [AppStore.ets#L607-L645](Words/src/main/ets/data/AppStore.ets#L607-L645)：`save()` 是 400 ms **节流**（首次调用计时，后续直接返回），注释写的是"合并写入"；`saveNow()` 同步触发 `flushState()`，但真正的 `db.sync()` 只是挂到 `writeChain` 上异步执行。
  - [AppStore.ets#L366](Words/src/main/ets/data/AppStore.ets#L366)：`await this.save()` 语义上是"已排期"，并不等待写库，调用方容易误判为已持久化。
  - [AppStore.ets#L680-L686](Words/src/main/ets/data/AppStore.ets#L680-L686)：写库失败 → `markAllDirty()` + 再次 `save()`，**没有重试次数上限**，也没有任何用户可见提示。
  - [WordsAbility.ets#L98-L102](Words/src/main/ets/wordsability/WordsAbility.ets#L98-L102)：`onBackground` 里 `flushNow()` 没有被框架等待，进程被冻结/回收时异步事务可能未完成。
- 影响：最后一段答题进度可能丢失；数据库持续失败时形成每 400 ms 一次的全表比对循环（1 万词条），既耗电又卡顿，且用户无感知。
- 建议：
  1. 提供显式的 `await store.persist(): Promise<boolean>`，返回真实写库结果；关键节点（答题提交、轮次完成、切换用户）使用它。
  2. 写失败加指数退避 + 上限（如 5 次），超过则降级为文件存档并弹一次提示。
  3. 把"清理脏标记"的时机从 flush 开始移到 `db.sync()` 成功之后（见 M2）。

### 4.2 Major

#### M1. `flushState()` 的 "snapshot" 是引用，且脏标记在写库前被清空

- 证据：[AppStore.ets#L665-L690](Words/src/main/ets/data/AppStore.ets#L665-L690)：`const snapshot: AppState = this.state;`（注释称快照，实际是同一对象引用），并在排队 `db.sync` 之前执行 `this.dirty = emptyDirty()`。
- 影响：`db.sync` 在事务内经历多次 `await`，期间用户操作会继续修改 `state`。跨表事务可能写入"半新半旧"的组合；更关键的是，这期间的改动只能指望下一次 flush，若紧接着进程被杀就是一次真实丢失。
- 建议：脏标记改为"在 sync 成功后按域清除"；或对关键小表（users/reviews/days/cursors）在 flush 时做结构化拷贝。

#### M2. 全局布尔 `audioBusy` 无法表达多音源并发，TTS 与音标音频会互相解锁

- 证据：[TtsService.ets#L137-L146](Words/src/main/ets/service/TtsService.ets#L137-L146) 与 [PhonemeAudio.ets#L76-L80](Words/src/main/ets/service/PhonemeAudio.ets#L76-L80) 都直接 `markAudioBusy(false)`；[AudioState.ets](Words/src/main/ets/common/AudioState.ets) 只有一个键。
- 影响：音标音频播放中触发 TTS，TTS 先结束时按钮提前解锁，用户可在朗读中切卡（即之前修过的 bug 会以并发形式复现）。
- 建议：改为 `Set<string>` 持有者集合或引用计数，`markAudioBusy(owner, busy)`。

#### M3. 词典检索在 `build()` 内做全量扫描，搜索输入即卡顿

- 证据：[DictionaryView.ets#L327-L354](Words/src/main/ets/view/DictionaryView.ets#L327-L354) 的 `spellingMatched()` / `suggestedBase()` 每次执行都遍历 `state.dictionary`（约 1 万条，每条调用 `normWord` 产生新字符串）；[DictionaryView.ets#L623-L643](Words/src/main/ets/view/DictionaryView.ets#L623-L643) 在渲染分支里连续调用 `suggestionWord()` 4 次。
- 影响：每敲一个字符触发多次 O(n) 扫描，合计数十万次字符串分配，低端机明显掉帧；与之前修复的"词条规范缓存"属于同一类问题，但搜索路径漏掉了。
- 建议：启动后构建 `Map<normalizedWord, DictEntry>` 与「基础词候选」索引，`suggestedBase` 改为常数次 Map 命中；搜索加 150–200 ms 防抖。

#### M4. `missingWordsForAllLibraries()` 是 O(词库词数 × 词典词数)

- 证据：[AppStore.ets#L959-L978](Words/src/main/ets/data/AppStore.ets#L959-L978) 对每个词库单词调用 `findEntry`；[Scheduler.ets#L213-L216](Words/src/main/ets/logic/Scheduler.ets#L213-L216) 的 `findEntry` 是 `state.dictionary.find(...)` 线性扫描。
- 影响：打开「词条规范」页（`reloadSpec` → `missingWordsForAllLibraries`）耗时随词库单词数线性放大，几百词即产生数百万次比较，是已知卡顿的残留来源。
- 建议：`findEntry` 改为基于 `Map` 的查询（与 M3 共用索引），或在 `AppStore` 内维护 `dictionaryIndex`。

#### M5. 音标音频泄漏文件描述符，且存在重复 release 路径

- 证据：[PhonemeAudio.ets#L55](Words/src/main/ets/service/PhonemeAudio.ets#L55) 取到 `raw.fd` 后从未调用 `resourceManager.closeRawFd`；[PhonemeAudio.ets#L65-L72](Words/src/main/ets/service/PhonemeAudio.ets#L65-L72) 的 `completed` 与 `error` 都可能触发 `releasePlayer`，而 `stopCurrent()` 也会 release。
- 影响：每次播放音标泄漏一个 fd，长时间使用可能触发 `Too many open files`；重复 release 会吞异常但掩盖真实状态。
- 建议：`releasePlayer` 中成对调用 `closeRawFd(file)`，并把 fd 保存在实例上；release 改为幂等状态标记。

#### M6. 启动路径成本偏高：3 MB JSON 同步解析 + 双份词典常驻

- 证据：[AppStore.ets#L498-L523](Words/src/main/ets/data/AppStore.ets#L498-L523) 使用 `getRawFileContentSync` + `JSON.parse`；[AppStore.ets#L370-L375](Words/src/main/ets/data/AppStore.ets#L370-L375) 之后又合并进 `state.dictionary`，`bundledDictionary` 仍然保留。
- 影响：冷启动一次性阻塞主线程（约 1 万对象），内存中同时存在两份词典；首次建库还要写入 1 万行。
- 建议：解析后立即合并并释放 `bundledDictionary`；词典改为按需懒加载或压缩为二进制/分片资源；`importAll` 已分批 500 行，可保持。

#### M7. 持久化层没有任何自动化测试，且单测未接入流水线

- 证据：`Words/src/test` 的 9 个用例全部集中在 `logic/` 与 `data` 的纯函数（CSV、查词、词形），`AppDatabase.ets`（1317 行，含迁移、事务、增量 diff）无一个用例；仓库无 CI 配置、无 lint/format 脚本。
- 影响：本次发现的 B2/B3/M1 这类问题恰好位于零覆盖区域，回归只能靠人工。
- 建议：至少补三类用例：①内存态 → SQLite → 重新加载的往返一致性；②写库失败/事务回滚后的重试与降级；③旧 JSON 迁移幂等性。可用 mock `RdbStore` 做本地单测。

#### M8. 权限与安全整体良好，但在线查词是唯一明显暴露面

- 证据：[LookupService.ets#L6-L32](Words/src/main/ets/service/LookupService.ets#L6-L32) 直接请求用户可配置的模板；[DictionaryLookup.ets#L49-L57](Words/src/main/ets/logic/DictionaryLookup.ets#L49-L57) 只做 `{word}` 替换，没有 scheme/域名白名单，也没有响应体大小上限。
- 影响：恶意/误配模板可导致任意地址请求（含明文 `http://`），返回超大响应会瞬时占满内存；儿童应用场景下建议收敛。
- 建议：仅允许 `https`，域名白名单（有道/自建），响应体限制 512 KB，并在设置页对非法 URL 直接拒绝。

### 4.3 Minor

| 编号 | 问题 | 证据 | 建议 |
|---|---|---|---|
| m1 | 中文界面出现英文硬编码按钮与提示 | [StudyView.ets#L389](Words/src/main/ets/view/StudyView.ets#L389)、[#L459](Words/src/main/ets/view/StudyView.ets#L459)、[#L478](Words/src/main/ets/view/StudyView.ets#L478)；[PracticeView.ets#L636](Words/src/main/ets/view/PracticeView.ets#L636)/[#L755](Words/src/main/ets/view/PracticeView.ets#L755)/[#L805](Words/src/main/ets/view/PracticeView.ets#L805)；[CardView.ets#L243](Words/src/main/ets/view/CardView.ets#L243)；[SoundPracticeView.ets#L535](Words/src/main/ets/view/SoundPracticeView.ets#L535)；[Index.ets#L346](Words/src/main/ets/pages/Index.ets#L346) 等处 `toast('Add a user first')` | 全部走 `tr()`；CI 增加"中文语言包缺键"检查 |
| m2 | 提醒服务硬编码包名/ability，失败静默 | [ReminderService.ets#L7-L8](Words/src/main/ets/service/ReminderService.ets#L7-L8)、[#L48-L53](Words/src/main/ets/service/ReminderService.ets#L48-L53) | 从 `applicationInfo` 读取；失败写消息中心 |
| m3 | `syncDictionary` 逐行 `await`，捆绑词典更新时首启慢 | [AppDatabase.ets#L415-L436](Words/src/main/ets/data/AppDatabase.ets#L415-L436) | 改为差异收集后 `batchInsert` |
| m4 | 死代码与无效属性 | [WordsView.ets](Words/src/main/ets/view/WordsView.ets) 无任何引用；[PracticeView.ets#L15](Words/src/main/ets/view/PracticeView.ets#L15)、[StudyView.ets#L14](Words/src/main/ets/view/StudyView.ets#L14) 的 `revision` 未使用 | 删除或补 `@Watch`，避免误导 |
| m5 | 表结构无外键、无查询索引，一致性全依赖应用代码 | [AppDatabase.ets#L41-L75](Words/src/main/ets/data/AppDatabase.ets#L41-L75)；`deleteUserRows` 只删 5 张表 [#L738-L748](Words/src/main/ets/data/AppDatabase.ets#L738-L748)（当前 `AppStore.deleteUser` 同步清理了 state，故暂未产生孤儿数据） | 增加 `review(user_id)`、`unit(library_id)` 索引；删除改为事务内级联 |
| m6 | 状态刷新依赖自增计数强制重建 | [Index.ets#L577-L585](Words/src/main/ets/pages/Index.ets#L577-L585)、[#L870-L875](Words/src/main/ets/pages/Index.ets#L870-L875) | 中长期引入可观测状态容器；短期至少注释清楚每个 key 的重建范围 |
| m7 | `Palette` 是可变静态类且不可观测 | [Ui.ets#L3-L57](Words/src/main/ets/common/Ui.ets#L3-L57) | 主题切换已用 `themeKey` 兜底，但 Dialog/Toast 等不参与重建的宿主建议改传色值 |
| m8 | `AppStore` 2203 行上帝对象，`state` 公开可变 | [AppStore.ets#L312-L330](Words/src/main/ets/data/AppStore.ets#L312-L330) | 按"状态仓库 / 词典仓库 / 学习会话 / 消息"拆分；对 `state` 增加 `private` + 只读视图 |
| m9 | 写盘失败无任何用户可见反馈 | 同 B3 | 消息中心记录一次即可，避免反复打扰 |

### 4.4 Suggestion

1. **把 `Scheduler` 的纯函数优势用起来**：目前 1285 行单测是资产，建议把 `AppDatabase` 的 diff 逻辑抽成纯函数（`diffDict(prevSnapshot, nextList)`），这样不用 mock RDB 也能测。
2. **`revision` 的传递链可以简化**：`Index` → 16 个 View 都接收 `revision`，但 `PracticeView/StudyView` 实际未使用。建议统一为 `@Prop @Watch('reload') revision` 或直接让子组件订阅 store 版本号。
3. **卡片同步 `publishCard()` 在每次 `flushNow()` 都会执行**（[AppStore.ets#L644](Words/src/main/ets/data/AppStore.ets#L644)），建议按 `cardConfigChanged()` 的既有思路加必要性判断。
4. **补充崩溃/异常可观测性**：目前所有 `catch` 都是静默吞掉（全仓 40+ 处），至少把 `relationalStore` 与 `media` 的异常码写入 24 小时消息中心，便于线上定位。

---

## 5. 性能专项

| 场景 | 现状 | 风险 | 建议 |
|---|---|---|---|
| 冷启动 | 解析 3 MB JSON + 读 1 万行 + 可能写 1 万行 | 首屏白屏时间随设备波动 | 词典按需加载；合并后释放副本；避免启动即全量 diff |
| 词典搜索 | `build()` 内 O(n) 扫描 × 4 次/渲染 | 输入掉帧 | Map 索引 + 防抖（M3） |
| 词条规范页 | `missingWordsForAllLibraries` O(m×n) | 首开 1–3 秒级卡顿 | 复用 Map 索引（M4） |
| 答题写盘 | 400 ms 节流 + 全表对比 | 大词典时 CPU 峰值 | 脏域精确化 + 小表优先 |
| 音标播放 | 每次创建 AVPlayer、泄漏 fd | 长时间使用后失败 | 复用 player + 正确释放（M5） |
| 卡片刷新 | `mainKey` 重建整个 Tabs | 切换用户时闪动 | 仅重建依赖子树 |

---

## 6. 安全与隐私

**做得好的部分**
- 权限最小化，仅提醒与网络两项（[module.json5#L12-L19](Words/src/main/module.json5#L12-L19)）。
- 备份 ability `exported: false`（[module.json5#L43-L55](Words/src/main/module.json5#L43-L55)）。
- 文件导入导出均走系统 picker，只读打开并限制大小（[FileService.ets#L23-L69](Words/src/main/ets/service/FileService.ets#L23-L69)）。
- `hilog` 只输出错误码与固定文案，未见儿童姓名、词库内容等敏感数据。

**需关注**
1. 在线查词 URL 完全可由用户配置，缺少 https/域名约束（M8）。
2. 家长 PIN 以明文存于 `app_meta.parent_pin`（[AppDatabase.ets#L205](Words/src/main/ets/data/AppDatabase.ets#L205)），本地威胁模型下可接受，但建议加盐哈希，避免备份文件泄露 PIN。
3. 备份 JSON 为全量明文数据，导出后由用户自行保管，建议在导出文件名/内容里注明包含学习记录。

---

## 7. 测试与验证建议

1. **本轮验证状态**：`assembleHap`（debug，`Words@default`）构建通过（BUILD SUCCESSFUL，约 10 s）。编译器给出 4 条 ArkTS 警告，全部落在本次重点问题附近：
   - `CardService.ets:170` 可能抛异常未处理；
   - `PhonemeAudio.ets:53` `media.createAVPlayer` 在部分设备不受支持，且 `53/55` 可能抛异常——与 B1、M5 直接相关（这些 throw 正是音频锁不复位、fd 不关闭的入口）。
   因本次评审 `hdc list targets` 为空，未执行 `ohosTest` 与真机用例。
2. **必须补的自动化用例**
   - 数据层：状态 → SQLite → 重新加载的往返一致性；写库失败回滚；旧 JSON 迁移幂等；降级会话恢复（覆盖 B2）。
   - 排程：空库、全部 mastered、跨天、到期不足、音标与单词混合队列（现有 `Scheduler.test.ets` 可扩展）。
   - 音频：用 mock 的 `TtsService` 验证"引擎不回调时 watchdog 复位"（覆盖 B1）。
3. **手工回归清单**：朗读中切卡/下一步、音标连点、弱项学习退出、设置二级页返回、词条规范大列表滚动、备份导入后重启。

---

## 8. 整改路线图

| 优先级 | 事项 | 对应问题 | 验收标准 |
|---|---|---|---|
| P0 | 音频锁 watchdog + 释放兜底 + 持有者模型 | B1、M2 | 断开 TTS/播放失败场景下按钮 3 秒内恢复可用 |
| P0 | 降级会话合并策略 | B2 | 模拟读库失败后重启，数据不丢 |
| P0 | 写盘 API 语义与失败处理 | B3、M1 | `persist()` 返回真实结果；失败 5 次后进入文件模式并提示 |
| P1 | 词典 Map 索引 + 搜索防抖 | M3、M4 | 1 万词条下输入延迟 < 50 ms |
| P1 | 音标 fd 与 release 修复 | M5 | 连续播放 100 次无 fd 增长 |
| P1 | 数据层单测 | M7 | 核心路径覆盖，可在本地/CI 无设备运行 |
| P2 | i18n 清理、死代码、提醒配置、URL 白名单 | m1–m4、M8 | 中文界面零英文残留；非法 URL 被拒绝 |
| P2 | 拆分 AppStore、补索引、卡片刷新收敛 | m5–m8 | 单文件 < 800 行；无全表刷新 |

---

## 9. 结语

项目在短时间内完成了从"单文件存档"到"SQLite 增量同步"的架构升级，并把排程逻辑抽成可测试的纯函数，这是正确的方向。当前的主要矛盾不在功能，而在**持久化与音频这两个"有状态边界"缺少失败路径设计**：它们平时不暴露，一旦触发就是用户数据丢失或界面卡死。建议下个迭代优先补齐这 3 个 P0，再处理词典索引与测试覆盖，整体质量即可进入稳定可发布区间。
