import { AppStore } from '../data/AppStore';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette } from '../common/Ui';

@Component
export struct PracticeView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @State typed: string = '';
  @State qDone: boolean = false;
  @State qEmpty: boolean = false;
  @State qType: string = '';
  @State qPrompt: string = '';
  @State qHint: string = '';
  @State qKey: string = '';
  @State qOptions: string[] = [];
  @State qAnswered: boolean = false;
  @State qPicked: number = -1;
  @State qCorrectIndex: number = -1;
  @State qIsCorrect: boolean = false;
  @State qIndex: number = 1;
  @State qTotal: number = 0;
  @State qCorrectCount: number = 0;
  @State qResultCount: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onChange: () => void = () => {};
  onExit: () => void = () => {};
  onToast: (message: string) => void = () => {};

  aboutToAppear(): void {
    TtsService.get().ensure();
    this.sync();
    this.speakPrompt();
  }

  private sync(): void {
    const quiz = this.store.quiz;
    if (!quiz) {
      this.qDone = true;
      this.qEmpty = true;
      return;
    }
    this.qIndex = quiz.index + 1;
    this.qTotal = quiz.questions.length;
    this.qCorrectCount = quiz.results.filter((r: number) => r === 1).length;
    this.qResultCount = quiz.results.length;
    if (quiz.index >= quiz.questions.length) {
      this.qDone = true;
      this.qEmpty = false;
      return;
    }
    this.qDone = false;
    this.qEmpty = false;
    const question = quiz.questions[quiz.index];
    this.qType = question.type;
    this.qPrompt = question.prompt;
    this.qHint = question.hint;
    this.qKey = question.key;
    this.qOptions = question.options;
    this.qAnswered = quiz.answered;
    this.qPicked = quiz.picked;
    this.qCorrectIndex = question.correctIndex;
    this.qIsCorrect = quiz.results.length > 0 && quiz.results[quiz.results.length - 1] === 1;
  }

  private speakPrompt(): void {
    if (!this.qDone && (this.qType === 'audio' || this.qType === 'listen-spell')) {
      TtsService.get().speak(this.qPrompt);
    }
  }

  private next(): void {
    const finished = this.store.nextQuestion();
    this.typed = '';
    this.sync();
    this.onChange();
    if (!finished) {
      this.speakPrompt();
    }
  }

  private finish(): void {
    this.store.clearQuiz();
    this.sync();
    this.onChange();
    this.onExit();
  }

  build() {
    Column() {
      if (this.qEmpty || this.qTotal === 0) {
        Blank()
        Text('No practice available')
          .fontSize(15)
          .fontColor(Palette.sub)
        Blank()
      } else if (this.qDone) {
        this.resultView()
      } else {
        this.quizView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  quizView() {
    Column({ space: 14 }) {
      Row() {
        Text('Practice')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(`${this.qIndex} / ${this.qTotal}`)
          .fontSize(13)
          .fontColor(Palette.sub)
        Text('  Close')
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.finish())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 4 })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 12 }) {
            Text(this.promptTitle())
              .fontSize(12)
              .fontColor(Palette.sub)
              .width('100%')

            if (this.qType === 'audio' || this.qType === 'listen-spell') {
              Text('Play word')
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor(Palette.primary)
                .textAlign(TextAlign.Center)
                .width('100%')
                .padding({ top: 16, bottom: 16 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(16)
                .onClick(() => TtsService.get().speak(this.qPrompt))
              // 固定高度占位，答完后才显示单词，避免元素位置跳动
              Text(this.qAnswered ? this.qPrompt : '')
                .fontSize(24)
                .fontWeight(FontWeight.Medium)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
                .height(34)
              Text('Tap to listen again')
                .fontSize(12)
                .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
                .textAlign(TextAlign.Center)
                .width('100%')
                .onClick(() => {
                  if (!this.audioBusy) {
                    TtsService.get().speak(this.qPrompt);
                  }
                })
            } else {
              Text(this.qPrompt)
                .fontSize(24)
                .fontWeight(FontWeight.Medium)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .lineHeight(32)
                .width('100%')
              if (this.qHint.length > 0) {
                Text(this.qHint)
                  .fontSize(16)
                  .fontColor(Palette.sub)
                  .textAlign(TextAlign.Center)
                  .width('100%')
              }
            }
          }
          .width('100%')
          .padding(24)
          .backgroundColor(Palette.surface)
          .borderRadius(22)

          if (this.qType === 'spelling' || this.qType === 'listen-spell') {
            this.spellingArea()
          } else {
            this.choiceArea()
          }

          // 反馈区始终占位，答完后只在原位显示文字并改变背景色
          Column({ space: 6 }) {
            Text(this.qAnswered ? (this.qIsCorrect ? 'Correct' : 'Not quite') : '')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.qIsCorrect ? Palette.success : Palette.danger)
            Text(this.qAnswered ? `Answer: ${this.correctAnswer()}` : '')
              .fontSize(14)
              .fontColor(Palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .height(76)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 14, right: 14 })
          .backgroundColor(this.qAnswered ? (this.qIsCorrect ? Palette.successSoft : Palette.dangerSoft) :
            Palette.bg)
          .borderRadius(14)

          if (this.qAnswered) {
            AppButton({ label: 'Next', onTap: () => this.next() })
          }
        }
        .padding({ left: 20, right: 20, top: 10, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  choiceArea() {
    Column({ space: 10 }) {
      ForEach(this.qOptions, (option: string, index: number) => {
        Text(option)
          .fontSize(16)
          .fontColor(this.optionColor(index))
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 14, bottom: 14, left: 12, right: 12 })
          .backgroundColor(this.optionBg(index))
          .borderRadius(14)
          .onClick(() => {
            if (!this.qAnswered) {
              this.store.answerChoice(index);
              this.sync();
              this.onChange();
            }
          })
      }, (option: string, index: number) => `${index}_${option}`)
    }
    .width('100%')
  }

  @Builder
  spellingArea() {
    Column({ space: 10 }) {
      TextInput({ placeholder: 'Type the word', text: this.typed })
        .fontSize(18)
        .constraintSize({ minHeight: 50 })
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .onChange((value: string) => {
          this.typed = value;
        })
      // 答完后按钮隐藏但保留占位，防止拼写区元素上移
      AppButton({
        label: 'Check',
        onTap: () => {
          if (this.qAnswered) {
            return;
          }
          this.store.answerSpelling(this.typed);
          this.sync();
          this.onChange();
        }
      })
        .visibility(this.qAnswered ? Visibility.Hidden : Visibility.Visible)
    }
    .width('100%')
  }

  @Builder
  resultView() {
    Column({ space: 18 }) {
      Blank()
      Text('Practice complete')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(`${this.qCorrectCount} correct out of ${this.qResultCount}`)
        .fontSize(15)
        .fontColor(Palette.sub)
      Blank()
      AppButton({ label: 'Back to Today', onTap: () => this.finish() })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 24, bottom: 24 })
  }

  private promptTitle(): string {
    if (this.qType === 'audio') {
      return 'Listen and choose the meaning';
    }
    if (this.qType === 'meaning') {
      return 'Choose the word that matches';
    }
    if (this.qType === 'sound') {
      return 'Choose the word with this sound';
    }
    if (this.qType === 'listen-spell') {
      return 'Listen and spell the word';
    }
    return 'Spell the word';
  }

  private optionBg(index: number): string {
    if (!this.qAnswered) {
      return Palette.surface;
    }
    if (index === this.qCorrectIndex) {
      return Palette.successSoft;
    }
    if (index === this.qPicked) {
      return Palette.dangerSoft;
    }
    return Palette.surface;
  }

  private optionColor(index: number): string {
    if (!this.qAnswered) {
      return Palette.ink;
    }
    if (index === this.qCorrectIndex) {
      return Palette.success;
    }
    if (index === this.qPicked) {
      return Palette.danger;
    }
    return Palette.sub;
  }

  private correctAnswer(): string {
    if (this.qType === 'spelling' || this.qType === 'listen-spell') {
      return this.qKey;
    }
    if (this.qCorrectIndex >= 0 && this.qCorrectIndex < this.qOptions.length) {
      return this.qOptions[this.qCorrectIndex];
    }
    return this.qKey;
  }
}
