import { AppStore } from '../data/AppStore';
import { letterEntry, letterNameForPhoneme } from '../data/AlphabetData';
import { PHONEMES, PhonemeInfo, IpaSegment, canPlayPhoneme, displayPhoneme, ipaSegments,
  phonemeColorFor, phonemeTypeBgFor, phonemeTypeColorFor, phonemeUsNote } from '../data/PhonemeData';
import { UserProfile, DictEntry, ItemKind, Library, ReviewState, SessionCard, Unit, cardShowsChinese,
  ipaFor, meaningFor, normWord } from '../model/Models';
import { userLibraries, findEntry, findReview } from '../logic/Scheduler';
import { canPin } from '../logic/Pins';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';
import { LookupService } from '../service/LookupService';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton, Tag } from '../common/Ui';
import { TappableText } from '../common/TappableText';
import { cardTr } from '../common/I18n';
import { wordArtOf } from '../common/WordArt';

// 音标卡的示例单词最多展示几个
const EXAMPLE_LIMIT: number = 4;

@Component
export struct CardView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @Prop cardKind: string = 'word';
  @Prop @Watch('onCardChanged') cardKey: string = '';
  @Prop cardIndex: number = 0;
  @Prop cardTotal: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 音标拆成独立的大号音符块，方便逐个点击
  @State ipaExpanded: boolean = false;
  // 词库未收录时自动在线查询，查到完整结果再提示添加到词典
  @State lookupBusy: boolean = false;
  @State lookupDone: boolean = false;
  @State lookupOk: boolean = false;
  @State lookupText: string = '';
  // 当前卡的收藏状态；单词与音标各自独立
  @State pinnedNow: boolean = false;
  // 选中的常见拼写；单选，再点一下取消
  @State activeSpelling: string = '';
  @State onlineIpa: string = '';
  @State onlineIpaUs: string = '';
  @State onlinePos: string = '';
  @State onlineMeaning: string = '';
  @State onlineMeaningCn: string = '';
  @State onlineExample: string = '';
  private lookupKey: string = '';
  onRoot: () => void = () => {};
  onClose: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onAddWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onPracticeSound: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};
  // 词条写入后通知外层刷新 revision，让本卡立刻显示新词条
  onChanged: () => void = () => {};
  // 左右滑动切到上一张 / 下一张，-1 为上一张
  onStep: (delta: number) => void = () => {};

  private isWord(): boolean {
    return this.cardKind === 'word';
  }

  private isSoundCard(): boolean {
    return this.cardKind === 'phoneme';
  }

  private t(en: string, zh: string): string {
    return cardTr(this.store, en, zh);
  }

  private soundPlayable(): boolean {
    return canPlayPhoneme(this.cardKey);
  }

  aboutToAppear(): void {
    TtsService.get().ensure();
    this.refreshPinned();
    if (this.isSoundCard()) {
      this.autoSpeak();
    } else {
      this.startLookup();
      this.autoSpeak();
    }
  }

  private onCardChanged(): void {
    this.ipaExpanded = false;
    this.activeSpelling = '';
    this.refreshPinned();
    this.resetLookup();
    if (this.isSoundCard()) {
      this.autoSpeak();
    } else {
      this.startLookup();
      this.autoSpeak();
    }
  }

  // 打开或切卡时自动发声：音标走录音，单词/短语/字母走 TTS
  private autoSpeak(): void {
    if (this.store.settings().autoSpeakOnCard === false) {
      return;
    }
    if (this.isSoundCard()) {
      this.playSound();
      return;
    }
    const word = this.cardKey.trim();
    if (word.length === 0) {
      return;
    }
    TtsService.get().speak(word);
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
    LookupService.fetchWord(key, settings.lookupUrl, settings.lookupHosts).then((result) => {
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
    if (cardShowsChinese(settings.showMeaningCn, settings.uiLanguage) && this.onlineMeaningCn.trim().length > 0) {
      return this.onlineMeaningCn;
    }
    return this.onlineMeaning;
  }

  private async addOnlineWord(): Promise<void> {
    if (this.lookupBusy || !this.lookupOk) {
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

  // 播放音标录音；没有录音的音标不可播放
  private playSound(): void {
    if (!this.soundPlayable()) {
      return;
    }
    PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, this.cardKey);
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

  private phoneme(): PhonemeInfo | undefined {
    return PHONEMES.find((p: PhonemeInfo) => p.symbol === this.cardKey);
  }

  private descriptionText(): string {
    const info = this.phoneme();
    return info ? info.description : '';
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

  // 常见字母拼写
  private spellings(): string[] {
    const info = this.phoneme();
    return info ? info.spellings : [];
  }

  private usNote(): string {
    return this.isSoundCard() ? phonemeUsNote(this.cardKey) : '';
  }

  // 该音标恰好是某个字母的读音时（如 /eɪ/ 是 A），在音标卡上显示这个字母
  private letterName(): string {
    return this.isSoundCard() ? letterNameForPhoneme(this.cardKey) : '';
  }

  private wordReview(): ReviewState | undefined {
    if (this.isLetterCard()) {
      return undefined;
    }
    const user = this.user();
    if (!user) {
      return undefined;
    }
    return findReview(this.store.state, user.id, ItemKind.WORD, normWord(this.cardKey));
  }

  private phonemeReview(): ReviewState | undefined {
    const user = this.user();
    if (!user) {
      return undefined;
    }
    return this.store.phonemeReview(user.id, this.cardKey);
  }

  private statusKind(): string {
    if (this.isWord() || this.isLetterCard()) {
      if (!this.entry()) {
        return 'missing';
      }
      const review = this.wordReview();
      if (review && review.mastered) {
        return 'mastered';
      }
      return review ? 'learning' : 'new';
    }
    const review = this.phonemeReview();
    if (review && review.mastered) {
      return 'mastered';
    }
    return review ? 'learning' : 'new';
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

  private inLibrary(): boolean {
    if (this.isLetterCard()) {
      return false;
    }
    const user = this.user();
    if (!user) {
      return false;
    }
    const key = normWord(this.cardKey);
    for (const library of userLibraries(this.store.state, user.id)) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          if (normWord(spelling) === key) {
            return true;
          }
        }
      }
    }
    return false;
  }

  private examples(): SessionCard[] {
    const user = this.user();
    if (!user) {
      return [];
    }
    return this.store.phonemeExamples(user.id, this.cardKey);
  }

  private segments(): IpaSegment[] {
    return ipaSegments(this.wordIpa());
  }

  private listenWord(): void {
    const entry = this.entry();
    TtsService.get().speak(entry ? entry.word : this.cardKey);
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

  private cardTargetKind(): ItemKind {
    if (this.isSoundCard()) {
      return ItemKind.PHONEME;
    }
    if (this.isLetterCard()) {
      return ItemKind.LETTER;
    }
    return ItemKind.WORD;
  }

  private refreshPinned(): void {
    const user = this.store.activeUser();
    const kind = this.cardTargetKind();
    this.pinnedNow = user !== undefined && canPin(kind) && this.store.isPinnedItem(user.id, kind, this.cardKey);
  }

  private canPinCard(): boolean {
    return canPin(this.cardTargetKind());
  }

  private togglePin(): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    this.pinnedNow = this.store.togglePinnedItem(user.id, this.cardTargetKind(), this.cardKey);
    this.onChanged();
  }

  build() {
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

      Scroll() {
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
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 20 })
        .onActionEnd((event: GestureEvent) => {
          if (event.offsetX <= -20) {
            this.onStep(1);
            return;
          }
          if (event.offsetX >= 20) {
            this.onStep(-1);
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
        if (this.inLibrary()) {
          Tag({ label: this.t('In your library', '已在词库中') })
        }
        Blank()
        SpeakerButton({
          canPlay: !this.audioBusy,
          onTap: () => this.listenWord()
        })
      }
      .width('100%')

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

        Stack({ alignContent: Alignment.TopEnd }) {
          Text(this.wordTitle())
            .fontSize(42)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
            .textAlign(TextAlign.Center)
            .width('100%')

          if (this.canPinCard()) {
            this.pinBadge()
          }
        }
        .width('100%')
      }
      .width('100%')

      if (this.wordIpa().length > 0) {
        Row({ space: 8 }) {
          if (!this.ipaExpanded) {
            Text() {
              ForEach(this.segments(), (segment: IpaSegment, index: number) => {
                if (segment.symbol.length > 0) {
                  Span(segment.text)
                    .fontColor(phonemeColorFor(segment.symbol))
                    .decoration({ type: TextDecorationType.Underline, color: phonemeColorFor(segment.symbol) })
                    .onClick(() => this.onOpenPhoneme(segment.symbol))
                } else {
                  Span(segment.text)
                    .fontColor(Palette.sub)
                }
              }, (segment: IpaSegment, index: number) => `${index}_${segment.text}`)
            }
            .fontSize(20)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          } else {
            // 打散：拉开音标间距，并给每个音标左右留白，点击宽度约翻倍
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center,
              alignItems: ItemAlign.Baseline }) {
              ForEach(this.segments(), (segment: IpaSegment, index: number) => {
                if (segment.symbol.length > 0) {
                  Text(segment.text)
                    .fontSize(20)
                    .fontColor(phonemeColorFor(segment.symbol))
                    .decoration({ type: TextDecorationType.Underline, color: phonemeColorFor(segment.symbol) })
                    .padding({ left: 8, right: 8 })
                    .margin({ left: 2, right: 2 })
                    .onClick(() => this.onOpenPhoneme(segment.symbol))
                } else {
                  Text(segment.text)
                    .fontSize(20)
                    .fontColor(Palette.sub)
                    .margin({ left: 2, right: 2 })
                }
              }, (segment: IpaSegment, index: number) => `${index}_${segment.text}`)
            }
            .layoutWeight(1)
          }

          Text(this.ipaExpanded ? this.t('Merge', '合并') : this.t('Split', '拆开'))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.primary)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(8)
            .onClick(() => {
              this.ipaExpanded = !this.ipaExpanded;
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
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
          TappableText({
            text: this.entryMeaning(),
            fontSize: 20,
            onWord: (word: string) => this.onOpenWord(word)
          })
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
            if (this.onlineIpa.length > 0) {
              Text(this.onlineIpa)
                .fontSize(16)
                .fontColor(Palette.sub)
                .textAlign(TextAlign.Center)
                .width('100%')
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
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      }

      if (this.wordReview()) {
        Row() {
          Text(this.reviewLine())
            .fontSize(11)
            .fontColor(Palette.sub)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(22)
    .backgroundColor(Palette.surface)
    .borderRadius(22)
  }

  @Builder
  pinBadge() {
    // 44×44 标准触控区：字形只有 20 左右，直接点字形命中率低；
    // 响应区向左下扩展，不向上扩以免抢到上方的喇叭按钮
    Row() {
      Text(this.pinnedNow ? '★' : '☆')
        .fontSize(20)
        .fontColor(this.pinnedNow ? Palette.primary : Palette.sub)
    }
    .width(44)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .responseRegion({ x: -12, y: 0, width: 56, height: 56 })
    .onClick(() => this.togglePin())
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
        Tag({ label: this.statusText(), bg: Palette.surface, fg: this.statusColor() })
        Blank()
        SpeakerButton({
          canPlay: this.soundPlayable() && !this.audioBusy,
          onTap: () => this.listenSound()
        })
      }
      .width('100%')

      Stack({ alignContent: Alignment.TopEnd }) {
        Row({ space: 8 }) {
          Text(displayPhoneme(this.cardKey))
            .fontSize(64)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.typeColor())
            .onClick(() => this.listenSound())
          // 音标与字母同音时，字母贴在音标右下角
          if (this.letterName().length > 0) {
            Text(`${this.letterName()} ${this.letterName().toLowerCase()}`)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.typeColor())
              .margin({ bottom: 12 })
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Bottom)

        if (this.canPinCard()) {
          this.pinBadge()
        }
      }
      .width('100%')

      Text(this.descriptionText())
        .fontSize(14)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
        .width('100%')

      if (this.usNote().length > 0) {
        Text(this.usNote())
          .fontSize(12)
          .fontColor(Palette.sub)
          .textAlign(TextAlign.Center)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(Palette.bg)
          .borderRadius(8)
      }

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

      AppButton({
        label: this.t('Practice this sound', '练习这个音标'),
        bg: Palette.primarySoft,
        fg: Palette.primary,
        onTap: () => this.onPracticeSound(this.cardKey)
      })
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
        onTap: () => TtsService.get().speak(example.word)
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

  private wordIpa(): string {
    const entry = this.entry();
    return entry ? ipaFor(entry, this.store.settings().ipaAccent) : '';
  }

  private entryPos(): string {
    const entry = this.entry();
    return entry ? entry.pos : '';
  }

  private entryMeaning(): string {
    const entry = this.entry();
    const settings = this.store.settings();
    return entry ? meaningFor(entry, cardShowsChinese(settings.showMeaningCn, settings.uiLanguage)) : '';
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
    const review = this.wordReview();
    if (!review) {
      return '';
    }
    if (review.mastered) {
      return this.t('This word is mastered. It still comes back for review.',
        '这个单词已掌握，仍会定期复习。');
    }
    return this.t(`Reviews: ${review.reps} · Next review in ${review.intervalDays} day(s)`,
      `复习 ${review.reps} 次 · ${review.intervalDays} 天后复习`);
  }
}
