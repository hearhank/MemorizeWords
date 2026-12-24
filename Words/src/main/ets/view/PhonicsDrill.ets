import { AppStore } from '../data/AppStore';
import { displayIpaByAccent, phonemeTypeColorFor } from '../data/PhonemeData';
import { ItemKind, accentOf, accentTagOf, ipaAccentOf, ipaFor, normWord } from '../model/Models';
import { buildPhonemeFillPlan, findEntry, ipaSourceOf } from '../logic/Scheduler';
import { phonemesForWord } from '../logic/PhonemeSplit';
import { PHONICS_QUESTION_CHOICE, PhonicsWord, phonicsQuestionTypeAt } from '../logic/Phonics';
import { applyPhonicsResult } from '../logic/PhonicsScore';
import { AudioFacade } from '../service/AudioFacade';
import { wordAudioFile } from '../data/WordAudioFiles';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { bumpStateRevision } from '../common/StateRevision';
import { tr } from '../common/I18n';
import { common } from '@kit.AbilityKit';

// 自然拼读练习：只做「听音选词」和「听音拼词」两种，与设置里的题型开关无关。
// 分数写进独立的 phonicsScores，不参与毕业、今日池与首页统计
@Component
export struct PhonicsDrill {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  words: PhonicsWord[] = [];
  optionPool: PhonicsWord[] = [];
  onExit: () => void = () => {};
  onEditWord: (word: string) => void = () => {};

  @State index: number = 0;
  @State mode: string = PHONICS_QUESTION_CHOICE;
  @State options: string[] = [];
  @State answered: boolean = false;
  @State right: boolean = false;
  @State picked: number = -1;
  @State unavailable: boolean = false;
  @State unavailableReason: string = '';
  @State fillChars: string[] = [];
  @State fillCharSlot: number[] = [];
  @State fillCharSymbol: string[] = [];
  @State fillSlots: string[] = [];
  @State fillSlotTile: number[] = [];
  @State fillUsed: boolean[] = [];
  @State fillOptions: string[] = [];
  @State fillOptionSymbols: string[] = [];

  aboutToAppear(): void {
    this.prepare();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private current(): PhonicsWord | undefined {
    return this.index < this.words.length ? this.words[this.index] : undefined;
  }

  // 当前词的词形：取不到词时给空串，调用点不再需要 as 断言
  private currentShape(): string {
    const word = this.current();
    return word === undefined ? '' : word.shape;
  }

  // 当前词的拼写：取不到词时给空串
  private currentWordText(): string {
    const word = this.current();
    return word === undefined ? '' : word.word;
  }

  private userId(): string {
    const user = this.store.activeUser();
    return user === undefined ? '' : user.id;
  }

  private context(): common.Context {
    return this.getUIContext().getHostContext() as common.Context;
  }

  private speak(word: string): void {
    if (this.audioBusy) {
      return;
    }
    const accent: string = this.store.settings().ipaAccent;
    const file = wordAudioFile(this.context(), word, accent);
    if (file.length > 0) {
      AudioFacade.playRawFile(this.context(), file);
      return;
    }
    AudioFacade.playWord(this.context(), word, accent);
  }

  private buildOptions(item: PhonicsWord): string[] {
    const pool: string[] = [];
    const seen: string[] = [item.word];
    const collect = (list: PhonicsWord[]): void => {
      for (const one of list) {
        if (!seen.includes(one.word)) {
          seen.push(one.word);
          pool.push(one.word);
        }
      }
    };
    collect(this.optionPool);
    collect(this.words);
    const picked: string[] = [];
    while (picked.length < 3 && pool.length > 0) {
      const at: number = Math.floor(Math.random() * pool.length);
      picked.push(pool[at]);
      pool.splice(at, 1);
    }
    picked.push(item.word);
    for (let i = picked.length - 1; i > 0; i--) {
      const j: number = Math.floor(Math.random() * (i + 1));
      const swap: string = picked[i];
      picked[i] = picked[j];
      picked[j] = swap;
    }
    return picked;
  }

  private syncFill(masked: string, options: string[], symbols: string[]): void {
    const chars: string[] = [];
    const charSlot: number[] = [];
    const charSymbol: string[] = [];
    const slots: string[] = [];
    const slotTiles: number[] = [];
    for (let i = 0; i < masked.length; i++) {
      const ch: string = masked.charAt(i);
      chars.push(ch);
      charSymbol.push(i < symbols.length ? symbols[i] : '');
      if (ch === '_') {
        charSlot.push(slots.length);
        slots.push('');
        slotTiles.push(-1);
      } else {
        charSlot.push(-1);
      }
    }
    const used: boolean[] = [];
    for (let i = 0; i < options.length; i++) {
      used.push(false);
    }
    this.fillChars = chars;
    this.fillCharSlot = charSlot;
    this.fillCharSymbol = charSymbol;
    this.fillSlots = slots;
    this.fillSlotTile = slotTiles;
    this.fillUsed = used;
  }

  // 两种题型交替出现；首次发音放在 onAppear 里，避免 aboutToAppear 阶段取不到 UIContext
  private prepare(): void {
    const item = this.current();
    this.answered = false;
    this.right = false;
    this.picked = -1;
    this.options = [];
    this.unavailable = false;
    this.unavailableReason = '';
    this.fillChars = [];
    this.fillCharSlot = [];
    this.fillCharSymbol = [];
    this.fillSlots = [];
    this.fillSlotTile = [];
    this.fillUsed = [];
    this.fillOptions = [];
    this.fillOptionSymbols = [];
    if (item === undefined) {
      return;
    }
    this.mode = phonicsQuestionTypeAt(this.index);
    const entry = findEntry(this.store.state, normWord(item.word));
    if (entry === undefined) {
      this.unavailable = true;
      this.unavailableReason = 'missing';
      return;
    }
    if (this.mode === PHONICS_QUESTION_CHOICE) {
      this.options = this.buildOptions(item);
      if (this.options.length < 2) {
        this.unavailable = true;
        this.unavailableReason = 'missing';
      }
      return;
    }
    const state = this.store.state;
    const ipa: string = ipaFor(entry, state.settings.ipaAccent);
    const plan = ipa.length === 0 ? null : buildPhonemeFillPlan(entry.word, ipa, Math.random, 0,
      phonemesForWord(entry.word, ipa, ipaSourceOf(state)));
    if (plan === null) {
      this.unavailable = true;
      this.unavailableReason = 'ipa';
      return;
    }
    this.fillOptions = plan.options.slice();
    this.fillOptionSymbols = plan.optionSymbols.slice();
    this.syncFill(plan.maskedWord, plan.options, plan.maskSymbols);
  }

  private speakCurrent(): void {
    const item = this.current();
    if (item !== undefined && !this.unavailable) {
      this.speak(item.word);
    }
  }

  private answer(correct: boolean): void {
    const item = this.current();
    if (item === undefined || this.answered || this.unavailable) {
      return;
    }
    this.answered = true;
    this.right = correct;
    const points: number = this.store.quizPointsFor(this.mode);
    applyPhonicsResult(this.store.state, this.userId(), item.word, correct, Date.now(), points);
    this.store.saveNow();
    bumpStateRevision();
    this.speak(item.word);
  }

  private fixedCharColor(index: number): string {
    const symbol = index >= 0 && index < this.fillCharSymbol.length ? this.fillCharSymbol[index] : '';
    if (symbol === '#') {
      return Palette.sub;
    }
    return this.answered && symbol.length > 0 ? phonemeTypeColorFor(symbol) : Palette.ink;
  }

  private fixedCharSilent(index: number): boolean {
    return index >= 0 && index < this.fillCharSymbol.length && this.fillCharSymbol[index] === '#';
  }

  private slotTextColor(index: number): string {
    if (!this.answered) {
      return Palette.ink;
    }
    const slot = this.fillCharSlot[index];
    if (slot < 0 || slot >= this.fillSlotTile.length) {
      return Palette.ink;
    }
    const tile = this.fillSlotTile[slot];
    if (tile < 0 || tile >= this.fillOptionSymbols.length) {
      return Palette.ink;
    }
    const symbol = this.fillOptionSymbols[tile];
    return symbol.length > 0 ? phonemeTypeColorFor(symbol) : Palette.ink;
  }

  private slotLetter(index: number): string {
    const slot = this.fillCharSlot[index];
    if (slot < 0 || slot >= this.fillSlots.length) {
      return '';
    }
    return this.fillSlots[slot];
  }

  private useTile(index: number): void {
    if (this.answered || index < 0 || index >= this.fillUsed.length || this.fillUsed[index]) {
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
    slots[target] = this.fillOptions[index];
    tiles[target] = index;
    used[index] = true;
    this.fillSlots = slots;
    this.fillSlotTile = tiles;
    this.fillUsed = used;
  }

  private unsetSlot(slot: number): void {
    if (this.answered || slot < 0 || slot >= this.fillSlotTile.length) {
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

  private checkFill(): void {
    const item = this.current();
    if (item === undefined || this.answered || this.unavailable) {
      return;
    }
    if (this.assembledWord().trim().length === 0) {
      return;
    }
    this.answer(normWord(this.assembledWord()) === normWord(item.word));
  }

  private next(): void {
    if (this.audioBusy) {
      return;
    }
    this.index += 1;
    this.prepare();
    this.speakCurrent();
  }

  private promptTitle(): string {
    if (this.mode === PHONICS_QUESTION_CHOICE) {
      return this.t('Listen and choose the word', '听音选词');
    }
    return this.t('Listen and spell the word', '听音拼写单词');
  }

  private correctIndex(): number {
    const item = this.current();
    if (item === undefined) {
      return -1;
    }
    return this.options.indexOf(item.word);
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

  private optionIpa(word: string): string {
    const entry = findEntry(this.store.state, normWord(word));
    if (entry === undefined) {
      return '';
    }
    const accent = this.store.settings().ipaAccent;
    const ipa = displayIpaByAccent(ipaFor(entry, accent), ipaAccentOf(entry, accent));
    if (ipa.length === 0) {
      return '';
    }
    return `${ipa} ${accentTagOf(ipaAccentOf(entry, accent))}`;
  }

  private currentPos(): string {
    const item = this.current();
    if (item === undefined) {
      return '';
    }
    const card = this.store.cardFor(ItemKind.WORD, normWord(item.word));
    return card === undefined ? '' : card.pos;
  }

  private currentMeaning(): string {
    const item = this.current();
    if (item === undefined) {
      return '';
    }
    const card = this.store.cardFor(ItemKind.WORD, normWord(item.word));
    return card === undefined ? '' : card.meaning;
  }

  private unavailableText(): string {
    if (this.unavailableReason === 'ipa') {
      return this.t('This word has no usable IPA, so the spelling question cannot be generated.',
        '这个词缺少可用的音标，暂时无法生成听音拼词。');
    }
    return this.t('The dictionary has no entry for this word yet, so no practice question can be generated.',
      '词典里还没有这个词条，暂时无法生成听音练习。');
  }

  private revealText(): string {
    const item = this.current();
    if (item === undefined || !this.answered) {
      return '';
    }
    if (this.right) {
      return item.word;
    }
    return this.t(`Correct answer: ${item.word}`, `正确答案：${item.word}`);
  }

  private revealColor(): string {
    return this.right ? Palette.success : Palette.danger;
  }

  private revealCorrectIpa(): string {
    const item = this.current();
    return item === undefined ? '' : this.optionIpa(item.word);
  }

  @Builder
  header() {
    Row() {
      Text(this.t('Listen & spell', '听音练习'))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
      Blank()
      Text(`${Math.min(this.index + 1, this.words.length)} / ${this.words.length}`)
        .fontSize(13)
        .fontColor(Palette.sub)
      Text(this.t('  Close', '  关闭'))
        .fontSize(13)
        .fontColor(Palette.primary)
        .onClick(() => this.onExit())
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 4 })
  }

  @Builder
  promptCard() {
    Column({ space: 12 }) {
      Row({ space: 6 }) {
        Text(this.currentShape())
          .fontSize(10)
          .fontColor(Palette.primary)
          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(6)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.promptTitle())
        .fontSize(12)
        .fontColor(Palette.sub)
        .width('100%')

      Column({ space: 6 }) {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            Text(this.t('Play word', '播放单词'))
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
              .maxLines(1)
              .minFontSize(14)
              .maxFontSize(28)
              .textAlign(TextAlign.Center)
              .width('100%')
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .visibility(this.answered ? Visibility.Hidden : Visibility.Visible)
            Text(this.currentWordText())
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
              .maxLines(1)
              .minFontSize(14)
              .maxFontSize(28)
              .textAlign(TextAlign.Center)
              .width('100%')
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .visibility(this.answered ? Visibility.Visible : Visibility.Hidden)
              .onClick(() => {
                if (this.answered) {
                  this.speak(this.currentWordText());
                }
              })
          }
          .layoutWeight(1)
          .constraintSize({ minHeight: 46 })
          .padding({ top: 16, bottom: 16, left: 16, right: 16 })
          .backgroundColor(this.audioBusy ? Palette.chipBg : Palette.primarySoft)
          .borderRadius(16)
          .opacity(this.audioBusy ? 0.6 : 1)
          .onClick(() => this.speak(this.currentWordText()))

          SpeakerButton({
            canPlay: !this.audioBusy,
            source: AudioFacade.wordAudioSource(this.context(),
              this.currentWordText(), this.store.settings().ipaAccent),
            accent: accentOf(this.store.settings().ipaAccent),
            playKey: AudioFacade.playKeyWord(this.currentWordText(),
              this.store.settings().ipaAccent),
            onTap: () => this.speak(this.currentWordText())
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.t('Tap to listen again', '点击再听一次'))
          .fontSize(12)
          .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
          .textAlign(TextAlign.Center)
          .width('100%')
          .maxLines(1)
          .visibility(this.answered ? Visibility.Hidden : Visibility.Visible)
        Text(this.t('Tap the word to hear it again', '点击单词再听一次'))
          .fontSize(11)
          .fontColor(Palette.sub)
          .textAlign(TextAlign.Center)
          .width('100%')
          .maxLines(1)
          .visibility(this.answered ? Visibility.Visible : Visibility.Hidden)
      }
      .width('100%')
    }
    .width('100%')
    .padding(24)
    .backgroundColor(Palette.surface)
    .borderRadius(22)
  }

  @Builder
  choiceArea() {
    Column({ space: 10 }) {
      ForEach(this.options, (option: string, index: number) => {
        Column({ space: 3 }) {
          Text(option)
            .fontSize(16)
            .fontColor(this.optionColor(index))
            .textAlign(TextAlign.Center)
            .width('100%')
          Text(this.answered ? this.optionIpa(option) : ' ')
            .fontSize(12)
            .minFontSize(9)
            .maxFontSize(12)
            .fontColor(this.optionColor(index))
            .textAlign(TextAlign.Center)
            .width('100%')
            .height(16)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding({ top: 12, bottom: 12, left: 12, right: 12 })
        .backgroundColor(this.optionBg(index))
        .borderRadius(14)
        .onClick(() => {
          if (this.answered) {
            return;
          }
          const item = this.current();
          if (item === undefined) {
            return;
          }
          this.picked = index;
          this.answer(option === item.word);
        })
      }, (option: string, index: number) => `${this.index}_${index}_${option}`)

      Column() {
        AppButton({
          label: this.t('Next', '下一个'),
          isEnabled: this.answered && !this.audioBusy,
          onTap: () => this.next()
        })
      }
      .width('100%')
      .visibility(this.answered ? Visibility.Visible : Visibility.Hidden)
    }
    .width('100%')
  }

  @Builder
  revealSlot() {
    Column({ space: 2 }) {
      Text(this.revealText())
        .fontSize(14)
        .fontColor(this.revealColor())
        .textAlign(TextAlign.Center)
        .width('100%')
        .height(22)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .visibility(this.answered ? Visibility.Visible : Visibility.Hidden)
      Text(this.revealCorrectIpa())
        .fontSize(13)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
        .width('100%')
        .height(16)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .visibility(this.answered && !this.right && this.revealCorrectIpa().length > 0
          ? Visibility.Visible : Visibility.Hidden)
    }
    .width('100%')
  }

  @Builder
  fillArea() {
    Column({ space: 14 }) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
        ForEach(this.fillChars, (ch: string, index: number) => {
          if (ch === '_') {
            Text(this.slotLetter(index))
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.slotTextColor(index))
              .textAlign(TextAlign.Center)
              .constraintSize({ minWidth: 34, minHeight: 44 })
              .padding({ left: 4, right: 4 })
              .backgroundColor(this.answered
                ? (this.right ? Palette.successSoft : Palette.dangerSoft)
                : (this.slotLetter(index).length > 0 ? Palette.primarySoft : Palette.chipBg))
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
              .fontColor(this.fixedCharColor(index))
              .decoration({
                type: this.fixedCharSilent(index) ? TextDecorationType.LineThrough : TextDecorationType.None,
                color: Palette.sub
              })
              .textAlign(TextAlign.Center)
              .width(26)
              .height(44)
          }
        }, (ch: string, index: number) => `f${this.index}_${index}`)
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        ForEach(this.fillOptions, (letter: string, index: number) => {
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
        }, (letter: string, index: number) => `t${this.index}_${index}_${letter}`)
      }
      .width('100%')

      this.revealSlot()
      AppButton({
        label: this.answered ? this.t('Next', '下一个') : this.t('Check', '检查'),
        isEnabled: this.answered ? !this.audioBusy : this.assembledWord().trim().length > 0,
        onTap: () => {
          if (this.answered) {
            this.next();
            return;
          }
          this.checkFill();
        }
      })
    }
    .width('100%')
  }

  @Builder
  unavailableView() {
    Column({ space: 14 }) {
      this.header()
      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 10 }) {
            Text(this.t('Skipped this round', '本轮出不了题'))
              .fontSize(11)
              .fontColor(Palette.warning)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .backgroundColor(Palette.warningSoft)
              .borderRadius(6)
            Text(this.currentWordText())
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
              .textAlign(TextAlign.Center)
              .width('100%')
            if (this.currentPos().length > 0 || this.currentMeaning().length > 0) {
              Text(this.currentMeaning().length > 0 ? this.currentMeaning() : this.currentPos())
                .fontSize(15)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
                .maxLines(3)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            Text(this.unavailableText())
              .fontSize(13)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
            Text(this.t('Edit this entry', '编辑此词条'))
              .fontSize(12)
              .fontColor(Palette.primary)
              .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
              .textAlign(TextAlign.Center)
              .width('100%')
              .onClick(() => {
                const item = this.current();
                if (item !== undefined) {
                  this.onEditWord(item.word);
                }
              })
          }
          .width('100%')
          .padding(24)
          .backgroundColor(Palette.surface)
          .borderRadius(22)
        }
        .padding({ left: 20, right: 20, top: 10, bottom: 24 })
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      AppButton({
        label: this.t('Next', '下一个'),
        isEnabled: !this.audioBusy,
        onTap: () => this.next()
      })
        .margin({ left: 20, right: 20, bottom: 20 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      if (this.current() === undefined) {
        this.header()
        Column() {
          Column({ space: 14 }) {
            Text(this.t('All done', '本轮练习完成'))
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
            AppButton({
              label: this.t('Back to list', '回到列表'),
              onTap: () => this.onExit()
            })
          }
          .width('100%')
          .padding(24)
          .backgroundColor(Palette.surface)
          .borderRadius(22)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ left: 20, right: 20 })
      } else if (this.unavailable) {
        this.unavailableView()
      } else {
        this.header()
        Scroll() {
          Column({ space: 16 }) {
            this.promptCard()
            if (this.mode === PHONICS_QUESTION_CHOICE) {
              this.choiceArea()
            } else {
              this.fillArea()
            }
          }
          .padding({ left: 20, right: 20, top: 10, bottom: 24 })
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
    .onAppear(() => {
      this.speakCurrent();
    })
  }
}
