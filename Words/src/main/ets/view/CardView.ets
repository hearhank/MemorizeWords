import { AppStore } from '../data/AppStore';
import { letterEntry } from '../data/AlphabetData';
import { PHONEMES, PhonemeInfo, canPlayPhoneme, displayIpa, displayPhoneme, exampleAccentFor, phonemeAccentTag,
  phonemeCardTip, phonemeFontSize, phonemeSampleWord, phonemeSymbolFor, phonemeTypeBgFor, phonemeTypeColorFor,
  spellingChips } from '../data/PhonemeData';
import { phonemeTipImage } from '../data/PhonemeTipImages';
import { UserProfile, DictEntry, GraduatedWord, ItemKind, Library, SessionCard, Unit, accentOf, accentTagOf,
  cardShowsChinese, hasIpaFor, ipaReadings, ipaAccentOf, meaningFor, normWord, todayKey } from '../model/Models';
import { findEntry, ipaSourceOf } from '../logic/Scheduler';
import { phonemesForWord } from '../logic/PhonemeSplit';
import { coveredOwners } from '../logic/PhonemeAlign';
import { graduatedOf, itemStateOf, studyWordKindOf } from '../logic/Score';
import { PHONEME_MAX_SCORE, phonemeStateOf } from '../logic/PhonemePlan';
import { AudioFacade } from '../service/AudioFacade';
import { common } from '@kit.AbilityKit';
import { OnlineLookup } from '../service/OnlineLookup';
import { AppButton, Palette, SpeakerButton, Tag } from '../common/Ui';
import { TappableText } from '../common/TappableText';
import { cardTr, isChinese } from '../common/I18n';
import { ShadowPracticeDialog } from './ShadowPracticeDialog';
import { wordArtOf } from '../common/WordArt';
import { IpaLine } from './IpaLine';
import { WordLine } from './WordLine';
import { GateDialog } from './GateDialog';
import { GATE_PIN, gateMode } from '../logic/PinGate';
import { isQueued } from '../logic/SpecQueue';
import { firstMeaning, splitMeanings } from '../logic/MeaningList';
import { MeaningDialog } from './MeaningDialog';
import { WordKindTag } from './WordKindTag';
import { display } from '@kit.ArkUI';

// 音标卡的示例单词最多展示几个
const EXAMPLE_LIMIT: number = 4;

@Component
export struct CardView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevision') revision: number = 0;
  @Prop cardKind: string = 'word';
  @Prop @Watch('onCardChanged') cardKey: string = '';
  @Prop cardIndex: number = 0;
  @Prop cardTotal: number = 0;
  // 卡片示例里不写数据，练习入口也就无意义（点了也不会计分），直接不渲染
  demo: boolean = false;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 音标默认整段显示，点击后拆成独立音标块逐个查看；
  // 设置里打开「学习卡默认拆成色块」时一进卡片就是拆开状态
  @State ipaExpanded: boolean = false;
  // 同一口音有多个读音时的展示序号，点注脚切换
  @State ipaReading: number = 0;
  // 英式、美式各自的读音序号：卡片同时显示两行音标，各自独立切换
  @State ukReading: number = 0;
  @State usReading: number = 0;
  // 卡片内容是否已滑到顶/底：上下滑翻卡只在边缘生效，避免和内容滚动打架
  @State atTop: boolean = true;
  @State atBottom: boolean = false;
  private scroller: Scroller = new Scroller();
  // 词库未收录时自动在线查询，查到完整结果再提示添加到词典
  @State lookupBusy: boolean = false;
  @State lookupDone: boolean = false;
  @State lookupOk: boolean = false;
  @State lookupText: string = '';
  // 选中的常见拼写；单选，再点一下取消
  @State activeSpelling: string = '';
  // 发音技巧弹层
  @State showTip: boolean = false;
  // 语音引擎不可用（无英语语音包/创建失败），界面要给提示而不是静默
  @StorageProp('ttsUnavailable') ttsUnavailable: boolean = false;
  @State onlineIpa: string = '';
  @State onlineIpaUs: string = '';
  // 在线结果里那行音标实际用的是美式还是英式
  @State onlineIpaAccent: string = '';
  @State onlinePos: string = '';
  @State onlineMeaning: string = '';
  @State onlineMeaningCn: string = '';
  @State onlineExample: string = '';
  private lookupKey: string = '';
  // 在线查词是否可用：关闭时不联网、不显示在线结果区入口。
  // 每次使用时求值，不在首帧固化：切到「仅本地功能」后不必重进页面
  private onlineAvailable(): boolean {
    return OnlineLookup.available();
  }
  // 上一次自动朗读的卡片：同一张卡不重复触发
  private lastAutoKey: string = '';
  private gateDialog: CustomDialogController | null = null;
  private shadowDialog: CustomDialogController | null = null;
  private meaningDialog: CustomDialogController | null = null;
  // 释义超过三行时右下角显示 more
  @State meaningOverflow: boolean = false;
  private shadowAvailable(): boolean {
    return this.store.settings().shadowEnabled !== false && this.cardKey.length > 0 &&
      (this.isSoundCard() || (this.isWord() && !this.isLetterCard()));
  }

  private openShadowDialog(): void {
    if (!this.shadowAvailable()) {
      return;
    }
    this.shadowDialog = new CustomDialogController({
      builder: ShadowPracticeDialog({
        kind: this.isSoundCard() ? ItemKind.PHONEME : ItemKind.WORD,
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

  onRoot: () => void = () => {};
  onClose: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onAddWord: (word: string) => void = () => {};
  // 编辑词条：交给宿主页去打开全屏词条编辑表单
  onEditWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onPracticeSound: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};
  // 词条写入后通知外层刷新 revision，让本卡立刻显示新词条
  onChanged: () => void = () => {};
  // 左右滑动切到上一张 / 下一张，-1 为上一张
  onStep: (delta: number) => void = () => {};

  private canPrev(): boolean {
    return this.cardIndex > 0;
  }

  private canNext(): boolean {
    return this.cardIndex + 1 < this.cardTotal;
  }

  // 该方向能不能翻：两侧箭头与滑动共用这一处判断
  private allows(forward: boolean): boolean {
    return forward ? this.canNext() : this.canPrev();
  }

  // 播放中的滑动一律不放行：新卡会立即自动朗读，两张卡的读音会叠在一起
  private step(delta: number): void {
    if (!this.allows(delta > 0)) {
      return;
    }
    if (this.audioBusy) {
      this.onToast(this.t('Wait for the audio to finish', '等朗读结束再换卡'));
      return;
    }
    this.onStep(delta);
  }

  // 箭头只作提示：不可滑或正在播音时置淡，占位不变（不写 if，避免布局跳动）
  private arrowOpacity(forward: boolean): number {
    if (!this.allows(forward)) {
      return 0;
    }
    return this.audioBusy ? 0.2 : 0.5;
  }

  // 上下滑切卡专用：当前卡的声音没播完就直接终止再换卡，避免两张卡叠音。
  // 只给滑动手势用；箭头点击仍走 step()，保持「等朗读结束再换卡」的原行为。
  private swipeStep(delta: number): void {
    if (!this.allows(delta > 0)) {
      return;
    }
    if (this.audioBusy) {
      AudioFacade.stopAll();
    }
    this.onStep(delta);
  }

  private isWord(): boolean {
    return this.cardKind === 'word';
  }

  private isSoundCard(): boolean {
    return this.cardKind === 'phoneme';
  }

  private t(en: string, zh: string): string {
    return cardTr(this.store, en, zh);
  }

  // 这个单词会用哪种音源（local / raw / tts）：用于播放按钮上的音源标签
  private wordSource(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.store.settings().ipaAccent);
  }

  // 发音技巧：站点文案按口音选，缺站点数据的音标回退手写技巧
  private tipText(): string {
    return phonemeCardTip(this.cardKey, isChinese(this.store), this.store.settings().ipaAccent);
  }

  private tipImage(): Resource | undefined {
    return phonemeTipImage(this.cardKey);
  }

  private soundPlayable(): boolean {
    return canPlayPhoneme(this.cardKey);
  }

  private soundAccentTag(): string {
    return phonemeAccentTag(this.cardKey);
  }

  private exampleAccent(): string {
    return exampleAccentFor(this.cardKey, this.store.settings().ipaAccent);
  }

  private exampleSource(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.exampleAccent());
  }

  aboutToAppear(): void {
    AudioFacade.ensure();
    this.ipaExpanded = this.defaultIpaExpanded();
    this.refreshMeaningOverflow();
    if (this.isSoundCard()) {
      this.autoSpeak();
    } else {
      this.startLookup();
      this.autoSpeak();
    }
  }

  // 与学习卡同一个设置项：关闭时卡片先整段显示，点击才拆成字母块与音标块（按用户解析）
  private defaultIpaExpanded(): boolean {
    return this.store.studyIpaExpanded();
  }

  private onCardChanged(): void {
    this.ipaExpanded = this.defaultIpaExpanded();
    this.ipaReading = 0;
    this.ukReading = 0;
    this.usReading = 0;
    // 换卡后回到顶部：否则上一张的滚动位置会让上下滑一直处于「已到底」
    this.atTop = true;
    this.atBottom = false;
    this.scroller.scrollEdge(Edge.Top);
    this.activeSpelling = '';
    this.showTip = false;
    this.meaningOverflow = false;
    this.resetLookup();
    this.refreshMeaningOverflow();
    if (this.isSoundCard()) {
      this.autoSpeak();
    } else {
      this.startLookup();
      this.autoSpeak();
    }
  }

  // 释义显示语言或词条内容变化后重新判断是否需要 more
  private onRevision(): void {
    this.refreshMeaningOverflow();
  }

  // 打开或切卡时自动发声：音标走录音，单词/短语/字母走 TTS
  private autoSpeak(): void {
    if (!this.store.autoSpeakOnCard()) {
      return;
    }
    // aboutToAppear 与 onCardChanged 会各调一次，同一张卡只读一次
    if (this.cardKey === this.lastAutoKey) {
      return;
    }
    this.lastAutoKey = this.cardKey;
    if (this.isSoundCard()) {
      this.playSound();
      return;
    }
    const word = this.cardKey.trim();
    if (word.length === 0) {
      return;
    }
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, word,
      this.store.settings().ipaAccent);
  }

  private resetLookup(): void {
    this.lookupBusy = false;
    this.lookupDone = false;
    this.lookupOk = false;
    this.lookupText = '';
    this.onlineIpa = '';
    this.onlineIpaUs = '';
    this.onlinePos = '';
    this.onlineMeaning = '';
    this.onlineMeaningCn = '';
    this.onlineExample = '';
    this.lookupKey = '';
  }

  // 只有词典里确实没有这个词才联网；同一张卡自动查一次，失败后可手动重试
  private startLookup(force: boolean = false): void {
    // 在线查词总开关关闭时完全不联网，只显示“词典未收录”
    if (!this.onlineAvailable()) {
      return;
    }
    if (!this.isWord() || this.entry() || this.cardKey.length === 0) {
      return;
    }
    const key = this.cardKey;
    if (this.lookupBusy) {
      return;
    }
    if (!force && this.lookupDone && this.lookupKey === key) {
      return;
    }
    this.lookupKey = key;
    this.lookupBusy = true;
    this.lookupDone = false;
    this.lookupOk = false;
    this.lookupText = '';
    const settings = this.store.settings();
    OnlineLookup.fetch(key, settings.lookupSource, settings.lookupUrl, settings.lookupHosts).then((result) => {
      // 请求返回时可能已经切到别的卡
      if (this.cardKey !== key) {
        return;
      }
      this.lookupBusy = false;
      this.lookupDone = true;
      if (result === null) {
        this.lookupText = this.t('Could not get complete information online.', '无法在线获取完整信息。');
        return;
      }
      const ipa = result.ipa.trim();
      const ipaUs = result.ipaUs.trim();
      const meaning = result.meaning.trim();
      const meaningCn = result.meaningCn.trim();
      const hasIpa = ipa.length > 0 || ipaUs.length > 0;
      const hasMeaning = (meaning.length > 0 && meaning.toUpperCase() !== 'N/A') || meaningCn.length > 0;
      if (!hasIpa || !hasMeaning) {
        this.lookupText = this.t('Could not get complete information online.', '无法在线获取完整信息。');
        return;
      }
      this.onlineIpa = ipa.length > 0 ? ipa : ipaUs;
      this.onlineIpaUs = ipaUs.length > 0 ? ipaUs : ipa;
      this.onlineIpaAccent = ipaUs.length > 0 ? 'us' : 'uk';
      this.onlinePos = result.pos;
      this.onlineMeaning = meaning;
      this.onlineMeaningCn = meaningCn;
      this.onlineExample = result.example;
      this.lookupOk = true;
    });
  }

  // 在线结果也遵守卡片语言门控：只有开启中文释义且界面为中文时才显示中文
  private onlineMeaningText(): string {
    const settings = this.store.settings();
    if (cardShowsChinese(this.store.showMeaningCn(), settings.uiLanguage) && this.onlineMeaningCn.trim().length > 0) {
      return this.onlineMeaningCn;
    }
    return this.onlineMeaning;
  }

  private async addOnlineWord(): Promise<void> {
    if (this.store.demo || this.lookupBusy || !this.lookupOk) {
      return;
    }
    const added = await this.store.addWord(this.cardKey, this.onlineIpa, this.onlinePos,
      this.onlineMeaning, this.onlineExample, this.onlineMeaningCn, this.onlineIpaUs);
    if (!added) {
      this.onToast(this.t('This word already exists', '该词条已存在'));
      this.onChanged();
      return;
    }
    this.onToast(this.t('Word added', '词条已添加'));
    this.onChanged();
  }

  // 播放音标录音
  private playSound(): void {
    if (!canPlayPhoneme(this.cardKey)) {
      return;
    }
    AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, this.cardKey);
  }

  // 用户点击 Listen：播放中不接受重复点击
  private listenSound(): void {
    if (this.audioBusy) {
      return;
    }
    this.playSound();
  }

  private user(): UserProfile | undefined {
    return this.store.activeUser();
  }

  private entry(): DictEntry | undefined {
    if (this.isLetterCard()) {
      return letterEntry(this.cardKey);
    }
    return findEntry(this.store.state, this.cardKey);
  }

  // 字母按单词卡展示，数据来自字母表，不写入共享词典
  private isLetterCard(): boolean {
    return this.cardKind === 'letter';
  }

  // 当前卡今天练了几次：学习卡与练习卡共用，0 次时不展示
  private practiceCount(): number {
    if (this.demo || this.cardKey.length === 0) {
      return 0;
    }
    const kind = this.isSoundCard() ? ItemKind.PHONEME : ItemKind.WORD;
    return this.store.practiceCountOf(kind, this.cardKey);
  }

  private practiceLabel(): string {
    return this.t(`Today ×${this.practiceCount()}`, `今天 ${this.practiceCount()} 次`);
  }

  private phoneme(): PhonemeInfo | undefined {
    return PHONEMES.find((p: PhonemeInfo) => p.symbol === this.cardKey);
  }

  private descriptionText(): string {
    const info = this.phoneme();
    return info ? info.description : '';
  }

  // 固定例词：「as in fish」里的那个词，也是喇叭读的词
  private fixedWord(): string {
    return phonemeSampleWord(this.cardKey);
  }

  // 把「as in fish」拆成前缀 + 可点的固定例词
  private descriptionPrefix(): string {
    const full = this.descriptionText();
    const word = this.fixedWord();
    if (word.length === 0) {
      return full;
    }
    const at = full.lastIndexOf(word);
    return at > 0 ? full.substring(0, at) : full;
  }

  // 具体发音类型：短元音、爆破音、摩擦音等（音标内容保持英文）
  private typeLabel(): string {
    const info = this.phoneme();
    return info ? info.type : '';
  }

  // 按发音类型着色
  private typeColor(): string {
    return phonemeTypeColorFor(this.cardKey);
  }

  private typeBg(): string {
    return phonemeTypeBgFor(this.cardKey);
  }

  // 常见字母拼写（展示用人工整理的列表）
  private spellings(): string[] {
    return spellingChips(this.cardKey);
  }

  // 单词的毕业行：未学过时为空
  private wordGraduated(): GraduatedWord | undefined {
    if (this.isLetterCard()) {
      return undefined;
    }
    const user = this.user();
    if (!user) {
      return undefined;
    }
    return graduatedOf(this.store.state, user.id, normWord(this.cardKey));
  }

  // 是否进入过学习（item_state 或毕业行）
  private wordStarted(): boolean {
    const user = this.user();
    if (!user) {
      return false;
    }
    const key = normWord(this.cardKey);
    return itemStateOf(this.store.state, user.id, key) !== undefined ||
      graduatedOf(this.store.state, user.id, key) !== undefined;
  }

  private phonemeScore(): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    const state = phonemeStateOf(this.store.state, user.id, this.cardKey);
    return state ? state.score : 0;
  }

  private phonemeSeen(): boolean {
    const user = this.user();
    if (!user) {
      return false;
    }
    const state = phonemeStateOf(this.store.state, user.id, this.cardKey);
    return state !== undefined && state.showCount > 0;
  }

  private statusKind(): string {
    if (this.isWord() || this.isLetterCard()) {
      if (!this.entry()) {
        return 'missing';
      }
      const word = this.wordGraduated();
      if (word && word.graduated === 1) {
        return 'mastered';
      }
      return this.wordStarted() ? 'learning' : 'new';
    }
    if (this.phonemeScore() >= PHONEME_MAX_SCORE) {
      return 'mastered';
    }
    return this.phonemeSeen() ? 'learning' : 'new';
  }

  private statusText(): string {
    const kind = this.statusKind();
    if (kind === 'missing') {
      return this.t('Not in dictionary', '词典未收录');
    }
    if (kind === 'mastered') {
      return this.t('Mastered', '已掌握');
    }
    if (kind === 'learning') {
      return this.t('Learning', '学习中');
    }
    return this.t('New', '新词');
  }

  private statusColor(): string {
    const kind = this.statusKind();
    if (kind === 'missing') {
      return Palette.warning;
    }
    if (kind === 'mastered') {
      return Palette.success;
    }
    if (kind === 'learning') {
      return Palette.primary;
    }
    return Palette.sub;
  }

  private examples(): SessionCard[] {
    const user = this.user();
    if (!user) {
      return [];
    }
    return this.store.phonemeExamples(user.id, this.cardKey);
  }

  private listenWord(): void {
    const entry = this.entry();
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context,
      entry ? entry.word : this.cardKey, this.store.settings().ipaAccent, true);
  }

  // 示例单词：按选中的常见拼写过滤，最多 4 个
  private filteredExamples(): SessionCard[] {
    const all = this.examples();
    const needle = this.activeSpelling.toLowerCase();
    const picked: SessionCard[] = [];
    for (const example of all) {
      if (needle.length > 0 && example.word.toLowerCase().indexOf(needle) < 0) {
        continue;
      }
      picked.push(example);
      if (picked.length >= EXAMPLE_LIMIT) {
        break;
      }
    }
    return picked;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.cardBody()
      // 上下两个提示箭头：上=上一张，下=下一张；Transparent 让 Scroll 与滑动手势照常拿到触摸
      Column() {
        this.arrowMark(false)
        Blank()
        this.arrowMark(true)
      }
      .width('100%')
      .height('100%')
      .padding({ top: 2, bottom: 2 })
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(HorizontalAlign.Center)
      .hitTestBehavior(HitTestMode.Transparent)
      if (this.showTip) {
        this.tipSheet()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  tipSheet() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.showTip = false;
        })
      Column({ space: 12 }) {
        Row() {
          Text(this.t('How to make it', '发音技巧'))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
          Blank()
          Text(this.t('Close', '关闭'))
            .fontSize(14)
            .fontColor(Palette.primary)
            .onClick(() => {
              this.showTip = false;
            })
        }
        .width('100%')
        Scroll() {
          Column({ space: 12 }) {
            if (this.tipImage() !== undefined) {
              Image(this.tipImage() as Resource)
                .width('100%')
                .aspectRatio(328 / 246)
                .objectFit(ImageFit.Contain)
                .backgroundColor('#FFFFFF')
                .borderRadius(10)
                .draggable(false)
            }
            Text(this.tipText())
              .fontSize(14)
              .fontColor(Palette.ink)
              .lineHeight(23)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .constraintSize({ maxHeight: 420 })
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
      }
      .margin({ left: 24, right: 24 })
      .padding(20)
      .backgroundColor(Palette.surface)
      .borderRadius(18)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  arrowMark(forward: boolean) {
    Image($r('app.media.ic_chevron_right'))
      .width(22)
      .height(22)
      .padding(6)
      .borderRadius(14)
      .fillColor(Palette.primary)
      .backgroundColor(Palette.surface)
      .opacity(this.arrowOpacity(forward))
      // 右箭头转成下箭头（下一张）与上箭头（上一张）
      .rotate({ angle: forward ? 90 : -90 })
      .onClick(() => this.step(forward ? 1 : -1))
  }

  // 一行音标 + 该口音自己的播放按钮，与学习卡同一结构
  @Builder
  ipaRow(accent: string) {
    Row({ space: 6 }) {
      Column() {
        IpaLine({
          ipa: this.accentIpa(accent),
          symbols: phonemesForWord(this.wordTitle(), this.accentIpa(accent),
            ipaSourceOf(this.store.state), accentOf(accent) === 'us'),
          covered: coveredOwners(this.wordTitle(), this.accentIpa(accent),
            phonemesForWord(this.wordTitle(), this.accentIpa(accent),
              ipaSourceOf(this.store.state), accentOf(accent) === 'us')),
          accentLabel: accentTagOf(accent),
          usStyle: accentOf(accent) === 'us',
          readingIndex: accent === 'uk' ? this.ukReading : this.usReading,
          readingTotal: this.accentReadings(accent).length,
          expanded: this.ipaExpanded,
          onToggle: (open: boolean) => {
            this.ipaExpanded = open;
          },
          onOpenPhoneme: (symbol: string) => this.onOpenPhoneme(symbol),
          onCycleReading: () => this.cycleAccentReading(accent)
        })
      }
      .layoutWeight(1)

      SpeakerButton({
        diameter: 32,
        canPlay: !this.audioBusy,
        source: this.accentSource(accent),
        accent: accent,
        playKey: AudioFacade.playKeyWord(this.wordTitle(), accent),
        onTap: () => this.speakAccent(accent, true)
      })
    }
    .width('100%')
  }

  @Builder
  cardBody() {
    Column() {
      Row({ space: 12 }) {
        Text(this.t('Root', '首张'))
          .fontSize(13)
          .fontColor(this.cardIndex > 0 ? Palette.primary : Palette.sub)
          .onClick(() => this.onRoot())
        Blank()
        Text(`${this.cardIndex + 1} / ${this.cardTotal}`)
          .fontSize(12)
          .fontColor(Palette.sub)
        Text(this.t('Done', '完成'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.onClose())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Scroll(this.scroller) {
        Column({ space: 16 }) {
          if (this.isSoundCard()) {
            this.soundCard()
          } else {
            this.wordCard()
          }
        }
        .padding({ left: 20, right: 20, bottom: 28 })
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
    // 上下滑翻卡：与内容滚动并行识别，只有滚到顶/底之后继续滑才换卡，避免抢走滚动
    .parallelGesture(
      PanGesture({ direction: PanDirection.Vertical, distance: 20 })
        .onActionStart(() => {
          this.atTop = this.scroller.currentOffset().yOffset <= 0;
          this.atBottom = this.scroller.isAtEnd();
        })
        .onActionEnd((event: GestureEvent) => {
          // 上滑 = 下一张（需已到底），下滑 = 上一张（需已在顶）；内容不够长时两个方向都可用
          if (event.offsetY <= -60 && this.atBottom) {
            this.swipeStep(1);
            return;
          }
          if (event.offsetY >= 60 && this.atTop) {
            this.swipeStep(-1);
          }
        })
    )
  }

  @Builder
  wordCard() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        if (this.entry() && this.entryPos().length > 0) {
          Text(this.entryPos())
            .fontSize(11)
            .fontColor(Palette.primary)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(8)
        }
        if (this.isLetterCard()) {
          Tag({ label: this.t('Letter', '字母'), bg: Palette.surface, fg: Palette.primary })
        } else {
          Tag({ label: this.statusText(), bg: Palette.surface, fg: this.statusColor() })
        }
        Tag({ label: this.practiceLabel() })
        if (this.wordKind().length > 0) {
          WordKindTag({ kinds: [this.wordKind()], zh: this.store.settings().uiLanguage === 'zh' })
        }
        Blank()
        // 单词卡的喇叭在英式、美式两行音标里，各管一个口音；字母卡没有音标行，仍放这里
        if (this.isLetterCard()) {
          SpeakerButton({
            canPlay: !this.audioBusy,
            source: this.wordSource(this.wordTitle()),
            accent: accentOf(this.store.settings().ipaAccent),
            playKey: AudioFacade.playKeyWord(this.wordTitle(), this.store.settings().ipaAccent),
            onTap: () => this.listenWord()
          })
        }
      }
      .width('100%')

      if (this.ttsUnavailable) {
        Text(this.t('Speech engine unavailable. Install the English voice pack in system settings.',
          '语音引擎不可用，请在系统设置中安装英语语音包'))
          .fontSize(11)
          .fontColor(Palette.sub)
          .width('100%')
      }

      // 所有单词卡都保留图片位：有配图显示简笔画，没有配图留空，切卡时不跳动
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

        if (this.isWord()) {
          WordLine({
            word: this.wordTitle(),
            ipa: this.wordIpa(),
            symbols: phonemesForWord(this.wordTitle(), this.wordIpa(), ipaSourceOf(this.store.state),
              this.wordIpaUsStyle()),
            expanded: this.ipaExpanded,
            lines: 2,
            onToggle: (expanded: boolean) => {
              this.ipaExpanded = expanded;
            }
          })
        } else {
          Text(this.wordTitle())
            .fontSize(42)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
            .textAlign(TextAlign.Center)
            .width('100%')
        }
      }
      .width('100%')

      // 只显示设置里选定的那一种口音的音标；另一种不显示。
      // 该口音没有音标（例如美式缺 ipaUs）时整块不渲染，也不退回另一种口音
      if (this.isWord() && this.hasAccentIpa(this.shownAccent())) {
        Column({ space: 2 }) {
          this.ipaRow(this.shownAccent())
        }
        .width('100%')
      }

      // 变形词（studies 等）标注与原形的关系，点击打开原形卡片
      if (this.formLabel().length > 0) {
        Text(this.formLabel())
          .fontSize(12)
          .fontColor(Palette.primary)
          .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 2 })
          .onClick(() => this.onOpenWord(this.formBase()))
      }

      Divider().color(Palette.line)

      if (this.entry()) {
        Column({ space: 8 }) {
          Text(this.t('Meaning', '释义'))
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
          // 释义最多三行，超出或多条时右下角显示 more，点开弹窗查看全部
          Column() {
            TappableText({
              text: this.displayedMeaning(),
              fontSize: 20,
              onWord: (word: string) => this.onOpenWord(word)
            })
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
            .onClick(() => this.openMeaningDialog())
          Text(this.t('Underlined words open their own card.', '带下划线的单词可以打开独立卡片。'))
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
        }
        .width('100%')

        // 变形词沿用原形释义，不展示原形的例句
        if (this.formBase().length === 0) {
          Column({ space: 6 }) {
            Text(this.t('Example', '例句'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
            TappableText({
              text: this.exampleText(),
              fontSize: 16,
              color: this.entryExample().length > 0 ? Palette.ink : Palette.sub,
              onWord: (word: string) => this.onOpenWord(word)
            })
          }
          .width('100%')
        }
      } else {
        Column({ space: 10 }) {
          if (this.lookupBusy) {
            Text(this.t('Looking up online...', '正在在线查询…'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
          } else if (this.lookupOk) {
            Text(this.t('Found online', '在线查询结果'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
            if (this.onlineIpaUs.length > 0) {
              Row({ space: 4 }) {
                Text(displayIpa(this.onlineIpaUs))
                  .fontSize(16)
                  .fontColor(Palette.sub)
                  .textAlign(TextAlign.Center)
                Text(this.onlineIpaAccent === 'us' ? 'US' : 'UK')
                  .fontSize(10)
                  .fontColor(Palette.sub)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
            }
            if (this.onlinePos.length > 0) {
              Text(this.onlinePos)
                .fontSize(10)
                .fontColor(Palette.sub)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor(Palette.chipBg)
                .borderRadius(6)
            }
            Text(this.onlineMeaningText())
              .fontSize(18)
              .fontColor(Palette.ink)
              .textAlign(TextAlign.Center)
              .width('100%')
            Row({ space: 10 }) {
              Text(this.t('Add to dictionary', '添加到词典'))
                .fontSize(14)
                .fontColor(Palette.onPrimary)
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(Palette.primary)
                .borderRadius(10)
                .onClick(() => {
                  this.addOnlineWord();
                })
              Text(this.t('Edit first', '先编辑'))
                .fontSize(14)
                .fontColor(Palette.primary)
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(10)
                .onClick(() => this.onAddWord(this.cardKey))
            }
          } else {
            Text(this.lookupText.length > 0 ? this.lookupText
              : this.t('This word is not in the shared dictionary yet.', '共享词典尚未收录这个单词。'))
              .fontSize(15)
              .fontColor(Palette.warning)
              .textAlign(TextAlign.Center)
              .width('100%')
            Row({ space: 10 }) {
              if (this.onlineAvailable()) {
                Text(this.t('Retry', '重试'))
                  .fontSize(14)
                  .fontColor(Palette.primary)
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(10)
                  .onClick(() => {
                    this.startLookup(true);
                  })
                Text(this.t('Add entry', '添加词条'))
                  .fontSize(14)
                  .fontColor(Palette.primary)
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(10)
                  .onClick(() => this.onAddWord(this.cardKey))
              }
            }
          }
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      }

      if (this.isSoundCard() || this.wordStarted()) {
        Row() {
          Text(this.reviewLine())
            .fontSize(11)
            .fontColor(Palette.sub)
        }
        .width('100%')
      }

      if (this.isWord() && !this.isLetterCard() && this.shadowAvailable()) {
        AppButton({
          label: this.t('Shadow this word', '跟读这个单词'),
          bg: Palette.primarySoft,
          fg: Palette.primary,
          onTap: () => this.openShadowDialog()
        })
      }

      if (this.onlineAvailable() && this.isWord() && !this.isLetterCard()) {
        Text(this.t('Edit this entry', '编辑此词条'))
          .fontSize(12)
          .fontColor(this.specQueued() ? Palette.sub : Palette.primary)
          .decoration({
            type: TextDecorationType.Underline,
            color: this.specQueued() ? Palette.sub : Palette.primary
          })
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 10 })
          .onClick(() => this.editWord())
      }
    }
    .width('100%')
    .padding(22)
    .backgroundColor(Palette.surface)
    .borderRadius(22)
  }

  @Builder
  soundCard() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Text(this.typeLabel())
          .fontSize(11)
          .fontColor(this.typeColor())
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(Palette.surface)
          .borderRadius(8)
        if (this.soundAccentTag().length > 0) {
          Tag({
            label: this.soundAccentTag(),
            bg: Palette.surface,
            fg: this.soundAccentTag() === 'US' ? Palette.usAccent : Palette.ukAccent
          })
        }
        Tag({ label: this.statusText(), bg: Palette.surface, fg: this.statusColor() })
        Tag({ label: this.practiceLabel() })
        Blank()
      }
      .width('100%')

      Stack({ alignContent: Alignment.TopEnd }) {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            // 只印设置口音对应的那个符号；该音在这套口音里不存在时不显示
            if (phonemeSymbolFor(this.cardKey, this.shownAccent()).length > 0) {
              Text(displayPhoneme(phonemeSymbolFor(this.cardKey, this.shownAccent())))
                .fontSize(phonemeFontSize(phonemeSymbolFor(this.cardKey, this.shownAccent()), 64))
                .fontWeight(FontWeight.Bold)
                .fontColor(this.typeColor())
                .onClick(() => this.listenSound())
            }
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Bottom)

        // 三个圆钮竖排固定在右上角：position 不占布局，音标的位置不会因为按钮变化
        Column({ space: 8 }) {
          SpeakerButton({
            canPlay: this.soundPlayable() && !this.audioBusy,
            source: AudioFacade.phonemePlaysFromFile(this.cardKey) ? 'raw' : 'tts',
            playKey: AudioFacade.playKeyPhoneme(this.cardKey),
            onTap: () => this.listenSound()
          })
          Row() {
            Text('?')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.primary)
          }
          .width(36)
          .height(36)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(Palette.primarySoft)
          .borderRadius(18)
          .opacity(this.tipText().length > 0 ? 1 : 0.4)
          .onClick(() => {
            if (this.tipText().length > 0) {
              this.showTip = true;
            }
          })
          if (this.shadowAvailable()) {
            Row() {
              Image($r('app.media.ic_mic'))
                .width(18)
                .height(18)
                .fillColor(Palette.primary)
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(Palette.primarySoft)
            .borderRadius(18)
            .onClick(() => this.openShadowDialog())
          }
        }
        .alignItems(HorizontalAlign.End)
        .position({ top: 0, right: 0 })
      }
      .width('100%')

      Row() {
        if (this.descriptionPrefix().length > 0) {
          Text(this.descriptionPrefix())
            .fontSize(14)
            .fontColor(Palette.sub)
        }
        Text(this.fixedWord())
          .fontSize(14)
          .fontColor(Palette.primary)
          .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
          .onClick(() => this.onOpenWord(this.fixedWord()))
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)

      if (this.spellings().length > 0) {
        Column({ space: 6 }) {
          Text(this.t('Common spellings', '常见拼写'))
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.spellings(), (spelling: string) => {
              Text(spelling)
                .fontSize(13)
                .fontColor(this.activeSpelling === spelling ? Palette.onPrimary : this.typeColor())
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(this.activeSpelling === spelling ? this.typeColor() : Palette.surface)
                .borderRadius(8)
                .margin({ right: 6, bottom: 6 })
                .onClick(() => {
                  // 单选，再点一下取消
                  this.activeSpelling = this.activeSpelling === spelling ? '' : spelling;
                })
            }, (spelling: string) => spelling)
          }
          .width('100%')
        }
        .width('100%')
      }

      Divider().color(Palette.line)

      Text(this.t('Example words', '示例单词'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
        .width('100%')

      Column({ space: 8 }) {
        ForEach(this.filteredExamples(), (example: SessionCard) => {
          this.exampleRow(example)
        }, (example: SessionCard, index: number) => `${index}_${example.word}`)
        if (this.filteredExamples().length === 0) {
          Text(this.t('No example with this spelling', '没有符合该拼写的示例单词'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
        }
      }
      .width('100%')

      if (!this.demo) {
        AppButton({
          label: this.t('Practice this sound', '练习这个音标'),
          bg: Palette.primarySoft,
          fg: Palette.primary,
          onTap: () => this.onPracticeSound(this.cardKey)
        })
      }
    }
    .width('100%')
    .padding(22)
    .backgroundColor(this.typeBg())
    .borderRadius(22)
  }

  @Builder
  exampleRow(example: SessionCard) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        if (this.isKnownWord(example.word)) {
          Text(example.word)
            .fontSize(17)
            .fontColor(Palette.primary)
            .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
            .onClick(() => this.onOpenWord(example.word))
        } else {
          Text(example.word)
            .fontSize(17)
            .fontColor(Palette.ink)
        }
        if (example.ipa.length > 0) {
          Text(example.ipa)
            .fontSize(12)
            .fontColor(Palette.sub)
        }
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      if (example.meaning.length > 0) {
        Text(example.meaning)
          .fontSize(11)
          .fontColor(Palette.sub)
          .maxLines(2)
          .textAlign(TextAlign.End)
          .layoutWeight(1)
      }
      SpeakerButton({
        canPlay: !this.audioBusy,
        diameter: 32,
        source: this.exampleSource(example.word),
        accent: accentOf(this.exampleAccent()),
        playKey: AudioFacade.playKeyWord(example.word, this.exampleAccent()),
        onTap: () => AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context,
          example.word, this.exampleAccent(), true)
      })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 9, bottom: 9 })
    .backgroundColor(Palette.bg)
    .borderRadius(12)
  }

  private isKnownWord(word: string): boolean {
    return findEntry(this.store.state, word) !== undefined;
  }

  private wordTitle(): string {
    const entry = this.entry();
    return entry ? entry.word : this.cardKey;
  }

  // 只有配了简笔画的单词返回资源，字母卡和音标卡不显示
  private art(): Resource | undefined {
    if (!this.isWord() || this.isLetterCard()) {
      return undefined;
    }
    return wordArtOf(normWord(this.wordTitle()));
  }

  private readings(): string[] {
    const entry = this.entry();
    return entry ? ipaReadings(entry, this.store.settings().ipaAccent) : [];
  }

  private wordIpa(): string {
    const list = this.readings();
    if (list.length === 0) {
      return '';
    }
    return list[Math.min(this.ipaReading, list.length - 1)];
  }

  private cycleIpaReading(): void {
    const total = this.readings().length;
    if (total > 1) {
      this.ipaReading = (this.ipaReading + 1) % total;
    }
  }

  // 卡片只显示一种音标：跟随设置里的口音
  private shownAccent(): string {
    return accentOf(this.store.settings().ipaAccent);
  }

  // 指定口音的全部读音：该口音没有音标时返回空数组
  private accentReadings(accent: string): string[] {
    const entry = this.entry();
    return entry ? ipaReadings(entry, accent) : [];
  }

  // 该口音有没有音标可显示：缺的那一套整行不渲染，与学习卡一致
  private hasAccentIpa(accent: string): boolean {
    const entry = this.entry();
    if (!entry) {
      return false;
    }
    return hasIpaFor(entry, accent);
  }

  private wordIpaUsStyle(): boolean {
    const entry = this.entry();
    return entry ? ipaAccentOf(entry, this.shownAccent()) === 'us' : false;
  }

  private accentIpa(accent: string): string {
    const list = this.accentReadings(accent);
    if (list.length === 0) {
      return '';
    }
    const index = accent === 'uk' ? this.ukReading : this.usReading;
    return list[Math.min(index, list.length - 1)];
  }

  private cycleAccentReading(accent: string): void {
    const total = this.accentReadings(accent).length;
    if (total <= 1) {
      return;
    }
    if (accent === 'uk') {
      this.ukReading = (this.ukReading + 1) % total;
    } else {
      this.usReading = (this.usReading + 1) % total;
    }
  }

  // 按指定口音朗读：两行音标各用自己口音的音源
  private speakAccent(accent: string, force: boolean): void {
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, this.wordTitle(), accent, force);
  }

  private accentSource(accent: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, this.wordTitle(), accent);
  }

  // 词类型标签（新 / 复 / 抽 / 补）：与学习卡同一套判定
  private wordKind(): string {
    if (!this.isWord() || this.isLetterCard() || this.cardKey.length === 0) {
      return '';
    }
    const user = this.store.activeUser();
    if (!user) {
      return '';
    }
    return studyWordKindOf(this.store.state, user.id, this.cardKey, todayKey());
  }

  // 音标注脚：与 wordIpa 同一口径，美式字段不可用时也是英式
  private accentLabel(): string {
    const entry = this.entry();
    if (!entry) {
      return '';
    }
    return accentTagOf(ipaAccentOf(entry, this.store.settings().ipaAccent));
  }

  // 已排进词条规范的词：链接置灰，再点一次把它上浮到列表最前
  private specQueued(): boolean {
    return this.cardKey.length > 0 && isQueued(this.store.state.specQueue, this.cardKey);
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
      this.onChanged();
    });
  }

  private entryPos(): string {
    const entry = this.entry();
    return entry ? entry.pos : '';
  }

  private entryMeaning(): string {
    const entry = this.entry();
    const settings = this.store.settings();
    return entry ? meaningFor(entry, cardShowsChinese(this.store.showMeaningCn(), settings.uiLanguage)) : '';
  }

  // 卡片默认只显示第一条释义，其余条目在 more 弹窗里查看
  private displayedMeaning(): string {
    return firstMeaning(this.entryMeaning());
  }

  // 释义条目：按分号拆分后的多条释义
  private meaningItems(): string[] {
    return splitMeanings(this.entryMeaning());
  }

  // 多条释义或单条被截断时显示 more，点开弹窗按列表展示全部释义
  private showMeaningMore(): boolean {
    return this.meaningOverflow || this.meaningItems().length > 1;
  }

  private openMeaningDialog(): void {
    this.meaningDialog = new CustomDialogController({
      builder: MeaningDialog({
        word: this.cardKey,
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
    const text = this.displayedMeaning();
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
    // 页面左右各 24vp，卡片左右各 20vp
    const widthVp = Math.max(120, screenVp - 88);
    const measure = this.getUIContext().getMeasureUtils();
    const full = measure.measureTextSize({
      textContent: text,
      fontSize: 20,
      lineHeight: 28,
      constraintWidth: widthVp
    });
    const clipped = measure.measureTextSize({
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
      this.meaningOverflow = text.length > 70;
      return;
    }
    this.meaningOverflow = fullHeight > clippedHeight + 0.5;
  }

  private entryExample(): string {
    const entry = this.entry();
    return entry ? entry.example : '';
  }

  // 变形词与原形的关系（如 plural of study）；不是变形词时为空
  private formLabel(): string {
    const entry = this.entry();
    if (!entry || entry.formOf === undefined) {
      return '';
    }
    const en = entry.formEn === undefined ? '' : entry.formEn;
    const zh = entry.formZh === undefined ? '' : entry.formZh;
    return cardTr(this.store, en, zh);
  }

  private formBase(): string {
    const entry = this.entry();
    return entry && entry.formOf !== undefined ? entry.formOf : '';
  }

  private exampleText(): string {
    const example = this.entryExample();
    return example.length > 0 ? example : this.t('[This is an example sentence.]', '[示例句子]');
  }

  private reviewLine(): string {
    if (this.isSoundCard()) {
      return this.t(`Score ${this.phonemeScore()} / ${PHONEME_MAX_SCORE}`, `得分 ${this.phonemeScore()} / ${PHONEME_MAX_SCORE}`);
    }
    const word = this.wordGraduated();
    if (word && word.graduated === 1) {
      return this.t('Graduated. Spot checks keep it fresh.', '已毕业，抽查会帮助巩固。');
    }
    const user = this.user();
    if (!user) {
      return '';
    }
    const item = itemStateOf(this.store.state, user.id, normWord(this.cardKey));
    if (!item) {
      return '';
    }
    return this.t(`Passed days: ${item.passDays} / 3 · Shown ${item.showCount} times`,
      `通过天数 ${item.passDays} / 3 · 出现 ${item.showCount} 次`);
  }
}
