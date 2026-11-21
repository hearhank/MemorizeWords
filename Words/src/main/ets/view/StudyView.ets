import { AppStore } from '../data/AppStore';
import { Grade, ItemKind, SessionCard } from '../model/Models';
import { IpaSegment, ipaSegments, phonemeColorFor } from '../data/PhonemeData';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette } from '../common/Ui';
import { TappableText } from '../common/TappableText';

@Component
export struct StudyView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @State revealed: boolean = false;
  onChange: () => void = () => {};
  onExit: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onToast: (message: string) => void = () => {};

  aboutToAppear(): void {
    TtsService.get().ensure();
    this.revealed = this.store.session ? this.store.session.revealed : false;
    const session = this.store.session;
    if (session && session.index < session.cards.length) {
      TtsService.get().speak(session.cards[session.index].word);
    }
  }

  private sessionDone(): boolean {
    const session = this.store.session;
    return session !== null && session.index >= session.cards.length;
  }

  private current(): SessionCard | null {
    const session = this.store.session;
    if (!session || session.index >= session.cards.length) {
      return null;
    }
    return session.cards[session.index];
  }

  private reveal(): void {
    this.store.revealCard();
    this.revealed = true;
    this.onChange();
  }

  private grade(grade: Grade): void {
    const done = this.store.gradeStudy(grade);
    this.revealed = false;
    this.onChange();
    if (!done) {
      const card = this.current();
      if (card) {
        TtsService.get().speak(card.word);
      }
    }
  }

  private finish(): void {
    this.store.clearSession();
    this.onChange();
    this.onExit();
  }

  build() {
    Column() {
      if (this.sessionDone()) {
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
        Text(`${(this.store.session ? this.store.session.index + 1 : 0)} / ${(this.store.session ? this.store.session.cards.length : 0)}`)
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

      if (this.current() !== null) {
        Scroll() {
          Column({ space: 16 }) {
            Column({ space: 12 }) {
              Row({ space: 10 }) {
                Text(this.currentCard().pos)
                  .fontSize(12)
                  .fontColor(Palette.primary)
                  .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(8)
                Blank()
                Text('Listen')
                  .fontSize(13)
                  .fontColor(Palette.primary)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(10)
                  .onClick(() => TtsService.get().speak(this.currentCard().word))
              }
              .width('100%')

              Text(this.currentCard().word)
                .fontSize(42)
                .fontWeight(FontWeight.Bold)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')

              if (this.currentCard().ipa.length > 0) {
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
                    text: this.currentCard().meaning,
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
      .height(46)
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

  private currentCard(): SessionCard {
    const session = this.store.session;
    if (session && session.index < session.cards.length) {
      return session.cards[session.index];
    }
    return {
      kind: ItemKind.WORD,
      key: '',
      word: '',
      ipa: '',
      pos: '',
      meaning: ''
    };
  }

  private segments(): IpaSegment[] {
    return ipaSegments(this.currentCard().ipa);
  }

  private resultCountText(): string {
    const session = this.store.session;
    if (!session) {
      return '';
    }
    return `${session.results.length} words reviewed`;
  }
}
