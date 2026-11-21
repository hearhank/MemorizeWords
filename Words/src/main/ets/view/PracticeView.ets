import { AppStore } from '../data/AppStore';
import { QuizQuestion } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette } from '../common/Ui';

@Component
export struct PracticeView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @State typed: string = '';
  onChange: () => void = () => {};
  onExit: () => void = () => {};
  onToast: (message: string) => void = () => {};

  aboutToAppear(): void {
    TtsService.get().ensure();
    this.speakPrompt();
  }

  private speakPrompt(): void {
    const quiz = this.store.quiz;
    if (quiz && quiz.index < quiz.questions.length) {
      const question = quiz.questions[quiz.index];
      if (question.type === 'audio') {
        TtsService.get().speak(question.prompt);
      }
    }
  }

  private question(): QuizQuestion | null {
    const quiz = this.store.quiz;
    if (!quiz || quiz.index >= quiz.questions.length) {
      return null;
    }
    return quiz.questions[quiz.index];
  }

  private done(): boolean {
    const quiz = this.store.quiz;
    return quiz !== null && quiz.index >= quiz.questions.length;
  }

  private next(): void {
    const finished = this.store.nextQuestion();
    this.typed = '';
    this.onChange();
    if (!finished) {
      this.speakPrompt();
    }
  }

  private finish(): void {
    this.store.clearQuiz();
    this.onChange();
    this.onExit();
  }

  build() {
    Column() {
      if (this.done()) {
        this.resultView()
      } else if (this.question() !== null) {
        this.quizView()
      } else {
        Blank()
        Text('No practice available')
          .fontSize(15)
          .fontColor(Palette.sub)
        Blank()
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
        Text(`${(this.store.quiz ? this.store.quiz.index + 1 : 0)} / ${(this.store.quiz ? this.store.quiz.questions.length : 0)}`)
          .fontSize(13)
          .fontColor(Palette.sub)
        Text('  Close')
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => {
            this.store.clearQuiz();
            this.onChange();
            this.onExit();
          })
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

            if (this.questionType() === 'audio') {
              Text('Play word')
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor(Palette.primary)
                .textAlign(TextAlign.Center)
                .width('100%')
                .padding({ top: 16, bottom: 16 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(16)
                .onClick(() => TtsService.get().speak(this.questionWord()))
              if (this.answered()) {
                Text(this.questionWord())
                  .fontSize(24)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                  .textAlign(TextAlign.Center)
                  .width('100%')
              }
              Text('Tap to listen again')
                .fontSize(12)
                .fontColor(Palette.sub)
                .textAlign(TextAlign.Center)
                .width('100%')
                .onClick(() => TtsService.get().speak(this.questionWord()))
            } else {
              Text(this.questionPrompt())
                .fontSize(24)
                .fontWeight(FontWeight.Medium)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .lineHeight(32)
                .width('100%')
              if (this.questionHint().length > 0) {
                Text(this.questionHint())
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

          if (this.questionType() === 'spelling') {
            this.spellingArea()
          } else {
            this.choiceArea()
          }

          if (this.answered()) {
            Column({ space: 6 }) {
              Text(this.isCorrect() ? 'Correct' : 'Not quite')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.isCorrect() ? Palette.success : Palette.danger)
              Text(`Answer: ${this.correctAnswer()}`)
                .fontSize(14)
                .fontColor(Palette.ink)
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.isCorrect() ? Palette.successSoft : Palette.dangerSoft)
            .borderRadius(14)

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
      ForEach(this.options(), (option: string, index: number) => {
        Text(option)
          .fontSize(16)
          .fontColor(this.optionColor(index))
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 14, bottom: 14, left: 12, right: 12 })
          .backgroundColor(this.optionBg(index))
          .borderRadius(14)
          .onClick(() => {
            if (!this.answered()) {
              this.store.answerChoice(index);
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
        .height(50)
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .onChange((value: string) => {
          this.typed = value;
        })
      if (!this.answered()) {
        AppButton({
          label: 'Check',
          onTap: () => {
            this.store.answerSpelling(this.typed);
            this.onChange();
          }
        })
      }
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
      Text(this.scoreText())
        .fontSize(15)
        .fontColor(Palette.sub)
      Blank()
      AppButton({ label: 'Back to Today', onTap: () => this.finish() })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 24, bottom: 24 })
  }

  private questionType(): string {
    const question = this.question();
    return question ? question.type : '';
  }

  private questionPrompt(): string {
    const question = this.question();
    return question ? question.prompt : '';
  }

  private questionWord(): string {
    const question = this.question();
    return question ? question.prompt : '';
  }

  private questionHint(): string {
    const question = this.question();
    return question ? question.hint : '';
  }

  private promptTitle(): string {
    const type = this.questionType();
    if (type === 'audio') {
      return 'Listen and choose the meaning';
    }
    if (type === 'meaning') {
      return 'Choose the word that matches';
    }
    if (type === 'sound') {
      return 'Choose the word with this sound';
    }
    return 'Spell the word';
  }

  private options(): string[] {
    const question = this.question();
    return question ? question.options : [];
  }

  private answered(): boolean {
    const quiz = this.store.quiz;
    return quiz ? quiz.answered : false;
  }

  private picked(): number {
    const quiz = this.store.quiz;
    return quiz ? quiz.picked : -1;
  }

  private correctIndex(): number {
    const question = this.question();
    return question ? question.correctIndex : -1;
  }

  private isCorrect(): boolean {
    const quiz = this.store.quiz;
    if (!quiz || quiz.results.length === 0) {
      return false;
    }
    return quiz.results[quiz.results.length - 1] === 1;
  }

  private optionBg(index: number): string {
    if (!this.answered()) {
      return Palette.surface;
    }
    if (index === this.correctIndex()) {
      return Palette.successSoft;
    }
    if (index === this.picked()) {
      return Palette.dangerSoft;
    }
    return Palette.surface;
  }

  private optionColor(index: number): string {
    if (!this.answered()) {
      return Palette.ink;
    }
    if (index === this.correctIndex()) {
      return Palette.success;
    }
    if (index === this.picked()) {
      return Palette.danger;
    }
    return Palette.sub;
  }

  private correctAnswer(): string {
    const question = this.question();
    if (!question) {
      return '';
    }
    if (question.type === 'spelling') {
      return question.key;
    }
    if (question.correctIndex >= 0 && question.correctIndex < question.options.length) {
      return question.options[question.correctIndex];
    }
    return question.key;
  }

  private scoreText(): string {
    const quiz = this.store.quiz;
    if (!quiz) {
      return '';
    }
    let correct = 0;
    for (const result of quiz.results) {
      if (result === 1) {
        correct += 1;
      }
    }
    return `${correct} correct out of ${quiz.results.length}`;
  }
}
