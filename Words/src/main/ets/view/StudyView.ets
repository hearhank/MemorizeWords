import { AppStore } from '../data/AppStore';
import { Grade, ItemKind } from '../model/Models';
import { IpaSegment, canPlayPhoneme, ipaSegments, phonemeColorFor } from '../data/PhonemeData';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette } from '../common/Ui';
import { TappableText } from '../common/TappableText';

@Component
export struct StudyView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @State revealed: boolean = false;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  @State finished: boolean = false;
  @State empty: boolean = true;
  @State isWordCard: boolean = true;
  @State cardKey: string = '';
  @State cardWord: string = '';
  @State cardIpa: string = '';
  @State cardPos: string = '';
  @State cardMeaning: string = '';
  @State cardCounter: string = '';
  onChange: () => void = () => {};
  onExit: () => void = () => {};
  // 学完最后一卡后自动进入练习，不再展示学习小结
  onDone: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};

  aboutToAppear(): void {
    TtsService.get().ensure();
    this.syncFromStore();
    this.speakCard();
  }

  // 单词卡读单词，音标卡播放音标录音
  private speakCard(): void {
    if (this.empty || this.finished) {
      return;
    }
    if (this.isWordCard) {
      TtsService.get().speak(this.cardWord);
      return;
    }
    if (!canPlayPhoneme(this.cardKey)) {
      return;
    }
    PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, this.cardKey);
  }

  // 没有录音的音标或播放中，Listen 置灰
  private canListen(): boolean {
    return (this.isWordCard || canPlayPhoneme(this.cardKey)) && !this.audioBusy;
  }

  private syncFromStore(): void {
    const session = this.store.session;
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
    this.cardIpa = card.ipa;
    this.cardPos = card.pos;
    this.cardMeaning = card.meaning;
  }

  private reveal(): void {
    this.store.revealCard();
    this.revealed = true;
    this.onChange();
  }

  private grade(grade: Grade): void {
    const done = this.store.gradeStudy(grade);
    this.syncFromStore();
    this.onChange();
    if (done) {
      this.store.clearSession();
      this.onDone();
      return;
    }
    if (!this.empty) {
      this.speakCard();
    }
  }

  private finish(): void {
    this.store.clearSession();
    this.onChange();
    this.onExit();
  }

  build() {
    Column() {
      if (this.finished) {
        this.resultView()
      } else {
        this.studyView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  studyView() {
    Column({ space: 14 }) {
      Row() {
        Text('Study')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(this.cardCounter)
          .fontSize(13)
          .fontColor(Palette.sub)
        Text('  Close')
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => {
            this.store.clearSession();
            this.onChange();
            this.onExit();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 4 })

      if (!this.empty) {
        Scroll() {
          Column({ space: 16 }) {
            Column({ space: 12 }) {
              Row({ space: 10 }) {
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
                Blank()
                if (!this.isWordCard) {
                  Text('Details')
                    .fontSize(13)
                    .fontColor(Palette.primary)
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .backgroundColor(Palette.primarySoft)
                    .borderRadius(10)
                    .onClick(() => this.onOpenPhoneme(this.cardKey))
                }
                Text('Listen')
                  .fontSize(13)
                  .fontColor(this.canListen() ? Palette.primary : Palette.sub)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(this.canListen() ? Palette.primarySoft : Palette.chipBg)
                  .borderRadius(10)
                  .onClick(() => {
                    if (this.canListen()) {
                      this.speakCard();
                    }
                  })
              }
              .width('100%')

              Text(this.cardWord)
                .fontSize(42)
                .fontWeight(FontWeight.Bold)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
                .decoration(this.isWordCard ? { type: TextDecorationType.None } :
                  { type: TextDecorationType.Underline, color: Palette.primary })
                .onClick(() => {
                  if (!this.isWordCard) {
                    this.onOpenPhoneme(this.cardKey);
                  }
                })

              if (this.cardIpa.length > 0) {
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

              if (this.revealed) {
                Column({ space: 10 }) {
                  Text('Meaning')
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .width('100%')
                  TappableText({
                    text: this.cardMeaning,
                    fontSize: 20,
                    onWord: (word: string) => this.onOpenWord(word)
                  })
                  Text('Underlined words open their own card.')
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .width('100%')
                }
                .width('100%')
                .padding({ top: 6, bottom: 6 })
              } else {
                Column({ space: 6 }) {
                  Text('Tap to reveal the meaning')
                    .fontSize(14)
                    .fontColor(Palette.sub)
                  Text('Try to remember before you look.')
                    .fontSize(12)
                    .fontColor(Palette.sub)
                }
                .width('100%')
                .padding({ top: 18, bottom: 18 })
                .onClick(() => this.reveal())
              }
            }
            .width('100%')
            .padding(22)
            .backgroundColor(Palette.surface)
            .borderRadius(22)

            if (this.revealed) {
              Column({ space: 10 }) {
                Text('How well did you remember?')
                  .fontSize(13)
                  .fontColor(Palette.sub)
                Row({ space: 8 }) {
                  this.rating('Again', Palette.dangerSoft, Palette.danger, Grade.AGAIN)
                  this.rating('Hard', Palette.warningSoft, Palette.warning, Grade.HARD)
                  this.rating('Good', Palette.successSoft, Palette.success, Grade.GOOD)
                }
                .width('100%')
              }
              .width('100%')
            } else {
              AppButton({
                label: 'Show meaning',
                onTap: () => this.reveal()
              })
            }

            Text('Cards come back on a schedule that follows your memory curve.')
              .fontSize(12)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ bottom: 24 })
          }
          .padding({ left: 20, right: 20, top: 10 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  rating(label: string, bg: string, fg: string, grade: Grade) {
    Text(label)
      .fontSize(15)
      .fontWeight(FontWeight.Medium)
      .fontColor(fg)
      .textAlign(TextAlign.Center)
      .constraintSize({ minHeight: 46 })
      .layoutWeight(1)
      .backgroundColor(bg)
      .borderRadius(12)
      .onClick(() => this.grade(grade))
  }

  @Builder
  resultView() {
    Column({ space: 18 }) {
      Blank()
      Text('Round complete')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(this.resultCountText())
        .fontSize(14)
        .fontColor(Palette.sub)
      Row({ space: 12 }) {
        this.resultStat(`${this.countGrade(Grade.GOOD)}`, 'Good', Palette.success)
        this.resultStat(`${this.countGrade(Grade.HARD)}`, 'Hard', Palette.warning)
        this.resultStat(`${this.countGrade(Grade.AGAIN)}`, 'Again', Palette.danger)
      }
      .width('100%')
      .padding({ top: 6, bottom: 6 })
      Blank()
      AppButton({ label: 'Back to Today', onTap: () => this.finish() })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 24, bottom: 24 })
  }

  @Builder
  resultStat(value: string, label: string, color: string) {
    Column({ space: 4 }) {
      Text(value)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
      Text(label)
        .fontSize(12)
        .fontColor(Palette.sub)
    }
    .layoutWeight(1)
    .padding({ top: 14, bottom: 14 })
    .backgroundColor(Palette.surface)
    .borderRadius(14)
  }

  private countGrade(grade: Grade): number {
    const session = this.store.session;
    if (!session) {
      return 0;
    }
    let count = 0;
    for (const result of session.results) {
      if (result === grade) {
        count += 1;
      }
    }
    return count;
  }

  private segments(): IpaSegment[] {
    return ipaSegments(this.cardIpa);
  }

  private resultCountText(): string {
    const session = this.store.session;
    if (!session) {
      return '';
    }
    return `${session.results.length} words reviewed`;
  }
}
