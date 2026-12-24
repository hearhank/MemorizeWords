import { AppStore } from '../data/AppStore';
import { ItemKind, accentOf, accentTagOf, hasIpaFor, ipaAccentOf, ipaReadings, meaningMissing, normWord,
  recallSecondsOf, todayKey, nearingProgressOfUser } from '../model/Models';
import { canPlayPhoneme, phonemeTypeColorFor } from '../data/PhonemeData';
import { graduatedOf, graduationScoreOf, itemStateOf, studyWordKindOf } from '../logic/Score';
import { ScoreRing } from './ScoreRing';
import { PHONEME_MAX_SCORE, phonemeStateOf } from '../logic/PhonemePlan';
import { AudioFacade } from '../service/AudioFacade';
import { display } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { TappableText } from '../common/TappableText';
import { cardTr } from '../common/I18n';
import { wordArtOf } from '../common/WordArt';
import { IpaLine } from './IpaLine';
import { WordLine } from './WordLine';
import { ShadowPracticeDialog } from './ShadowPracticeDialog';
import { findEntry, ipaSourceOf } from '../logic/Scheduler';
import { isQueued } from '../logic/SpecQueue';
import { phonemesForWord } from '../logic/PhonemeSplit';
import { coveredOwners } from '../logic/PhonemeAlign';
import { GATE_PIN, gateMode } from '../logic/PinGate';
import { GateDialog } from './GateDialog';
import { firstMeaning, inlineMeanings, splitMeanings } from '../logic/MeaningList';
import { MeaningDialog } from './MeaningDialog';
import { WordKindTag } from './WordKindTag';
import { OnlineLookup } from '../service/OnlineLookup';

@Component
export struct StudyView {
  store: AppStore = AppStore.get();
  // 在线查词是否可用：关闭时不显示「编辑此词条」入口。
  // 每次使用时求值，不在首帧固化：切到「仅本地功能」后不必重进页面
  private onlineAvailable(): boolean {
    return OnlineLookup.available();
  }
  phonics: boolean = false;
  @State revealed: boolean = false;
  // 打散：音标与单词（含短语）一起拆成色块着色；默认值由设置决定
  @State expanded: boolean = false;
  @State meaningOverflow: boolean = false;
  // 设置变更（切口音、改语言）要重建音标：学习卡的 ipa 是开卡时的快照
  @StorageProp('stateRev') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 语音引擎不可用：卡片上提示原因，否则按钮“点了没反应”
  @StorageProp('ttsUnavailable') ttsUnavailable: boolean = false;
  @State finished: boolean = false;
  // 学完后先进入闭眼回想的倒计时，再提示进入练习
  @State recalling: boolean = false;
  @State recallLeft: number = 0;
  @State recallDone: boolean = false;
  @State empty: boolean = true;
  @State isWordCard: boolean = true;
  @State cardKey: string = '';
  @State cardWord: string = '';
  @State cardIpa: string = '';
  @State cardPos: string = '';
  @State cardMeaning: string = '';
  // 词条配了真实例句才显示；没有例句时学习卡保持原样
  @State cardExample: string = '';
  @State cardCounter: string = '';
  // 同一口音有多个读音时的展示序号，点注脚切换；英式、美式各记一份
  @State ukReading: number = 0;
  @State usReading: number = 0;
  // 上一次自动朗读的卡片，避免同一张卡被重复触发
  private lastSpokenKey: string = '';
  // 释义区里点了子链接（单词 / 更多）后的去重窗口，避免同帧又被外层当成收起
  private revealToggleGuardUntil: number = 0;
  onChange: () => void = () => {};
  onExit: () => void = () => {};
  // 学完最后一卡后自动进入练习，不再展示学习小结
  onDone: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  // 编辑词条：交给宿主页去打开全屏词条编辑表单
  onEditWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};

  private timerId: number = -1;
  private gateDialog: CustomDialogController | null = null;
  private shadowDialog: CustomDialogController | null = null;
  private meaningDialog: CustomDialogController | null = null;

  private t(en: string, zh: string): string {
    return cardTr(this.store, en, zh);
  }

  // 某个口音的可选读音：卡片自带的 ipa 是开卡时的快照，只当英式兜底
  private readingsFor(accent: string): string[] {
    const entry = findEntry(this.store.state, normWord(this.cardKey));
    if (entry !== undefined) {
      return ipaReadings(entry, accent);
    }
    return accent === 'uk' && this.cardIpa.length > 0 ? [this.cardIpa] : [];
  }

  private accentIpa(accent: string): string {
    const list = this.readingsFor(accent);
    if (list.length === 0) {
      return '';
    }
    const index = accent === 'uk' ? this.ukReading : this.usReading;
    return list[Math.min(index, list.length - 1)];
  }

  // 这个口音是否有音标可显示：没有美式音标的词不占一行
  private hasAccentIpa(accent: string): boolean {
    const entry = findEntry(this.store.state, normWord(this.cardKey));
    if (entry === undefined) {
      return accent === 'uk' && this.cardIpa.length > 0;
    }
    return hasIpaFor(entry, accent);
  }

  // 卡片只显示一种音标：跟随设置里的口音
  private shownAccent(): string {
    return accentOf(this.store.settings().ipaAccent);
  }

  // 按设置口音取音标：单词切块着色与默认朗读都用这一套
  private displayIpa(): string {
    return this.accentIpa(accentOf(this.store.settings().ipaAccent));
  }

  private shownIpaUsStyle(): boolean {
    const entry = findEntry(this.store.state, normWord(this.cardWord.length > 0 ? this.cardWord : this.cardKey));
    const shown = accentOf(this.store.settings().ipaAccent);
    if (entry === undefined) {
      return shown === 'us';
    }
    return ipaAccentOf(entry, shown) === 'us';
  }

  private cycleReading(accent: string): void {
    const total = this.readingsFor(accent).length;
    if (total <= 1) {
      return;
    }
    if (accent === 'uk') {
      this.ukReading = (this.ukReading + 1) % total;
    } else {
      this.usReading = (this.usReading + 1) % total;
    }
  }

  // 音标注脚：这一行是哪一套音标
  private accentLabel(accent: string): string {
    return accentTagOf(accent);
  }

  // 已排进词条规范的词：链接置灰，再点一次把它上浮到列表最前
  private specQueued(): boolean {
    return this.cardKey.length > 0 && isQueued(this.store.state.specQueue, this.cardKey);
  }

  // 当前卡今天练了几次：词看 item_state，音标看 phoneme_state
  private practiceCount(): number {
    if (this.cardKey.length === 0) {
      return 0;
    }
    const kind = this.isWordCard ? ItemKind.WORD : ItemKind.PHONEME;
    return this.store.practiceCountOf(kind, this.cardKey);
  }

  private practiceLabel(): string {
    return this.t(`Today ×${this.practiceCount()}`, `今天 ${this.practiceCount()} 次`);
  }

  private shadowAvailable(): boolean {
    if (this.phonics || this.store.settings().shadowEnabled === false || this.empty || this.cardKey.length === 0) {
      return false;
    }
    // 单词与音标卡都能跟读；单字母词（a / I）也是词，不能按字母卡排除
    return true;
  }

  private openShadowDialog(): void {
    if (!this.shadowAvailable()) {
      return;
    }
    this.shadowDialog = new CustomDialogController({
      builder: ShadowPracticeDialog({
        kind: this.isWordCard ? ItemKind.WORD : ItemKind.PHONEME,
        itemKey: this.cardKey,
        onClosed: () => {
          if (this.shadowDialog !== null) {
            this.shadowDialog.close();
            this.shadowDialog = null;
          }
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.shadowDialog.open();
  }

  // 编辑词条：设置里没开「直接搜索」时只把词排进词条规范，等人工处理
  private editWord(): void {
    if (this.store.settings().editEntrySearch !== true) {
      this.queueSpecEntry();
      return;
    }
    const settings = this.store.settings();
    const mode = gateMode(settings.pinSettings, settings.pinDisabled);
    // 有密码就验密码，没密码直接进；编辑词条不再额外弹确认框
    if (mode !== GATE_PIN) {
      this.onEditWord(this.cardKey);
      return;
    }
    const dialog = new CustomDialogController({
      builder: GateDialog({
        title: this.t('Edit this entry', '编辑此词条'),
        message: this.t('Editing changes the shared dictionary. Enter your PIN to continue.',
          '编辑会修改共享词典，请输入密码后继续。'),
        needPin: true,
        onDone: () => this.onEditWord(this.cardKey),
        onClosed: () => {
          if (this.gateDialog !== null) {
            this.gateDialog.close();
            this.gateDialog = null;
          }
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.gateDialog = dialog;
    dialog.open();
  }

  // 排队模式不改词典，因此不需要 PIN；词典里没有的词条排进规范页也看不到，只给提示
  private queueSpecEntry(): void {
    const key = normWord(this.cardKey);
    if (key.length === 0) {
      return;
    }
    if (findEntry(this.store.state, key) === undefined) {
      this.onToast(this.t('The dictionary has no entry for this word yet.', '词典里还没有这个词条。'));
      return;
    }
    this.store.queueSpecEntry(key).then((added: boolean) => {
      this.onToast(added
        ? this.t('Added to normalize entries', '已加入词条规范')
        : this.t('Moved to the top of normalize entries', '已移到词条规范最前'));
      this.onChange();
    });
  }

  // 单词配图：只有配了简笔画的单词才显示，音标卡不显示
  private art(): Resource | undefined {
    if (!this.isWordCard) {
      return undefined;
    }
    return wordArtOf(normWord(this.cardWord.length > 0 ? this.cardWord : this.cardKey));
  }

  // 学习卡的词类型（新/复/抽/补）；音标卡或没有词时不显示
  private wordKind(): string {
    if (!this.isWordCard || this.cardKey.length === 0) {
      return '';
    }
    const user = this.store.activeUser();
    if (!user) {
      return '';
    }
    return studyWordKindOf(this.store.state, user.id, this.cardKey, todayKey());
  }

  // 变形词与原形的关系（如 plural of study）；不是变形词时为空
  private formLabel(): string {
    if (!this.isWordCard || this.cardWord.length === 0) {
      return '';
    }
    const entry = findEntry(this.store.state, normWord(this.cardWord));
    if (!entry || entry.formOf === undefined) {
      return '';
    }
    const en = entry.formEn === undefined ? '' : entry.formEn;
    const zh = entry.formZh === undefined ? '' : entry.formZh;
    return this.t(en, zh);
  }

  private formBase(): string {
    const entry = findEntry(this.store.state, normWord(this.cardWord));
    return entry && entry.formOf !== undefined ? entry.formOf : '';
  }

  aboutToAppear(): void {
    AudioFacade.ensure();
    this.syncFromStore();
    this.speakCard();
  }

  aboutToDisappear(): void {
    this.stopTimer();
  }

  // 当前卡片会用哪种音源：local 本机录音 / raw 随包录音 / tts
  private accentSource(accent: string): string {
    if (this.isWordCard) {
      const context = this.getUIContext().getHostContext() as common.Context;
      return AudioFacade.wordAudioSource(context, this.cardWord, accent);
    }
    return AudioFacade.phonemePlaysFromFile(this.cardKey) ? 'raw' : 'tts';
  }

  // 打开卡片时的自动朗读：只读设置项选中的口音
  private speakCard(force: boolean = false): void {
    if (this.empty || this.finished) {
      return;
    }
    // 同一张卡会被 aboutToAppear 与 advance 各触发一次，重复朗读会把上一句截断
    const key = `${this.cardKey}|${this.cardWord}`;
    if (!force && key === this.lastSpokenKey) {
      return;
    }
    this.lastSpokenKey = key;
    if (this.isWordCard) {
      this.speakAccent(accentOf(this.store.settings().ipaAccent), force);
      return;
    }
    if (canPlayPhoneme(this.cardKey)) {
      AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, this.cardKey);
    }
  }

  // 点某一行的喇叭：强制用那一行的口音朗读，不看设置
  private speakAccent(accent: string, force: boolean): void {
    if (!this.isWordCard) {
      return;
    }
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, this.cardWord, accent, force);
  }

  // 一行音标 + 该口音自己的播放按钮
  @Builder
  ipaRow(accent: string) {
    Row({ space: 6 }) {
      Column() {
        IpaLine({
          ipa: this.accentIpa(accent),
          symbols: phonemesForWord(this.cardWord, this.accentIpa(accent),
            ipaSourceOf(this.store.state), accentOf(accent) === 'us'),
          // x → /ɡz/ 这类「一个字母顶两个音标」的第二个音标，画虚线标出来
          covered: coveredOwners(this.cardWord, this.accentIpa(accent),
            phonemesForWord(this.cardWord, this.accentIpa(accent),
              ipaSourceOf(this.store.state), accentOf(accent) === 'us')),
          accentLabel: this.accentLabel(accent),
          usStyle: accentOf(accent) === 'us',
          readingIndex: accent === 'uk' ? this.ukReading : this.usReading,
          readingTotal: this.readingsFor(accent).length,
          expanded: this.expanded,
          onToggle: (open: boolean) => {
            this.expanded = open;
          },
          onOpenPhoneme: (symbol: string) => this.onOpenPhoneme(symbol),
          onCycleReading: () => this.cycleReading(accent)
        })
      }
      .layoutWeight(1)

      SpeakerButton({
        diameter: 32,
        canPlay: !this.audioBusy,
        source: this.accentSource(accent),
        accent: accent,
        playKey: AudioFacade.playKeyWord(this.cardWord, accent),
        onTap: () => this.speakAccent(accent, true)
      })
    }
    .width('100%')
  }

  // 没有录音或播放中，Listen 置灰
  private canListen(): boolean {
    return (this.isWordCard || canPlayPhoneme(this.cardKey)) && !this.audioBusy;
  }

  // 释义条目：按分号拆分后的多条释义
  private meaningItems(): string[] {
    return splitMeanings(this.cardMeaning);
  }

  // 释义全部缺失：卡片要给出「点击打开词卡」的入口，而不是一片空白
  private cardMeaningMissing(): boolean {
    return meaningMissing(firstMeaning(this.cardMeaning));
  }

  // 多条释义或单条被截断时显示 more，点开弹窗按列表展示全部释义
  private showMeaningMore(): boolean {
    return this.meaningOverflow || this.meaningItems().length > 1;
  }

  private openMeaningDialog(): void {
    this.meaningDialog = new CustomDialogController({
      builder: MeaningDialog({
        word: this.cardWord.length > 0 ? this.cardWord : this.cardKey,
        items: this.meaningItems(),
        tr: (en: string, zh: string) => this.t(en, zh)
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.meaningDialog.open();
  }

  // 判断释义是否超过三行，超过才显示 more...
  private refreshMeaningOverflow(): void {
    const text = firstMeaning(this.cardMeaning);
    if (text.length === 0) {
      this.meaningOverflow = false;
      return;
    }
    let screenVp = 360;
    try {
      screenVp = this.getUIContext().px2vp(display.getDefaultDisplaySync().width);
    } catch (err) {
      screenVp = 360;
    }
    // 页面左右各 20vp，卡片左右各 22vp
    const widthVp = Math.max(120, screenVp - 84);
    const full = this.getUIContext().getMeasureUtils().measureTextSize({
      textContent: text,
      fontSize: 20,
      lineHeight: 28,
      constraintWidth: widthVp
    });
    const clipped = this.getUIContext().getMeasureUtils().measureTextSize({
      textContent: text,
      fontSize: 20,
      lineHeight: 28,
      constraintWidth: widthVp,
      maxLines: 3
    });
    const fullHeight = full.height === undefined ? 0 : parseFloat(String(full.height));
    const clippedHeight = clipped.height === undefined ? 0 : parseFloat(String(clipped.height));
    if (!Number.isFinite(fullHeight) || !Number.isFinite(clippedHeight) ||
      fullHeight <= 0 || clippedHeight <= 0) {
      // 测量不可用时退化为字符数判断
      this.meaningOverflow = text.length > 70;
      return;
    }
    this.meaningOverflow = fullHeight > clippedHeight + 0.5;
  }

  private syncFromStore(): void {
    this.meaningOverflow = false;
    this.cardExample = '';
    this.expanded = this.store.studyIpaExpanded();
    const session = this.phonics ? this.store.phonicsSession : this.store.session;
    if (!session) {
      this.finished = true;
      this.empty = true;
      this.cardCounter = '0 / 0';
      return;
    }
    this.cardCounter = `${session.index + 1} / ${session.cards.length}`;
    if (session.index >= session.cards.length) {
      this.finished = true;
      this.empty = true;
      return;
    }
    this.finished = false;
    this.empty = false;
    const card = session.cards[session.index];
    this.revealed = session.revealed;
    this.isWordCard = card.kind === ItemKind.WORD;
    this.cardKey = card.key;
    this.cardWord = card.word;
    // 释义、音标、词性按当前词典和设置现算：改「卡片释义显示中文」或编辑词条后，
    // 本轮的卡不用等下一轮才更新；快照里的旧值只在词条被删时兜底
    const live = this.store.cardFor(card.kind, card.key);
    this.cardIpa = live === undefined ? card.ipa : live.ipa;
    this.ukReading = 0;
    this.usReading = 0;
    this.cardPos = live === undefined ? card.pos : live.pos;
    this.cardMeaning = inlineMeanings(live === undefined ? card.meaning : live.meaning);
    // 例句不在会话快照里，按当前词典现取：用户刚补过例句也能立刻显示
    if (this.isWordCard) {
      const entry = findEntry(this.store.state, normWord(this.cardWord.length > 0 ? this.cardWord : this.cardKey));
      this.cardExample = entry === undefined ? '' : entry.example;
    }
    this.refreshMeaningOverflow();
  }

  private reveal(): void {
    if (this.phonics) {
      this.store.revealPhonicsCard();
    } else {
      this.store.revealCard();
    }
    this.revealed = true;
    this.onChange();
  }

  private hideReveal(): void {
    if (this.phonics) {
      this.store.unrevealPhonicsCard();
    } else {
      this.store.unrevealCard();
    }
    this.revealed = false;
    this.onChange();
  }

  // 释义区内的链接（单词、更多）先响应，随后冒泡到外层的收起/展开要跳过：
  // 父容器与子组件的点击同帧都会触发，只能靠时间窗去重
  private markInnerTap(): void {
    this.revealToggleGuardUntil = Date.now() + 400;
  }

  // 释义区点一下显示，再点一下收起
  private toggleReveal(): void {
    if (this.revealed) {
      this.hideReveal();
      return;
    }
    this.reveal();
  }

  // 不再自评：前进一张即默认按 Good 推进记忆曲线
  private async advance(): Promise<void> {
    // 正在朗读时不响应下一步和滑动切卡
    if (this.empty || this.recalling || this.audioBusy) {
      return;
    }
    const session = this.phonics ? this.store.phonicsSession : this.store.session;
    // 弱项学习、到期复习与卡片示例不做闭眼回想，直接进入练习
    const skipRecall = this.phonics || (session !== null &&
      (session.mode === 'weak' || session.mode === 'review' || session.mode === 'demo'));
    const done = this.phonics ? this.store.advancePhonicsCard() : await this.store.advanceCard();
    this.onChange();
    if (!done) {
      this.syncFromStore();
      if (!this.empty) {
        this.speakCard();
      }
      return;
    }
    if (this.phonics) {
      this.store.clearPhonicsSession();
    } else {
      this.store.clearSession();
    }
    if (skipRecall) {
      this.onDone();
      return;
    }
    this.beginRecall();
  }

  private beginRecall(): void {
    const user = this.store.activeUser();
    const seconds = recallSecondsOf(user);
    // 0 秒表示不做闭眼回想，学完直接进入练习
    if (seconds <= 0) {
      this.onDone();
      return;
    }
    this.recallLeft = seconds;
    this.recallDone = false;
    this.recalling = true;
    this.startTimer();
  }

  private startTimer(): void {
    this.stopTimer();
    this.timerId = setInterval(() => {
      if (this.recallLeft <= 1) {
        this.recallLeft = 0;
        this.recallDone = true;
        this.stopTimer();
        return;
      }
      this.recallLeft -= 1;
    }, 1000);
  }

  private stopTimer(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private finish(): void {
    if (this.phonics) {
      this.store.clearPhonicsSession();
    } else {
      this.store.clearSession();
    }
    this.onChange();
    this.onExit();
  }

  build() {
    Column() {
      if (this.recalling) {
        this.recallView()
      } else if (this.finished) {
        this.emptyView()
      } else {
        this.studyView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  // 音标卡显示还差多少掌握；单词卡的新 / 复 / 抽 / 补由卡片中部的 WordKindTag 统一显示，
  // 这里不再重复，避免同一张卡出现两个不一致的状态。
  private sourceBadge(): string {
    const user = this.store.activeUser();
    if (!user || this.isWordCard) {
      return '';
    }
    const state = phonemeStateOf(this.store.state, user.id, this.cardKey);
    const score = state ? state.score : 0;
    const left = Math.max(0, Math.round((1 - score / PHONEME_MAX_SCORE) * 100));
    return this.t(`${left}% to go`, `还差 ${left}%`);
  }

  // 学习卡的毕业分圆环：只有单词卡、且分数达到「即将毕业」阈值时才显示，-1 表示不显示。
  // 音标不参与毕业，分数再高也不画圆环。
  private ringScore(): number {
    // 卡片示例不写 state，画真实分数会误导
    if (!this.isWordCard || this.store.demo) {
      return -1;
    }
    const user = this.store.activeUser();
    if (!user) {
      return -1;
    }
    const graduated = graduatedOf(this.store.state, user.id, this.cardKey);
    let score = 0;
    if (graduated !== undefined && graduated.graduated === 1) {
      score = graduationScoreOf(graduated);
    } else {
      const row = itemStateOf(this.store.state, user.id, this.cardKey);
      score = row === undefined ? 0 : graduationScoreOf(row);
    }
    // 「即将毕业」阈值按用户存：用户没设置过就回退设备级默认
    return score >= nearingProgressOfUser(this.store.state, this.store.state.activeUserId) ? score : -1;
  }

  @Builder
  studyView() {
    Column({ space: 14 }) {
      Row() {
        Text(this.t('Study', '学习'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(this.cardCounter)
          .fontSize(13)
          .fontColor(Palette.sub)
        Text(this.t('  Close', '  关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          // 中途关闭交给宿主页统一确认：确认后保留本轮进度，下次进入可以从这张卡继续
          .onClick(() => this.onExit())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 4 })

      if (!this.empty) {
        Scroll() {
          Column({ space: 16 }) {
            Column({ space: 12 }) {
              // 顶部一行：左侧词性标签与身份徽标，右侧喇叭，和单词卡片保持一致
              Row() {
                if (this.cardPos.length > 0) {
                  // 非交互标签：用中性灰底小字，和右侧可点击的蓝色按钮区分
                  Text(this.cardPos)
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.sub)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(Palette.chipBg)
                    .borderRadius(6)
                }
                if (this.phonics) {
                  Text(this.t('P', '自'))
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.primary)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(Palette.primarySoft)
                    .borderRadius(6)
                    .margin({ left: this.cardPos.length > 0 ? 6 : 0 })
                }
                if (!this.phonics && this.sourceBadge().length > 0) {
                  Text(this.sourceBadge())
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.primary)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(Palette.primarySoft)
                    .borderRadius(6)
                    .margin({ left: this.cardPos.length > 0 ? 6 : 0 })
                }
                if (!this.phonics) {
                  Text(this.practiceLabel())
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.primary)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(Palette.primarySoft)
                    .borderRadius(6)
                    .margin({ left: 6 })
                }
                // 词类型标签（新 / 复 / 抽 / 补）跟着顶部这一行，不再单独占单词上方一行
                if (!this.phonics && this.wordKind().length > 0) {
                  Row() {
                    WordKindTag({ kinds: [this.wordKind()], zh: this.store.settings().uiLanguage === 'zh' })
                  }
                  .margin({ left: 6 })
                }
                Blank()
                // 分数过了「即将毕业」阈值：右上角挂圆环，随时看到离毕业还差多少
                if (!this.phonics && this.ringScore() >= 0) {
                  ScoreRing({ score: this.ringScore() })
                }
                // 单词卡的喇叭在音标行里（英式、美式各一个），这里只给音标卡
                if (!this.isWordCard) {
                  SpeakerButton({
                    canPlay: this.canListen(),
                    source: AudioFacade.phonemePlaysFromFile(this.cardKey) ? 'raw' : 'tts',
                    playKey: AudioFacade.playKeyPhoneme(this.cardKey),
                    onTap: () => this.speakCard(true)
                  })
                }
              }
              .width('100%')

              if (this.ttsUnavailable && this.isWordCard) {
                Text(this.t('Speech engine unavailable. Install the English voice pack in system settings.',
                  '语音引擎不可用，请在系统设置中安装英语语音包'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width('100%')
              }

              // 所有卡片都保留图片位：有配图显示简笔画，没有配图留空，切卡时不跳动
              Column({ space: 2 }) {
                Row() {
                  if (this.art() !== undefined) {
                    Image(this.art() as Resource)
                      .width(72)
                      .height(72)
                      .objectFit(ImageFit.Contain)
                      .draggable(false)
                  }
                }
                .width('100%')
                .height(72)
                .margin({ top: -6, bottom: -6 })
                .justifyContent(FlexAlign.Center)

                // 单词和音标的字形高度不同，标题行按最高字形固定高度
                Row() {
                  if (this.isWordCard) {
                    WordLine({
                      word: this.cardWord,
                      ipa: this.displayIpa(),
                      symbols: phonemesForWord(this.cardWord, this.displayIpa(), ipaSourceOf(this.store.state),
                        this.shownIpaUsStyle()),
                      expanded: this.expanded,
                      onToggle: (open: boolean) => {
                        this.expanded = open;
                      }
                    })
                  } else {
                    Column({ space: 2 }) {
                      Text(this.cardWord)
                        .fontSize(42)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(phonemeTypeColorFor(this.cardKey))
                        .height(60)
                        .lineHeight(60)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .constraintSize({ maxWidth: '100%' })
                        .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                        .onClick(() => this.onOpenPhoneme(this.cardKey))
                    }
                  }
                }
                .width('100%')
                .constraintSize({ minHeight: 60 })
                .justifyContent(FlexAlign.Center)
              }
              .width('100%')

              // 音标卡的标题本身就是音标，不再重复一行；固定占位保持高度一致
              // 只显示设置里选定的那一种口音的音标；另一种不显示，
              // 该口音缺音标时保留占位，避免下方条目跳动
              if (this.isWordCard && this.hasAccentIpa(this.shownAccent())) {
                Column({ space: 2 }) {
                  this.ipaRow(this.shownAccent())
                }
                .width('100%')
              } else {
                Stack() {
                }
                .width('100%')
                .height(28)
              }

              // 变形词（studies 等）标注与原形的关系，点击打开原形卡片
              if (this.formLabel().length > 0) {
                Text(this.formLabel())
                  .fontSize(12)
                  .fontColor(Palette.primary)
                  .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .onClick(() => this.onOpenWord(this.formBase()))
              }

              Divider().color(Palette.line)

              // 未揭示提示和揭示后的释义共用固定高度
              Column({ space: 6 }) {
                if (this.revealed) {
                  Text(this.t('Meaning', '释义'))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .width('100%')
                  // 释义始终可点词跳转；默认只显示第一条，最多三行
                  Column() {
                    if (this.cardMeaningMissing()) {
                      // 三个释义字段都空：给一个入口直接去补词条
                      Text(this.t('N/A · tap to open the word', 'N/A · 点击打开词卡'))
                        .fontSize(20)
                        .fontColor(Palette.primary)
                        .decoration({ type: TextDecorationType.Underline })
                        .width('100%')
                        .onClick(() => {
                          // 点词条入口：只打开词卡，不收起释义
                          this.markInnerTap();
                          this.onOpenWord(this.cardKey);
                        })
                    } else {
                      TappableText({
                        text: firstMeaning(this.cardMeaning),
                        fontSize: 20,
                        onWord: (word: string) => {
                          this.markInnerTap();
                          this.onOpenWord(word);
                        }
                      })
                    }
                  }
                  .width('100%')
                  .constraintSize({ maxHeight: 90 })
                  .clip(true)

                  Text(this.t('more...', '更多...'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .width('100%')
                    .textAlign(TextAlign.End)
                    .visibility(this.showMeaningMore() ? Visibility.Visible : Visibility.Hidden)
                    .onClick(() => {
                      // 打开释义列表：不收起释义
                      this.markInnerTap();
                      this.openMeaningDialog();
                    })
                } else {
                  Text(this.t('Tap to reveal the meaning', '点击显示释义'))
                    .fontSize(14)
                    .fontColor(Palette.sub)
                  Text(this.t('Try to remember before you look.', '看答案前先回忆一下。'))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                }
              }
              .width('100%')
              .justifyContent(this.revealed ? FlexAlign.Start : FlexAlign.Center)
              .constraintSize({ minHeight: 140, maxHeight: 140 })
              .padding({ top: 4, bottom: 4 })
              .onClick(() => {
                // 点一下显示释义，再点一下收起；刚点过内部链接时跳过这次冒泡
                if (Date.now() < this.revealToggleGuardUntil) {
                  return;
                }
                this.toggleReveal();
              })

              // 例句区收起时保留布局但不绘制：卡片高度不随显示/隐藏变化，避免下方按钮跳动
              if (this.cardExample.length > 0) {
                Divider().color(Palette.line)
                  .visibility(this.revealed ? Visibility.Visible : Visibility.Hidden)
                Column({ space: 6 }) {
                  Text(this.t('Example', '例句'))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .width('100%')
                  TappableText({
                    text: this.cardExample,
                    fontSize: 15,
                    onWord: (word: string) => this.onOpenWord(word)
                  })
                }
                .width('100%')
                .visibility(this.revealed ? Visibility.Visible : Visibility.Hidden)
              }
            }
            .width('100%')
            .padding(22)
            .backgroundColor(Palette.surface)
            .borderRadius(22)
            .gesture(
              SwipeGesture({ direction: SwipeDirection.Horizontal })
                .onAction(() => this.advance())
            )

            AppButton({
              label: this.t('Next', '下一步'),
              isEnabled: !this.audioBusy,
              onTap: () => this.advance()
            })

            if (this.shadowAvailable()) {
              AppButton({
                label: this.t('Shadow this card', '跟读这张卡'),
                bg: Palette.primarySoft,
                fg: Palette.primary,
                onTap: () => this.openShadowDialog()
              })
            }

            if (this.onlineAvailable() && this.isWordCard && this.cardKey.length > 0) {
              Text(this.t('Edit this entry', '编辑此词条'))
                .fontSize(12)
                .fontColor(this.specQueued() ? Palette.sub : Palette.primary)
                .decoration({
                  type: TextDecorationType.Underline,
                  color: this.specQueued() ? Palette.sub : Palette.primary
                })
                .textAlign(TextAlign.Center)
                .width('100%')
                .onClick(() => this.editWord())
            }

            Text(this.t('Tap Next or swipe the card to continue.', '点“下一步”或滑动卡片继续。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ bottom: 24 })
          }
          .padding({ left: 20, right: 20, top: 10 })
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }

  // 闭眼回想倒计时：结束后提示进入练习
  @Builder
  recallView() {
    Column({ space: 18 }) {
      Row() {
        Blank()
        Text(this.t('Close', '关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.finish())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12 })

      Blank()
      Text(this.t('Close your eyes', '闭上眼睛'))
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
        .textAlign(TextAlign.Center)
      Text(this.t('Recall what you just learned in this round.', '回忆这一轮刚学过的内容。'))
        .fontSize(14)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
        .lineHeight(22)
        .padding({ left: 32, right: 32 })

      Text(`${this.recallLeft}`)
        .fontSize(92)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.recallDone ? Palette.success : Palette.primary)

      if (this.recallDone) {
        Text(this.t('Time is up. Ready for practice?', '时间到，准备练习了吗？'))
          .fontSize(16)
          .fontColor(Palette.ink)
          .textAlign(TextAlign.Center)
      } else {
        Text(this.t('Stay calm and go over the cards in your mind.', '放轻松，在脑海里过一遍卡片。'))
          .fontSize(13)
          .fontColor(Palette.sub)
          .textAlign(TextAlign.Center)
          .padding({ left: 32, right: 32 })
      }
      Blank()

      if (this.recallDone) {
        AppButton({
          label: this.t('Start practice', '开始练习'),
          onTap: () => this.onDone()
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, bottom: 24 })
  }

  @Builder
  emptyView() {
    Column({ space: 14 }) {
      Blank()
      Text(this.t('No cards for this round', '本轮没有卡片'))
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
      Blank()
      AppButton({ label: this.t('Close', '关闭'), onTap: () => this.finish() })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, bottom: 24 })
  }
}
