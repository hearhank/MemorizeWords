import { AppStore } from '../data/AppStore';
import { AudioFacade } from '../service/AudioFacade';

import { IpaSegment, canPlayPhoneme, displayIpaByAccent, displayPhoneme, ipaSegments, phonemeAccentTag, phonemeColorFor,
  phonemeFontSize, phonemeSymbolFor, phonemeTypeBgFor, phonemeTypeColorFor } from '../data/PhonemeData';
import { ItemKind, accentOf, accentTagOf, ipaAccentOf, ipaFor, ipaReadings, meaningMissing, normWord,
  nearingProgressOfUser, todayKey } from '../model/Models';
import { findEntry, restoreFillTiles } from '../logic/Scheduler';
import { DayTypeVolume, graduatedOf, graduationScoreOf, itemStateOf,
  quizTypeLabelEn, quizTypeLabelZh, studyWordKindsOf, UNAVAILABLE_TYPE } from '../logic/Score';
import { PHONEME_MAX_SCORE, phonemeStateOf } from '../logic/PhonemePlan';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { cardTr } from '../common/I18n';
import { ShadowCardView } from './ShadowCardView';
import { ScoreRing } from './ScoreRing';
import { firstMeaning, splitMeanings } from '../logic/MeaningList';
import { MeaningDialog } from './MeaningDialog';
import { WordKindTag } from './WordKindTag';

// 填词与拼写两种作答区共用同一个按钮；这两个值只当标识用，不含任何状态。
// 把它们当参数传是安全的；把「能不能点」也当参数传就不安全了（见 answerButton 注释）。
const ANSWER_FILL: string = 'fill';
const ANSWER_SPELLING: string = 'spelling';
// 毕业弹窗：停留 3 秒自动收起，图案每次从这组彩色 emoji 里随机取一个
const GRAD_HINT_MS: number = 3000;
// 顶部彩带与圆环同高，圆环正好压在彩带左端
const GRAD_RING_SIZE: number = 42;
const GRAD_EMBLEMS: string[] = ['🎉', '😄', '👍', '👏', '🎁', '🍎', '🚗', '✈️', '🚀'];

@Component
export struct PracticeView {
  store: AppStore = AppStore.get();
  // 答题会改写当日练次等状态：订阅版本号，避免界面停在旧值
  @StorageProp('stateRev') revision: number = 0;
  // 卡片示例：只影响结果页文案，不参与判分与落库
  demo: boolean = false;
  @State typed: string = '';
  @State qDone: boolean = false;
  @State qEmpty: boolean = false;
  @State qKind: string = 'word';
  @State qType: string = '';
  // 本轮所有已启用题型都凑不出素材时给的说明卡：不计分、不计练习次数
  @State qUnavailable: boolean = false;
  @State unavailableMeaning: string = '';
  @State qScored: number = 0;
  // 右上角毕业分圆环的数值（-1 = 不显示）：落成状态，答题扣分/加分后靠它立即刷新
  @State qRingScore: number = -1;
  @State qPrompt: string = '';
  @State qHint: string = '';
  @State qKey: string = '';
  // 同一口音有多个读音时的展示序号，点注脚切换
  @State hintReading: number = 0;
  @State todayCount: number = 0;
  @State qOptions: string[] = [];
  @State qAnswered: boolean = false;
  @State qCorrectIndex: number = -1;
  // 用户的选择与拼写输入，用于结果层展示错选项
  @State qPicked: number = -1;
  @State qTyped: string = '';
  @State qMasked: string = '';
  // 填空项与固定字符对应的音标，用于作答后上色
  @State qOptionSymbols: string[] = [];
  @State qMaskSymbols: string[] = [];
  // 看音标题干的音标符号：按发音类型着色，并能播放录音
  @State qPhoneme: string = '';
  // 跟读题被显式跳过：不写分数与练次
  @State qShadowSkipped: boolean = false;
  @State fillChars: string[] = [];
  @State fillCharSlot: number[] = [];
  // 与 fillChars 等长：固定字符的音标，'#' 表示不发音
  @State fillCharSymbol: string[] = [];
  @State fillSlots: string[] = [];
  @State fillSlotTile: number[] = [];
  @State fillUsed: boolean[] = [];
  @State qIndex: number = 1;
  @State qTotal: number = 0;
  @State qFirstTry: number = 0;
  @State qReviewed: number = 0;
  @State qNeedsReview: string[] = [];
  // 小结点「本轮题型统计」：从会话题目算出来落成状态，store 不是可观测对象
  @State qVolumes: DayTypeVolume[] = [];
  @State reviewing: boolean = false;
  @State quick: boolean = false;
  @State showResult: boolean = false;
  @State resultCorrect: boolean = false;
  // 回答瞬间的题目快照：错题会被重新插回队列，弹层不能读 sync 后的字段
  @State ansKind: string = 'word';
  @State ansType: string = '';
  @State ansKey: string = '';
  @State ansOptions: string[] = [];
  @State ansCorrectIndex: number = -1;
  @State ansPicked: number = -1;
  @State ansTyped: string = '';
  // 作答时的音标快照：题号推进后 qKey/qPhoneme 会变，跳卡片不能读活值
  @State ansPhoneme: string = '';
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
  private meaningDialog: CustomDialogController | null = null;
  // 左滑露出 more 的选项下标；-1 表示全部收起
  @State openOption: number = -1;
  // 毕业达标动画：答完这题分数刚好满 100 时弹一次，3 秒后自动收起，点空白处也能立刻关
  @State gradShown: boolean = false;
  @State gradWord: string = '';
  @State gradConsolidated: boolean = false;
  @State gradEmblem: string = '';
  private gradTimer: number = -1;

  private t(en: string, zh: string): string {
    return cardTr(this.store, en, zh);
  }

  // 释义默认只显示第一条；有多条时右下角出现 more
  private meaningItems(text: string): string[] {
    return splitMeanings(text);
  }

  private firstMeaningOf(text: string): string {
    return firstMeaning(text);
  }

  private hasMoreMeaning(text: string): boolean {
    return this.meaningItems(text).length > 1;
  }

  // 选项是否为释义：听音选义与看形选义的选项都是释义，需要单条显示 + more
  private meaningOptionType(): boolean {
    return this.qType === 'audio' || this.qType === 'form';
  }

  // 释义选项只显示第一条；还有其它释义时右侧出现左滑箭头，提示可左滑看更多
  private optionMainText(option: string): string {
    if (!this.meaningOptionType()) {
      return option;
    }
    return this.firstMeaningOf(option);
  }

  // 弹窗标题用词条原形；找不到时退回 key 本身
  private wordForDialog(key: string): string {
    const entry = findEntry(this.store.state, normWord(key));
    return entry !== undefined ? entry.word : key;
  }

  private openMeaningDialog(word: string, text: string): void {
    const items = this.meaningItems(text);
    if (items.length === 0) {
      return;
    }
    this.meaningDialog = new CustomDialogController({
      builder: MeaningDialog({
        word: word,
        items: items,
        tr: (en: string, zh: string) => this.t(en, zh)
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.meaningDialog.open();
  }

  // 答题后 sync() 会刷新：不依赖 stateRev 的异步通知，避免界面停在旧值
  private refreshTodayCount(): void {
    if (this.qKey.length === 0) {
      this.todayCount = 0;
      return;
    }
    const kind = this.qKind === 'phoneme' ? ItemKind.PHONEME : ItemKind.WORD;
    this.todayCount = this.store.practiceCountOf(kind, this.qKey);
  }

  private practiceLabel(): string {
    return this.t(`Today ×${this.todayCount}`, `今天 ${this.todayCount} 次`);
  }

  private roundText(): string {
    const user = this.store.activeUser();
    if (!user) {
      return '';
    }
    const rounds = this.store.todayStudyRounds(user.id);
    const max = this.store.settingsFor(user.id).maxSessionsPerDay;
    return this.t(`Today is done · Round ${rounds}/${max}`,
      `任务已完成 · 第 ${rounds}/${max} 轮`);
  }

  // 当前题的来源标识：巩固 / 音标掌握度；普通练习返回空串。
  // 单词的新 / 复 / 抽 / 补类型由 WordKindTag（studyWordKindOf）统一显示，这里不再重复。
  private roundBadge(): string {
    const quiz = this.store.quiz;
    if (!quiz) {
      return '';
    }
    if (quiz.roundKind === 'consolidation') {
      return this.t('Review pack', '巩固');
    }
    if (quiz.reviewing) {
      return '';
    }
    if (this.qKind === 'phoneme') {
      const user = this.store.activeUser();
      return user ? this.masteryBadge(user.id) : '';
    }
    return '';
  }

  // 练习卡的词类型标签（新/复/抽/补）；音标题或没有词时不显示。
  // 抽查词当天练过不止一次时返回「抽 + 复」两个：短时巩固里再练到已毕业的词也能看出是复习
  private wordKinds(): string[] {
    if (this.qKind !== 'word' || this.qKey.length === 0) {
      return [];
    }
    const user = this.store.activeUser();
    if (!user) {
      return [];
    }
    return studyWordKindsOf(this.store.state, user.id, this.qKey, todayKey(), this.todayCount);
  }

  // 音标还差多少掌握：score 0–5，差 20% × (5 − score)
  private masteryBadge(userId: string): string {
    const state = phonemeStateOf(this.store.state, userId, this.qKey);
    const score = state ? state.score : 0;
    const left = Math.max(0, Math.round((1 - score / PHONEME_MAX_SCORE) * 100));
    return this.t(`${left}% to go`, `还差 ${left}%`);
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
    return this.t(`${value} words graduated!`, `已毕业 ${value} 个单词！`);
  }

  // 答完一题后把「分数刚满 100」的提示弹出来：学习轮与短时巩固共用同一条计分路径
  private announceGraduations(): void {
    const hits = this.store.takeGraduationHits();
    if (hits.length === 0) {
      return;
    }
    // 一次作答只改一个词的分数；万一积压多条，展示最后一条即可
    const hit = hits[hits.length - 1];
    this.gradWord = hit.word;
    this.gradConsolidated = hit.consolidated;
    this.gradEmblem = GRAD_EMBLEMS[Math.floor(Math.random() * GRAD_EMBLEMS.length)];
    this.gradShown = true;
    if (this.gradTimer >= 0) {
      clearTimeout(this.gradTimer);
    }
    this.gradTimer = setTimeout(() => {
      this.dismissGraduationHint();
    }, GRAD_HINT_MS);
  }

  // 收起毕业提示：自动到时与点空白处共用
  private dismissGraduationHint(): void {
    this.gradShown = false;
    if (this.gradTimer >= 0) {
      clearTimeout(this.gradTimer);
      this.gradTimer = -1;
    }
  }

  // 弹窗里的音标：与学习卡同一口径（当前口音 + 该音标实际属于哪一套）
  private gradWordIpa(): string {
    const entry = findEntry(this.store.state, normWord(this.gradWord));
    if (entry === undefined) {
      return '';
    }
    const accent = this.store.settings().ipaAccent;
    return displayIpaByAccent(ipaFor(entry, accent), ipaAccentOf(entry, accent));
  }

  // 音标题只显示设置口音的那一个符号
  private shownAccent(): string {
    return accentOf(this.store.settings().ipaAccent);
  }

  aboutToDisappear(): void {
    if (this.gradTimer >= 0) {
      clearTimeout(this.gradTimer);
      this.gradTimer = -1;
    }
  }

  aboutToAppear(): void {
    AudioFacade.ensure();
    this.sync();
    this.speakPrompt();
  }

  private sync(): void {
    // 换题或作答后收起所有左滑选项
    this.openOption = -1;
    const quiz = this.store.quiz;
    if (!quiz) {
      this.qDone = true;
      this.qEmpty = true;
      this.reviewing = false;
      this.todayCount = 0;
      this.qVolumes = [];
      this.qRingScore = -1;
      return;
    }
    this.qTotal = quiz.items.length;
    this.quick = quiz.noRound;
    this.qIndex = Math.min(quiz.index + 1, this.qTotal);
    this.qFirstTry = this.store.quizFirstTryCorrect();
    this.qScored = this.store.quizScoredTotal();
    this.qVolumes = this.store.quizTypeVolumes();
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
      this.hintReading = 0;
      this.refreshTodayCount();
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
      this.qRingScore = this.computeRingScore();
      return;
    }
    this.reviewing = false;
    this.lastReviewing = false;
    if (quiz.index >= quiz.items.length) {
      // 到达小结即视为本轮完成，兜底避免个别路径漏记轮次
      this.store.ensureRoundCompleted();
      this.announceMilestones();
      this.qDone = true;
      this.qEmpty = false;
      this.qRingScore = -1;
      return;
    }
    this.qDone = false;
    this.qEmpty = false;
    const question = quiz.items[quiz.index].question;
    this.qKind = question.kind === ItemKind.PHONEME ? 'phoneme' : 'word';
    this.qType = question.type;
    this.qUnavailable = question.type === UNAVAILABLE_TYPE;
    if (this.qUnavailable) {
      const card = this.store.cardFor(ItemKind.WORD, question.key);
      this.unavailableMeaning = card ? card.meaning : '';
    }
    this.qPrompt = question.prompt;
    this.qHint = question.hint;
    this.qKey = question.key;
    this.hintReading = 0;
    this.refreshTodayCount();
    this.qOptions = question.options;
    this.qAnswered = quiz.answered;
    this.qCorrectIndex = question.correctIndex;
    this.qPicked = quiz.picked;
    this.qTyped = quiz.typed;
    this.qMasked = question.maskedWord !== undefined ? question.maskedWord : '';
    this.qOptionSymbols = question.optionSymbols !== undefined ? question.optionSymbols : [];
    this.qMaskSymbols = question.maskSymbols !== undefined ? question.maskSymbols : [];
    this.qPhoneme = question.phoneme !== undefined ? question.phoneme : '';
    this.qShadowSkipped = quiz.items[quiz.index].skipped === true;
    this.syncFill();
    this.restoreAnsweredState(quiz.answered, quiz.picked, quiz.typed);
    this.qRingScore = this.computeRingScore();
  }

  // 从卡片返回时本组件会重建：把作答快照、输入文字、已填字母按 store 恢复，
  // 否则选项颜色虽然还在，揭示行与拼写结果却会变空
  private restoreAnsweredState(answered: boolean, picked: number, typed: string): void {
    if (!answered) {
      return;
    }
    if (this.ansKey.length === 0) {
      this.snapshotAnswer(picked, typed);
    }
    if (this.typed.length === 0) {
      this.typed = typed;
    }
    if (this.fillSlots.length > 0 && !this.hasFilledSlot()) {
      this.restoreFillAnswer(typed);
    }
  }

  private hasFilledSlot(): boolean {
    for (const tile of this.fillSlotTile) {
      if (tile >= 0) {
        return true;
      }
    }
    return false;
  }

  // 按已提交的答案把字母块重新摆回空位；池子里凑不齐就保持空白，不造假
  private restoreFillAnswer(answer: string): void {
    const tiles = restoreFillTiles(this.qMasked, this.qOptions, answer);
    if (tiles === null || tiles.length !== this.fillSlots.length) {
      return;
    }
    const used: boolean[] = [];
    for (let i = 0; i < this.qOptions.length; i++) {
      used.push(false);
    }
    const texts: string[] = [];
    for (const tile of tiles) {
      used[tile] = true;
      texts.push(this.qOptions[tile]);
    }
    this.fillSlots = texts;
    this.fillSlotTile = tiles;
    this.fillUsed = used;
  }

  // 题目变化（含错题重试时选项重洗）才重建填空状态，作答过程不重置
  private syncFill(): void {
    const fillType = this.qType === 'spelling' || this.qType === 'listen-spell';
    if (!fillType || this.qMasked.length === 0) {
      if (this.fillSig.length > 0) {
        this.fillSig = '';
        this.fillChars = [];
        this.fillCharSlot = [];
        this.fillCharSymbol = [];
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
    const charSymbol: string[] = [];
    const slots: string[] = [];
    const slotTiles: number[] = [];
    for (let i = 0; i < this.qMasked.length; i++) {
      const ch = this.qMasked.charAt(i);
      chars.push(ch);
      charSymbol.push(i < this.qMaskSymbols.length ? this.qMaskSymbols[i] : '');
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
    this.fillCharSymbol = charSymbol;
    this.fillSlots = slots;
    this.fillSlotTile = slotTiles;
    this.fillUsed = used;
  }

  // 固定字母：不发音的始终灰色加删除线，看得到的音标在作答后上色
  private fixedCharColor(index: number): string {
    const symbol = index >= 0 && index < this.fillCharSymbol.length ? this.fillCharSymbol[index] : '';
    if (symbol === '#') {
      return Palette.sub;
    }
    return this.qAnswered && symbol.length > 0 ? phonemeTypeColorFor(symbol) : Palette.ink;
  }

  private fixedCharSilent(index: number): boolean {
    return index >= 0 && index < this.fillCharSymbol.length && this.fillCharSymbol[index] === '#';
  }

  // 槽内字母按所选选项对应的音标着色；对错仍由底色区分
  private slotTextColor(index: number): string {
    if (!this.qAnswered) {
      return Palette.ink;
    }
    const slot = this.fillCharSlot[index];
    if (slot < 0 || slot >= this.fillSlotTile.length) {
      return Palette.ink;
    }
    const tile = this.fillSlotTile[slot];
    if (tile < 0 || tile >= this.qOptionSymbols.length) {
      return Palette.ink;
    }
    const symbol = this.qOptionSymbols[tile];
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
    // 音标题的 key 就是音标；单词的 sound 题把被问的音标记下来
    this.ansPhoneme = this.qKind === 'phoneme' ? this.qKey : this.qPhoneme;
  }

  private checkFill(): void {
    if (this.qAnswered || this.reviewing || this.inputLocked()) {
      return;
    }
    // 未填入任何字母时不判错
    if (this.assembledWord().trim().length === 0) {
      return;
    }
    this.lockInput();
    this.snapshotAnswer(-1, this.assembledWord());
    this.refreshRingAfterAnswer(this.store.answerSpelling(this.assembledWord()));
    this.sync();
    this.onChange();
    this.showAnswerLayer();
    this.announceGraduations();
  }

  private shadowScore(): number {
    if (this.demo) {
      return 0;
    }
    const user = this.store.activeUser();
    if (!user) {
      return 0;
    }
    if (this.qKind === 'phoneme') {
      const state = phonemeStateOf(this.store.state, user.id, this.qKey);
      return state ? state.score : 0;
    }
    const graduated = graduatedOf(this.store.state, user.id, this.qKey);
    if (graduated !== undefined && graduated.graduated === 1) {
      return graduationScoreOf(graduated);
    }
    const row = itemStateOf(this.store.state, user.id, this.qKey);
    return row === undefined ? 0 : graduationScoreOf(row);
  }

  // 练习卡的毕业分圆环：单词题、且分数达到「即将毕业」阈值时才显示，-1 表示不显示。
  // 计算结果落进 qRingScore：答题后靠 @State 变化重绘，不依赖父组件是否重建。
  private computeRingScore(): number {
    if (this.qKind !== 'word' || this.qUnavailable || this.qDone || this.qEmpty) {
      return -1;
    }
    const score = this.shadowScore();
    // 「即将毕业」阈值按用户存：用户没设置过就回退设备级默认
    return score >= nearingProgressOfUser(this.store.state, this.store.state.activeUserId) ? score : -1;
  }

  // 答题落库是异步的：promise 结束后再刷一次圆环，避免右上角停在答题前的数字
  private refreshRingAfterAnswer(pending: Promise<void>): void {
    pending.then(() => {
      this.qRingScore = this.computeRingScore();
      this.qScored = this.store.quizScoredTotal();
      this.onChange();
    }).catch((): void => {});
  }

  private rateShadow(grade: string): void {
    this.store.answerShadow(grade).then(() => {
      this.sync();
      this.onChange();
      this.announceGraduations();
    });
  }

  // 自动评分只是预览：点「下一个」时才把档位落库，再推进（跳过走空档位）
  private advanceShadow(grade: string): void {
    if (grade.length === 0 || this.qAnswered) {
      this.next(true);
      return;
    }
    this.store.answerShadow(grade).then(() => {
      this.sync();
      this.onChange();
      this.announceGraduations();
      this.next(true);
    });
  }

  private skipShadowQuestion(): void {
    this.store.skipShadow().then(() => {
      this.sync();
      this.onChange();
    });
  }

  private isShadowQuestion(): boolean {
    return this.qType === 'shadow' || this.qType === 'sound-shadow';
  }

  @Builder
  shadowQuestion() {
    Column({ space: 10 }) {
      ShadowCardView({
        kind: this.qKind === 'phoneme' ? ItemKind.PHONEME : ItemKind.WORD,
        itemKey: this.qKey,
        scored: true,
        points: this.store.quizPointsFor(this.qType),
        currentScore: this.shadowScore(),
        resetKey: `${this.qType}|${this.qKey}|${this.qIndex}`,
        showNext: this.qAnswered,
        canNext: !this.audioBusy,
        nextLabel: this.t('Next', '下一个'),
        onAdvance: (grade: string) => this.advanceShadow(grade),
        onRated: (grade: string) => this.rateShadow(grade),
        onSkip: () => this.skipShadowQuestion()
      })
      // 常驻占位：跳过提示出现时不能把卡片底部那一格顶下去
      Text(this.t('Skipped. Nothing was scored for this card.', '已跳过，本卡不计分。'))
        .fontSize(12)
        .fontColor(Palette.sub)
        .width('100%')
        .height(18)
        .maxLines(1)
        .visibility(this.qShadowSkipped ? Visibility.Visible : Visibility.Hidden)
    }
    .width('100%')
  }

  // 单词题读单词；音标题播音标录音
  // 这个单词会用哪种音源：local 本机录音 / raw 随包录音 / tts
  private wordSource(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.store.settings().ipaAccent);
  }

  // 题干音源与 speakPrompt 的分流保持一致，否则按钮标签会和实际音源对不上
  private promptSource(): string {
    if (this.qKind === 'phoneme') {
      return AudioFacade.phonemePlaysFromFile(this.qKey) ? 'raw' : 'tts';
    }
    if (this.qType === 'sound') {
      return AudioFacade.phonemePlaysFromFile(this.qPhoneme) ? 'raw' : 'tts';
    }
    if (this.qType === 'audio' || this.qType === 'listen-spell' || this.qType === 'listen-word') {
      return this.wordSource(this.qPrompt);
    }
    return 'tts';
  }

  private speakPrompt(): void {
    if (this.qDone || this.reviewing) {
      return;
    }
    // 跟读卡自己控制原音播放，避免进题时播两遍
    if (this.qType === 'shadow' || this.qType === 'sound-shadow') {
      return;
    }
    if (this.qKind === 'phoneme') {
      if (canPlayPhoneme(this.qKey)) {
        AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, this.qKey);
      }
      return;
    }
    if (this.qType === 'sound') {
      this.playPromptPhoneme();
      return;
    }
    if (this.qType === 'audio' || this.qType === 'listen-spell' || this.qType === 'listen-word') {
      AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, this.qPrompt,
        this.store.settings().ipaAccent);
    }
  }

  private playPromptPhoneme(): void {
    if (this.qPhoneme.length === 0 || !canPlayPhoneme(this.qPhoneme)) {
      return;
    }
    AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, this.qPhoneme);
  }

  // 回顾层的音标也跟当前口音走；音标题没有词典条目，回退当时的快照
  private reviewIpaText(): string {
    const accent = this.store.settings().ipaAccent;
    const entry = findEntry(this.store.state, normWord(this.reviewKey));
    const raw = entry !== undefined ? ipaFor(entry, accent) : this.reviewIpa;
    const shown = entry !== undefined ? ipaAccentOf(entry, accent) : accent;
    return displayIpaByAccent(raw, shown);
  }

  private hintReadings(): string[] {
    const entry = findEntry(this.store.state, normWord(this.qKey));
    if (entry !== undefined) {
      return ipaReadings(entry, this.store.settings().ipaAccent);
    }
    return this.qHint.length > 0 ? [this.qHint] : [];
  }

  // 题干里的音标提示跟当前口音走：题目是早先生成的，切口音后 hint 会停在旧写法
  private displayHint(): string {
    if (!this.qHint.startsWith('/')) {
      return this.qHint;
    }
    const shown = this.accentShownFor(this.qKey);
    const list = this.hintReadings();
    if (list.length === 0) {
      return displayIpaByAccent(this.qHint, shown);
    }
    return displayIpaByAccent(list[Math.min(this.hintReading, list.length - 1)], shown);
  }

  private cycleHintReading(): void {
    const total = this.hintReadings().length;
    if (total > 1) {
      this.hintReading = (this.hintReading + 1) % total;
    }
  }

  // 三种听音题共用一块题干布局：audio 听音选义、listen-spell 听音拼词、listen-word 听音选词
  private isListenQuestion(): boolean {
    return this.qType === 'audio' || this.qType === 'listen-spell' || this.qType === 'listen-word';
  }

  // 听音题作答后展示的词条音标：按当前显示口音取第 hintReading 条读音
  private promptIpaText(): string {
    const readings = this.hintReadings();
    if (readings.length === 0) {
      return '';
    }
    return displayIpaByAccent(readings[Math.min(this.hintReading, readings.length - 1)],
      this.accentShownFor(this.qKey));
  }

  // 口音注脚与读音序号，点击切换下一个读音
  @Builder
  hintAccentTag() {
    Row({ space: 2 }) {
      Text(this.accentLabelFor(this.qKey))
        .fontSize(10)
        .fontColor(Palette.sub)
      if (this.hintReadings().length > 1) {
        Text(`${this.hintReading + 1}/${this.hintReadings().length}`)
          .fontSize(10)
          .fontColor(Palette.primary)
      }
    }
    .padding({ left: 4, right: 4 })
    .onClick(() => this.cycleHintReading())
  }

  // 音标注脚：实际显示的是哪一套。查不到词条（回退到题目快照）时不给注脚
  private accentLabelFor(word: string): string {
    const entry = findEntry(this.store.state, normWord(word));
    if (entry === undefined) {
      return '';
    }
    return accentTagOf(ipaAccentOf(entry, this.store.settings().ipaAccent));
  }

  // 该词条实际显示的是哪一套音标：与 accentLabelFor 同一来源，供音标块选字形
  private accentShownFor(word: string): string {
    const entry = findEntry(this.store.state, normWord(word));
    if (entry === undefined) {
      return this.store.settings().ipaAccent;
    }
    return ipaAccentOf(entry, this.store.settings().ipaAccent);
  }

  private accentUsFor(word: string): boolean {
    return this.accentShownFor(word) !== 'uk';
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
        AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, this.reviewKey);
      }
      return;
    }
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, this.reviewWord,
      this.store.settings().ipaAccent);
  }

  // 防止一次点击在卡片切换瞬间穿透到下一题
  private inputLockUntil: number = 0;
  private lastSpeakAt: number = 0;

  private lockInput(): void {
    this.inputLockUntil = Date.now() + 400;
  }

  private inputLocked(): boolean {
    return Date.now() < this.inputLockUntil;
  }

  // 题干整块与内部喇叭都指向这里：父容器点击与按钮点击可能同帧双触发，
  // audioBusy 是 @StorageProp，同帧读到的还是旧值，挡不住，所以另加时间窗去重
  private tapSpeak(): void {
    if (this.audioBusy || Date.now() - this.lastSpeakAt < 350) {
      return;
    }
    this.lastSpeakAt = Date.now();
    this.speakPrompt();
  }

  private answer(index: number): void {
    if (this.qAnswered || this.reviewing || this.inputLocked()) {
      return;
    }
    this.lockInput();
    this.snapshotAnswer(index, '');
    this.refreshRingAfterAnswer(this.store.answerChoice(index));
    this.sync();
    this.onChange();
    this.showAnswerLayer();
    this.announceGraduations();
  }

  // 答题后只在原位给出反馈，并自动读一遍正确单词
  private showAnswerLayer(): void {
    if (!this.qAnswered) {
      return;
    }
    this.speakCorrectWord();
  }

  private speakCorrectWord(): void {
    const word = this.resultInfo();
    if (word.trim().length > 0) {
      AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, word,
        this.store.settings().ipaAccent);
    }
  }

  private answerWasCorrect(): boolean {
    if (this.ansType === 'spelling' || this.ansType === 'listen-spell') {
      return normWord(this.ansTyped) === normWord(this.ansKey);
    }
    return this.ansPicked >= 0 && this.ansPicked === this.ansCorrectIndex;
  }

  private checkSpelling(): void {
    if (this.qAnswered || this.reviewing || this.inputLocked()) {
      return;
    }
    // 未输入内容时不判错
    if (this.typed.trim().length === 0) {
      return;
    }
    this.lockInput();
    this.snapshotAnswer(-1, this.typed);
    this.refreshRingAfterAnswer(this.store.answerSpelling(this.typed));
    this.sync();
    this.onChange();
    this.showAnswerLayer();
    this.announceGraduations();
  }

  private next(speak: boolean = true): void {
    // 朗读中或刚切过卡片时忽略输入
    if (this.audioBusy || this.inputLocked()) {
      return;
    }
    this.lockInput();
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
    // 朗读中或刚切过卡片时忽略输入
    if (this.audioBusy || this.inputLocked()) {
      return;
    }
    this.lockInput();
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
    // 朗读中或刚切过卡片时不关闭结果层、不进入下一题
    if (this.audioBusy || this.inputLocked()) {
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
        } else if (this.qUnavailable) {
          this.unavailableView()
        } else {
          this.quizView()
        }
      }
      .width('100%')
      .height('100%')

      if (this.showResult) {
        this.resultOverlay()
      }
      if (this.gradShown) {
        this.graduationHint()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  // 说明卡：这个词本轮一个题都出不了，不静默跳过，告诉用户原因
  @Builder
  unavailableView() {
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
          Column({ space: 10 }) {
            Text(this.t('Skipped this round', '本轮出不了题'))
              .fontSize(11)
              .fontColor(Palette.warning)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .backgroundColor(Palette.warningSoft)
              .borderRadius(6)
            Text(this.qPrompt)
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
              .textAlign(TextAlign.Center)
              .width('100%')
            if (this.qHint.length > 0) {
              Row({ space: 4 }) {
                Text(this.qHint)
                  .fontSize(16)
                  .fontColor(Palette.sub)
                Text(this.accentLabelFor(this.qKey))
                  .fontSize(10)
                  .fontColor(Palette.sub)
              }
              .justifyContent(FlexAlign.Center)
              .width('100%')
            }
            if (this.unavailableMeaning.length > 0) {
              Text(this.firstMeaningOf(this.unavailableMeaning))
                .fontSize(15)
                .fontColor(Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
              if (this.hasMoreMeaning(this.unavailableMeaning)) {
                Text(this.t('more...', '更多...'))
                  .fontSize(12)
                  .fontColor(Palette.primary)
                  .width('100%')
                  .textAlign(TextAlign.End)
                  .onClick(() => this.openMeaningDialog(this.wordForDialog(this.qKey), this.unavailableMeaning))
              }
            }
            Text(this.t('None of your enabled question types have enough material for this word, so it is skipped this round.',
              '你启用的题型都凑不出这个词的素材，这一轮跳过它。'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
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
        label: this.t('Continue', '继续'),
        onTap: () => this.next(false)
      })
        .margin({ left: 20, right: 20, bottom: 20 })
    }
    .width('100%')
    .height('100%')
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
        // 本轮没做完就关闭：交给页面统一确认，别把这一轮直接丢掉
        Text(this.t('  Close', '  关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.onExit())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 4 })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 12 }) {
            Row({ space: 6 }) {
              if (this.roundBadge().length > 0) {
                Text(this.roundBadge())
                  .fontSize(10)
                  .fontColor(Palette.primary)
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(6)
              }
              Text(this.practiceLabel())
                .fontSize(10)
                .fontColor(Palette.primary)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(6)
              if (this.wordKinds().length > 0) {
                WordKindTag({ kinds: this.wordKinds(), zh: this.store.settings().uiLanguage === 'zh' })
              }
              // 分数过了「即将毕业」阈值：右上角挂圆环，答对加分后立刻往前跳
              if (this.qRingScore >= 0) {
                Blank()
                ScoreRing({ score: this.qRingScore })
              }
            }
            .width('100%')

            Row() {
              Text(this.promptTitle())
                .fontSize(12)
                .fontColor(Palette.sub)
              Blank()
              // 听音题作答后单词才露出来，把「点单词看卡片」的提示挪到题型这一行
              if (this.qAnswered && this.isListenQuestion()) {
                Text(this.t('Tap the word for its card', '点击单词查看卡片'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .maxLines(1)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            // 跟读卡的卡片单独渲染在这层下方：塞进来会被多套一层内边距，
            // 两侧按钮就会比学习卡弹层窄一圈
            if (this.isShadowQuestion()) {
              Column() {
              }
              .width('100%')
              .height(0)
            } else if (this.qKind === 'phoneme') {
              Row({ space: 12 }) {
                Column({ space: 2 }) {
                  // 只印设置口音对应的那个符号；该音在这套口音里不存在时不显示
                  if (phonemeSymbolFor(this.qKey, this.shownAccent()).length > 0) {
                    Text(displayPhoneme(phonemeSymbolFor(this.qKey, this.shownAccent())))
                      .fontSize(phonemeFontSize(phonemeSymbolFor(this.qKey, this.shownAccent()), 48))
                      .fontWeight(FontWeight.Bold)
                      .fontColor(phonemeTypeColorFor(this.qKey))
                      .textAlign(TextAlign.Center)
                      .onClick(() => {
                        // 标题就是音标：答完后直接点它进例词卡
                        if (this.qAnswered) {
                          this.openPhonemeCard();
                        }
                      })
                  }
                  if (phonemeAccentTag(this.qKey).length > 0) {
                    Text(phonemeAccentTag(this.qKey))
                      .fontSize(10)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(Palette.sub)
                  }
                }
                .padding({ left: 20, right: 20, top: 6, bottom: 6 })
                .backgroundColor(phonemeTypeBgFor(this.qKey))
                .borderRadius(16)
                SpeakerButton({
                  canPlay: canPlayPhoneme(this.qKey) && !this.audioBusy,
                  source: AudioFacade.phonemePlaysFromFile(this.qKey) ? 'raw' : 'tts',
                  playKey: AudioFacade.playKeyPhoneme(this.qKey),
                  onTap: () => this.speakPrompt()
                })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              // 入口提示常驻占位：只在作答后可见，否则揭晓瞬间整块变高、下方内容下跑
              Text(this.t('Tap the sound for its examples', '点击音标查看例词'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .textAlign(TextAlign.Center)
                .width('100%')
                .maxLines(1)
                .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
            } else if (this.qType === 'audio' || this.qType === 'listen-spell' || this.qType === 'listen-word') {
              // 作答前后同骨架：两个文案常驻，只切可见性。
              // Hidden 仍参与测量，Stack 取两者较高者 ⇒ 块高与显示哪个文案无关。
              // 喇叭放在色块外：它的圆底也是 primarySoft，放进色块里会与块底同色而“变小”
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
                      .visibility(this.qAnswered ? Visibility.Hidden : Visibility.Visible)
                    Text(this.qPrompt)
                      .fontSize(28)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(Palette.ink)
                      .maxLines(1)
                      .minFontSize(14)
                      .maxFontSize(28)
                      .textAlign(TextAlign.Center)
                      .width('100%')
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
                      .onClick(() => {
                        // 答完后标题就是单词：直接点它进卡片
                        if (this.qAnswered) {
                          this.openWordCard();
                        }
                      })
                  }
                  .layoutWeight(1)
                  .constraintSize({ minHeight: 46 })
                  .padding({ top: 16, bottom: 16, left: 16, right: 16 })
                  .backgroundColor(this.audioBusy ? Palette.chipBg : Palette.primarySoft)
                  .borderRadius(16)
                  .opacity(this.audioBusy ? 0.6 : 1)
                  .onClick(() => this.tapSpeak())
                  SpeakerButton({
                    canPlay: !this.audioBusy,
                    source: this.promptSource(),
                    accent: this.qKind === 'word' ? accentOf(this.store.settings().ipaAccent) : '',
                    playKey: this.qKind === 'word'
                      ? AudioFacade.playKeyWord(this.qPrompt, this.store.settings().ipaAccent)
                      : AudioFacade.playKeyPhoneme(this.qKey),
                    onTap: () => this.tapSpeak()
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
                  .visibility(this.qAnswered ? Visibility.Hidden : Visibility.Visible)
                // 作答后这一行换成词条音标，按当前口音逐音着色；缺音标时留空占位保持高度。
                // 这里不用 ipaLine：@Builder 按值传参不会随状态刷新，换题后会停留在上一题的音标
                Row({ space: 4 }) {
                  if (this.promptIpaText().length > 0) {
                    Text() {
                      ForEach(ipaSegments(this.promptIpaText(), this.accentUsFor(this.qKey)),
                        (segment: IpaSegment, index: number) => {
                          Span(segment.text)
                            .fontColor(segment.symbol.length > 0
                              ? phonemeColorFor(segment.symbol)
                              : Palette.sub)
                        },
                        (segment: IpaSegment, index: number) => `${this.qKey}_${index}_${segment.text}`)
                    }
                    .fontSize(15)
                    .maxLines(1)
                    .textAlign(TextAlign.Center)
                    Text(this.accentLabelFor(this.qKey))
                      .fontSize(10)
                      .fontColor(Palette.sub)
                  }
                }
                .width('100%')
                .height(20)
                .justifyContent(FlexAlign.Center)
                .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
              }
              .width('100%')
            } else if (this.qType === 'sound') {
              Row({ space: 12 }) {
                Text(this.promptPhonemeText())
                  .fontSize(this.qPhoneme.length > 0 ? phonemeFontSize(this.qPhoneme, 44) : 44)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.promptPhonemeColor())
                  .textAlign(TextAlign.Center)
                  .padding({ left: 20, right: 20, top: 6, bottom: 6 })
                  .backgroundColor(this.promptPhonemeBg())
                  .borderRadius(16)
                  .onClick(() => {
                    // 标题就是音标：答完后直接点它进例词卡
                    if (this.qAnswered) {
                      this.openPhonemeCard();
                    }
                  })
                SpeakerButton({
                  canPlay: canPlayPhoneme(this.qPhoneme) && !this.audioBusy,
                  source: AudioFacade.phonemePlaysFromFile(this.qPhoneme) ? 'raw' : 'tts',
                  playKey: AudioFacade.playKeyPhoneme(this.qPhoneme),
                  onTap: () => this.playPromptPhoneme()
                })
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              // 与音标题一致：提示常驻占位，只切可见性
              Text(this.t('Tap the sound for its examples', '点击音标查看例词'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .textAlign(TextAlign.Center)
                .width('100%')
                .maxLines(1)
                .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
            } else if (this.qType === 'form') {
              // 看形选义：直接展示单词与音标，选项是释义；作答后可点单词进卡片
              Column({ space: 6 }) {
                Text(this.qPrompt)
                  .fontSize(30)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Palette.ink)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .onClick(() => {
                    if (this.qAnswered) {
                      this.openWordCard();
                    }
                  })
                if (this.displayHint().length > 0) {
                  Row({ space: 4 }) {
                    Text(this.displayHint())
                      .fontSize(16)
                      .fontColor(Palette.sub)
                      .textAlign(TextAlign.Center)
                    this.hintAccentTag()
                  }
                  .width('100%')
                  .justifyContent(FlexAlign.Center)
                }
                Text(this.t('Tap the word for its card', '点击单词查看卡片'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .maxLines(1)
                  .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
              }
              .width('100%')
            } else {
              // 通过词义选单词/拼写：默认只显示第一条释义，其余走 more 弹窗
              if (meaningMissing(this.firstMeaningOf(this.qPrompt))) {
                // 词义全缺：这道题无从作答，给个入口去补词条
                Text(this.t('N/A · tap to open the word', 'N/A · 点击打开词卡'))
                  .fontSize(22)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.primary)
                  .decoration({ type: TextDecorationType.Underline })
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .onClick(() => this.onOpenWord(this.qKey))
              } else {
                Text(this.firstMeaningOf(this.qPrompt))
                  .fontSize(24)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                  .textAlign(TextAlign.Center)
                  .lineHeight(32)
                  .width('100%')
              }
              if (this.hasMoreMeaning(this.qPrompt)) {
                Text(this.t('more...', '更多...'))
                  .fontSize(12)
                  .fontColor(Palette.primary)
                  .width('100%')
                  .textAlign(TextAlign.End)
                  .onClick(() => this.openMeaningDialog(
                    this.qAnswered ? this.wordForDialog(this.qKey) : '', this.qPrompt))
              }
            }
          }
          .width('100%')
          // 跟读题的卡片自带白底与内边距，外面这层只包住标题：内边距给 16，
          // 下边那张跟读卡才能拿到整页宽度，与学习卡弹层同宽
          .padding(this.isShadowQuestion() ? 16 : 24)
          .backgroundColor(Palette.surface)
          .borderRadius(this.isShadowQuestion() ? 16 : 22)

          if (this.isShadowQuestion()) {
            // 跟读卡单独渲染在标题卡下方，不放进这层卡片里（否则两侧按钮会窄一圈）
          } else if ((this.qType === 'spelling' || this.qType === 'listen-spell') && this.qMasked.length > 0) {
            this.fillArea()
          } else if (this.qType === 'spelling' || this.qType === 'listen-spell') {
            this.spellingArea()
          } else {
            this.choiceArea()
          }

          if (this.isShadowQuestion()) {
            this.shadowQuestion()
          }
        }
        .padding({ left: 20, right: 20, top: 10, bottom: 24 })
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  // 选项里的单词：能查到词条才给打开
  private openWordCardByOption(option: string): void {
    const key = normWord(option);
    if (key.length === 0 || findEntry(this.store.state, key) === undefined) {
      return;
    }
    this.onOpenWord(key);
  }

  @Builder
  choiceArea() {
    Column({ space: 10 }) {
      ForEach(this.qOptions, (option: string, index: number) => {
        Stack({ alignContent: Alignment.End }) {
          // 左滑露出的 more：只有释义选项、存在多条释义且当前项已滑开时才渲染
          if (this.meaningOptionType() && this.hasMoreMeaning(option) && this.openOption === index) {
            Text(this.t('more', '更多'))
              .fontSize(12)
              .fontColor(Palette.onPrimary)
              .width(64)
              // 不能用 height('100%')：Stack 高度由内容决定，百分比会导致选项被撑到整屏高
              .padding({ top: 12, bottom: 12 })
              .textAlign(TextAlign.Center)
              .backgroundColor(Palette.primary)
              .borderRadius(14)
              .onClick(() => {
                this.openOption = -1;
                this.openMeaningDialog('', option);
              })
          }
          Column({ space: 3 }) {
            // 通过单词选词义（audio）：选项默认只显示第一条释义，多条时右侧显示左滑箭头
            Text(this.optionMainText(option))
              .fontSize(16)
              .fontColor(this.optionColor(index))
              .textAlign(TextAlign.Center)
              .width('100%')
              .decoration({
                type: this.qAnswered && this.pairOpenable(option)
                  ? TextDecorationType.Underline : TextDecorationType.None,
                color: this.optionColor(index)
              })
            // 选项是单词时预留音标行高度，作答后再填入内容，避免卡片变高
            if (this.optionShowsIpa()) {
              Text(this.qAnswered ? this.optionIpa(option) : ' ')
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
          }
          .width('100%')
          .padding({ top: 12, bottom: 12, left: 12, right: 12 })
          .backgroundColor(this.optionBg(index))
          .borderRadius(14)
          .translate({ x: this.openOption === index ? -64 : 0 })
          .animation({ duration: 200, curve: Curve.EaseOut })
          .gesture(
            PanGesture({ direction: PanDirection.Horizontal, distance: 16 })
              .onActionEnd((event: GestureEvent) => {
                if (!this.meaningOptionType() || !this.hasMoreMeaning(option)) {
                  return;
                }
                if (event.offsetX <= -16) {
                  this.openOption = index;
                } else if (event.offsetX >= 16) {
                  this.openOption = -1;
                }
              })
          )
          .onClick(() => {
            if (this.qAnswered) {
              // 标题是释义时，入口挂在单词选项上
              this.openWordCardByOption(option);
              return;
            }
            this.answer(index);
          })

          // 右侧固定的左滑箭头：还有其它释义、且当前项没滑开时提示可以左滑看「更多」
          if (this.meaningOptionType() && this.hasMoreMeaning(option) && this.openOption !== index) {
            Image($r('app.media.ic_chevron_left'))
              .width(14)
              .height(14)
              .fillColor(this.optionColor(index))
              .margin({ right: 6 })
              .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .width('100%')
        .clip(true)
      }, (option: string, index: number) => `${this.qIndex}_${index}_${option}`)
      // 按钮常驻占位：不可见时叠 isEnabled 兜底，避免看不见却点到直接跳题
      Column() {
        AppButton({
          label: this.t('Next', '下一个'),
          isEnabled: this.qAnswered && !this.audioBusy,
          onTap: () => this.next(true)
        })
      }
      .width('100%')
      .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
    }
    .width('100%')
  }

  // 选项是否为单词：单词选项显示音标
  private optionShowsIpa(): boolean {
    return this.qKind === 'phoneme' || this.qType === 'meaning' ||
      this.qType === 'sound' || this.qType === 'listen-word';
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
    // 选项音标也带口音注脚，同一页不会出现分不清哪套音标的情况
    return `${ipa} ${this.accentLabelFor(word)}`;
  }

  // 填写题答错时展示正确单词与音标
  // 拼写/填空的结果行：答对显示单词本身，答错显示「正确答案：X」
  // 两者都挂在同一个元素上，给跳词卡用
  private revealText(): string {
    if (!this.qAnswered) {
      return '';
    }
    if (this.answerWasCorrect()) {
      return this.ansKey;
    }
    return this.t(`Correct answer: ${this.ansKey}`, `正确答案：${this.ansKey}`);
  }

  private revealColor(): string {
    return this.answerWasCorrect() ? Palette.success : Palette.danger;
  }

  private revealCorrectIpa(): string {
    return this.optionIpa(this.ansKey);
  }

  // 两行常驻占位：内容只在作答后可见。两行都必须有固定高度：
  // 空串的 Text 测量为 0 高，光靠 visibility(Hidden) 托不住位置，
  // 作答瞬间会凭空长出一行把下方按钮顶下去。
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
        .decoration({
          type: this.qAnswered && this.pairOpenable(this.ansKey)
            ? TextDecorationType.Underline : TextDecorationType.None,
          color: this.revealColor()
        })
        .visibility(this.qAnswered ? Visibility.Visible : Visibility.Hidden)
        .onClick(() => {
          // 标题是释义时，入口挂在拼写出来的单词上
          if (this.qAnswered) {
            this.openWordCard();
          }
        })
      Text(this.revealCorrectIpa())
        .fontSize(13)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
        .width('100%')
        .height(16)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .visibility(this.qAnswered && !this.answerWasCorrect() && this.revealCorrectIpa().length > 0
          ? Visibility.Visible : Visibility.Hidden)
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
              .fontColor(this.slotTextColor(index))
              .textAlign(TextAlign.Center)
              .constraintSize({ minWidth: 34, minHeight: 44 })
              .padding({ left: 4, right: 4 })
              .backgroundColor(this.qAnswered
                ? (this.answerWasCorrect() ? Palette.successSoft : Palette.dangerSoft)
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

      // 填错时在下方直接给出正确单词与音标
      this.revealSlot()
      this.answerButton(ANSWER_FILL)
    }
    .width('100%')
  }

  // 作答前是「检查」，作答后是「下一个」；能否点只看输入内容，作答后看放音。
  // 不能把 canCheck 当参数传：@Builder 按值参数不更新，按钮会永远停在首次构建的禁用态
  private canCheckInput(kind: string): boolean {
    if (kind === ANSWER_FILL) {
      return this.assembledWord().trim().length > 0;
    }
    return this.typed.trim().length > 0;
  }

  @Builder
  answerButton(kind: string) {
    AppButton({
      label: this.qAnswered ? this.t('Next', '下一个') : this.t('Check', '检查'),
      isEnabled: this.qAnswered ? !this.audioBusy : this.canCheckInput(kind),
      onTap: () => {
        if (this.qAnswered) {
          this.next(true);
          return;
        }
        if (kind === ANSWER_FILL) {
          this.checkFill();
        } else {
          this.checkSpelling();
        }
      }
    })
  }

  @Builder
  spellingArea() {
    Column({ space: 10 }) {
      TextInput({ placeholder: this.t('Type the word', '输入单词'), text: this.typed })
        .fontSize(18)
        .fontColor(this.qAnswered
          ? (this.answerWasCorrect() ? Palette.success : Palette.danger)
          : Palette.ink)
        .constraintSize({ minHeight: 50 })
        .borderRadius(12)
        .backgroundColor(this.qAnswered
          ? (this.answerWasCorrect() ? Palette.successSoft : Palette.dangerSoft)
          : Palette.surface)
        .padding({ left: 14, right: 14 })
        .enabled(!this.qAnswered)
        .onChange((value: string) => {
          this.typed = value;
        })
      this.revealSlot()
      this.answerButton(ANSWER_SPELLING)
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
        if (this.roundBadge().length > 0) {
          Text(this.roundBadge())
            .fontSize(10)
            .fontColor(Palette.primary)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(6)
            .margin({ left: 8 })
        }
        Blank()
        Text(`${this.qIndex} / ${this.qTotal}`)
          .fontSize(13)
          .fontColor(Palette.sub)
        // 复习卡中途关闭同样走确认，避免误触中断本轮
        Text(this.t('  Close', '  关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.onExit())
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
                source: this.reviewIsSound
                  ? (AudioFacade.phonemePlaysFromFile(this.reviewKey) ? 'raw' : 'tts')
                  : this.wordSource(this.reviewWord),
                accent: this.reviewIsSound ? '' : accentOf(this.store.settings().ipaAccent),
                playKey: this.reviewIsSound
                  ? AudioFacade.playKeyPhoneme(this.reviewKey)
                  : AudioFacade.playKeyWord(this.reviewWord, this.store.settings().ipaAccent),
                onTap: () => this.speakReview()
              })
            }
            .width('100%')

            Text(this.reviewWord)
              .fontSize(this.reviewIsSound ? 56 : 40)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.reviewOpenable() ? Palette.primary : Palette.ink)
              .textAlign(TextAlign.Center)
              .width('100%')
              .decoration({
                type: this.reviewOpenable()
                  ? TextDecorationType.Underline : TextDecorationType.None,
                color: Palette.primary
              })
              .onClick(() => this.openReviewCard())

            if (this.reviewOpenable()) {
              Text(this.reviewIsSound
                ? this.t('Tap the sound for its examples', '点击音标查看例词')
                : this.t('Tap the word for its card', '点击单词查看卡片'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .textAlign(TextAlign.Center)
                .width('100%')
            }

            if (this.reviewIpaText().length > 0) {
              Row({ space: 4 }) {
                Text(this.reviewIpaText())
                  .fontSize(20)
                  .fontColor(Palette.sub)
                  .textAlign(TextAlign.Center)
                Text(this.accentLabelFor(this.reviewKey))
                  .fontSize(10)
                  .fontColor(Palette.sub)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
            }

            Divider().color(Palette.line)

            if (this.reviewIsSound) {
              Column({ space: 4 }) {
                Text(this.firstMeaningOf(this.reviewMeaning))
                  .fontSize(17)
                  .fontColor(Palette.ink)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                if (this.hasMoreMeaning(this.reviewMeaning)) {
                  Text(this.t('more...', '更多...'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .width('100%')
                    .textAlign(TextAlign.End)
                    .onClick(() => this.openMeaningDialog(this.reviewWord, this.reviewMeaning))
                }
              }
              .width('100%')
            } else {
              Column({ space: 8 }) {
                Text(this.t('Meaning', '释义'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width('100%')
                if (meaningMissing(this.firstMeaningOf(this.reviewMeaning))) {
                  Text(this.t('N/A · tap to open the word', 'N/A · 点击打开词卡'))
                    .fontSize(20)
                    .fontColor(Palette.primary)
                    .decoration({ type: TextDecorationType.Underline })
                    .width('100%')
                    .onClick(() => this.onOpenWord(this.reviewKey))
                } else {
                  Text(this.firstMeaningOf(this.reviewMeaning))
                    .fontSize(20)
                    .fontColor(Palette.ink)
                    .width('100%')
                }
                if (this.hasMoreMeaning(this.reviewMeaning)) {
                  Text(this.t('more...', '更多...'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .width('100%')
                    .textAlign(TextAlign.End)
                    .onClick(() => this.openMeaningDialog(this.reviewWord, this.reviewMeaning))
                }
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
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  // 只有能查到词条的才给打开卡片入口
  private pairOpenable(text: string): boolean {
    return text.length > 0 && findEntry(this.store.state, normWord(text)) !== undefined;
  }

  // 弹层音标与学习卡一致：逐个音标按发音类型着色。
  // 这里用 @Component + @Prop，不用 @Builder 按值传参：按值传参不参与状态订阅，
  // 换题后 builder 内部会停在上一题的音标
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
        // 音标题：音标本身可点，直接进音标例词卡
        if (this.resultPhoneme().length > 0) {
          Column({ space: 4 }) {
            Text(displayPhoneme(this.resultPhoneme()))
              .fontSize(phonemeFontSize(this.resultPhoneme(), 30))
              .fontWeight(FontWeight.Bold)
              .fontColor(this.resultPhonemeColor())
              .padding({ left: 18, right: 18, top: 6, bottom: 6 })
              .backgroundColor(this.resultPhonemeBg())
              .borderRadius(16)
              .onClick(() => this.openPhonemeCard())
            Text(this.t('Tap the sound for its examples', '点击音标查看例词'))
              .fontSize(11)
              .fontColor(Palette.sub)
          }
          .alignItems(HorizontalAlign.Center)
        }
        Row({ space: 8 }) {
          Text(this.resultInfo())
            .fontSize(this.qKind === 'phoneme' ? 28 : 26)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.pairOpenable(this.resultInfo()) ? Palette.primary : Palette.ink)
            .textAlign(TextAlign.Center)
            .decoration({
              type: this.pairOpenable(this.resultInfo())
                ? TextDecorationType.Underline : TextDecorationType.None,
              color: Palette.primary
            })
            .onClick(() => this.openWordCard())
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        // 单词题：结果词本身就是入口，这里补一行明示
        if (this.qKind !== 'phoneme' && this.pairOpenable(this.resultInfo())) {
          Text(this.t('Tap the word for its card', '点击单词查看卡片'))
            .fontSize(11)
            .fontColor(Palette.sub)
        }
        if (this.resultIpa().length > 0) {
          Row() {
            ResultIpaLine({ ipa: this.resultIpa(), usStyle: this.accentUsFor(this.resultInfo()) })
            Text(this.accentLabelFor(this.resultInfo()))
              .fontSize(10)
              .fontColor(Palette.sub)
              .margin({ left: 4 })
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

  // 毕业达标提示：遮罩 + 缩放弹入的卡片。卡片顶部一条与圆环等高的渐变色带（彩带），
  // 满格圆环嵌在彩带左端，下面才是随机彩色图标与逐音素着色的音标。
  // 3 秒后自动收起，点遮罩空白处也立刻收起；点卡片本身不响应
  @Builder
  graduationHint() {
    Column() {
      Column() {
        // 彩带：只在圆环右侧，像是圆环从右往左滑过留下的痕迹，越远越淡
        Row() {
          this.gradRing()
          // Column()
          //   .layoutWeight(1)
          //   .height(GRAD_RING_SIZE)
          //   .linearGradient({
          //     direction: GradientDirection.Right,
          //     colors: this.ribbonColors()
          //   })
          //   .borderRadius({ topRight: 22 })
        }
        .width('100%')
        .height(GRAD_RING_SIZE)
        .padding({ left: 10 })

        Column({ space: 6 }) {
          Text(this.gradEmblem)
            .fontSize(38)
          Text(this.gradWord)
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
            .textAlign(TextAlign.Center)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.gradWordIpa().length > 0) {
            ResultIpaLine({ ipa: this.gradWordIpa(), usStyle: this.accentUsFor(this.gradWord) })
          }
          Text(this.gradConsolidated
            ? this.t('Check done', '巩固完成')
            : this.t('Graduated', '已毕业'))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.success)
          Text(this.gradConsolidated
            ? this.t('Congrats on graduating · next check in 7 days', '恭喜毕业 · 7 天后再次抽查')
            : this.t('Congrats on graduating · moves to spot checks', '恭喜毕业 · 进入抽查阶段'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .textAlign(TextAlign.Center)
        }
        .padding({ left: 26, right: 26, top: 14, bottom: 24 })
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .width('78%')
      .backgroundColor(Palette.surface)
      .borderRadius(22)
      .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
      // 卡片本身不响应点击：只有遮罩空白处才关
      .onClick(() => {})
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#26000000')
    .onClick(() => {
      this.dismissGraduationHint();
    })
    .transition(TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.7, y: 0.7 }))
      .animation({ duration: 220, curve: Curve.EaseOut }))
  }

  // 彩带渐变：只用一档色，从比圆环更浅的绿淡到卡片底色，远看就是拖尾
  private ribbonColors(): Array<[ResourceColor, number]> {
    const colors: Array<[ResourceColor, number]> = [];
    colors.push([Palette.successSoft, 0.0]);
    colors.push([Palette.surface, 1.0]);
    return colors;
  }

  // 彩带左端的满格圆环：毕业分已满 100，中间只留数字
  @Builder
  gradRing() {
    Stack() {
      Progress({ value: 100, total: 100, type: ProgressType.Ring })
        .width(GRAD_RING_SIZE)
        .height(GRAD_RING_SIZE)
        .color(Palette.success)
        .backgroundColor(Palette.line)
        .style({ strokeWidth: 5 })
      Text('100')
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.success)
    }
    .width(GRAD_RING_SIZE)
    .height(GRAD_RING_SIZE)
  }

  // 本轮题型量：只统计刚结束这一轮，不叠加之前轮次，也不随池内累计变化
  private roundVolumes(): DayTypeVolume[] {
    return this.qVolumes;
  }

  private roundVolumeTotal(): number {
    let total = 0;
    for (const item of this.roundVolumes()) {
      total += item.count;
    }
    return total;
  }

  // 条长按本轮最高题型缩放；有量的题型至少留一点长度，短条也看得见
  private volumeRatio(count: number): number {
    let max = 0;
    for (const item of this.roundVolumes()) {
      if (item.count > max) {
        max = item.count;
      }
    }
    if (max <= 0) {
      return 0;
    }
    return Math.max(8, Math.floor(count * 100 / max));
  }

  private volumeLabel(type: string): string {
    return this.t(quizTypeLabelEn(type), quizTypeLabelZh(type));
  }

  @Builder
  roundVolumeChart() {
    Column({ space: 8 }) {
      if (this.roundVolumeTotal() > 0) {
        Row() {
          Text(this.t('This round by type', '本轮题型统计'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
          Blank()
          Text(this.t(`${this.roundVolumeTotal()} items`, `${this.roundVolumeTotal()} 题`))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.primary)
        }
        .width('100%')
      }

      ForEach(this.roundVolumes(), (item: DayTypeVolume) => {
        Row({ space: 8 }) {
          Text(this.volumeLabel(item.type))
            .fontSize(12)
            .fontColor(Palette.sub)
            .width(84)
            .maxLines(1)
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width('100%')
              .height(10)
              .backgroundColor(Palette.primarySoft)
              .borderRadius(5)
            Row()
              .width(`${this.volumeRatio(item.count)}%`)
              .height(10)
              .backgroundColor(Palette.primary)
              .borderRadius(5)
          }
          .layoutWeight(1)

          Text(`${item.count}`)
            .fontSize(12)
            .fontColor(Palette.sub)
            .width(30)
            .textAlign(TextAlign.End)
        }
        .width('100%')
      }, (item: DayTypeVolume) => `${item.type}_${item.count}`)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor(Palette.surface)
    .borderRadius(14)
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
      if (!this.demo && this.qVolumes.length > 0) {
        this.roundVolumeChart()
      }
      Text(this.qScored > 0
        ? this.t(`${this.qFirstTry} / ${this.qScored} correct on first try`,
          `${this.qFirstTry} / ${this.qScored} 首次答对`)
        : this.t('No questions could be generated', '本轮没能生成任何题目'))
        .fontSize(12)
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
    if (this.qType === 'shadow') {
      return this.t('Shadow this word', '跟读这个单词');
    }
    if (this.qType === 'sound-shadow') {
      return this.t('Shadow this sound', '跟读这个音标');
    }
    if (this.qKind === 'phoneme') {
      return this.t('Which word has this sound?', '哪个单词包含这个音？');
    }
    if (this.qType === 'audio') {
      return this.t('Listen and choose the meaning', '听音选择释义');
    }
    if (this.qType === 'form') {
      return this.t('See the form and choose the meaning', '看形选择释义');
    }
    if (this.qType === 'listen-word') {
      return this.t('Listen and choose the word', '听音选词');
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
    if (index === this.ansCorrectIndex) {
      return Palette.successSoft;
    }
    if (index === this.ansPicked) {
      return Palette.dangerSoft;
    }
    return Palette.surface;
  }

  private optionColor(index: number): string {
    if (!this.qAnswered) {
      return Palette.ink;
    }
    if (index === this.ansCorrectIndex) {
      return Palette.success;
    }
    if (index === this.ansPicked) {
      return Palette.danger;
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

  // 音标题的结果层要能跳到音标例词卡；这里读作答快照，不读会随题号变化的活值
  private resultPhoneme(): string {
    return this.ansPhoneme;
  }

  private resultPhonemeColor(): string {
    return this.resultPhoneme().length > 0 ? phonemeTypeColorFor(this.resultPhoneme()) : Palette.ink;
  }

  private resultPhonemeBg(): string {
    return this.resultPhoneme().length > 0 ? phonemeTypeBgFor(this.resultPhoneme()) : Palette.chipBg;
  }

  // 跳卡片入口：不推进题目——作答后会自动朗读并上 400ms 输入锁，
  // resultNext 会被挡住，点了没反应比多留一步更糟
  private openPhonemeCard(): void {
    const symbol = this.resultPhoneme();
    if (symbol.length > 0) {
      this.onOpenPhoneme(symbol);
    }
  }

  private openWordCard(): void {
    const key = normWord(this.ansKey);
    if (key.length === 0 || findEntry(this.store.state, key) === undefined) {
      return;
    }
    this.onOpenWord(key);
  }

  // 复习层能否打开卡片：音标只要有符号，单词要能查到词条
  private reviewOpenable(): boolean {
    if (this.reviewIsSound) {
      return this.reviewKey.length > 0;
    }
    return this.reviewKey.length > 0 &&
      findEntry(this.store.state, normWord(this.reviewKey)) !== undefined;
  }

  // 复习层不推进题目，返回后仍然停在当前复习卡
  private openReviewCard(): void {
    if (this.reviewIsSound) {
      if (this.reviewKey.length > 0) {
        this.onOpenPhoneme(this.reviewKey);
      }
      return;
    }
    const key = normWord(this.reviewKey);
    if (findEntry(this.store.state, key) !== undefined) {
      this.onOpenWord(key);
    }
  }

  // 答对弹层里朗读当前单词
  private speakResultWord(): void {
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, this.qKey,
      this.store.settings().ipaAccent);
  }

  private resultIpa(): string {
    const word = this.resultInfo();
    if (word.length === 0) {
      return '';
    }
    const entry = findEntry(this.store.state, normWord(word));
    if (entry === undefined) {
      return '';
    }
    const accent = this.store.settings().ipaAccent;
    return displayIpaByAccent(ipaFor(entry, accent), ipaAccentOf(entry, accent));
  }
}

// 弹层里的一行音标：逐个音标按发音类型着色。
// 必须走 @Prop 传参——@Builder 的按值参数不参与状态订阅，换题后不会刷新
@Component
struct ResultIpaLine {
  @Prop ipa: string = '';
  @Prop usStyle: boolean = true;

  build() {
    Text() {
      ForEach(ipaSegments(this.ipa, this.usStyle), (segment: IpaSegment, index: number) => {
        if (segment.symbol.length > 0) {
          Span(segment.text)
            .fontColor(phonemeColorFor(segment.symbol))
        } else {
          Span(segment.text)
            .fontColor(Palette.sub)
        }
      }, (segment: IpaSegment, index: number) => `${index}_${segment.text}`)
    }
    .fontSize(15)
    .textAlign(TextAlign.Center)
    .maxLines(1)
  }
}
