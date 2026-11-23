import { AppStore } from '../data/AppStore';
import { PHONEMES, PhonemeInfo, IpaSegment, canPlayPhoneme, displayPhoneme, ipaSegments,
  phonemeColorFor, phonemeTypeBgFor, phonemeTypeColorFor, phonemeUsNote } from '../data/PhonemeData';
import { ChildProfile, DictEntry, ItemKind, Library, ReviewState, SessionCard, Unit, ipaFor, meaningText,
  normWord } from '../model/Models';
import { childLibraries, findEntry, findReview } from '../logic/Scheduler';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, Tag } from '../common/Ui';
import { TappableText } from '../common/TappableText';

@Component
export struct CardView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @Prop cardKind: string = 'word';
  @Prop @Watch('onCardChanged') cardKey: string = '';
  @Prop cardIndex: number = 0;
  @Prop cardTotal: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onRoot: () => void = () => {};
  onClose: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onPracticeSound: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};

  private isWord(): boolean {
    return this.cardKind === 'word';
  }

  // 播放中或没有录音时 Listen 置灰
  private listenColor(canPlay: boolean): string {
    return canPlay && !this.audioBusy ? Palette.primary : Palette.sub;
  }

  private listenBackground(canPlay: boolean): string {
    return canPlay && !this.audioBusy ? Palette.primarySoft : Palette.chipBg;
  }

  private soundPlayable(): boolean {
    return canPlayPhoneme(this.cardKey);
  }

  aboutToAppear(): void {
    TtsService.get().ensure();
    if (!this.isWord()) {
      this.playSound();
    }
  }

  private onCardChanged(): void {
    if (!this.isWord()) {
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

  private child(): ChildProfile | undefined {
    return this.store.activeChild();
  }

  private entry(): DictEntry | undefined {
    return findEntry(this.store.state, this.cardKey);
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
    return this.isWord() ? '' : phonemeUsNote(this.cardKey);
  }

  private wordReview(): ReviewState | undefined {
    const child = this.child();
    if (!child) {
      return undefined;
    }
    return findReview(this.store.state, child.id, ItemKind.WORD, normWord(this.cardKey));
  }

  private phonemeReview(): ReviewState | undefined {
    const child = this.child();
    if (!child) {
      return undefined;
    }
    return this.store.phonemeReview(child.id, this.cardKey);
  }

  private statusText(): string {
    if (this.isWord()) {
      if (!this.entry()) {
        return 'Not in dictionary';
      }
      const review = this.wordReview();
      if (review && review.mastered) {
        return 'Mastered';
      }
      return review ? 'Learning' : 'New';
    }
    const review = this.phonemeReview();
    if (review && review.mastered) {
      return 'Mastered';
    }
    return review ? 'Learning' : 'New';
  }

  private statusColor(): string {
    if (this.isWord() && !this.entry()) {
      return Palette.warning;
    }
    if (this.statusText() === 'Mastered') {
      return Palette.success;
    }
    if (this.statusText() === 'Learning') {
      return Palette.primary;
    }
    return Palette.sub;
  }

  private inLibrary(): boolean {
    const child = this.child();
    if (!child) {
      return false;
    }
    const key = normWord(this.cardKey);
    for (const library of childLibraries(this.store.state, child.id)) {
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
    const child = this.child();
    if (!child) {
      return [];
    }
    return this.store.phonemeExamples(child.id, this.cardKey);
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
        Text('Root')
          .fontSize(13)
          .fontColor(this.cardIndex > 0 ? Palette.primary : Palette.sub)
          .onClick(() => this.onRoot())
        Blank()
        Text(`${this.cardIndex + 1} / ${this.cardTotal}`)
          .fontSize(12)
          .fontColor(Palette.sub)
        Text('Done')
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.onClose())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 16 }) {
          if (this.isWord()) {
            this.wordCard()
          } else {
            this.soundCard()
          }
        }
        .padding({ left: 20, right: 20, bottom: 28 })
        .width('100%')
      }
      .layoutWeight(1)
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
        Tag({ label: this.statusText(), bg: Palette.surface, fg: this.statusColor() })
        if (this.inLibrary()) {
          Tag({ label: 'In your library' })
        }
        Blank()
        Text('Listen')
          .fontSize(13)
          .fontColor(this.listenColor(true))
          .onClick(() => {
            if (!this.audioBusy) {
              this.listenWord();
            }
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
        .width('100%')
      }

      Divider().color(Palette.line)

      if (this.entry()) {
        Column({ space: 8 }) {
          Text('Meaning')
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
          TappableText({
            text: this.entryMeaning(),
            fontSize: 20,
            onWord: (word: string) => this.onOpenWord(word)
          })
          Text('Underlined words open their own card.')
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
        }
        .width('100%')

        Column({ space: 6 }) {
          Text('Example')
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
        Column({ space: 6 }) {
          Text('This word is not in the shared dictionary yet.')
            .fontSize(15)
            .fontColor(Palette.warning)
            .textAlign(TextAlign.Center)
            .width('100%')
          Text('Add it from Words > Dictionary, then it can be studied and linked here.')
            .fontSize(12)
            .fontColor(Palette.sub)
            .textAlign(TextAlign.Center)
            .width('100%')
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
        Text('Listen')
          .fontSize(13)
          .fontColor(this.listenColor(this.soundPlayable()))
          .onClick(() => this.listenSound())
      }
      .width('100%')

      Text(displayPhoneme(this.cardKey))
        .fontSize(64)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.typeColor())
        .textAlign(TextAlign.Center)
        .width('100%')
        .onClick(() => this.listenSound())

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
          Text('Common spellings')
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

      Text('Example words')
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
        label: 'Practice this sound',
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
      Text('Listen')
        .fontSize(11)
        .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.audioBusy ? Palette.chipBg : Palette.primarySoft)
        .borderRadius(8)
        .onClick(() => {
          if (!this.audioBusy) {
            TtsService.get().speak(example.word);
          }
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
    return entry ? meaningText(entry) : '';
  }

  private entryExample(): string {
    const entry = this.entry();
    return entry ? entry.example : '';
  }

  private exampleText(): string {
    const example = this.entryExample();
    return example.length > 0 ? example : '[This is an example sentence.]';
  }

  private reviewLine(): string {
    const review = this.wordReview();
    if (!review) {
      return '';
    }
    if (review.mastered) {
      return 'This word is mastered. It still comes back for review.';
    }
    return `Reviews: ${review.reps} · Next review in ${review.intervalDays} day(s)`;
  }
}
