# 音标补丁改动 · 双人独立审核合并报告

> 审核对象：工作区未提交改动（`git diff HEAD`），主题为「随包音标补丁」链路
> 审核日期：2026-12-13
> 参与方：审核员 A、审核员 B（各自独立完成，再行对齐）
> 合并与复核：主审（本人）

## 0. 审核范围与流程

| 阶段 | 动作 |
| --- | --- |
| 第 1 轮 | A、B 各自独立审阅同一批改动，互不可见，输出带编号问题清单 |
| 第 2 轮 | 交换结论，逐条判定「同意 / 部分同意 / 不同意」并给依据 |
| 第 3 轮 | 仅对残留分歧各做一次收尾说明 |
| 合并 | 主审复核双方证据、剔除重复、裁定级别、记录残留分歧 |

改动清单：

| 文件 | 性质 |
| --- | --- |
| [app.json5](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/AppScope/app.json5#L4-L5) | 版本 0.2.2/1006 → 0.2.4/1008 |
| [AppStore.ets](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/AppStore.ets#L186-L191) | 启动编排新增 `applyIpaPatch` |
| [DictionaryStore.ets](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L411-L478) | 新增 `applyIpaPatch()` / `copyWithIpa()` |
| [DictionaryView.ets](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/view/DictionaryView.ets#L285-L300) | `allEntries()` 排序重写 |
| `Words/src/main/resources/rawfile/ipa_patch.json` | 3636 条，381,314 B（新增） |
| `tools/ipa-normalize.js` 等 + `docs/ipa-*.md`、`ipa-fix-list.csv` | 生成器与配套报告（新增） |
| [release-process.md](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/docs/release-process.md#L14-L14) | 版本号同步（仅部分） |

## 1. 结论

**两位审核员一致：当前状态不建议合入。** 两人最终结论一致（B 在第 2 轮把自己的总评从「严重但可用」上调为与 A 相同的「阻断」）。

分三层看：

1. **数据层是干净的**。补丁条目数、改前值比对、CSV 与 JSON 一致性、生成器归一化口径，双方各自独立验证后结论相同，未发现数据错误。
2. **机制层有硬伤**。补丁把 3636 条系统词变成「用户编辑副本」，而项目里「音标待规范 / 词条规范 / 已修改标签」全部以 `builtin` 为判据，语义被整体击穿。
3. **工程层有风险**。首启主线程同步做 O(n²) upsert + 二次解析 6.3 MB 随包词典；补丁不可撤销、不可升级。

## 2. 合并后的问题清单（已去重、定级）

| # | 级别 | 问题 | 来源 | 复核 |
| --- | --- | --- | --- | --- |
| P1 | **阻断** | 补丁副本击穿「音标待规范 / 词条规范」语义 | A1（阻断）、B1（严重→第 2 轮上调阻断） | 已核实 |
| P2 | **严重** | 121 条专名/缩写显示被强制小写 | A2（严重）、B4（一般→上调严重） | 已核实 |
| P3 | **严重** | 补丁不可撤销、不可升级 | A3（严重）、B3（严重） | 已核实 |
| P4 | **严重** | 首启 O(n²) upsert + 二次解析 6.3 MB 词典 | A4（严重）、B2（严重） | 已核实 |
| P5 | 一般 | 字母分类桶排序未同步 + 3636 条误标「已修改」 | A5、B5（互补） | 已核实 |
| P6 | 一般 | 用户词库备份凭空多 3636 条副本 | B6（一般，A 原列为未确认） | 已核实 |
| P7 | 一般 | 版本号/报告数字半更新 | A6（一般）、B7（建议） | 部分不成立，见下 |
| P8 | 建议 | 副本丢 `level` 字段 | A7、B8 | 已核实（定级有分歧，见 D4） |
| P9 | 建议 | 相关 .ets 均超 300 行红线 | A8、B9 | 已核实 |
| P10 | 提示 | 与既有产品约定冲突：裸 `ɔ` 明确「不自动归一化」 | 主审新增 | 已确认并修正数据，见 §7 |
| P11 | 提示 | 升级后 `dict_edit` 表新增 3636 行 | 主审新增 | 已核实 |

### P1 阻断｜补丁副本击穿「音标待规范 / 词条规范」语义

证据（[DictionaryView.ets](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/view/DictionaryView.ets#L278-L283)）：

```ts
private specEntryMatches(entry: DictEntry): boolean {
  if (this.specDone === SPEC_DONE_DONE) {
    return !entry.builtin && this.typeMatches(entry.word);
  }
  return entry.builtin && this.typeMatches(entry.word);
}
```

```ts
// DictionaryView.ets:340 —— 已有副本的原词条直接从「音标待规范」里剔除
if (entry.builtin && replaced.has(normWord(entry.word))) {
  continue;
}
```

而 [DictionaryMerge.ets](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/logic/DictionaryMerge.ets#L52-L59) 会用副本整条替换系统词条（`effective = edit`），于是补丁命中的词全部变成 `builtin === false`。

影响：
- 「待规范」列表：约 239 条中约 225 条被补丁覆盖，列表剩约 14 条（A、B 第 3 轮已统一为「239 → 约 14」，B 原先的「清空」表述已撤回）。
- 「已规范」计数：[reloadSpec](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/view/DictionaryView.ets#L591-L602) 按 `!entry.builtin` 计 done，计数从个位数跳到 3636，语义反转。
- 结果：本该人工看的词（补丁没修干净的）反而从待办里消失，而修好的词进了「已规范」——同一行标签与所在 tab 自相矛盾。

建议：给补丁副本加显式来源标记（如 `patchVersion`），判定改为「用户手工编辑过的副本」而非 `!builtin`；或把补丁做成运行时音标覆盖层，不写 `dictionaryEdits`。

### P2 严重｜121 条专名/缩写显示被强制小写

证据（[DictionaryStore.ets:465-477](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L465-L477)）：

```ts
const copy: DictEntry = {
  word: normWord(entry.word),
  ...
  origin: origin
};
```

列表直接渲染 `Text(entry.word)`（[DictionaryView.ets:1249](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/view/DictionaryView.ets#L1249-L1249)），而 `mergeDictionaryEntries` 用副本替换原词条，因此显示值即副本的 `word`。

主审复核（只读统计）：补丁 3636 条中，`normWord(word) !== word` 的有 **121 条**，例如 `A level → a level`、`CD-ROM → cd-rom`、`Alzheimer's Disease → alzheimer's disease`、`Antarctica`、`B.C.`、`Buddhism`。

附带影响：`origin === normWord(word)` 后，[DictionaryView.ets:1307](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/view/DictionaryView.ets#L1307-L1307) 的「替代原词条」提示对这 121 条不再出现（A 提出，主审认为属预期副作用，不计为独立缺陷）。

**已排除的加重项**：主审额外核查了发音链路，[WordAudioFiles.ets:40-47](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/WordAudioFiles.ets#L40-L47) 用 `map.get(normWord(word))` 取音频，大小写不敏感，因此这 121 条**不会**导致发音失效。问题限于显示与搜索展示。

建议：`word: entry.word`，仅 `origin` 用归一化键。

### P3 严重｜补丁不可撤销、不可升级

证据（[DictionaryStore.ets:442-450](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L442-L450)）：

```ts
if (item.ipa !== undefined && item.ipaBefore !== undefined && entry.ipa === item.ipaBefore) {
  nextIpa = item.ipa;
}
```

以及 [deleteWord:535-543](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L535-L543) 删除副本时只从 `dictionaryEdits` 移除记录。

影响：
- 用户删掉某条副本「恢复系统音标」，下次启动 `before` 又匹配（此时是系统原值）→ 副本被重建，撤销无效。
- 补丁无版本号。若 v2 修正错误，`ipaBefore` 仍按系统原值写，而已打过补丁的词当前值是改后值 → 静默跳过，旧值永久残留。报告中自列的「确定错误 49 + 待确认 73」无法通过后续补丁交付。

建议：meta 存 `ipaPatchVersion`，`before` 校验改为「等于系统原值或上一版补丁值」；提供「清除音标补丁」入口。

### P4 严重｜首启 O(n²) upsert + 二次解析 6.3 MB 词典

证据：
- [upsertDictionaryEdit:312-321](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L312-L321) 每条都线性扫 `dictionaryEdits`，且比较键走 `editOriginOf → normWord`（含正则）。3636 条累计约 660 万次比较。
- [mergeBundledFromDisk:78-89](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L78-L89) 合并后立即 `releaseBundled()`；`applyIpaPatch` 结尾调 `mergeBundledDictionary()`（`:458`），经 [bundledEntries:110-117](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L110-L117) 重新 `getRawFileContentSync` + `JSON.parse` 一次 `pep_dictionary.json`（6,352,518 B）。

双方独立测得同一量级：桌面同构循环约 396 ms（B），设备主线程估 1–3 s（A/B 一致）。且补丁之后每次启动仍会读 381,314 B、解析并遍历 3636 条（幂等只保证不写库，不保证不做功）。

建议：先建 `Map<origin, copy>` 一次性写入；已应用则用版本标记整体跳过；补丁应用延后到首帧之后或移入 TaskPool。

### P5 一般｜分类桶排序未同步 + 「已修改」标签误标

证据：
- [DictionaryView.ets:536-550](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/view/DictionaryView.ets#L536-L550) 字母分类分支仍是 `return custom.concat(builtin);`，未纳入本次 `allEntries()` 的新判定 → 选任意字母时 3636 条副本又挤到该桶最前，字母序错乱。本次改动只修好了「全部」页。
- [:1288-1289](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/view/DictionaryView.ets#L1288-L1289) 只要 `origin` 非空就打 `Tag('已修改')` → 3636 条用户从未编辑过的词全部被标成「已修改」。

建议：抽出统一的 `isPatchedCopy(entry)` / `isSystemLike(entry)` 供两处复用；补丁副本另用「音标已规范化」标签。

### P6 一般｜用户词库备份膨胀

证据（[BackupBundle.ets:163-177](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/logic/BackupBundle.ets#L163-L177)）：`entries: state.dictionary.filter(!builtin)` 与 `edits: state.dictionaryEdits.slice()` 各含 3636 条。

影响：导出「用户词库」凭空多 3636 条自动生成副本，两份合计约 3.0–3.7 MB（A 估算 3 MB，B 实测单份序列化 1,949,314 B）。恢复路径本身自洽（[applyUserWords:217](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/logic/BackupBundle.ets#L217-L217)），故定级一般而非严重。

建议：导出时剔除补丁副本，或改存补丁版本号由 App 再生。

### P7 一般｜版本号与报告数字半更新

- [release-process.md:14](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/docs/release-process.md#L14-L14) 已改 0.2.4/1008，但 [:50-51](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/docs/release-process.md#L50-L51) 仍写 `1006`、`0.2.2` —— 成立，已修。
- `docs/ipa-report-uk.md`、`ipa-report-us.md` 仍是补丁 3500 条时的快照且未标时点 —— 成立，已补口径说明。
- **`docs/ipa-user-dict-report.md:171/180` 的「数字错误」不成立**：主审用 `tools/ipa-online.json` 复算，216 条中「英式缺、美式有」8 条、「英式有、美式缺」109 条、「两栏都缺」99 条（这 99 条在该文件里英、美两栏均已填值，正是整条替换项），可信度 high 193 / medium 21 / none 2。报告写 109/99 与「218 条核对记录、low 1、none 3」是**两个口径**（218 条核对记录扣掉 2 条 apply=no 后为 216 条，low 1 被剔除、none 3→2），数字自洽。两位审核员都按「同一文件同一口径」比对，因而误判为错数据。

### P8 建议｜副本丢 `level` 字段

`copyWithIpa` 未复制 `level`（[Models.ets:76](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/model/Models.ets#L76-L76)），3636 条被补丁词全部带 level、副本全部丢失。当前仅备份回写消费（[BackupBundle.ets:415](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/logic/BackupBundle.ets#L415-L415)），且 `updateWord` 早有同样遗漏，属既有缺陷被放量。建议补 `level: entry.level` 并顺手修 `updateWord`。

### P9 建议｜文件体量超红线

`DictionaryView.ets` 1616 行、`AppStore.ets` 1195 行、`DictionaryStore.ets` 558 行，均超项目 300 行红线。A、B 建议一致：补丁读写抽成 `data/store/IpaPatchStore.ets`，规范列表计算下沉 ViewModel。

### P10 提示（主审新增）｜与既有产品约定冲突

项目既有约定：英式音标含裸 `ɔ` 的词条「既可能是 /ɒ/ 也可能是 /ɔː/，**不做自动归一化**，仅提供人工修订入口」。本次补丁自动改了 9 条（`betting shop`、`by-product`、`CD-ROM`、`death squad`、`food processor`、`ice hockey`、`op. cit.`、`comic book`、`unheard of`），等于用批量脚本替代了当时刻意保留的人工判断。审核员只在机制层面提到「待规范列表被影响」，未指出这是**决策层面的反转**，需要产品确认。

### P11 提示（主审新增）｜`dict_edit` 表新增 3636 行

`dictionaryEdits` 会落库（[AppDatabase.ets:638](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/AppDatabase.ets#L638-L638)、[:682](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/AppDatabase.ets#L682-L682) 走 `syncDictionary('dict_edit', ...)`）。升级后该表新增 3636 行、含完整释义与例句文本，且每次启动 `syncDictionary` 需逐行 diff；同时内存里 `state.dictionary` 与 `state.dictionaryEdits` 各存一份同内容副本。两位审核员都未量化这一项。

## 3. 双方一致确认「无问题」的部分

以下为两份独立结论的交集，主审抽查后采信：

1. **数据自洽**：`total = 3636 = items`；3636 个词全部命中词库；`ipaBefore/ipaUsBefore` 与 `pep_dictionary.json`（7892 条）逐条相等（0 条不符）；无重复键、无空改后值。
2. **文档主指标与数据吻合**：英式 674（441+233）、美式 3403（441+2962），`ipa-online.json` 216 条与文档一致。
3. **CSV 与 JSON 一致**：`ipa-fix-list.csv` 3636 数据行全为 `apply=yes`，与 JSON 条目 1:1、四列取值一致。
4. **生成器口径**：`ipa-normalize.js` 键归一 `trim().toLowerCase()` 与 `normWord` 等价；`writePatch` 对清单漂移有硬校验，可重复执行。
5. **ArkTS 红线**：新增代码无 `any/unknown/as any`、无解构、`catch (error)` 未标类型、无动态属性访问、无 `@ohos.*`；`JSON.parse(text) as IpaPatchFile` 与既有 `DictionaryStore.ets:101` 写法一致；未混用 V2 状态管理。
6. **分层**：读写都在 Model 层（`data/store`），`AppStore` 只做启动编排，View 仅改排序，无 View 直调 DAO。
7. **`allEntries()` 新实现正确**：own/rest 为完整分区，无丢词、无重复。
8. **幂等与用户保护成立**：二次启动 `applied = 0` 不写库；用户改过音标的副本因 `before` 不等被跳过；用户自建同名词被 [:439](file:///c:/Users/Hank/DevEcoStudioProjects/Memorize/Words/src/main/ets/data/store/DictionaryStore.ets#L439-L439) 显式跳过；`host.demo` 提前返回 0。

## 4. 残留分歧记录

第 3 轮后仍有 4 项未收敛，如实记录：

### D1 文档问题定级（A：一般 ／ B：建议）

- 事实认定：**双方共同的证据前提有误**。主审复算 `tools/ipa-online.json` 后确认 109/99 与 `low 1 / none 3` 都是正确口径，`ipa-user-dict-report.md` 无需改数字（详见 P7）。
- A 立场：`ipa-report-uk/us` 认可为「v1 时点快照，补标注即可」，但认定 `ipa-user-dict-report.md:171/180` 是错数据，应算一般。
- B 立场：两份报告本就是 3500 条口径的快照，「补『截至 X 日』即可」，定建议。
- 未收敛原因：双方对「历史快照」与「当前数据错误」的边界判断不同。
- 合并处理：数字错误一项作废；剩下的只有「快照是否要标注」的分级差异，主审裁定**建议**（不影响功能，仅文档口径）。

### D2 性能修复主次（A：延后/分批 ／ B：Map 索引 + 版本标记优先）

- A 主张：`mergeBundledFromDisk:78-89` 的 `releaseBundled()` 是刻意的内存策略，复用 `bundledDictionary` 会让约 6.3 MB 常驻，应延后/分批。
- B 主张：主修应是 Map 索引 + 版本号跳过重跑，A 的「首帧后/分批」可作备选，二者不互斥。
- 未收敛原因：双方对「首要修法」排序不同；B 已部分接受 A 的顾虑。
- 合并处理：两项都写进建议，均为必须项，不排序。

### D3 「待规范」残留计数口径（1635 ／ 1638 ／ 983）

- B：1635 条（全库 `ipaUs` 命中 `oʊ|ɝ|ɚ`）。A：1638 条（含裸 `ɔ` 与连写判定）。
- 主审复算：仅统计补丁条目内 `ipaUs` 命中 `oʊ|ɝ|ɚ` 为 **983 条**。
- 未收敛原因：三者统计口径不同（全库 vs 补丁内、是否计入 `ɔ`、是否计入连写），且**三方都未复刻 `hasOverlongTranscription` 的分词逻辑**。
- 合并处理：该数字不具验收效力。需要以 `ipaNeedsNotationReview` / `needsUsIpaReview` 的真实实现复算后才能作为验收标准。

### D4 `level` 字段定级（双方互换立场，未收敛）

- 第 3 轮：A 从「一般」让步到「建议」，B 从「建议」让步到「一般」，两侧恰好互换，未形成一致。
- 合并处理：主审裁定为**建议**。依据：唯一消费点是备份回写，且 `updateWord` 早有同样遗漏，不构成本次回归的独立风险。

### 已消解的分歧（备查）

| 分歧 | 消解结果 |
| --- | --- |
| 待规范列表「清空」vs「239→约14」 | B 撤回「清空」，统一为 239→约 14 |
| B1 定级 严重 vs A1 阻断 | B 第 2 轮上调为阻断，与 A 一致 |
| B4 定级 一般 vs A2 严重 | B 上调为严重，与 A 一致 |
| B6 定级 建议 vs A 一般 | B 上调为一般，与 A 一致 |
| 备份体积 3 MB vs 3.7 MB | 均为估算/实测差异，不影响定级，取区间 3.0–3.7 MB |
| `level`/`ɔ` 的 `updateWord` 既有缺陷 | 双方一致：不计入本次回归，但建议顺手修 |

## 5. 主审复核意见

**采信情况**：P1–P9 全部抽查代码后采信，未发现两位审核员的误报；对 A 的「阻断」定级认可（机制击穿既有功能，非风格问题）。

**对双方结论的修正**：

1. **A2 的影响面应缩小**：A 未核查发音链路，B 也未核查。主审确认 `WordAudioFiles.ets` 走 `normWord` 查表，121 条小写**不会**导致发音失效，问题限于显示与展示一致性——但这不改变「严重」定级，因为词典页是核心界面。
2. **A 的「替代原词条提示失效」不单列为缺陷**：`origin === word` 时不显示该提示属预期行为。
3. **D3 的计数不能当验收指标**：三个数字口径互不相同，任何一方都未复刻真实判定函数。
4. **双方都漏了产品决策层问题（P10）与 `dict_edit` 落库（P11）**，已补入。
5. **A6 / B 的「报告数字错误」是误报**：两人用同一文件同一口径比对，忽略了报告里 218 条核对记录与 216 条最终条目是两个口径。主审复算后撤销该项。

**仍需人工确认的点**：

| 项 | 待确认内容 |
| --- | --- |
| P10 | 「裸 `ɔ` 不自动归一化」这条既有约定是否仍然有效？若有效，本补丁的产品前提不成立 |
| 版本跳号 | 0.2.2/1006 → 0.2.4/1008，跳过了 0.2.3/1007，是否为有意为之 |
| D3 | 需要真实函数复算，不宜用正则近似值验收 |
| 实机性能 | 两位审核员都未上机，P4 的 1–3 s 为桌面同构推算 |
| 补丁后 `ipaNeedsNotationReview` 的完整命中 | 同上，需真实函数复算 |

## 6. 建议处置顺序

1. 先定 P10：若「不自动归一化」的约定仍有效，整个补丁方案需要重新设计（改为运行时覆盖层或只做提示）。
2. 修 P1：给副本加来源标记，`specEntryMatches` / `ipaEntries` / `reloadSpec` 改判据。
3. 修 P2：`copyWithIpa` 改 `word: entry.word`。
4. 修 P4 + P3：Map 索引、版本号跳过、撤销入口；性能与可回滚一起做。
5. 修 P5 + P6 + P11：分类桶复用同一判定、备份剔除副本、评估 `dict_edit` 落库必要性。
6. 收尾 P7 + P8 + P9：文档版本与数字、`level`、文件拆分。

---

**数据来源说明**：本报告中 3636 / 121 / 1 / 381,314 B 为主审只读复算值；6,352,518 B、7892 条、674 / 3403、396 ms 为 A、B 独立测得的同源数值；标注「近似」的数字（约 14、1635、1638、983）均未复刻真实判定函数，仅用于判断量级。

## 7. 处置结论（2026-12-13）

按项目负责人决定：**不改应用代码逻辑，补丁仍在运行时写进用户词库副本；验证通过后只改数据**——用脚本把补丁结果覆盖到 `pep_dictionary.json`，覆盖前强制备份。

| 编号 | 处置 |
| --- | --- |
| P1 | 暂不处理（已知副作用：补丁副本会让「待规范 / 已规范」计数与标签错位；固化进系统词库后该副作用自然消失） |
| P2 | 暂不处理（固化后 `word` 取系统原拼写，121 条小写问题随之消失） |
| P3 | 由数据脚本替代：`tools/ipa-write-dict.js` 幂等，重复执行不会二次改写 |
| P4 | 暂不处理（首启开销保留；固化后补丁链路整体下线） |
| P5 / P6 / P11 | 同 P1，随固化消失 |
| P7 | 已修：`release-process.md:50-51` 的 1006/0.2.2 → 1008/0.2.4；两份旧报告补「在线补齐前的快照」说明；`ipa-user-dict-report.md` 的 109/99 与 `low 1 / none 3` 经复算**无误**，未改 |
| P8 | 暂不处理 |
| P9 | 未改代码，不涉及 |
| P10 | 已确认（2026-12-13）：允许自动归一化，但逐条以词典为准。`food processor` 英式应为 `/ˈfuːd ˌprəʊsesə/`（`əʊ` 非 `ɒ`），已改回；`code of conduct` 原值 `/kəudɒvˈkɔndʌkt/` 缺词间边界且 `conduct` 未改，已按 Cambridge 修正为 `/ˌkəʊd əv ˈkɒndʌkt/`。补丁内英式裸 `ɔ` 残留为 0 |

### 数据固化脚本

`tools/ipa-write-dict.js`：

```
node tools/ipa-write-dict.js            # 只检查，打印命中数/待改写数/异常项
node tools/ipa-write-dict.js --write    # 备份到 tools/ipa-backup/ 后覆盖系统词库
```

- 只改 `ipa` / `ipaUs` 两个字段，其余字段与顺序、1 空格缩进、结尾换行均保持原样。
- 逐条比对 `ipaBefore`：当前值等于改后值视为「已应用」，等于改前值才写入，其他情况记为「改前值不符」并跳过。
- 出现「未命中」或「改前值不符」时默认中止写入（需 `--force` 才跳过继续），避免半套数据落进系统词库。
- 备份默认放 `tools/ipa-backup/`，不放在 `rawfile/` 内，避免备份文件被打进安装包。

实测：命中 3636 / 未命中 0，英式 674 处、美式 3403 处；写入后复查为「待改写 0 处、已应用 4077 处」，其他字段差异 0。

### 固化结果（2026-12-13 已执行）

- 备份：`tools/ipa-backup/pep_dictionary.20261213-191309.json`（6,352,518 B，与原文件等长）
- 覆盖：`pep_dictionary.json` 英式 674 处、美式 3403 处，共 4077 处；条数仍为 7892，其他字段差异 0，缩进与结尾换行保持原样
- 复查：`node tools/ipa-write-dict.js` → 待改写 0、已应用 4077
- 连带效果：App 侧补丁链路已删除，启动时不再写用户词库副本，P1/P2 等副本副作用随之消失

### 补丁链路移除（2026-12-13 已执行）

补丁只是「先在用户词库验证、再固化」的过渡手段，数据已进系统词库，运行时绑定全部撤掉：

- 删除 `Words/src/main/resources/rawfile/ipa_patch.json`、`tools/ipa-normalize.js`、`tools/ipa-write-dict.js`（补丁生成器与一次性固化脚本；核对依据保留在 `docs/ipa-fix-list.csv` 与 `tools/ipa-online.json`）
- 删除 `DictionaryStore.applyIpaPatch()` / `copyWithIpa()` / `IpaPatchItem` / `IpaPatchFile` 与 `IPA_PATCH_FILE` 常量
- 删除 `AppStore.init()` 里的 `applyIpaPatch` 调用
- 保留 `purgeRedundantEdits()`：清理早期版本已写出的、与系统词条内容完全一致的副本
- `MEANING_SEED_VERSION` 升到 `mr-2026-12-13`，换清单时清掉上一版自动并入的条目（已修好的词不再挂在「待规范」）
- 构建与单测：`Tests run: 686, Failure: 0`