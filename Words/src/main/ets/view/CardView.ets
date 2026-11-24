import { AppStore } from '../data/AppStore';
import { letterEntry, letterNameForPhoneme } from '../data/AlphabetData';
import { PHONEMES, PhonemeInfo, IpaSegment, canPlayPhoneme, displayPhoneme, ipaSegments,
  phonemeColorFor, phonemeTypeBgFor, phonemeTypeColorFor, phonemeUsNote } from '../data/PhonemeData';
import { UserProfile, DictEntry, ItemKind, Library, ReviewState, SessionCard, Unit, cardShowsChinese,
  ipaFor, meaningFor, normWord } from '../model/Models';
import { userLibraries, findEntry, findReview } from '../logic/Scheduler';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton, Tag } from '../common/Ui';
import { TappableText } from '../common/TappableText';
import { cardTr } from '../common/I18n';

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
  onRoot: () => void = () => {};
  onClose: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onAddWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onPracticeSound: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};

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
    if (this.isSoundCard()) {
      this.playSound();
    }
  }

  private onCardChanged(): void {
    this.ipaExpanded = false;
    if (this.isSoundCard()) {
      TtsService.get().ensure();
      this.playSound();
    }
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

      Text(this.wordTitle())
        .fontSize(42)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
        .textAlign(TextAlign.Center)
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
      } else {
        Column({ space: 10 }) {
          Text(this.t('This word is not in the shared dictionary yet.', '共享词典尚未收录这个单词。'))
            .fontSize(15)
            .fontColor(Palette.warning)
            .textAlign(TextAlign.Center)
            .width('100%')
          Text(this.t('Add it as an entry, then it can be studied and linked here.',
            '添加词条后，就能在这里学习并关联。'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .textAlign(TextAlign.Center)
            .width('100%')
          Text(this.t('Add entry', '添加词条'))
            .fontSize(14)
            .fontColor(Palette.primary)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => this.onAddWord(this.cardKey))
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
                .fontColor(this.typeColor())
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(Palette.surface)
                .borderRadius(8)
                .margin({ right: 6, bottom: 6 })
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
        ForEach(this.examples(), (example: SessionCard) => {
          this.exampleRow(example)
        }, (example: SessionCard, index: number) => `${index}_${example.word}`)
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
