import { AppStore } from '../data/AppStore';
import { PHONEMES, PhonemeInfo, containsPhoneme, displayPhoneme } from '../data/PhonemeData';
import { DictEntry, SessionCard, normWord } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette } from '../common/Ui';

function shuffleWords(items: string[]): string[] {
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
export struct SoundDetailView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  symbol: string = '';
  onBack: () => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  @State options: string[] = [];
  @State correctWord: string = '';
  @State picked: number = -1;
  @State answered: boolean = false;
  @State questionRound: number = 0;

  aboutToAppear(): void {
    TtsService.get().ensure();
    this.buildQuestion();
  }

  private info(): PhonemeInfo | undefined {
    return PHONEMES.find((p: PhonemeInfo) => p.symbol === this.symbol);
  }

  private descriptionText(): string {
    const info = this.info();
    return info ? info.description : '';
  }

  private examples(): SessionCard[] {
    const child = this.store.activeChild();
    if (!child) {
      return [];
    }
    return this.store.phonemeExamples(child.id, this.symbol);
  }

  private mastered(): boolean {
    const child = this.store.activeChild();
    if (!child) {
      return false;
    }
    const review = this.store.phonemeReview(child.id, this.symbol);
    return review !== undefined && review.mastered;
  }

  private buildQuestion(): void {
    const child = this.store.activeChild();
    if (!child) {
      return;
    }
    const examples = this.examples();
    if (examples.length === 0) {
      this.options = [];
      return;
    }
    const correctIndex = Math.floor(Math.random() * examples.length);
    const correct = examples[correctIndex].word;
    const distractors: string[] = [];
    for (const entry of this.store.state.dictionary) {
      if (distractors.length >= 3) {
        break;
      }
      if (!containsPhoneme(entry.ipa, this.symbol) && normWord(entry.word) !== normWord(correct)) {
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
    this.options = shuffleWords(all);
    this.correctWord = correct;
    this.picked = -1;
    this.answered = false;
    this.questionRound += 1;
  }

  private answer(index: number): void {
    if (this.answered) {
      return;
    }
    const child = this.store.activeChild();
    if (!child) {
      return;
    }
    this.picked = index;
    this.answered = true;
    const correct = normWord(this.options[index]) === normWord(this.correctWord);
    this.store.gradePhoneme(child.id, this.symbol, correct);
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

  private listenExamples(): void {
    const words: string[] = [];
    for (const example of this.examples()) {
      words.push(example.word);
    }
    if (words.length > 0) {
      TtsService.get().speak(words.join(', '));
    } else {
      this.onToast('No example words yet.');
    }
  }

  build() {
    Column() {
      Row() {
        Text('Back')
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text('Sound')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('')
          .width(40)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 8 }) {
            Text(displayPhoneme(this.symbol))
              .fontSize(64)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Text(this.descriptionText())
              .fontSize(14)
              .fontColor(Palette.sub)
            Text(this.mastered() ? 'Mastered' : 'Learning')
              .fontSize(11)
              .fontColor(this.mastered() ? Palette.success : Palette.primary)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor(this.mastered() ? Palette.successSoft : Palette.primarySoft)
              .borderRadius(8)
          }
          .width('100%')
          .padding(24)
          .backgroundColor(Palette.surface)
          .borderRadius(22)

          Row() {
            Text('Example words')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
            Blank()
            Text('Listen to all')
              .fontSize(13)
              .fontColor(Palette.primary)
              .onClick(() => this.listenExamples())
          }
          .width('100%')

          Column({ space: 8 }) {
            ForEach(this.examples(), (example: SessionCard) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(example.word)
                    .fontSize(17)
                    .fontColor(Palette.ink)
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
                    .layoutWeight(1)
                    .textAlign(TextAlign.End)
                }
                Text('Listen')
                  .fontSize(11)
                  .fontColor(Palette.primary)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(8)
                  .onClick(() => TtsService.get().speak(example.word))
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .backgroundColor(Palette.surface)
              .borderRadius(12)
            }, (example: SessionCard, index: number) => `${index}_${example.word}`)
          }
          .width('100%')

          if (this.options.length > 0) {
            Column({ space: 12 }) {
              Text('Which word has this sound?')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(Palette.ink)
                .width('100%')
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.options, (option: string, index: number) => {
                  Text(option)
                    .fontSize(16)
                    .fontColor(this.optionColor(index))
                    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
                    .backgroundColor(this.optionBg(index))
                    .borderRadius(12)
                    .margin({ right: 8, bottom: 8 })
                    .onClick(() => this.answer(index))
                }, (option: string, index: number) => `${this.questionRound}_${index}_${option}`)
              }
              .width('100%')

              if (this.answered) {
                Text(this.picked >= 0 && normWord(this.options[this.picked]) === normWord(this.correctWord) ? 'Correct' : `Answer: ${this.correctWord}`)
                  .fontSize(14)
                  .fontColor(this.picked >= 0 && normWord(this.options[this.picked]) === normWord(this.correctWord)
                    ? Palette.success : Palette.danger)
                AppButton({
                  label: 'Next sound question',
                  bg: Palette.primarySoft,
                  fg: Palette.primary,
                  onTap: () => this.buildQuestion()
                })
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(Palette.surface)
            .borderRadius(16)
          }

          Text('Example words are taken from your library first, then from the system dictionary.')
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
            .padding({ bottom: 28 })
        }
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
