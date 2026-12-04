# 词语搜索 + TTS 配置补全（实施计划 v1）

> 不单独提版本号（跟随下一次发布）　基线：commit `095e488`
> **零 DDL 变更**：`tts_rate` / `tts_person` 两列早已存在
> v1 一审：PASS_WITH_REQUIRED_CHANGES（P1–P12 必改 / S1–S8 建议）→ v2 已全部吸收，见 §10

## 0. 需求与决策

| 编号 | 需求 | 决策 |
| --- | --- | --- |
| N1 | 记录页上方加词语搜索，默认用户库 → 系统库 → 在线，搜不到给提示 | 见 §2.1 |
| N2 | TTS 增加更多配置：可选不同质量的模型；儿童女 / 儿童男 / 成人男 / 成人女 四种声音 | 见 §2.3（含两条 SDK 硬约束） |
| Q1 | — | 采用**设备真实音色列表**，不硬编码假音色 |
| Q2 | — | 搜索结果用**弹层** |
| Q3 | — | 结果行要能**看词信息 + 播放声音** |
| Q4 | — | 在线结果给**「加入词库」** |
| Q5 | — | TTS 入口**搬到设置 → 发音**，用户页移除 |

## 1. 现状核实（先查再定）

### 1.1 TTS 已经有一半了

`view/UserView.ets` 里已有朗读速度 Slider（`:217`）、音色 chips（`:326-338`，`自动` + `TtsService.englishVoices()`）、试听（`:previewVoice`）。`ttsRate` / `ttsPerson` 按用户落库（`tts_rate` / `tts_person`），`store.updateTtsSettings(userId, rate, person)` 是唯一写入口（`UserStore.ets:198`）。

缺的是：标签不可读（`female #8`）、入口在用户页而不是设置里、没有「需下载」状态。

### 1.2 SDK 的两条硬约束（本机 `@hms.ai.textToSpeech.d.ts` 实测）

- **没有质量/模型参数**。`CreateEngineParams.online`：`0` = 在线模式且注释写明「当前不支持」，`1` = 离线；`extraParams` 只认 `style`（仅 `interaction-broadcast`）、`locate`（仅 CN）、`name`、`isBackStage`
- **没有年龄维度**。`VoiceInfo` = `language / person / style / gender / description / status`
  - `gender` 只有 `Male` / `Female`
  - `status` 三态：`GA` 可下载、`INSTALLED` 已下载、`EOM` 不可用
  - `description` 是**唯一的角色属性来源**（注释：role attributes and emotions）——设备若报了儿童音色，这里会有线索；没报就不能编

### 1.3 搜索可复用的东西

| 能力 | 现成的 |
| --- | --- |
| 系统库 / 用户库 | `state.dictionary` 已合并；`DictEntry.builtin` / `origin` 区分来源 |
| 本地检索 | `logic/DictionaryIndex`：全局共享索引，但**只有精确 `find()` 与首字母分桶，不支持前缀/包含**，所以 `localSearch` 实为全表线性扫（万条量级），结果必须缓进 `@State`，不能在 `build()` 里调 |
| 在线查词 | `LookupService.fetchWord(word, url, hosts): Promise<LookupResult \| null>`（https + 白名单 + 512 KB 上限） |
| 写词库 | `store.addWord(word, ipa, pos, meaning, example, meaningCn, ipaUs): Promise<boolean>`；**内部先 `findEntry`，命中即返回 false**，而 `findEntry` 带变形词回退（`went` → `go`） |
| 弹层 | `CustomDialogController`（`DictionaryView:80`、`SettingsView:83` 有先例） |

## 2. 设计

### 2.1 词语搜索

入口：`RecordsView` 标题下方一条假输入框（`Palette.surface` + 圆角 + 放大镜 + 占位「搜索单词或短语」），点击 `dialog.open()`。

弹层 `WordSearchDialog` 结构：

```
┌─ 搜索 ─────────────────────── ✕ ┐
│ [ 输入框（自动聚焦）           ] │
│ 输入即搜 · 用户库 → 系统库 → 在线│
│ ─────────────────────────────── │
│ credit card            [我的] 🔊 │
│ /ˈkredɪt kɑːd/ · 信用卡          │
│ ─────────────────────────────── │
│ credenza               [在线] 🔊+│
└──────────────────────────────────┘
```

行为：
- 输入 **400ms 防抖**；每次请求带自增 token，回包 token 不匹配就丢弃（防乱序）
- 先搜本地（用户库 + 系统库），**本地有命中就不联网**
- 本地无命中且输入非空 → 调在线；返回 `null` → 空态「本地未收录，在线也没查到」
- 空态/错误态都在弹层内显示，同时 `onToast` 给一条提示
- 结果行：词 + 音标（按当前口音）+ 释义（按 `showMeaningCn`）+ 来源标签 + 喇叭按钮
- 点行主体 → `onPick(word)` → **先 `tokens++` 并 `controller.close()`，再** `onOpenCards([{kind: WORD, key: normWord(word)}], 0)`（打开卡片会切 `route='card'`，`RecordsView` 当场销毁，顺序反了有抛错风险）
- 在线行的 `+`：
  - 若 `findEntry(state, word)` 已命中（含变形词）→ 不显示 `+`，只展示
  - 若 `canAddDirectly(hit)` 为真 → 直接 `store.addWord(...)`，成功就把该行改成「我的词条」并 toast；失败按因分文案（已收录 / 写入失败）
  - 否则 → `onManualAdd(word)`：关闭搜索弹层→ 打开 `WordLookupDialog({ initialWord: word, showForm: true })` 走现有保存门槛
- 弹层关闭（点遮罩/✕）后下次 `open()` 前重置 `query/hits/status/token`，并在 `aboutToDisappear()` 里清防抖 timer + `close()`
- `RecordsView` 新增 `onToast` 参数，由 `Index` 传入

### 2.2 纯逻辑 `logic/WordSearch.ets`（新增，可单测）

```ts
export const SEARCH_USER: string = 'user';
export const SEARCH_SYSTEM: string = 'system';
export const SEARCH_ONLINE: string = 'online';

export interface SearchHit {
  source: string;      // 上面三个常量之一
  system: boolean;     // 视图直接读，不再自行推一遍
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
}

// 内置词、以及内置词的修改副本（带 origin）都算系统词条；
// 只按 builtin 分组会把「改过的内置词」错标成「我的」
export function isSystemEntry(entry: DictEntry): boolean;

// 本地检索：非系统（用户自建）在前、系统在后；各自内部按 完全匹配 > 前缀 > 包含，同分按词长、再按字典序
export function localSearch(entries: DictEntry[], query: string, limit: number): SearchHit[];

export function hitFromOnline(result: LookupResult): SearchHit;

// 在线结果是否够格直接落库：至少一个音标 + 至少一种释义（同 WordLookupDialog 的 canSave 门槛）
export function canAddDirectly(hit: SearchHit): boolean;
```

「是否已在本地」不要用 `localSearch` 判断（派生词条不在 `state.dictionary` 里），视图统一用 `findEntry(state, word) !== undefined`。

### 2.3 TTS 配置

**`service/TtsService.ets`**：`TtsVoice` 扩展为

```ts
export interface TtsVoice {
  person: number;
  gender: string;       // 'Male' | 'Female' | ''
  description: string;  // 设备的角色属性描述，可能为空
  installed: boolean;   // status === 'INSTALLED'
}
```

`englishVoices()` 去掉 `label` 字段（标签交给视图本地化），保留 `status === 'EOM'` 过滤与 person 去重。

**`view/SettingsView.ets`** 的「发音」分区（`section === 'voice'`）新增：

1. 「仅对当前学习者生效」提示（与「每日学习节奏」同款口径）
2. **朗读速度**：Slider + 当前倍率文字（`0.9×`），复用 `clampTtsRate`，落 `ttsRate`
3. **朗读声音**：`自动` + 设备音色 chips
   - 标签：`Male` → `男声 · 21`，`Female` → `女声 · 8`，空 → `音色 · 8`
   - `installed === false` → 追加「需下载」小字；`description` 非空时在标签下显示原文（这是唯一能暴露「儿童音色」的地方）
   - 排序：已安装在前 → 性别（女→男→未知）→ person 升序
4. 保留现有「测试英文发音」「安装英文语音」两个按钮；**「需下载」的 chip 可点**，对该 `person` 调 `textToSpeech.downloadVoice({requestId, language:'en-US', person, style:'interaction-broadcast'}, cb)`（`@since 5.1.1(19)`，基线 6.1.0(23) 可用），成功后就地刷新音色列表。现有 `installEnglishVoice()` 只下载第一个英文音色，与用户选中的可能不是同一支，这一改动同时修掉这个旧问题
5. 状态同步：`refreshLists()` 里补 `ttsRateValue/ttsPersonValue = ttsRateOf/ttsPersonOf(activeUser)`（该函数已被 `aboutToAppear` 与 `onRevisionChanged` 调用，切用户会重跑）；`englishVoices()` 只在 `aboutToAppear` 调一次，**不要**放进 `refreshLists`（那是 IPC，会被每次 revision bump 重打）
6. `common/Ui.ets` 的 `Chip` 增 `@Prop note: string = ''`（第二行小字），否则「需下载」与 `description` 没地方放

**`view/UserView.ets`**：移除朗读速度 Slider、朗读声音 chips、试听按钮，以及随之失效的 `ttsRateValue` / `ttsPersonValue` / `ttsVoices` / `ttsRate()` / `ttsPerson()` / `setTtsRate()` / `onSpeedChange()` / `setTtsVoice()` / `previewVoice()`。

## 3. 代码变更清单

| 文件 | 动作 |
| --- | --- |
| `logic/WordSearch.ets` | 新增（纯函数 + 常量） |
| `view/WordSearchDialog.ets` | 新增（`@CustomDialog`） |
| `view/RecordsView.ets` | 标题下加搜索入口 + `CustomDialogController` + `onPick` 接 `onOpenCards` |
| `service/TtsService.ets` | `TtsVoice` 扩展、`englishVoices()` 返回 gender/description/installed |
| `view/SettingsView.ets` | 「发音」分区新增速度 Slider + 音色 chips + 提示 |
| `view/UserView.ets` | 移除 TTS 区块与相关成员（含 `aboutToAppear` / `onRevisionChanged` 里的赋值、`TtsService` / `TtsVoice` / `SpeakerButton` import） |
| `common/Ui.ets` | `Chip` 增 `note` 副标题 |
| `test/WordSearch.test.ets` | 新增，登记到 `List.test.ets` |
| `docs/TODO.md`、`docs/EXECUTION_STATUS.md` | 同步 |

## 4. 测试

`WordSearch.test.ets`（新增 7 条）：

1. 用户自建词排在系统词之前
2. 完全匹配 > 前缀 > 包含
3. 大小写与首尾空格归一（走 `normWord`）
4. `limit` 截断
5. 无命中返回空数组
6. `hitFromOnline` 字段映射正确
7. `isSystemEntry`：`builtin:true` 为系统；`builtin:false + origin` 也算系统；只有 `builtin:false` 无 `origin` 才是用户词条

预期总数：**312 → 322**（WordSearch 8 条 + VoiceOrder 2 条）。`List.test.ets` 需手工登记 `wordSearchTest()` 与 `voiceOrderTest()`。

TTS 与弹层属于视图层，沿用现有惯例**不加单测**，靠真机验收。

## 5. 影响面

| 面 | 影响 |
| --- | --- |
| UI | 记录页新增搜索入口与弹层；设置「发音」分区从 2 个按钮扩成完整配置；用户页移除 TTS 区块 |
| 业务逻辑 | 新增纯逻辑模块；TTS 服务返回结构扩展（仅两个消费方） |
| 数据 | **零 DDL**；`ttsRate` / `ttsPerson` 语义不变 |
| 平台兼容 | 无新增 API；`listVoices` 已在用 |
| 网络 | 仅在本地无命中时联网，沿用 https + 域名白名单 + 512 KB 上限 |

## 6. 不做的事

- 不做「模型质量」选项（SDK 无此参数）
- 不硬编码「儿童女 / 儿童男」标签（设备无对应音色时会变成假选项）
- 不把 TTS 配置在两处都留（刚在音标开关上踩过重复控件的坑）
- 不改在线查词的白名单与解析逻辑

## 7. 验收

自动化：

1. `scripts/run-tests.ps1` → `Tests run: 322, Failure: 0`
2. `assembleHap`（debug）→ BUILD SUCCESSFUL
3. `scripts/check-i18n.ps1` → passed
4. 改动文件诊断 → 0 error 0 warning

真机：

5. 记录页搜索框可点开弹层，输入即出结果，本地命中时**不联网**（飞行模式下也能搜到）
6. 用户库的词排在系统库之前；来源标签正确（我的 / 系统 / 在线）
7. 点喇叭能发音；点行主体打开该词卡片
8. 在线命中显示「+」，点击后变成「我的」，重开弹层仍能搜到（说明已落库）
9. 搜一个不存在的词（如 `zzzz`）→ 弹层空态 + toast，不卡死
10. 输入 `a` 后快速改成 `ab`：结果不闪回旧查询（token 丢弃生效）
11. 设置 → 发音：速度 Slider 有倍率文字，改动后朗读速度立即变化；退出重进保持
12. 设置 → 发音：音色 chips 显示「女声 · N / 男声 · N」，需下载的标出来；选中后朗读声音确实变化
13. 用户页不再有朗读速度 / 朗读声音区块

## 8. 回滚

单 commit，`git revert` 即可。零 DDL，回滚后数据无残留（`ttsRate` / `ttsPerson` 仍被用户页旧 UI 使用）。

## 9. 风险

| 风险 | 缓解 |
| --- | --- |
| 音色 `person` 切到未下载的音色可能失败 | 标注「需下载」并提示，失败走 `TtsService` 既有的降级重试 |
| 在线查词在输入时被频繁触发 | 400ms 防抖 + 本地命中即停 + 请求 token 丢弃乱序回包 |
| 弹层内异步回包晚于关闭 | 关闭时 token 自增，回包到达即丢弃 |
| 设置页「发音」分区原来几乎为空，加内容后变长 | 分区内用 `Column` 分段，沿用现有 `SectionTitle` 风格 |
| 移除用户页 TTS 区块导致 `TtsService` 在该页的仅存引用消失 | 已确认 `configure` 另有 `Index.ets:309` 与设置页调用 |

## 10. 一审处置记录

| 编号 | 问题 | 处置 |
| --- | --- | --- |
| P1 | `UserView` 移除清单缺 `aboutToAppear` / `onRevisionChanged` 里的赋值与三个 import | §3 已补；实施时整块删完再清 import |
| P2 | `TtsVoice.label` 的消费方只有 `UserView` 一处（不是两处）；`description` 运行时可能缺失 | 更正；用 `typeof voice.description === 'string'` 兜底，`installed` 严格判 `=== 'INSTALLED'` |
| P3 | 按 `builtin` 分组会把「改过的内置词」错标成用户词条 | 改用 `isSystemEntry`（`builtin \|\| origin`），并单独加单测 |
| P4 | `addWord` 内部走 `findEntry`（带变形词回退），在线派生词会误报「已存在」 | 「是否已在本地」统一用 `findEntry`；失败文案按因区分 |
| P5 | 直接 `addWord` 绕过「至少一个音标 + 至少一种释义」门槛 | 加 `canAddDirectly`；不达标走 `onManualAdd` 打开 `WordLookupDialog` |
| P6 | `RecordsView` 没有 `onToast`，也没有 `aboutToDisappear` | 两者都加；防抖照抄 `DictionaryView` 的 `scheduleSearch/cancelSearch` |
| P7 | 弹层 controller 写法与关闭顺序 | 采 `DictionaryView` 的可空字段 + 按需 `new`；关闭必须 `tokens++ → close() → onOpenCards` |
| P8 | `defaultFocus` 在 `@CustomDialog` 里不可靠，项目无先例 | 改用 `getFocusController().requestFocus(id)`，`onAppear` 后延时 100ms，包 try/catch |
| P9 | i18n 必加键未列 | 已按评审清单补进 §2 与验收；所有新文案走 `this.t`，中英不同 |
| P10 | `Chip` 装不下副标题 | `Ui.ets` 增 `note`，已进变更清单 |
| P11 | 计划声称「目标 0.1.4」但 `app.json5` 仍是 0.1.3 | 头部改为「不单独提版本号」 |
| P12 | 自述与代码不符（行号、设置页并未调用 `configure`、`DictionaryIndex` 无前缀检索） | 全部更正 |

采纳的建议：

- **S1** 本地命中但缺音标/释义时，行尾给「在线补全」入口（走 `LookupService`）
- **S2** 「需下载」chip 可点，按 `person` 调 `downloadVoice`；`installEnglishVoice` 改为接受 `person`
- **S3** 音色标签与排序抽到 `logic/VoiceOrder.ets` 并单测（+2 条，总数 321）
- **S4** `englishVoices()` 只在 `aboutToAppear` 调一次
- **S5** 来源标签用「我的词条 / 系统词典 / 在线」，避开已占用的「词库」术语
- **S6** 竞态兜底：防抖 timer 清理、`addWord` 飞行中关闭丢弃、连点 `+` 加 `busy` 闸门
- **S7** 行内喇叭用 `@StorageProp('audioBusy')` 做 `canPlay`，避免叠音
- **S8** 新增模块后在 `docs/EXECUTION_STATUS.md` 记一条；架构图产物留到下次统一重生成
