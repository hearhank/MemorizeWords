import { AppStore } from '../data/AppStore';
import { PHONEMES, PhonemeInfo, canPlayPhoneme, containsPhoneme, displayIpaByAccent, displayPhoneme, exampleAccentFor,
  exampleMatchesUs, phonemeAccentTag, phonemeFontSize, phonemeSymbolFor, phonemeTip, phonemeTypeBgFor,
  phonemeTypeColorFor, spellingChips } from '../data/PhonemeData';
import { DictEntry, ItemKind, SessionCard, accentOf, accentTagOf, ipaAccentOf, ipaFor, normWord } from '../model/Models';
import { findEntry } from '../logic/Scheduler';
import { PHONEME_MAX_SCORE } from '../logic/PhonemePlan';
import { PHONEME_SOUND_TYPE } from '../logic/Score';
import { indexExampleWords, indexWordPool, isExampleWord } from '../logic/PhonemeIndex';
import { AudioFacade } from '../service/AudioFacade';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { cardTr, isChinese } from '../common/I18n';

// 干扰项取词典时的扫描上限：containsPhoneme 要拆音标串，不能全量扫
const DISTRACTOR_SCAN_LIMIT: number = 60;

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
  @StorageProp('stateRev') revision: number = 0;
  symbol: string = '';
  symbols: string[] = [];
  onBack: () => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  private total: number = 5;

  private t(en: string, zh: string): string {
    return cardTr(this.store, en, zh);
  }

  // 当前音标今天已经练了几次
  private practiceLabel(): string {
    const count = this.store.practiceCountOf(ItemKind.PHONEME, this.currentSymbol());
    return this.t(`Today ×${count}`, `今天 ${count} 次`);
  }
  // 已经出现过的选项单词，尽量让 5 道题不重复
  private usedWords: string[] = [];
  @State questionIndex: number = 0;
  @State results: number[] = [];
  @State options: string[] = [];
  @State correctWord: string = '';
  @State picked: number = -1;
  @State answered: boolean = false;
  @State finished: boolean = false;
  @State seed: number = 0;
  // 详情浮层：练习中用浮层展示，避免离开页面丢失答题进度
  @State showDetail: boolean = false;
  @StorageProp('audioBusy') audioBusy: boolean = false;

  private detailInfo(): PhonemeInfo | undefined {
    return PHONEMES.find((p: PhonemeInfo) => p.symbol === this.currentSymbol());
  }

  // 音标内容保持英文
  private detailType(): string {
    const info = this.detailInfo();
    return info ? info.type : '';
  }

  private detailColor(): string {
    return phonemeTypeColorFor(this.currentSymbol());
  }

  private detailBg(): string {
    return phonemeTypeBgFor(this.currentSymbol());
  }

  private detailDescription(): string {
    const info = this.detailInfo();
    return info ? info.description : '';
  }

  private exampleAccent(): string {
    return exampleAccentFor(this.currentSymbol(), this.store.settings().ipaAccent);
  }

  private detailSpellings(): string[] {
    return spellingChips(this.currentSymbol());
  }

  private detailTip(): string {
    return phonemeTip(this.currentSymbol(), isChinese(this.store));
  }

  aboutToAppear(): void {
    this.total = this.symbols.length > 0 ? Math.max(5, this.symbols.length) : 5;
    this.usedWords = [];
    AudioFacade.ensure();
    this.buildQuestion();
    this.speakQuestion();
  }

  private canListen(): boolean {
    return canPlayPhoneme(this.currentSymbol()) && !this.audioBusy;
  }

  // 详情卡里的喇叭放音标录音
  private canListenExample(): boolean {
    return canPlayPhoneme(this.currentSymbol()) && !this.audioBusy;
  }

  private speakExample(): void {
    if (canPlayPhoneme(this.currentSymbol())) {
      AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, this.currentSymbol());
    }
  }

  private isUsed(word: string): boolean {
    const key = normWord(word);
    for (const used of this.usedWords) {
      if (used === key) {
        return true;
      }
    }
    return false;
  }

  private sessionSymbols(): string[] {
    return this.symbols.length > 0 ? this.symbols : [this.symbol];
  }

  // 干扰项不再使用本轮练习的任何音标例词，避免消耗后续题目的正确词；
  // 美式还要按美式字段排除，否则 hot 这类英式 ɒ / 美式 ɑː 的词会混进 ɑː 题的干扰项
  private hasSessionPhoneme(entry: DictEntry): boolean {
    const us = this.store.settings().ipaAccent !== 'uk';
    for (const symbol of this.sessionSymbols()) {
      if (containsPhoneme(entry.ipa, symbol)) {
        return true;
      }
      if (us && exampleMatchesUs(entry.ipa, entry.ipaUs, symbol)) {
        return true;
      }
    }
    return false;
  }

  // 多音标模式下按题号轮换，单音标模式固定一个
  private currentSymbol(): string {
    if (this.symbols.length === 0) {
      return this.symbol;
    }
    return this.symbols[this.questionIndex % this.symbols.length];
  }

  // 音标题只显示设置口音的那一个符号
  private shownAccent(): string {
    return accentOf(this.store.settings().ipaAccent);
  }

  // 只播放音标录音；没有录音的音标不可播放
  private speakQuestion(): void {
    if (!canPlayPhoneme(this.currentSymbol())) {
      return;
    }
    AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, this.currentSymbol());
  }

  private examples(): SessionCard[] {
    const user = this.store.activeUser();
    if (!user) {
      return [];
    }
    return this.store.phonemeExamples(user.id, this.currentSymbol());
  }

  private acceptDistractor(entry: DictEntry, correct: string, allowUsed: boolean,
    distractors: string[]): boolean {
    if (this.hasSessionPhoneme(entry) || normWord(entry.word) === normWord(correct)) {
      return false;
    }
    if (!allowUsed && this.isUsed(entry.word)) {
      return false;
    }
    for (const added of distractors) {
      if (normWord(added) === normWord(entry.word)) {
        return false;
      }
    }
    return true;
  }

  private buildQuestion(): void {
    const examples = this.examples();
    if (examples.length === 0) {
      this.options = [];
      return;
    }
    // 优先使用没出现过的例词；例词不足时再允许重复
    const fresh: SessionCard[] = [];
    for (const card of examples) {
      if (!this.isUsed(card.word)) {
        fresh.push(card);
      }
    }
    const pool = fresh.length > 0 ? fresh : examples;
    const correct = pool[Math.floor(Math.random() * pool.length)].word;
    const distractors: string[] = [];
    const collect = (allowUsed: boolean, fromPool: boolean): void => {
      let scanned = 0;
      // 干扰项优先用索引词池（教材级简单词），凑不满再扫词典
      const pool: string[] = fromPool ? indexWordPool(this.store.state.dictionary) : [];
      const source: DictEntry[] = this.store.state.dictionary;
      while (distractors.length < 3 && scanned < DISTRACTOR_SCAN_LIMIT) {
        if (pool.length > 0) {
          const key = pool[Math.floor(Math.random() * pool.length)];
          const found = findEntry(this.store.state, key);
          if (found === undefined) {
            scanned += 1;
            continue;
          }
          scanned += 1;
          if (!this.acceptDistractor(found, correct, allowUsed, distractors)) {
            continue;
          }
          distractors.push(found.word);
          continue;
        }
        if (source.length === 0) {
          break;
        }
        const entry = source[Math.floor(Math.random() * source.length)];
        scanned += 1;
        if (!isExampleWord(entry.word)) {
          continue;
        }
        if (!this.acceptDistractor(entry, correct, allowUsed, distractors)) {
          continue;
        }
        distractors.push(entry.word);
      }
    };
    collect(false, true);
    if (distractors.length < 3) {
      collect(true, false);
    }
    const all: string[] = [correct];
    for (const word of distractors) {
      all.push(word);
    }
    // 记录本题展示过的单词，后续题目优先避开
    for (const word of all) {
      this.usedWords.push(normWord(word));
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
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    const correct = normWord(this.options[index]) === normWord(this.correctWord);
    this.picked = index;
    this.answered = true;
    this.results.push(correct ? 1 : 0);
    this.store.gradePhoneme(user.id, this.currentSymbol(), correct, PHONEME_SOUND_TYPE);
    if (this.symbols.length <= 1 &&
      this.store.phonemeScore(user.id, this.currentSymbol()) >= PHONEME_MAX_SCORE) {
      this.finished = true;
    }
    this.onChange();
  }

  private next(): void {
    // 放音没结束不许换题
    if (this.audioBusy) {
      return;
    }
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
    this.usedWords = [];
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

  // 例词音标附 UK / US 注脚：卡片快照里的 ipa 是构建时按设置口音取的
  private ipaWithTag(word: string, ipa: string): string {
    const entry = findEntry(this.store.state, word);
    if (entry === undefined) {
      return ipa;
    }
    const accent = ipaAccentOf(entry, this.exampleAccent());
    return `${ipa} ${accentTagOf(accent)}`;
  }

  // 选项单词的音标，按设置里的口音取英式或美式，并标出是哪一套
  private optionIpa(word: string): string {
    const entry = findEntry(this.store.state, word);
    if (entry === undefined) {
      return '';
    }
    const accent = this.store.settings().ipaAccent;
    const shown = ipaAccentOf(entry, accent);
    const ipa = displayIpaByAccent(ipaFor(entry, accent), shown);
    if (ipa.length === 0) {
      return '';
    }
    return `${ipa} ${accentTagOf(shown)}`;
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Text(this.t('Back', '返回'))
            .fontSize(14)
            .fontColor(Palette.primary)
            .onClick(() => this.onBack())
          Blank()
          Text(this.t('Sound practice', '音标练习'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
          Text(this.practiceLabel())
            .fontSize(10)
            .fontColor(Palette.primary)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(6)
            .margin({ left: 6 })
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

      if (this.showDetail) {
        this.detailSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  // 音标详情浮层：类型、常见拼写、例词、发音
  @Builder
  detailSheet() {
    Column() {
      Row() {
        Text(this.t('Sound Details', '音标详情'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(this.t('Close', '关闭'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => {
            this.showDetail = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 14, bottom: 4 })

      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 2 }) {
            // 只印设置口音对应的那个符号；该音在这套口音里不存在时不显示
            if (phonemeSymbolFor(this.currentSymbol(), this.shownAccent()).length > 0) {
              Text(displayPhoneme(phonemeSymbolFor(this.currentSymbol(), this.shownAccent())))
                .fontSize(phonemeFontSize(phonemeSymbolFor(this.currentSymbol(), this.shownAccent()), 64))
                .fontWeight(FontWeight.Bold)
                .fontColor(this.detailColor())
                .textAlign(TextAlign.Center)
                .width('100%')
            }
            if (phonemeAccentTag(this.currentSymbol()).length > 0) {
              Text(phonemeAccentTag(this.currentSymbol()))
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(Palette.sub)
                .textAlign(TextAlign.Center)
                .width('100%')
            }
          }
          .width('100%')

          Text(this.detailType())
            .fontSize(12)
            .fontColor(this.detailColor())
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(Palette.surface)
            .borderRadius(8)

          Text(this.detailDescription())
            .fontSize(14)
            .fontColor(Palette.sub)
            .textAlign(TextAlign.Center)
            .width('100%')

          if (this.detailTip().length > 0) {
            Column({ space: 6 }) {
              Text(this.t('How to make it', '发音技巧'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .width('100%')
              Text(this.detailTip())
                .fontSize(13)
                .fontColor(Palette.ink)
                .lineHeight(21)
                .width('100%')
                .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                .backgroundColor(Palette.surface)
                .borderRadius(10)
            }
            .width('100%')
          }

          if (this.detailSpellings().length > 0) {
            Column({ space: 6 }) {
              Text(this.t('Common spellings', '常见拼写'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .width('100%')
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.detailSpellings(), (spelling: string) => {
                  Text(spelling)
                    .fontSize(13)
                    .fontColor(this.detailColor())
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

          if (this.examples().length === 0) {
            Text(this.t('No example words yet', '还没有示例单词'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .width('100%')
          } else {
            ForEach(this.examples(), (card: SessionCard) => {
              Column({ space: 2 }) {
                Text(card.word)
                  .fontSize(15)
                  .fontColor(Palette.ink)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (card.ipa.length > 0) {
                  Text(this.ipaWithTag(card.word, card.ipa))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 12, right: 12, top: 10, bottom: 10 })
              .backgroundColor(Palette.bg)
              .borderRadius(10)
              .width('100%')
              .onClick(() => AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context,
                card.word, this.exampleAccent()))
            }, (card: SessionCard) => card.key)
          }

          Column() {
            SpeakerButton({
              canPlay: this.canListenExample(),
              source: AudioFacade.phonemePlaysFromFile(this.currentSymbol()) ? 'raw' : 'tts',
              playKey: AudioFacade.playKeyPhoneme(this.currentSymbol()),
              onTap: () => this.speakExample()
            })
          }
          .width('100%')
          .padding({ top: 4, bottom: 24 })
        }
        .padding({ left: 20, right: 20 })
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.detailBg())
  }

  @Builder
  questionView() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 8 }) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              if (phonemeSymbolFor(this.currentSymbol(), this.shownAccent()).length > 0) {
                Text(displayPhoneme(phonemeSymbolFor(this.currentSymbol(), this.shownAccent())))
                  .fontSize(phonemeFontSize(phonemeSymbolFor(this.currentSymbol(), this.shownAccent()), 48))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.detailColor())
                  .decoration({
                    type: this.answered ? TextDecorationType.Underline : TextDecorationType.None,
                    color: this.detailColor()
                  })
                  .onClick(() => {
                    if (this.answered) {
                      this.showDetail = true;
                    }
                  })
              }
              if (phonemeAccentTag(this.currentSymbol()).length > 0) {
                Text(phonemeAccentTag(this.currentSymbol()))
                  .fontSize(10)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Palette.sub)
              }
            }
            SpeakerButton({
              canPlay: this.canListen(),
              source: AudioFacade.phonemePlaysFromFile(this.currentSymbol()) ? 'raw' : 'tts',
              playKey: AudioFacade.playKeyPhoneme(this.currentSymbol()),
              onTap: () => this.speakQuestion()
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          Text(this.t('Which word has this sound?', '哪个单词包含这个音？'))
            .fontSize(15)
            .fontColor(Palette.sub)
          // 入口提示常驻占位，只切可见性：否则作答后卡片变高、下方选项会下跑
          Text(this.t('Tap the sound for its examples', '点击音标查看例词'))
            .fontSize(11)
            .fontColor(Palette.sub)
            .maxLines(1)
            .visibility(this.answered ? Visibility.Visible : Visibility.Hidden)
        }
        .width('100%')
        .padding(22)
        .backgroundColor(Palette.surface)
        .borderRadius(22)

        if (this.options.length === 0) {
          Text(this.t('No example words are available for this sound yet.', '这个音标暂时还没有示例单词。'))
            .fontSize(14)
            .fontColor(Palette.sub)
            .width('100%')
        } else {
          Column({ space: 10 }) {
            ForEach(this.options, (option: string, index: number) => {
              Column({ space: 3 }) {
                Text(option)
                  .fontSize(18)
                  .fontColor(this.optionColor(index))
                  .textAlign(TextAlign.Center)
                  .width('100%')
                // 音标始终占位，答题前后只切换可见性，行高和位置保持不变
                Text(this.optionIpa(option))
                  .fontSize(12)
                  .fontColor(this.optionColor(index))
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .height(16)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .visibility(this.answered ? Visibility.Visible : Visibility.Hidden)
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .backgroundColor(this.optionBg(index))
              .borderRadius(14)
              .onClick(() => this.answer(index))
            }, (option: string, index: number) => `${this.seed}_${index}_${option}`)
          }
          .width('100%')

          // 按钮始终占位，答题前后只切换可见性，避免内容高度变化；
          // 答对后会自动读一遍，未播完时不置灰，否则会抢在朗读前跳题
          AppButton({
            label: this.t('Next', '下一步'),
            isEnabled: !this.audioBusy,
            onTap: () => this.next()
          })
            .visibility(this.answered ? Visibility.Visible : Visibility.Hidden)
        }
      }
      .padding({ left: 20, right: 20, top: 8, bottom: 24 })
      .width('100%')
    }
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  summaryView() {
    Column() {
      Column({ space: 14 }) {
        Text(this.t('Sound practice complete', '音标练习完成'))
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
          .textAlign(TextAlign.Center)
          .width('100%')
        Text(this.t(`${this.score()} correct out of ${this.results.length}`,
          `${this.results.length} 题中答对 ${this.score()} 题`))
          .fontSize(15)
          .fontColor(Palette.sub)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')

      Column({ space: 12 }) {
        AppButton({ label: this.t('Practice again', '再练一次'), onTap: () => this.restart() })
        AppButton({
          label: this.t('Back to sound card', '返回音标卡片'),
          bg: Palette.primarySoft,
          fg: Palette.primary,
          onTap: () => this.onBack()
        })
      }
      .width('100%')
      .margin({ top: 32 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 24, right: 24 })
  }
}
