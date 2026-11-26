import { AppStore } from '../data/AppStore';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';
import { ReminderService } from '../service/ReminderService';
import { IpaSegment, canPlayPhoneme, displayPhoneme, ipaSegments, phonemeColorFor, phonemeTypeBgFor,
  phonemeTypeColorFor } from '../data/PhonemeData';
import { ItemKind, ipaFor, normWord } from '../model/Models';
import { findEntry } from '../logic/Scheduler';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { cardTr } from '../common/I18n';

@Component
export struct PracticeView {
  store: AppStore = AppStore.get();
  // 卡片示例：只影响结果页文案，不参与判分与落库
  demo: boolean = false;
  @State typed: string = '';
  @State qDone: boolean = false;
  @State qEmpty: boolean = false;
  @State qKind: string = 'word';
  @State qType: string = '';
  @State qPrompt: string = '';
  @State qHint: string = '';
  @State qKey: string = '';
  @State qOptions: string[] = [];
  @State qAnswered: boolean = false;
  @State qCorrectIndex: number = -1;
  // 用户的选择与拼写输入，用于结果层展示错选项
  @State qPicked: number = -1;
  @State qTyped: string = '';
  @State qMasked: string = '';
  // 看音标题干的音标符号：按发音类型着色，并能播放录音
  @State qPhoneme: string = '';
  @State fillChars: string[] = [];
  @State fillCharSlot: number[] = [];
  @State fillSlots: string[] = [];
  @State fillSlotTile: number[] = [];
  @State fillUsed: boolean[] = [];
  @State qIndex: number = 1;
  @State qTotal: number = 0;
  @State qFirstTry: number = 0;
  @State qReviewed: number = 0;
  @State qNeedsReview: string[] = [];
  @State reviewing: boolean = false;
  @State quick: boolean = false;
  @State showResult: boolean = false;
  @State resultCorrect: boolean = false;
  // 答错时的中性对照层：不标示成功/失败，只列正确项与所选项
  @State showWrongPair: boolean = false;
  // 回答瞬间的题目快照：错题会被重新插回队列，弹层不能读 sync 后的字段
  @State ansKind: string = 'word';
  @State ansType: string = '';
  @State ansKey: string = '';
  @State ansOptions: string[] = [];
  @State ansCorrectIndex: number = -1;
  @State ansPicked: number = -1;
  @State ansTyped: string = '';
  @State reviewIsSound: boolean = false;
  @State reviewKey: string = '';
  @State reviewWord: string = '';
  @State reviewIpa: string = '';
  @State reviewPos: string = '';
  @State reviewMeaning: string = '';
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onChange: () => void = () => {};
  onExit: () => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onToast: (message: string) => void = () => {};
  private lastReviewing: boolean = false;
  private fillSig: string = '';

  private t(en: string, zh: string): string {
    return cardTr(this.store, en, zh);
  }

  private roundText(): string {
    const user = this.store.activeUser();
    if (!user) {
      return '';
    }
    const rounds = this.store.todayRounds(user.id);
    const max = this.store.settingsFor(user.id).maxSessionsPerDay;
    return this.t(`Today is done · Round ${rounds}/${max}`,
      `任务已完成 · 第 ${rounds}/${max} 轮`);
  }

  // 正常轮次结束后提示新达到的里程碑；快捷复习不计入轮次，也不提示
  private announceMilestones(): void {
    if (this.quick) {
      return;
    }
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    const milestones = this.store.takeMilestones(user.id);
    for (const milestone of milestones) {
      this.onToast(this.milestoneText(milestone.type, milestone.value));
    }
  }

  private milestoneText(type: string, value: number): string {
    if (type === 'streak') {
      return this.t(`${value}-day streak! Keep it going.`, `连续 ${value} 天！继续保持。`);
    }
    return this.t(`${value} words mastered!`, `已掌握 ${value} 个单词！`);
  }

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
      this.reviewing = false;
      return;
    }
    this.qTotal = quiz.items.length;
    this.quick = quiz.noRound;
    this.qIndex = Math.min(quiz.index + 1, this.qTotal);
    this.qFirstTry = this.store.quizFirstTryCorrect();
    const needs = this.store.quizNeedsReviewCards();
    this.qReviewed = needs.length;
    const labels: string[] = [];
    for (const card of needs) {
      labels.push(card.word);
    }
    this.qNeedsReview = labels;
    if (quiz.reviewing !== null) {
      const item = quiz.reviewing;
      const card = this.store.cardFor(item.question.kind, item.question.key);
      this.reviewing = true;
      this.reviewIsSound = item.question.kind === ItemKind.PHONEME;
      this.reviewKey = item.question.key;
      // 复习分支也要同步题目字段，否则对照层会用上一题的内容
      this.qKind = item.question.kind === ItemKind.PHONEME ? 'phoneme' : 'word';
      this.qType = item.question.type;
      this.qKey = item.question.key;
      this.qOptions = item.question.options;
      this.qCorrectIndex = item.question.correctIndex;
      this.qPicked = quiz.picked;
      this.qTyped = quiz.typed;
      this.reviewWord = card ? card.word : item.question.key;
      this.reviewIpa = card ? card.ipa : '';
      this.reviewPos = card ? card.pos : '';
      this.reviewMeaning = card ? card.meaning : '';
      if (!this.lastReviewing) {
        this.speakReview();
      }
      this.lastReviewing = true;
      return;
    }
    this.reviewing = false;
    this.lastReviewing = false;
    if (quiz.index >= quiz.items.length) {
      // 到达小结即视为本轮完成，兜底避免个别路径漏记轮次
      this.store.ensureRoundCompleted();
      this.announceMilestones();
      // 今日轮次可能刚好完成，刷新提醒以跳过今天
      ReminderService.reschedule(this.store).catch(() => {});
      this.qDone = true;
      this.qEmpty = false;
      return;
    }
    this.qDone = false;
    this.qEmpty = false;
    const question = quiz.items[quiz.index].question;
    this.qKind = question.kind === ItemKind.PHONEME ? 'phoneme' : 'word';
    this.qType = question.type;
    this.qPrompt = question.prompt;
    this.qHint = question.hint;
    this.qKey = question.key;
    this.qOptions = question.options;
    this.qAnswered = quiz.answered;
    this.qCorrectIndex = question.correctIndex;
    this.qPicked = quiz.picked;
    this.qTyped = quiz.typed;
    this.qMasked = question.maskedWord !== undefined ? question.maskedWord : '';
    this.qPhoneme = question.phoneme !== undefined ? question.phoneme : '';
    this.syncFill();
  }

  // 题目变化（含错题重试时选项重洗）才重建填空状态，作答过程不重置
  private syncFill(): void {
    const fillType = this.qType === 'spelling' || this.qType === 'listen-spell';
    if (!fillType || this.qMasked.length === 0) {
      if (this.fillSig.length > 0) {
        this.fillSig = '';
        this.fillChars = [];
        this.fillCharSlot = [];
        this.fillSlots = [];
        this.fillSlotTile = [];
        this.fillUsed = [];
      }
      return;
    }
    const sig = `${this.qIndex}|${this.qKey}|${this.qMasked}|${this.qOptions.join(',')}`;
    if (sig === this.fillSig) {
      return;
    }
    this.fillSig = sig;
    const chars: string[] = [];
    const charSlot: number[] = [];
    const slots: string[] = [];
    const slotTiles: number[] = [];
    for (let i = 0; i < this.qMasked.length; i++) {
      const ch = this.qMasked.charAt(i);
      chars.push(ch);
      if (ch === '_') {
        charSlot.push(slots.length);
        slots.push('');
        slotTiles.push(-1);
      } else {
        charSlot.push(-1);
      }
    }
    const used: boolean[] = [];
    for (let i = 0; i < this.qOptions.length; i++) {
      used.push(false);
    }
    this.fillChars = chars;
    this.fillCharSlot = charSlot;
    this.fillSlots = slots;
    this.fillSlotTile = slotTiles;
    this.fillUsed = used;
  }

  private slotLetter(index: number): string {
    const slot = this.fillCharSlot[index];
    if (slot < 0 || slot >= this.fillSlots.length) {
      return '';
    }
    return this.fillSlots[slot];
  }

  private useTile(index: number): void {
    if (this.qAnswered || this.reviewing || index < 0 || index >= this.fillUsed.length || this.fillUsed[index]) {
      return;
    }
    let target = -1;
    for (let i = 0; i < this.fillSlots.length; i++) {
      if (this.fillSlotTile[i] < 0) {
        target = i;
        break;
      }
    }
    if (target < 0) {
      return;
    }
    const slots = this.fillSlots.slice();
    const tiles = this.fillSlotTile.slice();
    const used = this.fillUsed.slice();
    slots[target] = this.qOptions[index];
    tiles[target] = index;
    used[index] = true;
    this.fillSlots = slots;
    this.fillSlotTile = tiles;
    this.fillUsed = used;
  }

  private unsetSlot(slot: number): void {
    if (this.qAnswered || this.reviewing || slot < 0 || slot >= this.fillSlotTile.length) {
      return;
    }
    const tile = this.fillSlotTile[slot];
    if (tile < 0) {
      return;
    }
    const slots = this.fillSlots.slice();
    const tiles = this.fillSlotTile.slice();
    const used = this.fillUsed.slice();
    slots[slot] = '';
    tiles[slot] = -1;
    used[tile] = false;
    this.fillSlots = slots;
    this.fillSlotTile = tiles;
    this.fillUsed = used;
  }

  private assembledWord(): string {
    let out = '';
    for (let i = 0; i < this.fillChars.length; i++) {
      const ch = this.fillChars[i];
      if (ch === '_') {
        out += this.slotLetter(i);
      } else {
        out += ch;
      }
    }
    return out;
  }

  private snapshotAnswer(picked: number, typed: string): void {
    this.ansKind = this.qKind;
    this.ansType = this.qType;
    this.ansKey = this.qKey;
    this.ansOptions = this.qOptions.slice();
    this.ansCorrectIndex = this.qCorrectIndex;
    this.ansPicked = picked;
    this.ansTyped = typed;
  }

  private checkFill(): void {
    if (this.qAnswered || this.reviewing) {
      return;
    }
    this.snapshotAnswer(-1, this.assembledWord());
    this.store.answerSpelling(this.assembledWord());
    this.sync();
    this.onChange();
    this.showAnswerLayer();
  }

  // 单词题读单词，音标题播放音标录音
  private speakPrompt(): void {
    if (this.qDone || this.reviewing) {
      return;
    }
    if (this.qKind === 'phoneme') {
      if (canPlayPhoneme(this.qKey)) {
        PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, this.qKey);
      }
      return;
    }
    if (this.qType === 'sound') {
      this.playPromptPhoneme();
      return;
    }
    if (this.qType === 'audio' || this.qType === 'listen-spell') {
      TtsService.get().speak(this.qPrompt);
    }
  }

  private playPromptPhoneme(): void {
    if (this.qPhoneme.length === 0 || !canPlayPhoneme(this.qPhoneme)) {
      return;
    }
    PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, this.qPhoneme);
  }

  private promptPhonemeText(): string {
    return this.qPhoneme.length > 0 ? displayPhoneme(this.qPhoneme) : this.qPrompt;
  }

  private promptPhonemeColor(): string {
    return this.qPhoneme.length > 0 ? phonemeTypeColorFor(this.qPhoneme) : Palette.ink;
  }

  private promptPhonemeBg(): string {
    return this.qPhoneme.length > 0 ? phonemeTypeBgFor(this.qPhoneme) : Palette.chipBg;
  }

  private canListenReview(): boolean {
    if (this.reviewIsSound && !canPlayPhoneme(this.reviewKey)) {
      return false;
    }
    return !this.audioBusy;
  }

  private speakReview(): void {
    if (this.reviewIsSound) {
      if (canPlayPhoneme(this.reviewKey)) {
        PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, this.reviewKey);
      }
      return;
    }
    TtsService.get().speak(this.reviewWord);
  }

  private answer(index: number): void {
    if (this.qAnswered || this.reviewing) {
      return;
    }
    this.snapshotAnswer(index, '');
    this.store.answerChoice(index);
    this.sync();
    this.onChange();
    this.showAnswerLayer();
  }

  // 答对进成功层；答错进中性对照层，不再自动跳学习卡
  private showAnswerLayer(): void {
    if (!this.qAnswered) {
      return;
    }
    if (this.answerWasCorrect()) {
      this.showResult = true;
      this.resultCorrect = true;
      this.speakPopupWord(this.resultInfo());
      return;
    }
    this.showWrongPair = true;
    this.speakPopupWord(this.pairCorrectWord());
  }

  // 弹层出现时自动读一遍层上的单词
  private speakPopupWord(word: string): void {
    if (word.trim().length === 0) {
      return;
    }
    TtsService.get().speak(word);
  }

  private answerWasCorrect(): boolean {
    if (this.ansType === 'spelling' || this.ansType === 'listen-spell') {
      return normWord(this.ansTyped) === normWord(this.ansKey);
    }
    return this.ansPicked >= 0 && this.ansPicked === this.ansCorrectIndex;
  }

  private checkSpelling(): void {
    if (this.qAnswered || this.reviewing) {
      return;
    }
    this.snapshotAnswer(-1, this.typed);
    this.store.answerSpelling(this.typed);
    this.sync();
    this.onChange();
    this.showAnswerLayer();
  }

  private next(speak: boolean = true): void {
    // 朗读中不切换题目
    if (this.audioBusy) {
      return;
    }
    this.store.nextQuestion();
    this.typed = '';
    this.fillSig = '';
    this.sync();
    this.onChange();
    if (speak && !this.qDone && !this.reviewing) {
      this.speakPrompt();
    }
  }

  private async continueReview(): Promise<void> {
    // 朗读中不切回复习队列
    if (this.audioBusy) {
      return;
    }
    const quiz = this.store.quiz;
    let finalWrong = false;
    if (quiz) {
      const reviewing = quiz.reviewing;
      if (reviewing) {
        finalWrong = reviewing.attempts >= 3;
      }
    }
    const finished = await this.store.continueQuizReview();
    this.typed = '';
    this.fillSig = '';
    this.sync();
    this.onChange();
    if (finalWrong) {
      // 错误次数已满：复习卡关闭后再给出错误提示
      this.showResult = true;
      this.resultCorrect = false;
      return;
    }
    if (!finished) {
      this.speakPrompt();
    }
  }

  // 结果弹层按钮：答对后进入下一题；错满时已由 AppStore 推进，直接刷新
  private resultNext(speak: boolean = true): void {
    // 朗读中不关闭结果层、不进入下一题
    if (this.audioBusy) {
      return;
    }
    this.showResult = false;
    this.next(speak);
  }

  private finish(): void {
    this.showResult = false;
    // 最后一题已答完但未点“下一题”就关闭时，先把本轮结算掉，避免轮次丢失或整轮被恢复
    this.store.ensureRoundCompleted();
    this.store.clearQuiz();
    this.sync();
    this.onChange();
    this.onExit();
  }

  build() {
    Stack() {
      Column() {
        if (this.qEmpty || this.qTotal === 0) {
          Blank()
          Text(this.t('No practice available', '暂无可练习的内容'))
            .fontSize(15)
            .fontColor(Palette.sub)
          Blank()
        } else if (this.qDone) {
          this.resultView()
        } else if (this.reviewing) {
          this.reviewView()
        } else {
          this.quizView()
        }
      }
      .width('100%')
      .height('100%')

      if (this.showResult) {
        this.resultOverlay()
      }
      if (this.showWrongPair) {
        this.wrongPairOverlay()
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
        Text(this.t('Practice', '练习'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(`${this.qIndex} / ${this.qTotal}`)
          .fontSize(13)
          .fontColor(Palette.sub)
        Text(this.t('  Close', '  关闭'))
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

            if (this.qKind === 'phoneme') {
              Row({ space: 12 }) {
                Text(displayPhoneme(this.qKey))
                  .fontSize(48)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(phonemeTypeColorFor(this.qKey))
                  .textAlign(TextAlign.Center)
                  .padding({ left: 20, right: 20, top: 6, bottom: 6 })
                  .backgroundColor(phonemeTypeBgFor(this.qKey))
                  .borderRadius(16)
                SpeakerButton({
                  canPlay: canPlayPhoneme(this.qKey) && !this.audioBusy,
                  onTap: () => this.speakPrompt()
                })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
            } else if (this.qType === 'audio' || this.qType === 'listen-spell') {
              Row({ space: 10 }) {
                Image($r('app.media.ic_speaker'))
                  .width(26)
                  .height(26)
                  .fillColor(this.audioBusy ? Palette.sub : Palette.primary)
                Text(this.t('Play word', '播放单词'))
                  .fontSize(28)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 16, bottom: 16 })
              .backgroundColor(this.audioBusy ? Palette.chipBg : Palette.primarySoft)
              .borderRadius(16)
              .opacity(this.audioBusy ? 0.6 : 1)
              .onClick(() => {
                if (!this.audioBusy) {
                  TtsService.get().speak(this.qPrompt);
                }
              })
              // 固定高度占位，答完后才显示单词，避免元素位置跳动
              Text(this.qAnswered ? this.qPrompt : '')
                .fontSize(24)
                .fontWeight(FontWeight.Medium)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
                .height(34)
              Text(this.t('Tap to listen again', '点击再听一次'))
                .fontSize(12)
                .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
                .textAlign(TextAlign.Center)
                .width('100%')
                .onClick(() => {
                  if (!this.audioBusy) {
                    TtsService.get().speak(this.qPrompt);
                  }
                })
            } else if (this.qType === 'sound') {
              Row({ space: 12 }) {
                Text(this.promptPhonemeText())
                  .fontSize(44)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.promptPhonemeColor())
                  .textAlign(TextAlign.Center)
                  .padding({ left: 20, right: 20, top: 6, bottom: 6 })
                  .backgroundColor(this.promptPhonemeBg())
                  .borderRadius(16)
                SpeakerButton({
                  canPlay: canPlayPhoneme(this.qPhoneme) && !this.audioBusy,
                  onTap: () => this.playPromptPhoneme()
                })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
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

          if ((this.qType === 'spelling' || this.qType === 'listen-spell') && this.qMasked.length > 0) {
            this.fillArea()
          } else if (this.qType === 'spelling' || this.qType === 'listen-spell') {
            this.spellingArea()
          } else {
            this.choiceArea()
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
          .onClick(() => this.answer(index))
      }, (option: string, index: number) => `${this.qIndex}_${index}_${option}`)
    }
    .width('100%')
  }

  // 字母填空：上方是带空位的单词，下方是字母池，点字母填入、点空位退回
  @Builder
  fillArea() {
    Column({ space: 14 }) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
        ForEach(this.fillChars, (ch: string, index: number) => {
          if (ch === '_') {
            Text(this.slotLetter(index))
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
              .textAlign(TextAlign.Center)
              .constraintSize({ minWidth: 34, minHeight: 44 })
              .padding({ left: 4, right: 4 })
              .backgroundColor(this.slotLetter(index).length > 0 ? Palette.primarySoft : Palette.chipBg)
              .borderRadius(8)
              .onClick(() => this.unsetSlot(this.fillCharSlot[index]))
          } else if (ch === ' ') {
            Text(' ')
              .fontSize(24)
              .width(12)
              .height(44)
          } else {
            Text(ch)
              .fontSize(24)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
              .textAlign(TextAlign.Center)
              .width(26)
              .height(44)
          }
        }, (ch: string, index: number) => `f${this.fillSig}_${index}`)
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        ForEach(this.qOptions, (letter: string, index: number) => {
          Text(letter)
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.fillUsed[index] ? Palette.sub : Palette.ink)
            .textAlign(TextAlign.Center)
            .constraintSize({ minWidth: 40, minHeight: 44 })
            .padding({ left: 6, right: 6 })
            .margin(4)
            .backgroundColor(this.fillUsed[index] ? Palette.chipBg : Palette.surface)
            .borderRadius(10)
            .onClick(() => this.useTile(index))
        }, (letter: string, index: number) => `t${this.fillSig}_${index}_${letter}`)
      }
      .width('100%')

      // 答完后按钮隐藏但保留占位，防止填空区元素上移
      AppButton({
        label: this.t('Check', '检查'),
        onTap: () => this.checkFill()
      })
        .visibility(this.qAnswered ? Visibility.Hidden : Visibility.Visible)
    }
    .width('100%')
  }

  @Builder
  spellingArea() {
    Column({ space: 10 }) {
      TextInput({ placeholder: this.t('Type the word', '输入单词'), text: this.typed })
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
        label: this.t('Check', '检查'),
        onTap: () => this.checkSpelling()
      })
        .visibility(this.qAnswered ? Visibility.Hidden : Visibility.Visible)
    }
    .width('100%')
  }

  // 答错后弹出对应的学习卡，读完点 Continue 回到练习
  @Builder
  reviewView() {
    Column({ space: 14 }) {
      Row() {
        Text(this.t('Review', '复习'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(`${this.qIndex} / ${this.qTotal}`)
          .fontSize(13)
          .fontColor(Palette.sub)
        Text(this.t('  Close', '  关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.finish())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 4 })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 12 }) {
            Row({ space: 10 }) {
              if (this.reviewPos.length > 0 && !this.reviewIsSound) {
                Text(this.reviewPos)
                  .fontSize(12)
                  .fontColor(Palette.primary)
                  .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(8)
              }
              Blank()
              SpeakerButton({
                canPlay: this.canListenReview(),
                onTap: () => this.speakReview()
              })
            }
            .width('100%')

            Text(this.reviewWord)
              .fontSize(this.reviewIsSound ? 56 : 40)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
              .textAlign(TextAlign.Center)
              .width('100%')

            if (this.reviewIpa.length > 0) {
              Text(this.reviewIpa)
                .fontSize(20)
                .fontColor(Palette.sub)
                .textAlign(TextAlign.Center)
                .width('100%')
            }

            Divider().color(Palette.line)

            if (this.reviewIsSound) {
              Text(this.reviewMeaning)
                .fontSize(17)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
            } else {
              Column({ space: 8 }) {
                Text(this.t('Meaning', '释义'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width('100%')
                Text(this.reviewMeaning)
                  .fontSize(20)
                  .fontColor(Palette.ink)
                  .width('100%')
              }
              .width('100%')
            }

            Text(this.t('This card will come back in the practice.', '这张卡稍后会在练习中再次出现。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
          }
          .width('100%')
          .padding(22)
          .backgroundColor(Palette.surface)
          .borderRadius(22)

          AppButton({ label: this.t('Continue', '继续'), isEnabled: !this.audioBusy, onTap: () => this.continueReview() })
        }
        .padding({ left: 20, right: 20, top: 10, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  // 答对或错误次数用满时，用弹层覆盖练习卡片：信息在上，按钮在下
  // 答错后的中性对照层：不标成功/失败图标，只列正确项与所选项，可分别打开学习卡
  @Builder
  wrongPairOverlay() {
    Column() {
      Column() {
        Column({ space: 12 }) {
        // 与成功弹层对齐：保留图标的位置与尺寸，不绘制任何图标
        Text('')
          .width(46)
          .height(46)
        this.pairRow(this.pairCorrectWord(), this.pairCorrectIpa())
        if (this.pairWrongText().length > 0) {
          this.pairRow(this.pairWrongText(), this.pairWrongIpa())
        }
        }
        .width('100%')
        AppButton({
          label: this.t('Next', '下一个'),
          onTap: () => {
            this.showWrongPair = false;
            this.next(true);
          }
        })
      }
      .width('86%')
      .constraintSize({ minHeight: 320 })
      .justifyContent(FlexAlign.SpaceBetween)
      .padding(24)
      .backgroundColor(Palette.surface)
      .borderRadius(22)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
    .onClick(() => {})
  }

  // 弹层音标与学习卡一致：逐个音标按发音类型着色
  @Builder
  ipaLine(ipa: string, size: number) {
    Text() {
      ForEach(ipaSegments(ipa), (segment: IpaSegment, index: number) => {
        if (segment.symbol.length > 0) {
          Span(segment.text)
            .fontColor(phonemeColorFor(segment.symbol))
        } else {
          Span(segment.text)
            .fontColor(Palette.sub)
        }
      }, (segment: IpaSegment, index: number) => `${index}_${segment.text}`)
    }
    .fontSize(size)
    .textAlign(TextAlign.Center)
    .maxLines(1)
  }

  @Builder
  pairRow(text: string, ipa: string) {
    if (ipa.length > 0) {
      Row({ space: 8 }) {
        Text(text)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pairOpenable(text) ? Palette.primary : Palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .onClick(() => {
            this.openPairCard(text);
          })
        this.ipaLine(ipa, 13)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      // 没有音标时多为长释义，整行居中并允许换行，避免只显示一行加省略号
      Text(text)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.pairOpenable(text) ? Palette.primary : Palette.ink)
        .textAlign(TextAlign.Center)
        .width('100%')
        .onClick(() => {
          this.openPairCard(text);
        })
    }
  }

  private pairCorrectWord(): string {
    if (this.ansKind === 'phoneme') {
      if (this.ansCorrectIndex >= 0 && this.ansCorrectIndex < this.ansOptions.length) {
        return this.ansOptions[this.ansCorrectIndex];
      }
      return displayPhoneme(this.ansKey);
    }
    return this.ansKey;
  }

  private pairIpa(word: string): string {
    const entry = findEntry(this.store.state, normWord(word));
    return entry ? ipaFor(entry, this.store.settings().ipaAccent) : '';
  }

  private pairCorrectIpa(): string {
    return this.pairIpa(this.pairCorrectWord());
  }

  private pairWrongText(): string {
    if (this.ansType === 'spelling' || this.ansType === 'listen-spell') {
      const typed = this.ansTyped.trim();
      return typed === normWord(this.ansKey) ? '' : typed;
    }
    if (this.ansPicked < 0 || this.ansPicked >= this.ansOptions.length ||
      this.ansPicked === this.ansCorrectIndex) {
      return '';
    }
    return this.ansOptions[this.ansPicked];
  }

  private pairWrongIpa(): string {
    return this.pairIpa(this.pairWrongText());
  }

  // 只有能查到词条的才给打开卡片入口
  private pairOpenable(text: string): boolean {
    return text.length > 0 && findEntry(this.store.state, normWord(text)) !== undefined;
  }

  // 单词本身即链接：能查到词条才打开对应学习卡，否则不跳转
  private openPairCard(text: string): void {
    if (!this.pairOpenable(text)) {
      return;
    }
    const key = normWord(text);
    this.showWrongPair = false;
    // 先推进到下一题，避免从学习卡返回后停在已答状态
    if (!this.audioBusy) {
      this.next(false);
    }
    this.onOpenWord(key);
  }

  @Builder
  resultOverlay() {
    Column() {
      Column() {
        Column({ space: 16 }) {
        // 只有答对才显示成功图标；失败时结果层不作对错标记
        if (this.resultCorrect) {
          Image($r('app.media.ic_answer_correct'))
            .width(46)
            .height(46)
        } else {
          // 失败不画图标，但保留与成功图标相同的位置与尺寸
          Text('')
            .width(46)
            .height(46)
        }
        Row({ space: 8 }) {
          Text(this.resultInfo())
            .fontSize(this.qKind === 'phoneme' ? 28 : 26)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pairOpenable(this.resultInfo()) ? Palette.primary : Palette.ink)
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.openResultCard();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        if (this.resultIpa().length > 0) {
          Row() {
            this.ipaLine(this.resultIpa(), 15)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        if (!this.resultCorrect) {
          Text(this.t('You have used all three tries for this card. It will come back in review.',
            '这张卡的三次机会已用完，稍后会在复习中再次出现。'))
            .fontSize(13)
            .fontColor(Palette.sub)
            .textAlign(TextAlign.Center)
            .lineHeight(20)
            .width('100%')
        }
        }
        .width('100%')
        AppButton({ label: this.t('Next', '下一步'), isEnabled: !this.audioBusy, onTap: () => this.resultNext() })
      }
      .width('86%')
      .constraintSize({ minHeight: 320 })
      .justifyContent(FlexAlign.SpaceBetween)
      .padding(24)
      .backgroundColor(Palette.surface)
      .borderRadius(22)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
    .onClick(() => {})
  }

  @Builder
  resultView() {
    Column({ space: 14 }) {
      Blank()
      Text(this.demo ? this.t('Demo complete', '示例结束')
        : this.quick ? this.t('Review complete', '复习完成') : this.t('Round complete', '本轮完成'))
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(this.demo ? this.t('This demo records nothing', '示例不记录任何数据')
        : this.quick
          ? this.t('Quick review · not counted in today\'s rounds', '快捷复习 · 不计入今日轮次')
          : this.roundText())
        .fontSize(13)
        .fontColor(this.demo || this.quick ? Palette.sub : Palette.success)
      Text(this.t(`${this.qFirstTry} / ${this.qTotal} correct on first try`,
        `${this.qFirstTry} / ${this.qTotal} 首次答对`))
        .fontSize(15)
        .fontColor(Palette.sub)
      if (this.qReviewed > 0) {
        Text(this.t(`${this.qReviewed} cards reviewed`, `${this.qReviewed} 张卡片需要复习`))
          .fontSize(14)
          .fontColor(Palette.warning)
        Column({ space: 8 }) {
          Text(this.t('Needs review', '需要复习'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
          ForEach(this.qNeedsReview, (label: string, index: number) => {
            Text(label)
              .fontSize(16)
              .fontColor(Palette.ink)
              .width('100%')
              .padding({ top: 8, bottom: 8, left: 12, right: 12 })
              .backgroundColor(Palette.surface)
              .borderRadius(10)
          }, (label: string, index: number) => `${index}_${label}`)
        }
        .width('100%')
      } else if (this.qTotal > 0) {
        Text(this.t('All correct on the first try', '首次全部答对'))
          .fontSize(14)
          .fontColor(Palette.success)
      }
      Blank()
      AppButton({
        label: this.demo ? this.t('Back to settings', '返回设置')
          : this.quick ? this.t('Back to chart', '返回图表') : this.t('Back to Today', '返回今天'),
        onTap: () => this.finish()
      })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 24, bottom: 24 })
  }

  private promptTitle(): string {
    if (this.qKind === 'phoneme') {
      return this.t('Which word has this sound?', '哪个单词包含这个音？');
    }
    if (this.qType === 'audio') {
      return this.t('Listen and choose the meaning', '听音选择释义');
    }
    if (this.qType === 'meaning') {
      return this.t('Choose the word that matches', '选择对应的单词');
    }
    if (this.qType === 'sound') {
      return this.t('Choose the word with this sound', '选择包含这个音的单词');
    }
    if (this.qType === 'listen-spell') {
      if (this.qMasked.length > 0) {
        return this.t('Listen and build the word', '听音拼出单词');
      }
      return this.t('Listen and spell the word', '听音拼写单词');
    }
    if (this.qType === 'spelling' && this.qMasked.length > 0) {
      return this.t('Complete the word', '补全单词');
    }
    return this.t('Spell the word', '拼写单词');
  }

  private optionBg(index: number): string {
    if (!this.qAnswered) {
      return Palette.surface;
    }
    if (index === this.qCorrectIndex) {
      return Palette.successSoft;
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
    return Palette.sub;
  }

  private resultInfo(): string {
    if (this.ansKind === 'phoneme') {
      // 音标题展示应选的单词，而不是音标符号
      const correct = this.ansCorrectIndex >= 0 && this.ansCorrectIndex < this.ansOptions.length
        ? this.ansOptions[this.ansCorrectIndex] : '';
      return correct.length > 0 ? correct : displayPhoneme(this.ansKey);
    }
    return this.ansKey;
  }

  // 选择题取选中的选项；拼写题取用户输入
  private wrongText(): string {
    if (this.resultCorrect) {
      return '';
    }
    if (this.qType === 'spelling' || this.qType === 'listen-spell') {
      const typed = this.qTyped.trim();
      return typed === normWord(this.qKey) ? '' : typed;
    }
    if (this.qPicked < 0 || this.qPicked >= this.qOptions.length) {
      return '';
    }
    if (this.qPicked === this.qCorrectIndex) {
      return '';
    }
    return this.qOptions[this.qPicked];
  }

  private wrongIpa(): string {
    const text = this.wrongText();
    if (text.length === 0) {
      return '';
    }
    const entry = findEntry(this.store.state, normWord(text));
    return entry ? ipaFor(entry, this.store.settings().ipaAccent) : '';
  }

  // 错选项本身是词典词条时，才能打开它的学习卡
  private wrongCardWord(): string {
    const text = this.wrongText();
    if (text.length === 0) {
      return '';
    }
    const key = normWord(text);
    return findEntry(this.store.state, key) ? key : '';
  }

  private openWrongCard(): void {
    const key = this.wrongCardWord();
    if (key.length === 0) {
      return;
    }
    this.resultNext(false);
    this.onOpenWord(key);
  }

  // 答对弹层里朗读当前单词
  private speakResultWord(): void {
    TtsService.get().speak(this.qKey);
  }

  private resultIpa(): string {
    const word = this.resultInfo();
    if (word.length === 0) {
      return '';
    }
    const entry = findEntry(this.store.state, normWord(word));
    return entry ? ipaFor(entry, this.store.settings().ipaAccent) : '';
  }

  private openResultCard(): void {
    const word = this.resultInfo();
    // 推进下一题会改写 qKey/qKind，分支和单词都要先定下来
    const kind = this.qKind;
    // 先推进练习，避免从学习卡返回后停留在已答但无 Next 的状态
    this.resultNext(false);
    if (kind === 'phoneme') {
      // 结果层展示的是单词，打开它的单词卡
      if (findEntry(this.store.state, normWord(word)) !== undefined) {
        this.onOpenWord(normWord(word));
      }
      return;
    }
    this.onOpenWord(normWord(word));
  }
}
