# 练习卡稳态布局 + 音标练习卡去图标 + 卡片命名体系（实施计划 v2）

> 目标版本：0.1.4（跟随下一次发布，不单独提版本号）　基线：commit `8b23ea9`
> 本轮无 DDL、无 `DB_VERSION` 变更
> v1 一审：PASS_WITH_REQUIRED_CHANGES（P1–P7 必改 / S1–S5 建议）→ v2 已全部吸收

## 0. 需求原文

1. 练习卡要避免在选择或填写完成后出现闪烁。需要保证在选择前后，所有元素大小位置固定，尽力不能因为某些元素的显示隐藏，而改变练习卡片的大小。
2. 音标练习卡去掉正确/失败的图标，作为标准的听音选词的音标练习卡。
3. 练习卡取音、形、义中的两行来测试用户对音标、单词的掌握情况。需要在所有练习卡名称前添加"音形义"中的两个字作为类型别名，并附加卡片名称和基本的功能说明。例：`音形-音标听音选词` + "听音标，选出带此音标的词或句"。

## 1. 决策记录

| 编号 | 决策 |
| --- | --- |
| D1 | 别名只给**练习卡**；单词学习卡、音标学习卡、词卡不加别名、不改 |
| D2 | 音标练习卡命名为 `音形-音标听音选词`（避开已有的 `listen-word`「听音选词」） |
| D3 | 别名 + 说明只出现在**设置 > 卡片示例**；「题型隐藏」只同步名称（中英文都同步）；练习卡顶部保留问句 |
| D4 | 补第 6 个题型的示例入口 `听音选词`（`listen-word`），卡片示例 9 → 10 条 |
| D5 | **不用空格占位**：占位一律"真实文案常驻 + `Visibility.Hidden`"。一审证据：全仓 4 处 `Text(' ')` / `Text('')` 全都另外写死了宽高，没有任何"空字符串撑出一行"的先例 |
| D6 | **不用写死高度换恒定**：题干用 `Stack` 叠两个常驻 `Text`（按可见性切换），高度由"两个子节点中较高者"决定，与当前显示哪一个无关；辅以 `.height(46)` 让 `minFontSize` 有约束可依 |
| D7 | 放弃 v1 的「填空槽改固定宽」——一审证明默认字号下槽宽本就恒定，改成硬宽反而在字体放大时裁字 |
| D8 | 播放入口加 350ms 时间去重，无论父子点击是否冒泡都只播一次 |
| D9 | 听音题的喇叭按钮放在色块**外**（块右侧的兄弟节点） | `SpeakerButton` 圆底是 `primarySoft`，放进同样是 `primarySoft` 的播放块里会与块底同色，圆底消失、只剩 22vp 图标，真机上看起来比其它题型小一圈。全卡片的按钮直径本来就都是默认 46，问题在背景而非尺寸 |

## 2. 现状诊断

### 2.1 练习卡（`view/PracticeView.ets`，1439 行）

| 编号 | 位置 | 现状 | 后果 |
| --- | --- | --- | --- |
| L1 | `:622-679` | 听音类题（`audio` / `listen-spell` / `listen-word`）未答是"播放块 + 点击再听一次"两行，答完换成单词 + 右上角喇叭 | 两态结构不同，字体放大后高度差更大 |
| L2 | `:766-768`、`:868-876`、`:916-924` | `if (qAnswered)` 才渲染 Next；选择区答前完全没有按钮 | 内容高度突变 |
| L3 | `:850-866`、`:899-915` | 答错才渲染"正确答案 + 音标"两行揭示块，且第二行还带 `if (ipa.length > 0)` | 下方按钮被顶下去 |
| L5 | `:576-584` | 头部 `roundBadge()` 徽标 `if (length > 0)` 条件渲染；`pendingRecheck` / `graduated` 在**作答瞬间**被改写（`Graduation.ets:171/190/224`） | 补考答错瞬间徽标消失 → `Blank()` 吃掉宽度 → 右上角"1 / 10 · 关闭"横向跳约 40vp |

已确认**不需要动**：`:747-758` 选择区选项音标行已用 `' '` + `.height(16)` 预留；`SoundPracticeView:519-528` 已用 `visibility` 预留；`:1182-1242` `resultOverlay` 是模态层；`:705-711` `qHint` 是题目级。

**v1 的 L4 已撤销**：`:807` 的 `constraintSize({ minWidth: 34, minHeight: 44 })` 在 20fp 下最宽字形 ≈17vp + padding 8 = 25，本来就恒小于 34，"填不同字母导致 Flex 换行"在默认字号下不成立；改硬宽会在字体放大时裁字。

### 2.2 音标练习卡（`view/SoundPracticeView.ets`，587 行）

- `:298-303` `answerBadge(correct)` 画 46×46 ✓/✗ 图
- `:471-477` 用 `Stack().width(46).height(46)` 占位
- `:249-253` `pickedIsCorrect()` 仅 `:473` 使用

### 2.3 命名：同一题型三处不同名

`SettingsView.typeLabel` 那套（听音选义 / 看义选词 / 拼写单词 / 音标辨词 / 音标分块拼写 / 听音选词）作为基准；`CardDemo.DEMO_CARDS` 的 `听音辨义` / `辨义选词` / `音标练习卡` 对齐过来，英文一并统一（一审 S3：否则中英各留一套词汇表）。

## 3. 最终行为

### 3.1 练习卡布局恒定

| 区域 | 修法 |
| --- | --- |
| 听音类题干 | 喇叭按钮常驻；标题行用 `Stack` 叠"播放单词"与单词本身两个常驻 `Text`，只切可见性；下方"点击再听一次"同样常驻只切可见性 |
| 选择区按钮 | Next 常驻，未作答时 `visibility(Hidden)` + `isEnabled(false)` |
| 填空/拼写揭示块 | 两行常驻（内容是真的正确答案/音标），未触发时 `visibility(Hidden)`；第二行固定 `height(16)` |
| 头部徽标 | 固定 `constraintSize({ minWidth: 46 })` 的槽位常驻，徽标为空时槽位仍在 |
| 填空槽 | **不动** |

### 3.2 音标练习卡

删 ✓/✗ 图标与 46×46 占位块；"符号 + 喇叭"一行 `width('100%')` + `justifyContent(FlexAlign.Center)` 居中。对错只体现在选项绿/红底与文字色，符号作答后仍带下划线（可点开详情），下划线不影响布局。

`ic_answer_wrong` 删图标后全仓零引用，成为死资源；**保留文件不删**（`ic_answer_correct` 仍被 `resultOverlay` 使用）。

### 3.3 命名与说明

| 卡片 | 别名 | 名称（中 / 英） | 说明（中 / 英） |
| --- | --- | --- | --- |
| 单词学习卡 | — | 单词学习卡 / Word study card | 翻卡看释义，点喇叭听发音 / Flip to reveal the meaning, tap to hear it |
| 音标学习卡 | — | 音标学习卡 / Phoneme study card | 符号、真人录音与例词 / Symbol, recording and example words |
| 听音选义 | 音义 | 听音选义 / Listen and choose the meaning | 听单词，选出对应的英文释义 / Hear the word, choose the English meaning |
| 看义选词 | 义形 | 看义选词 / Choose the word for a meaning | 看释义，选出对应的单词 / Read the meaning, choose the spelling |
| 看义拼词 | 义形 | 看义拼词 / Spell from the meaning | 看释义补全缺失的字母 / Fill in the missing letters |
| 音标辨词 | 音形 | 音标辨词 / Choose the word with a sound | 看音标，选出含该音标的单词 / Read the phoneme, choose a word containing it |
| 听音选词（新增） | 音形 | 听音选词 / Listen and choose the word | 听单词，选出对应的拼写 / Hear the word, choose the spelling |
| 听音拼词 | 音形 | 听音拼词 / Spell from the sound | 一个音标一个字母块，无需键盘 / One block per phoneme, no keyboard needed |
| 音标练习卡 | 音形 | 音标听音选词 / Phoneme listen and pick | 听音标，选出带此音标的词或句 / Hear the phoneme, pick a word that has it |
| 词卡 | — | 词卡 / Word card | 可翻页、发音与收藏的浏览卡 / Browse card with audio and favourites |

- 第一行渲染 `别名-名称`，无别名的只渲染名称
- 英文别名：`Sound→Meaning` / `Meaning→Form` / `Sound→Form`
- 别名顺序 = 源 → 目标

## 4. 代码变更

### 4.1 `view/PracticeView.ets`

**L1 听音类题干**（替换 `:622-679`）：

```ts
} else if (this.qType === 'audio' || this.qType === 'listen-spell' || this.qType === 'listen-word') {
  Column({ space: 6 }) {
    Row({ space: 10 }) {
      SpeakerButton({ canPlay: !this.audioBusy, onTap: () => this.tapSpeak() })
      Stack({ alignContent: Alignment.Center }) {
        Text(this.t('Play word', '播放单词'))
          .fontSize(28).fontWeight(FontWeight.Bold)
          .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
          .maxLines(1).minFontSize(14).maxFontSize(28)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .visibility(this.qAnswered ? Visibility.Hidden : Visibility.Visible)
        Text(this.qPrompt)
          .fontSize(28).fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
          .maxLines(1).minFontSize(14).maxFontSize(28)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
      }
      .constraintSize({ minHeight: 46 })
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 16, bottom: 16 })
    .backgroundColor(this.audioBusy ? Palette.chipBg : Palette.primarySoft)
    .borderRadius(16)
    Text(this.t('Tap to listen again', '点击再听一次'))
      .fontSize(12).fontColor(Palette.primary).textAlign(TextAlign.Center).width('100%').maxLines(1)
      .visibility(this.qAnswered ? Visibility.Hidden : Visibility.Visible)
  }
  .width('100%')
}
```

- 两个 `Text` 常驻：`Visibility.Hidden` 仍参与测量，`Stack` 取两个孩子中较高者，所以块高与当前显示哪一个**无关**（这是 D6 的核心，不依赖任何行高猜测）
- `constraintSize({ minHeight: 46 })` 只用来兜住 `SpeakerButton` 的 46 直径，**不写死高度**：写死会在系统字体放大时裁字，这正是 D5/D7 反对的做法；`minFontSize` 靠 `maxLines(1)` 生效（仓库唯一先例 `:748-752` 是配 `.height(16)`）

**v3 补记（真机反餈）**：喇叭按钮从播放块**内**移到块**右**，块本身改为 `layoutWeight(1)` 的 `Stack`（内边距 16、圆角 16、背景与点击不变）。原因见 D9：按钮圆底与块底同为 `primarySoft`，叠在一起等于隐形，看起来“变小”。移到块外后与音标辨词卡完全同构。上面的代码片段是最初结构，以仓库代码为准。
- 整块可点播放 ⇒ `onClick` 挂在 `Row` 上，与 `SpeakerButton` 的点击**可能**双触发，统一走 `tapSpeak()` 去重

**L2 按钮占位**（`choiceArea`，S1+S2）：

```ts
Column() {
  AppButton({ label: this.t('Next', '下一个'), isEnabled: this.qAnswered, onTap: () => this.next(true) })
}
.width('100%')
.visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
```

外包 `Column` 挂属性是本仓库主流写法（`ConfirmDialog` / `ImportResultDialog` / `CardView` 都这么干）；`isEnabled` 再兜一层，杜绝"看不见但点到直接跳题"。`fillArea` / `spellingArea` 的 Check ↔ Next 同尺寸，不动。

**L3 揭示块**：新增两个成员，`fillArea` / `spellingArea` 无条件调用

```ts
private revealShown(): boolean {
  return this.qAnswered && !this.answerWasCorrect();
}

@Builder
revealSlot() {
  Column({ space: 2 }) {
    Text(this.revealCorrectText())
      .fontSize(14).fontColor(Palette.danger).textAlign(TextAlign.Center).width('100%')
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .visibility(this.revealShown() ? Visibility.Visible : Visibility.Hidden)
    Text(this.revealCorrectIpa())
      .fontSize(13).fontColor(Palette.sub).textAlign(TextAlign.Center).width('100%')
      .height(16).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .visibility(this.revealShown() && this.revealCorrectIpa().length > 0
        ? Visibility.Visible : Visibility.Hidden)
  }
  .width('100%')
}
```

**不写 `minFontSize`**：缩字号会让行高随字号变化，位移从"块出现"变成"块内缩"，等于没修。

**L5 头部徽标**（`:576-584`）：

```ts
Stack() {
  if (this.roundBadge().length > 0) {
    Text(this.roundBadge())
      .fontSize(10).fontColor(Palette.primary)
      .padding({ left: 7, right: 7, top: 2, bottom: 2 })
      .backgroundColor(Palette.primarySoft).borderRadius(6)
  }
}
.constraintSize({ minWidth: 46 })
.margin({ left: 8 })
```

槽位常驻 ⇒ 徽标消失时"1 / 10 · 关闭"不横向跳动。

**D8 播放入口去重**：

```ts
private lastSpeakAt: number = 0;

private tapSpeak(): void {
  if (this.audioBusy || Date.now() - this.lastSpeakAt < 350) {
    return;
  }
  this.lastSpeakAt = Date.now();
  this.speakPrompt();
}
```

`Row.onClick` 与 `SpeakerButton.onTap` 都指向它。

### 4.2 `view/SoundPracticeView.ets`

- 删 `:298-303` `answerBadge`
- 删 `:249-253` `pickedIsCorrect`（唯一调用点是 `:473`；`correctIndex()` 仍被 `:270/:283` 使用，保留）
- `:469-495` 的 `Row` 去掉 46×46 占位 `Stack`，补 `.width('100%').justifyContent(FlexAlign.Center)`

### 4.3 `logic/CardDemo.ets`

- `DemoCardInfo` 增 `aliasEn: string` / `aliasZh: string`（10 条字面量全部补齐）
- 新增 `DEMO_QUIZ_LISTEN_WORD = 'quiz-listen-word'`；`demoQuizType` 的 `substring(5)` 天然得到 `listen-word`，`Index.ets` 的 demo 路由不需改
- `DEMO_CARDS` 按 §3.3 重写，插入位置：`sound` 之后、`listen-spell` 之前

### 4.4 `view/SettingsView.ets`

- `demoRow(title, note, demoId)` → `demoRow(title, note, demoId, alias)`（`:1559`）
- 三处调用（`:1480`、`:1490`、`:1500`）补第四参 `this.zh() ? item.aliasZh : item.aliasEn`
- 第一行（`:1562-1565`）改为 `alias.length > 0 ? \`${alias}-${title}\` : title`，并补 `.maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })`（现状第一行没有 `maxLines`，英文名称会被别名撑成两行）
- 三处 `ForEach` 切片：`slice(0,2)` / `slice(2,7)` / `slice(7)` → `slice(0,2)` / `slice(2,8)` / `slice(8)`
- `typeLabel` 不动（基准名）

### 4.5 测试 `Words/src/test/CardDemo.test.ets`

| 用例 | 变化 |
| --- | --- |
| `every_demo_card_has_a_unique_id_and_bilingual_labels` | `DEMO_CARDS.length` 9 → **10** |
| 新增 `quiz_cards_carry_a_two_char_alias` | `quiz-*` 与 `DEMO_SOUND_CARD` 的 `aliasZh` 长度为 2、`aliasEn` 非空；`DEMO_STUDY_WORD` / `DEMO_STUDY_PHONEME` / `DEMO_WORD_CARD` 的 `aliasZh` 为空 |
| `quiz_id_maps_to_the_underlying_type` | 补 `demoQuizType(DEMO_QUIZ_LISTEN_WORD) === 'listen-word'` |

预期总数 **312**（311 + 1）。`List.test.ets` 已登记 `cardDemoTest()`，注册表不动。

### 4.6 文档

| 文件 | 动作 |
| --- | --- |
| `docs/practice-card-polish-plan.md` | 本文件 |
| `docs/CONTEXT.md:37` | 「五种题型」→ 六种，并补「听音选词」 |
| `docs/TODO.md:220` | 回归清单第 5 条「五种题型」补「听音选词」 |
| `docs/TODO.md` | 新增 0.1.4 条目（稳态布局 + 去图标 + 命名体系 + 9→10 张卡片）与真机验收条目 |
| `docs/EXECUTION_STATUS.md` | 追加 `D16.9 练习卡稳态布局与命名体系（代码完成，待真机）` |

## 5. 影响面

| 面 | 影响 |
| --- | --- |
| UI | 练习卡各题型的作答态、头部徽标、音标练习卡头部、设置 > 卡片示例（9→10 条，首行带别名） |
| 业务逻辑 | 无。`PracticeView` / `SoundPracticeView` 只改渲染，`CardDemo.ets` 只改静态表 |
| 数据 | 无 schema、无备份格式变更 |
| 平台兼容 | 无新增 API；`minFontSize` / `maxFontSize` / `Visibility.Hidden` 均为项目内已有用法 |
| 测试 | 312（+1） |

## 6. 不做的事

- 不动填空槽的 `constraintSize`（D7）
- 不改「题型隐藏」的文案结构（只同步名称）
- 不改练习卡顶部问句（`promptTitle`）
- 不新增 `ItemKind`、不改题库生成逻辑
- 不改 `resultOverlay` 视觉
- 不删 `ic_answer_correct` / `ic_answer_wrong` 资源文件
- 不动 `wrongPairOverlay`（一审发现 `showWrongPair` 全仓从未置 `true`，是死路径，另开条目）

## 7. 验收

自动化：

1. `scripts/run-tests.ps1` → `Tests run: 312, Failure: 0, Error: 0`
2. `assembleHap`（debug）→ BUILD SUCCESSFUL
3. `scripts/check-i18n.ps1` → passed
4. 改动文件诊断 → 0 error 0 warning

真机（布局类改动必须肉眼确认）：

5. 听音选义：点选项的**瞬间**，题干块、选项、按钮纹丝不动，只有底色/文字色变化
6. 听音拼写 / 听音选词：作答后题干由"播放单词"变单词，块高不变
7. 看义拼词：输入框原位；答错时"正确答案 + 音标"填入**原有空位**，下方按钮不下移；答对时该位置是空白
8. 三道题连续作答，整卡高度与滚动位置不抖
9. ~~系统字体放大到最大档~~ —— 用户反馈：改系统字体对本 App 没影响，此项不适用
10. **未作答时点 Next 的位置**（不可见区域）：不得跳题（`visibility(Hidden)` + `isEnabled(false)` 双保险）
11. 补考题答错（降级）时头部徽标消失，“1 / 10 · 关闭”**不横向跳动**（当前账号无补考词，待有数据时验证）
12. 听音题连点题干三次：只播一次
13. 音标练习卡：答完后无 ✓/✗ 图标；符号与喇叭居中；对错只体现在选项颜色
14. 各题型的喇叭按钮**视觉尺寸一致**：都是 46 圆底 + `primarySoft`，不因卡片而异
15. 设置 > 卡片示例：11 条；练习卡首行依次为 `音义-听音选义`、`义形-看义选词`、`义形-看义拼词`、`音形-音标辨词`、`音形-听音选词`、`音形-听音拼词`；卡片组为 `单词信息卡`、`音标例词卡`、`音标预练习卡`（无别名）；第二行说明正常
16. 切英文界面重看 15：首行不换行（超长省略），别名换成 `Sound→Form` 等
17. 「题型隐藏」列表名称与卡片示例一致

## 8. 回滚

单个 commit，`git revert` 即可。无数据变更，回滚后无需清理。

## 9. 风险

| 风险 | 缓解 |
| --- | --- |
| 字体放大时高度仍不等 | D6：`Stack` 双 `Text` 常驻，`Hidden` 仍参与测量，高度取两者较高者，与显示哪个无关；辅以 `constraintSize({minHeight:46})` 兜住喇叭直径；验收 9 专门覆盖 |
| 空格占位被裁成 0 高 | D5：全部改成真实文案 + `Visibility.Hidden` |
| `Visibility.Hidden` 仍吃点击 | S1：再叠 `isEnabled(qAnswered)`；验收 10 覆盖 |
| 父容器 `onClick` 与 `SpeakerButton` 双触发导致播两次 | D8：350ms 时间去重；验收 12 覆盖 |
| 揭示块加 `minFontSize` 反而制造位移 | §4.1：不写 `minFontSize`，宁可省略号 |
| 卡片示例 9→10 时切片错位 | §4.4 三个切片一并改；验收 14 逐条核对 |
| 英文名称被别名撑成两行 | §4.4 第一行补 `maxLines(1)` + 省略；验收 15 覆盖 |
