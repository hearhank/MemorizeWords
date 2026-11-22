import { AppStore } from '../data/AppStore';
import { canPlayPhoneme, containsPhoneme, displayPhoneme } from '../data/PhonemeData';
import { SessionCard, normWord } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette } from '../common/Ui';

function shufflePractice(items: string[]): string[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

@Component
export struct SoundPracticeView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  symbol: string = '';
  symbols: string[] = [];
  onBack: () => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  private total: number = 5;
  @State questionIndex: number = 0;
  @State results: number[] = [];
  @State options: string[] = [];
  @State correctWord: string = '';
  @State picked: number = -1;
  @State answered: boolean = false;
  @State finished: boolean = false;
  @State seed: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;

  aboutToAppear(): void {
    this.total = this.symbols.length > 0 ? Math.max(5, this.symbols.length) : 5;
    TtsService.get().ensure();
    this.buildQuestion();
    this.speakQuestion();
  }

  // 多音标模式下按题号轮换，单音标模式固定一个
  private currentSymbol(): string {
    if (this.symbols.length === 0) {
      return this.symbol;
    }
    return this.symbols[this.questionIndex % this.symbols.length];
  }

  // 只播放音标录音；没有录音的音标不可播放
  private speakQuestion(): void {
    if (!canPlayPhoneme(this.currentSymbol())) {
      return;
    }
    PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, this.currentSymbol());
  }

  private examples(): SessionCard[] {
    const child = this.store.activeChild();
    if (!child) {
      return [];
    }
    return this.store.phonemeExamples(child.id, this.currentSymbol());
  }

  private buildQuestion(): void {
    const examples = this.examples();
    if (examples.length === 0) {
      this.options = [];
      return;
    }
    const correct = examples[Math.floor(Math.random() * examples.length)].word;
    const distractors: string[] = [];
    for (const entry of this.store.state.dictionary) {
      if (distractors.length >= 3) {
        break;
      }
      if (!containsPhoneme(entry.ipa, this.currentSymbol()) && normWord(entry.word) !== normWord(correct)) {
        let exists = false;
        for (const added of distractors) {
          if (normWord(added) === normWord(entry.word)) {
            exists = true;
          }
        }
        if (!exists) {
          distractors.push(entry.word);
        }
      }
    }
    const all: string[] = [correct];
    for (const word of distractors) {
      all.push(word);
    }
    this.options = shufflePractice(all);
    this.correctWord = correct;
    this.picked = -1;
    this.answered = false;
    this.seed += 1;
  }

  private answer(index: number): void {
    if (this.answered) {
      return;
    }
    const child = this.store.activeChild();
    if (!child) {
      return;
    }
    const correct = normWord(this.options[index]) === normWord(this.correctWord);
    this.picked = index;
    this.answered = true;
    this.results.push(correct ? 1 : 0);
    this.store.gradePhoneme(child.id, this.currentSymbol(), correct);
    this.onChange();
  }

  private next(): void {
    if (this.questionIndex + 1 >= this.total) {
      this.finished = true;
      this.onChange();
      return;
    }
    this.questionIndex += 1;
    this.buildQuestion();
    this.speakQuestion();
    this.onChange();
  }

  private restart(): void {
    this.questionIndex = 0;
    this.results = [];
    this.finished = false;
    this.buildQuestion();
    this.speakQuestion();
    this.onChange();
  }

  private correctIndex(): number {
    for (let i = 0; i < this.options.length; i++) {
      if (normWord(this.options[i]) === normWord(this.correctWord)) {
        return i;
      }
    }
    return -1;
  }

  private score(): number {
    let count = 0;
    for (const item of this.results) {
      if (item === 1) {
        count += 1;
      }
    }
    return count;
  }

  private optionBg(index: number): string {
    if (!this.answered) {
      return Palette.surface;
    }
    if (index === this.correctIndex()) {
      return Palette.successSoft;
    }
    if (index === this.picked) {
      return Palette.dangerSoft;
    }
    return Palette.surface;
  }

  private optionColor(index: number): string {
    if (!this.answered) {
      return Palette.ink;
    }
    if (index === this.correctIndex()) {
      return Palette.success;
    }
    if (index === this.picked) {
      return Palette.danger;
    }
    return Palette.sub;
  }

  build() {
    Column() {
      Row() {
        Text('Back')
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text('Sound practice')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(`${this.questionIndex + 1} / ${this.total}`)
          .fontSize(12)
          .fontColor(Palette.sub)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      if (this.finished) {
        this.summaryView()
      } else {
        this.questionView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  questionView() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 8 }) {
          Row({ space: 10 }) {
            Text(displayPhoneme(this.symbol))
              .fontSize(48)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Text('Listen')
              .fontSize(13)
              .fontColor(canPlayPhoneme(this.symbol) && !this.audioBusy ? Palette.primary : Palette.sub)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(canPlayPhoneme(this.symbol) && !this.audioBusy ? Palette.primarySoft : Palette.chipBg)
              .borderRadius(10)
              .onClick(() => {
                if (!this.audioBusy) {
                  this.speakQuestion();
                }
              })
          }
          Text('Which word has this sound?')
            .fontSize(15)
            .fontColor(Palette.sub)
        }
        .width('100%')
        .padding(22)
        .backgroundColor(Palette.surface)
        .borderRadius(22)

        if (this.options.length === 0) {
          Text('No example words are available for this sound yet.')
            .fontSize(14)
            .fontColor(Palette.sub)
            .width('100%')
        } else {
          Column({ space: 10 }) {
            ForEach(this.options, (option: string, index: number) => {
              Text(option)
                .fontSize(18)
                .fontColor(this.optionColor(index))
                .textAlign(TextAlign.Center)
                .width('100%')
                .padding({ top: 15, bottom: 15 })
                .backgroundColor(this.optionBg(index))
                .borderRadius(14)
                .onClick(() => this.answer(index))
            }, (option: string, index: number) => `${this.seed}_${index}_${option}`)
          }
          .width('100%')

          // 反馈区固定占位，答完后原位显示文字并改变背景色
          Column({ space: 8 }) {
            Text(this.answered ?
              (normWord(this.options[this.picked]) === normWord(this.correctWord) ? 'Correct' :
                `Answer: ${this.correctWord}`) : '')
              .fontSize(15)
              .fontColor(normWord(this.options[this.picked]) === normWord(this.correctWord)
                ? Palette.success : Palette.danger)
              .width('100%')
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height(56)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.answered ?
            (normWord(this.options[this.picked]) === normWord(this.correctWord) ? Palette.successSoft :
              Palette.dangerSoft) : Palette.bg)
          .borderRadius(14)

          if (this.answered) {
            AppButton({ label: 'Next', onTap: () => this.next() })
          }
        }
      }
      .padding({ left: 20, right: 20, top: 8, bottom: 24 })
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  summaryView() {
    Column({ space: 18 }) {
      Blank()
      Text('Sound practice complete')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(`${this.score()} correct out of ${this.results.length}`)
        .fontSize(15)
        .fontColor(Palette.sub)
      Blank()
      AppButton({ label: 'Practice again', onTap: () => this.restart() })
      AppButton({
        label: 'Back to sound card',
        bg: Palette.primarySoft,
        fg: Palette.primary,
        onTap: () => this.onBack()
      })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 24, bottom: 24 })
  }
}
