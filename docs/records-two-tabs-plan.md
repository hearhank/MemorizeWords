# 记录页二次重构：两 tab + 四过滤（实施计划 v2）

> 目标版本：0.1.4　基线：commit `76ce216`（0.1.3）
> 前序：`docs/records-rework-plan.md`（0.1.3 的三 tab 重构，本文取代其 §2.1 / §2.2）
> v1 一审：PASS_WITH_REQUIRED_CHANGES（P1–P5 必改 / S1–S8 建议）
> v2 已落入 P1–P5 与 S1–S8 全部条目，落盘为 `docs/records-two-tabs-plan.md`。
> v3 用户复核：“取消收藏后不马上消失就应当给反悔机会”——收藏页星标改为开关，取消后行留在原位，再点即恢复；行到下次 `refresh()` 才消失。

## 0. 需求原文

1. 记录页面显示当天学习的所有单词、短语和音标，默认按学习时间倒序排列。
2. 增加过滤功能，包括当天出错的项、当天毕业的词、其它。出错的项按出错次数倒序，毕业的词按毕业时间倒序，其它按学练时间倒序。
3. 收藏列表保留，但收藏来源是当天能学的所有内容（单词、音标和短语）。

## 1. 决策记录（三轮 grilling 收敛）

| 编号 | 决策 | 取舍理由 |
| --- | --- | --- |
| D1 | 主列表范围 = **学习池全部**（未毕业词 + 当天音标集合 + 今天抽查过的词 + 待补考词），不限于"今天真正作答过的" | 用户原话"学习池里面所有单词、短语和音标"；也保住待补考/未学词的可见性 |
| D2 | **2 个 tab**：`学习池` + `收藏`；"今天毕业"降级为过滤 chip | 需求 2 把毕业列为过滤项，与独立 tab 重复 |
| D3 | 收藏 tab 保留**全量历史**收藏；两个 tab 的星标都是开关；取消后行**不立即消失**（给反悔窗口），原位再点即恢复；行到下次 `refresh()` 才消失 | “保留”与“来源限定”同时成立；若无星标则收藏无法撤销；行若立即消失会连反悔机会一起取消（v3） |
| D4 | "出错次数" = `error_count` **跨天运行余额**（错 +1、对 −1、连对 3 清零），不新增当天计数 | 需求 2 的"按出错次数倒序"沿用已定语义；加 `day_error` 列会与"答对减一"自相矛盾 |
| D5 | 短语 = 含空格的词条（沿用 `DictionaryView.isPhrase`），不加 `ItemKind`、不加行内标签 | 数据层无短语 kind；记录页展示需求与单词完全一致 |
| D6 | `全部` = 学习池 ∪ 当天毕业 | 保证"全部 ⊇ 每个子集"，否则切到毕业再切回全部会像丢数据 |
| D7 | 三个过滤**互斥**，优先级 `毕业 > 出错 > 其它` | 用户明确选择。**2026-11-29 改判：过滤名改为 `薄弱项`，判定从 `errorCount > 0` 改为 `errorCount >= correctCount`**（只错一次但对过很多次的词不再算薄弱），互斥完备性靠共用的 `isWeak` 保证。 |
| D8 | 当天毕业的行给：毕业时间 + 喇叭 + 收藏，**不给练习** | 经一审核实：`startMixedPractice` 走 `noRound = true`，`applyCheckOutcome` 在 `noRound` 时首行返回，`applyStatCount` 按 `graduatedOf` 分派到 `graduated_word` 且宿主缺失时静默跳过 —— 因此**不会**污染毕业/补考链路，真实后果只是给毕业词的 `×N` 加一笔。仍不给按钮是产品选择：毕业词不该靠练习页反复练，抽查与补考由系统调度 |
| D9 | 主 tab 名称保持 `学习池` | 与设置页说明、`docs/daily-learning-plan.md` 术语一致。**2026-11-29 改判：tab 改为 `学习列表`、过滤 `出错` 改为 `薄弱项`**，理由："池"是对内部数据结构的称呼，不是用户语言；筛出的是弱项而不是错误条目。
| D10 | "当天毕业"的行在 `全部` 里**整体沉底**，不参与时间排序；组内按毕业时间倒序 | 用户明确选择 |
| D11 | 毕业行显示 `×N` / `✓N` 的判据与池行一致（值 > 0 才显示） | 统一判据比按来源特判更难写错 |
| D12 | 收藏入口的"来源限定"**只作用于记录页**；词典页、卡片组、搜索结果的收藏按钮不动 | 全应用收窄是产品级行为倒退 |
| D13 | 文档新开本文件，`records-rework-plan.md` 头部加一行指向 | 保留三轮评审记录的可追溯性 |

### 1.1 一审处置记录

| 编号 | 问题 | 处置 |
| --- | --- | --- |
| P1 | `filter` 回调参数未标类型，ArkTS 编译不过 | §4.1 全部改为 `(entry: PoolEntry) =>` |
| P2 | 验收判据写成 `309+` 等于没判 | 改为硬数字 `Tests run: 309`（删 2 增 4） |
| P3 | 收藏 tab 取消后立即重算 → 行上移 → 连点误删邻行 | 星标只翻不重算缓存，行留到下次 `refresh()` 才消失；v3 进一步把只取消的守卫改成开关（允许反悔） |
| P4 | `daily-learning-plan.md:184`、`TODO.md:118` 会漏改 | 写进 §4.4 的显式清单 |
| P5 | 副标题口径矛盾；`sourceLabel` 的毕业分支不可达；新增 i18n 文案未枚举 | §2.3 定优先级，§4.2 给文案表，`sourceLabel` 不加毕业分支 |
| S1 | `libraryRank` 用 `indexOf`，比较器内 O(m)，实际是 O(n log n × m) | §4.1 改为排序入口折一次 `Map` |
| S2 | `poolTargets()` 在 `ForEach` 每行重建 | §4.2 三个目标数组在 `refresh()` 预算 |
| S3 | "其它"依赖 `errorOf` 钳位才完备 | 改成互补条件 `!(errorCount > 0)`，并加脏数据用例 |
| S4 | `'graduate'` 与 `'graduated'` 命名易混 | source 改用 `'grad_today'` |
| S5 | D8 的理由不成立 | D8 理由改写（见上） |
| S6 | chip「毕业」与 ChartView「已毕业」术语不一致 | 保留 chip 用「毕业」：ChartView 的「已毕业」是**累计**指标，chip 是"今天毕业的"过滤，概念不同；§4.4 注明 |
| S7 | 验收 11 不可判定 | 改为"点第 k 行练习，第一题 key 必须等于第 k 行 key" |
| S8 | 删 `graduatedToday` 后测试 `CardTarget` import 变未使用 | §4.3 列出 |

## 2. 最终行为

### 2.1 两个 tab

| tab | 内容 |
| --- | --- |
| 学习池 | `U` = 学习池（未毕业词 ∪ 当天音标集合 ∪ 今天抽查过的词 ∪ 待补考词）∪ 当天毕业的词 |
| 收藏 | 全量历史收藏，最后收藏的在最前（沿用 `favoriteItems`）；星标只能取消 |

`U` 内 `(kind, key)` 唯一，优先保留顺序 `补考 > 当天毕业 > 抽查 > 音标 > 未毕业`。

### 2.2 四个过滤（仅学习池 tab）

| chip | 判据 | 排序 |
| --- | --- | --- |
| 全部（默认） | `U` | 非毕业行：`lastAt` 倒序；`lastAt = 0` 排尾 → 库内顺序 → `key`。毕业行：整体沉底，组内 `graduatedAt` 倒序 → `key` |
| 出错 | `source !== 毕业 && errorCount > 0` | `errorCount` 倒序 → `lastAt` 倒序 → `key` |
| 毕业 | `source === 毕业` | `graduatedAt` 倒序 → `key` |
| 其它 | `source !== 毕业 && !(errorCount > 0)` | 同「全部」的非毕业行口径 |

- 互斥且完备：`毕业 ∪ 出错 ∪ 其它 = U`，任意两项无交集
- 「其它」写成 `!(errorCount > 0)` 而非 `errorCount === 0`：即使将来某处构造 `PoolEntry` 漏过 `errorOf` 钳位（负数 / NaN），条目也不会从三个过滤里同时消失
- 抽查行（`lastCheckAt ∈ 今天`，但 `graduatedAt` 不是今天）不属于"毕业"，按池行处理

### 2.3 行内容

- 主标题：单词/短语原形，或音标符号（`displayPhoneme`）
- 单词/短语行尾随音标（`ipaFor` + 当前用户口音）
- `×N`：`errorCount > 0`，琥珀色 `Palette.warning` / `warningSoft`
- `✓N`：`correctCount > 0`，绿色 `Palette.success` / `successSoft`
- 副标题**按此优先级取一个**（顺序不可调换，见 P5）：
  1. `source === POOL_SOURCE_GRAD_TODAY` → 毕业时刻 `clockText(entry.graduatedAt)`，色 `Palette.sub`
  2. `kind === PHONEME` → 两个例词（`PHONEMES.fallback.slice(0, 2)`，` · ` 连接），色 `Palette.sub`
  3. `sourceLabel(source)` 非空（抽查/补考）→ 该标签，色 `Palette.primary`
  4. 其余 → 不渲染副标题
- 短语不额外标记（D5）

### 2.4 行操作

| 位置 | 星标 | 喇叭 | 练习 | 点击主体 |
| --- | --- | --- | --- | --- |
| 学习池·非毕业行 | 可增可删 | 可用 | 有 | 打开卡片组 |
| 学习池·毕业行 | 可增可删 | 可用 | **无** | 打开卡片组 |
| 收藏 tab | 开关（取消后不立即消失，原位再点即恢复） | 可用 | 无（现状） | 打开卡片组 |

### 2.5 分页与状态

- 每页 20 条，两个 tab 与四个过滤共用一套页码
- 切 tab、切过滤 → 回第 1 页
- 换用户 → tab 回 `学习池`、过滤回 `全部`、页码回 1
- 同一用户内的数据变更（收藏开关、练习返回）**不清页码**（现状保留）

## 3. 数据与迁移

**零 DDL 变更，零 `DB_VERSION` 变更。**

`item_state.lastAt` / `phoneme_state.lastAt` / `graduated_word.graduatedAt` / `graduated_word.lastCheckAt` / 四组计数列全部已存在（`data/RowShape.ets` 列清单）。备份、恢复、覆盖安装、跨零点均不受影响。

## 4. 代码变更

### 4.1 `logic/TodayPool.ets`

新增常量（S4：source 与 mode 不用同形字符串，避免自动补全误选后静默返回空列表）：

```ts
export const POOL_SOURCE_GRAD_TODAY: string = 'grad_today';
export const POOL_GRADUATED: string = 'graduated';
```

`PoolEntry` 增加字段：

```ts
export interface PoolEntry {
  kind: ItemKind;
  key: string;
  source: string;
  errorCount: number;
  correctCount: number;
  lastAt: number;
  graduatedAt: number;   // 仅 POOL_SOURCE_GRAD_TODAY 非 0
}
```

`PoolEntry` 的唯一生产者是本文件的 `push()`，5 个构造点漏字段是**编译错误**（ArkTS 结构检查），不会静默 `undefined`。

`poolEntries(state, userId, dayPhonemes, dayStart, dayEnd)` —— **签名不变，语义扩为"记录页全集 U"**：

- 单个 `graduatedWords` 循环内按 `pendingRecheck → 当天毕业 → 抽查窗口` 顺序判定，命中即 `push` 并 `continue`
- 当天毕业分支：`graduated === 1 && graduatedAt ∈ [dayStart, dayEnd)`，`source = POOL_SOURCE_GRAD_TODAY`，`graduatedAt` 原样带上，`lastAt = lastCheckAt > 0 ? lastCheckAt : graduatedAt`
- 非毕业分支的 `graduatedAt` 一律填 0
- 其余三个来源（音标集合、`itemStates`）不变

删除 `graduatedToday()`（一审已确认：全仓调用点只有 `RecordsView` 三处与测试两处，无备份 / 报告页消费）。

`filterEntries(list, mode)` 增三个分支（P1：回调参数必须显式标注类型）：

```ts
if (mode === POOL_GRADUATED) {
  return list.filter((entry: PoolEntry) => entry.source === POOL_SOURCE_GRAD_TODAY);
}
if (mode === POOL_ERROR) {
  return list.filter((entry: PoolEntry) =>
    entry.source !== POOL_SOURCE_GRAD_TODAY && entry.errorCount > 0);
}
if (mode === POOL_OTHER) {
  return list.filter((entry: PoolEntry) =>
    entry.source !== POOL_SOURCE_GRAD_TODAY && !(entry.errorCount > 0));
}
return list.slice();
```

`sortEntries(list, mode, libraryOrder)`：

- 分支布尔值在 `sort()` **外**算一次（现状是每次比较都比字符串）
- 库内顺序折成 `Map<string, number>` 一次（S1：现状 `libraryRank` 在比较器内 `indexOf`，n≈140 / m≈1e4 时每次刷新约 2×10⁷ 次字符串比较）；签名不变，测试传 `[]` 不用改
- 四个分支：
  - `POOL_GRADUATED`：`graduatedAt` 倒序 → `key`
  - `POOL_ERROR`：`errorCount` 倒序 → `lastAt` 倒序 → `key`
  - `POOL_OTHER`：现有非出错分支
  - `POOL_ALL`：先按 `source === POOL_SOURCE_GRAD_TODAY` 分组（毕业组在后）；毕业组内 `graduatedAt` 倒序 → `key`；非毕业组走现有 `lastAt` 倒序 / 0 排尾 / 库内顺序 / `key`

`libraryOrderOf` 保持返回 `string[]`（`RecordsView` 与测试都传数组）。

### 4.2 `view/RecordsView.ets`

常量与状态：

- 删 `TAB_GRADUATED`；新增 `MODE_GRAD = POOL_GRADUATED`
- `@State` 删 `graduatedCache`
- `@State` 新增两个预算好的目标数组（S2：现状 `poolRow(this.poolTargets(), ...)` 在 `ForEach` 的 itemGenerator 里逐行重建，20 行 × 140 条 = 每帧约 2800 次对象分配）：
  - `poolTargetList: CardTarget[]` —— 打开卡片组用，含毕业行
  - `practiceTargetList: CardTarget[]` —— 练习用，去掉毕业行
- 新增 `practiceIndexList: number[]`？**不需要**：`practiceIndexOf(entry)` 用 `poolCache` 现算一次即可（只在点击时调用，不在渲染期）

刷新：

```ts
refresh():
  const entries = poolEntries(state, id, dayPhonemes(), dayStart, dayEnd);
  poolCache = sortEntries(filterEntries(entries, mode), mode, libraryOrderOf(state, id));
  poolTargetList = poolCache.map(...)                       // 全量
  practiceTargetList = poolCache.filter(非毕业).map(...)      // 练习
  favoriteCache = favoriteItems(store.pinnedItems(id));
```

渲染：

- `tabsRow()`：两个 chip（`学习池` / `收藏`）
- `modeRow()`：四个 chip（`全部` / `出错` / `毕业` / `其它`）
- `poolList()` → `poolRow(entry, index)`：目标数组从 `@State` 取，不再每行重建
- `poolRow` 副标题按 §2.3 四级优先级实现，毕业判断**放在音标分支之前**
- `poolRow` 的"练习"按钮：`entry.source !== POOL_SOURCE_GRAD_TODAY` 时才渲染，`onClick` 用 `practiceTargetList` + `practiceIndexOf(entry)`
- `poolRow` 的点击主体：`onOpenCards(poolTargetList, pageIndex() * PAGE_SIZE + index)`
- 删除 `graduatedList()`、`simpleRow` 的 `showGraduatedAt` 参数、`graduatedAtOf()`
- `sourceLabel()` **不加**毕业分支（一审：毕业行的 `graduatedAt` 恒 > 0，`clockText` 永不返回空串，加了就是死代码）
- 删除 `unpinItem()`；两个 tab 共用 `togglePin(item)`（P3 + v3）：

```ts
togglePin(item):
  store.togglePinnedItem(id, item.kind, item.key);
  pinTick += 1;                          // 只翻星标，不重算 favoriteCache
```

  **不重算 `favoriteCache`** 是硬要求：一旦重算，该行立刻消失、后续行整体上移，用户在同一位置连点会把下一行的收藏也误取消掉，而且反悔窗口也没了。行留到下次 `refresh()`（切 tab / 切过滤 / 导航回来时的 `revision` 变化）才出现或消失。

  据此“只取消”的旧守卫（`isPinned` 为假则空操作）已删除：用户反悔的那一次点击必须能重新收藏。
- `refresh()` 仍然是收藏集合的唯一重算点，所以进入收藏 tab（`tabChip` → `refresh()`）总能看到最新的收藏列表

### 4.3 文案表（P5）

| 位置 | 动作 | 文案 |
| --- | --- | --- |
| `tabsRow` | **删** | `t('Graduated today', '今日毕业')` |
| `tabsRow` | 保留 | `t('Study pool', '学习池')`、`t('Favorites', '收藏')` |
| `modeRow` | **增** | `t('Graduated', '毕业')` |
| `modeRow` | 保留 | `t('All', '全部')`、`t('Errors', '出错')`、`t('Other', '其它')` |
| `emptyText` `MODE_ALL` | 保留 | `t('Nothing in today\u2019s pool yet', '今天的学习池还是空的')` |
| `emptyText` `MODE_ERROR` | 保留 | `t('No errors in the pool', '学习池里没有出错的项')` |
| `emptyText` `MODE_GRAD` | **移入**（原毕业 tab 的空态） | `t('No words graduated today', '今天还没有毕业的词')` |
| `emptyText` `MODE_OTHER` | 保留 | `t('Nothing here', '这里还没有内容')` |
| `emptyText` `TAB_FAVORITE` | 保留 | `t('No favorites yet', '还没有收藏')` |

`check-i18n.ps1` 的判据：中文分支不为空、不与英文相同、不得出现硬编码英文 `Text('...')` / `label:` / `placeholder:` / `toast(`。上表新增项中英不同，合规。

### 4.4 测试 `Words/src/test/TodayPool.test.ets`

`baseState()` 不变；断言全部重算（一审已用真实数据复算，下表数字确认无误）：

| 用例 | 变化 |
| --- | --- |
| `collects_four_sources` → `collects_five_sources` | `expect(6)`（apple / zebra / cat / dog / bird / aɪ），新增 `POOL_SOURCE_GRAD_TODAY` 断言 |
| `drops_items_outside_the_window` | `bird` 改为**在池内**（当天毕业）；`fox`（未毕业）、`wolf`（`graduatedAt = DAY_END`，被 `< dayEnd` 排除）仍在池外 |
| `keeps_one_entry_per_kind_and_key` | 脏数据重复插入 `cat` 后 `expect(5)`，`cat.source === POOL_SOURCE_SPOT` |
| `sorts_by_last_seen_with_new_items_last` | 顺序变为 `apple(+500) → cat(+200) → dog(−5000) → aɪ(0) → zebra(0) → bird(沉底)`，补断言 `sorted[sorted.length-1].key === 'bird'` |
| `sorts_errors_by_count_desc` | 不变（zebra 2 → cat 1） |
| `other_filter_excludes_errors` | 仍为 3（apple / dog / aɪ），显式断言 `bird` 与 `cat` 都不在内 |
| `carries_error_and_correct_counts` | 不变 |
| `lists_todays_graduates_by_time` | **删除**（`graduatedToday` 已移除） |
| `excludes_graduates_at_the_boundary` | **改写**为对「毕业」过滤的断言，边界用例保留 |

新增用例：

1. `marks_todays_graduates`：`bird.source === POOL_SOURCE_GRAD_TODAY` 且 `graduatedAt === DAY_START + 50`
2. `graduated_filter_sorts_by_graduation_desc`：再塞一个 `moon`（`graduatedAt = DAY_START + 400`），`POOL_GRADUATED` 下顺序 `moon → bird`
3. `all_mode_sinks_graduates`：`POOL_ALL` 下 `bird` 排在所有池行之后
4. `filters_are_exclusive_and_complete`：三份过滤的 `(kind,key)` 集合两两无交集，并集等于 `U`
5. `other_filter_survives_negative_error_count`（S3）：塞一条 `errorCount: -1` 的脏数据，断言它出现在「其它」且不出现在「出错」

顺手删掉因删除 `graduatedToday` 而不再使用的 `CardTarget` import（S8）。

预期用例总数：**311**（现状 307；本文件 10 → 14，净 +4：删 1 增 5，并保留改写后的边界用例）。`List.test.ets` 已登记 `todayPoolTest()`，注册表不用动。

> 与 v2 正文的偏差：v2 原估 309（按"删 2 增 4"）。落地时保留了 `excludes_graduates_at_the_boundary`（改成对「毕业」过滤的断言，边界值 `graduatedAt = dayEnd` 必须继续被挡在窗外），因此实际为 311。

### 4.5 文档

| 文件 | 动作 |
| --- | --- |
| `docs/records-two-tabs-plan.md` | 本文件（已落盘） |
| `docs/records-rework-plan.md` | 头部加一行：`> 记录页 tab 与过滤口径已被 docs/records-two-tabs-plan.md 取代` |
| `docs/daily-learning-plan.md:184` | **必改**（P4）：`记录页"出错"过滤 = error_count > 0` → 追加"且排除当天毕业的词" |
| `docs/TODO.md:114` | 「记录页重构」条目追加"（0.1.4 改为两 tab + 四过滤，见 `docs/records-two-tabs-plan.md`）" |
| `docs/TODO.md:118` | **必改**（P4）：`跨零点毕业 tab 归零` → `跨零点毕业 chip 归零` |
| `docs/TODO.md` | 新增 `- [ ] 记录页两 tab 真机验收`（清单见 §7） |
| `docs/EXECUTION_STATUS.md` | 补一条 0.1.4 执行日志 |
| 术语备注 | ChartView / 桌面卡的 `t('Graduated', '已毕业')` 是**累计**毕业数，与 chip「毕业」（今天毕业的过滤）概念不同，保持两套措辞 |

## 5. 影响面

| 面 | 影响 |
| --- | --- |
| UI | 记录页 tab 3 → 2；过滤 3 → 4；行副标题与按钮差异；其他页面零改动 |
| 业务逻辑 | 仅 `TodayPool.ets` 四个导出函数 + `RecordsView.ets`；不触及排程、队列、毕业、计数写入 |
| 数据 | 无 schema 变更、无迁移、无备份格式变更 |
| 平台兼容 | 无（纯 ArkTS 逻辑与 ArkUI 声明式渲染，无 API 调用变化） |
| 性能 | 池子条目 +N（N = 当天毕业数，典型 0–20），n ≈ 140。`sortEntries` 由 O(n log n × m) 降为 O(n log n)（库内顺序折成 Map）；`poolTargets` 从"每行重建"降为"每次刷新一次"；渲染仍按 20 条分页 |

## 6. 不做的事

- 不新增 `day_error` 之类"当天出错次数"列（D4）
- 不新增 `ItemKind.PHRASE`（D5）
- 不收紧词典页 / 卡片组 / 搜索结果的收藏入口（D12）
- 不改"学习池"以外任何页面的 tab 结构
- 不恢复 `weakItems` 的视图消费（0.1.3 已决定保留代码不展示）
- 不动 `round_log` 的写入与保留策略

## 7. 验收清单

单测 / 构建：

1. `scripts/run-tests.ps1` → `test_result.txt` 原文为 `Tests run: 311, Failure: 0, Error: 0`（硬数字，不接受 `+`）
2. `assembleHap`（debug）→ BUILD SUCCESSFUL
3. `scripts/check-i18n.ps1` → passed
4. 诊断：**改动过的两个文件** 0 error 0 warning

真机 / 人工：

5. 学习池 tab 四个 chip（全部 / 出错 / 毕业 / 其它），收藏 tab 一个列表
6. `全部`：最近学的在顶；毕业行在整页最底部；多个毕业行之间按毕业时间倒序
7. `出错`：`×N` 大的在前，**不含**当天毕业的词
8. `其它`：全部 `errorCount === 0`，**不含**当天毕业的词
9. `毕业`：只含当天毕业的词，按毕业时间倒序，副标题显示 `HH:mm`
10. 毕业行**没有**"练习"按钮，星标与喇叭可点
11. **练习不串行**：在 `全部` 下点第 k 行"练习"，打开的**第一题 key 必须等于第 k 行的 key**（同时抓住下标错位）
12. 收藏 tab 点星标 → 星标变空心、**行不消失**；在原位再点一次 → 恢复为实心（反悔成功）；再取消后**相邻另一条收藏始终在**；切到别的 tab 再回来，已取消的行才消失
13. 主列表点星标 → 立即变实心/空心，页码不跳
14. 切 tab / 切过滤 → 回第 1 页；分页每页 20 条
15. 含空格的短语（如 `(be) bound to (do)`）与单词同样展示、同样有音标
16. 音标行副标题是两个例词，不显示音标字段
17. 中英切换后四个 chip 与四种空态文案正确

## 8. 回滚

单个 commit，`git revert <sha>` 即可。无 schema 变更 → 回滚后不需要任何数据清理；`error_count` / `correct_streak` / `day.phonemes` 等 0.1.3 字段继续被旧视图使用。

## 9. 风险

| 风险 | 缓解 |
| --- | --- |
| `poolEntries` 语义变化，六条既有断言的期望值全部要重算 | §4.4 逐条列出新值与理由，一审已用 `baseState()` 实测复算 |
| `全部` 模式下"练习"按钮下标错位 | `practiceTargetList` 与 `poolTargetList` 成对预算；验收 11 用"第一题 key 等于该行 key"判定 |
| 收藏 tab 取消收藏时误删邻行 | 星标只翻不重算缓存（列表不重排），并保留反悔窗口；验收 12 显式覆盖 |
| 毕业行沉底导致用户找不到刚毕业的词 | 毕业 chip 就是为此存在的入口；副标题带 `HH:mm` 便于定位 |
| 池子条目数增加 | 典型 +0–20 条，分页 20 不受影响 |
