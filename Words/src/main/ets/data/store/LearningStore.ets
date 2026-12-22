import {
  AppState,
  CardTarget,
  ConsolidationChain,
  DictEntry,
  ItemKind,
  ItemState,
  PlanResult,
  QuizItem,
  QuizQuestion,
  QuizSession,
  REASON_ALL_DONE,
  REASON_DAY_DONE,
  REASON_NONE,
  REASON_NO_CARDS,
  REASON_NO_LEARNED,
  REASON_ROUNDS_DONE,
  RoundLog,
  Session,
  SessionCard,
  TypeScore,
  cardShowsChinese,
  disabledQuizTypesOf,
  ipaFor,
  meaningFor,
  normWord,
  showMeaningCnOf,
  studyMeaningExpandedOf,
  todayKey
} from '../../model/Models';
import { PHONEMES, PhonemeInfo, displayIpaByAccent, exampleAccentFor, exampleMatchesUk, exampleMatchesUs } from '../../data/PhonemeData';
import { needsUsIpaReview } from '../../data/IpaUsReview';
import { weakWordKeys } from '../../logic/TodayPool';
import { buildMixedQuiz } from '../../logic/Records';
import {
  advanceCursorIfGraduated,
  allUnitsGraduated,
  buildQuizForKeys,
  buildPhonemeQuestionOfType,
  buildWordQuestionOfType,
  claimRoundCount,
  dailySettings,
  dayKeyOf,
  findEntry,
  findUnit,
  getDayState,
  newWordCandidates,
  nextRoundIndex,
  phonemeCard,
  rebuildQuestion,
  resolveChainDay,
  startConsolidationAfterRound,
  unavailableQuestion as unavailableQuestionOf,
  unbuildableReason,
  userLibraries
} from '../../logic/Scheduler';
import {
  UNAVAILABLE_TYPE,
  WORD_QUIZ_TYPES,
  WORD_SHADOW_TYPE,
  PHONEME_QUIZ_TYPES,
  PHONEME_SHADOW_TYPE,
  PHONEME_SOUND_TYPE,
  DayTypeVolume,
  countDailyPractice,
  countGraduatedPractice,
  enabledPhonemeTypes,
  enabledTypes,
  ensureTypeScore,
  graduatedOf,
  isShadowType,
  itemStateOf,
  materializeWord,
  crossedScoreMax,
  nextGraduationScore,
  recordRoundOutcome,
  recordFallback,
  resetFallback,
  resetPoolTypeProgress,
  quizPointsOf,
  shadowCorrect,
  shadowDelta,
  SCORE_MAX,
  SCORE_MIN,
  tallyAttempt,
  bumpTypeVolume,
  pickRoundType,
  pickType,
  quizTypeVolumes as quizTypeVolumesOf,
  typeScoreOf,
  typeScoresOf,
  typeOrder,
  withShadowDisabled
} from '../../logic/Score';
import { buildRoundPlan, ensureDailyPool, ensureRoundRows, markRoundWords } from '../../logic/RoundPlanner';
import { diagLog } from '../../service/Diagnostics';
import {
  FIRST_GRADUATE_LEVEL,
  SPOT_INTERVAL_MS,
  SPOT_RETIRE_LEVEL,
  resetSpotCycleScores,
  settleAndGraduate
} from '../../logic/Graduation';
import {
  FIRST_PROMPT_DELAY_MS,
  SECOND_PROMPT_DELAY_MS,
  chainActionable,
  chainForRound,
  chainRoundOf,
  chainsOf,
  completeFirst,
  completeSecond,
  CONSOLIDATION_DONE_KIND,
  CONSOLIDATION_SAMPLE,
  consolidationBody,
  consolidationTitle,
  markFirstStarted,
  markSecondStarted,
  stepOf
} from '../../logic/Consolidation';
import { applyToGraduatedWord, applyToItemState, applyToPhonemeState } from '../../logic/ErrorStats';
import {
  applyPhonemeDelta,
  applyPhonemeResult,
  countPhonemePractice,
  ensureDailyPhonemes,
  ensurePhonemeState,
  markPhonemeShown,
  markPhonemeShownInDay,
  phonemeStateOf,
  settlePhonemeDays
} from '../../logic/PhonemePlan';
import {
  PracticeSeed,
  QuizContent,
  QuizItemSeed,
  StudyContent,
  allQuizItemsResolved,
  canResumeSnapshot,
  parsePracticeSnapshot,
  parseQuizSnapshot,
  parseStudySnapshot,
  practiceSnapshotText,
  quizSnapshotText,
  sessionFromContent,
  studySnapshotText
} from '../../logic/SessionResume';
import { StoreHost } from './StoreHost';
import { awaitsRetry, requeueAfterWrong, spaceShadowQuestions } from '../../logic/QuizQueue';
import { indexExampleWords, isExampleWord } from '../../logic/PhonemeIndex';

// 巩固链不设固定条数上限：每轮最多两条（+5 分钟 / +30 分钟），
// 上限跟当日轮数走（见 trimChainReminders），不再写死常量

function shuffleQuiz(items: QuizQuestion[]): QuizQuestion[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

// 洗牌后把相邻的两道跟读拆开：录音卡连出两张的体验最差
function shuffleAndSpace(items: QuizQuestion[]): QuizQuestion[] {
  return spaceShadowQuestions(shuffleQuiz(items));
}

// 例词只取小写普通单词：跳过 "(be) bound to (do)"、"Alan Turing"
// 这类说明性短语与专有名词，它们在字母序里永远排在最前面

// 词典井底取例词时的扫描上限：hasSymbol 要把整条音标串拆一遍，不能全量扫
const EXAMPLE_SCAN_LIMIT: number = 60;

// 题型降级日志：HiLog 与应用内「诊断与反馈」共用同一份记录，按 word/target/actual/reason 检索
const TAG = 'MemorizeQuizType';
// 题型分配日志：记的是「这一轮的题型是怎么挑出来的」，与降级日志分开，便于在诊断页区分两类事件
const TAG_ASSIGN = 'MemorizeQuizAssign';

// 学习与练习域：会话/题目状态机、快照恢复、结算
// 作答瞬间「刚达到毕业分」的一次事件，交给练习页弹动画。
// 只是界面提示，不参与落库；每次练习会话开始/结束都会清空。
export interface GraduationHit {
  word: string;
  // true = 已毕业词的抽查循环满 100（巩固完成）；false = 未毕业词首次到达毕业分
  consolidated: boolean;
}

export class LearningStore {
  private host: StoreHost;
  // 当前轮次信息随学习/练习快照一起冻结，恢复时不再重新随机题型
  private roundIndex: number = 1;
  private roundKind: string = 'normal';
  private wordTypes: string[] = [];
  // 会话序号：给每次练习一个不重复的标记，防止同一毫秒开的两个会话撞成一次
  private practiceSeq: number = 0;
  private graduationHits: GraduationHit[] = [];

  constructor(host: StoreHost) {
    this.host = host;
  }

  private disabledTypes(): string[] {
    // 隐藏题型按用户存：用当前学习者解析，未设置时回退设备级默认
    return withShadowDisabled(disabledQuizTypesOf(this.host.state, this.host.state.activeUserId),
      this.host.state.settings.shadowEnabled);
  }

  // 音标题型：整卡一种，按当天各题型出现过的次数升序，平手随机
  private phonemeTypeFor(userId: string): string {
    const disabled = this.disabledTypes();
    const pool = enabledPhonemeTypes(disabled);
    if (pool.length === 0) {
      return '';
    }
    if (pool.length === 1) {
      return pool[0];
    }
    const day = todayKey();
    const counts: Map<string, number> = new Map<string, number>();
    for (const type of pool) {
      counts.set(type, 0);
    }
    for (const row of this.host.state.dayScores) {
      if (row.userId !== userId || row.day !== day || row.kind !== 'phoneme') {
        continue;
      }
      const current = counts.get(row.type);
      if (current !== undefined) {
        counts.set(row.type, current + 1);
      }
    }
    let min = Number.MAX_SAFE_INTEGER;
    for (const type of pool) {
      const value = counts.get(type);
      if (value !== undefined && value < min) {
        min = value;
      }
    }
    const ties: string[] = [];
    for (const type of pool) {
      if (counts.get(type) === min) {
        ties.push(type);
      }
    }
    return ties[Math.floor(Math.random() * ties.length)];
  }

  private phonemeQuestionsOf(userId: string, sounds: string[]): QuizQuestion[] {
    const questions: QuizQuestion[] = [];
    if (sounds.length === 0) {
      return questions;
    }
    const type = this.phonemeTypeFor(userId);
    if (type.length === 0) {
      return questions;
    }
    for (const symbol of sounds) {
      const question = buildPhonemeQuestionOfType(this.host.state, userId, symbol, type);
      if (question) {
        questions.push(question);
      }
    }
    return questions;
  }

  // 轮次在池子不足时会重复同一个词（RoundPlanner 第 8 步按 pool 取模回填），
  // 而题型分配只按全轮均衡、不看词，同一个词的几份拷贝会都拿到跟读题型，
  // 用户就会在同一轮里反复录同一个词。这里保证每词每轮最多一道跟读题，
  // 替换时优先挑该词本轮还没用过的题型，避免换成两道同样的题。
  private dedupeShadowQuestions(userId: string, questions: QuizQuestion[]): void {
    const shadowSeen: Set<string> = new Set<string>();
    const usedTypes: Map<string, Set<string>> = new Map<string, Set<string>>();
    for (let i = 0; i < questions.length; i++) {
      const question = questions[i];
      const id = `${question.kind}|${question.key}`;
      let used = usedTypes.get(id);
      if (used === undefined) {
        used = new Set<string>();
        usedTypes.set(id, used);
      }
      if (!isShadowType(question.type)) {
        used.add(question.type);
        continue;
      }
      if (!shadowSeen.has(id)) {
        shadowSeen.add(id);
        used.add(question.type);
        continue;
      }
      const replacement = this.replacementQuestion(userId, question, used);
      if (replacement !== null) {
        questions[i] = replacement;
        used.add(replacement.type);
      }
    }
  }

  // 把重复的跟读题换成同词的非跟读题：先用本轮该词没用过的题型，凑不出再退回任意可用题型
  private replacementQuestion(userId: string, question: QuizQuestion,
    used: Set<string>): QuizQuestion | null {
    const phoneme = question.kind === ItemKind.PHONEME;
    const allowed = phoneme
      ? enabledPhonemeTypes(this.disabledTypes())
      : enabledTypes(this.disabledTypes());
    const unused: string[] = [];
    const rest: string[] = [];
    for (const type of allowed) {
      if (isShadowType(type)) {
        continue;
      }
      if (used.has(type)) {
        rest.push(type);
      } else {
        unused.push(type);
      }
    }
    for (const type of unused) {
      const built = this.questionOfType(userId, question, type);
      if (built !== null) {
        return built;
      }
    }
    for (const type of rest) {
      const built = this.questionOfType(userId, question, type);
      if (built !== null) {
        return built;
      }
    }
    return null;
  }

  private questionOfType(userId: string, question: QuizQuestion, type: string): QuizQuestion | null {
    if (question.kind === ItemKind.PHONEME) {
      return buildPhonemeQuestionOfType(this.host.state, userId, question.key, type);
    }
    return this.wordQuestionFor(userId, question.key, type);
  }

  // 取最低分的未通过题型；并列时随机，避免固定落到排在第一的题型上
  private typeFor(userId: string, key: string): string {
    const disabled = this.disabledTypes();
    // 补齐题型行：新增题型对旧词也可立即参与出题
    for (const type of WORD_QUIZ_TYPES) {
      if (typeScoreOf(this.host.state, userId, key, type) === undefined) {
        ensureTypeScore(this.host.state, userId, key, type);
        this.host.markTypeScoresDirty();
      }
    }
    const type = pickType(typeScoresOf(this.host.state, userId, key), disabled, Math.random);
    if (type.length > 0) {
      return type;
    }
    // 全部可用题型都 N/A 时退回第一个已启用题型，绝不再出已关闭的题型
    const allowed = enabledTypes(disabled);
    return allowed.length > 0 ? allowed[0] : 'audio';
  }

  // 按冻结题型生成题目；素材不足触发降级时累计 fallback_count。
  // 降级只在已启用题型内进行，全都凑不出素材时返回一张说明卡
  // prefer 是本轮已经出过的题型统计：目标题型凑不出素材时优先换成用得最少的那个
  private wordQuestionFor(userId: string, key: string, target: string,
    prefer: string[] = []): QuizQuestion | null {
    const entry = findEntry(this.host.state, key);
    if (!entry) {
      return null;
    }
    if (target === UNAVAILABLE_TYPE) {
      return this.unavailableQuestion(entry);
    }
    const allowed = enabledTypes(this.disabledTypes());
    const question = buildWordQuestionOfType(this.host.state, entry, target, allowed, prefer);
    if (question === null) {
      return this.unavailableQuestion(entry);
    }
    const score = typeScoreOf(this.host.state, userId, key, target);
    if (question.type !== target) {
      // 降级留痕：哪张卡、目标题型、实际题型、出不了题的原因
      diagLog(TAG, `fallback word=${entry.word} target=${target} ` +
        `actual=${question.type} reason=${unbuildableReason(this.host.state, entry, target)}`);
    }
    if (score) {
      const changed = question.type === target ? resetFallback(score) : recordFallback(score);
      if (changed) {
        this.host.markTypeScoresDirty();
      }
    }
    return question;
  }

  // 题型分配留痕：只在**真的有单词没进巩固包**时写诊断，正常轮次什么都不记。
  // 抽查模式（每轮只取 N 个）按设置丢词，属于预期，同样不记。
  // 真的凑不出素材的卡另写 fallback 日志，这里只管「有没有丢词」。
  private logChainAssignment(chain: ConsolidationChain, cards: CardTarget[]): void {
    const counts: Map<string, number> = new Map<string, number>();
    const packed: Set<string> = new Set<string>();
    let total = 0;
    for (const item of chain.pack) {
      if (item.kind !== ItemKind.WORD) {
        continue;
      }
      counts.set(item.type, (counts.get(item.type) || 0) + 1);
      packed.add(item.key);
      total += 1;
    }
    const missing: string[] = [];
    for (const card of cards) {
      if (card.kind === ItemKind.WORD && !packed.has(card.key)) {
        missing.push(card.key);
      }
    }
    if (missing.length === 0) {
      return;
    }
    if (dailySettings(this.host.state, chain.userId).consolidationMode === CONSOLIDATION_SAMPLE) {
      return;
    }
    let summary = '';
    counts.forEach((count: number, type: string) => {
      summary = summary.length > 0 ? `${summary} ${type}:${count}` : `${type}:${count}`;
    });
    const head = missing.slice(0, 5).join(' ');
    const tail = missing.length > 5 ? ` …+${missing.length - 5}` : '';
    diagLog(TAG_ASSIGN, `assign round=${chainRoundOf(chain)} words=${total} dropped=${missing.length} ` +
      `missing=${head}${tail} types=${summary}`);
  }

  // 整轮降级顺序：本轮出现次数少的题型排前面，次数相同按固定题型顺序。
  // 素材不足的卡会按这个顺序换题型，不会全部堆到同一个题型上。
  private fallbackOrder(used: Map<string, number>): string[] {
    const order = enabledTypes(this.disabledTypes());
    order.sort((a: string, b: string): number => {
      const left = used.get(a) || 0;
      const right = used.get(b) || 0;
      if (left !== right) {
        return left - right;
      }
      return typeOrder(a) - typeOrder(b);
    });
    return order;
  }

  // 已启用题型全部凑不出素材：给一张说明卡，让用户知道这个词这轮出不了题
  private unavailableQuestion(entry: DictEntry): QuizQuestion {
    return unavailableQuestionOf(this.host.state, entry);
  }

  // 一组词的一次性题型分配：当天练得少的题型优先，次数相同随机。
  // 学习轮与练习轮共用。
  // 整轮题型逐卡分配：后面的卡要看本轮前面已抽到的题型统计，
  // 所以这里按词顺序一张一张挑，不能一次性按当日计数平摊。
  private practiceTypes(userId: string, words: string[]): string[] {
    const used: Map<string, number> = new Map<string, number>();
    const result: string[] = [];
    for (const key of words) {
      for (const type of WORD_QUIZ_TYPES) {
        if (typeScoreOf(this.host.state, userId, key, type) === undefined) {
          ensureTypeScore(this.host.state, userId, key, type);
          this.host.markTypeScoresDirty();
        }
      }
      const type = pickRoundType(typeScoresOf(this.host.state, userId, key), this.disabledTypes(), used);
      result.push(type);
      if (type.length > 0) {
        used.set(type, (used.get(type) || 0) + 1);
      }
    }
    return result;
  }

  // 快照只记录“这一轮有哪些内容”，不记录进度；每次操作刷新快照时间，有效期到当天结束
  private saveStudySnapshot(): void {
    if (this.host.demo) {
      return;
    }
    const session = this.host.session;
    if (!session) {
      this.host.state.sessionSnapshot = '';
      return;
    }
    const content: StudyContent = {
      userId: session.userId,
      mode: session.mode,
      cards: session.cards,
      words: this.host.lastStudyWords.slice(),
      sounds: this.host.lastStudySounds.slice(),
      roundIndex: this.roundIndex,
      roundKind: this.roundKind,
      wordTypes: this.wordTypes.slice()
    };
    this.host.state.sessionSnapshot = studySnapshotText(content, Date.now());
  }

  // 只有整轮学完才产生待练内容；学习途中退出不应出现“去练习”入口
  private savePracticeSeed(session: Session): void {
    if (this.host.demo) {
      return;
    }
    // 只有学习轮次会进入练习；弱项学习不覆盖已有的待练内容
    if (session.mode !== 'study' && session.mode !== 'review') {
      return;
    }
    const seed: PracticeSeed = {
      userId: session.userId,
      words: this.host.lastStudyWords.slice(),
      sounds: this.host.lastStudySounds.slice(),
      roundIndex: this.roundIndex,
      roundKind: this.roundKind,
      wordTypes: this.wordTypes.slice()
    };
    this.host.state.practiceSnapshot = practiceSnapshotText(seed, Date.now());
  }

  private saveQuizSnapshot(): void {
    if (this.host.demo) {
      return;
    }
    const quiz = this.host.quiz;
    if (!quiz || quiz.resumable !== true) {
      return;
    }
    const items: QuizItemSeed[] = [];
    for (const item of quiz.items) {
      items.push({ kind: item.question.kind, key: item.question.key, type: item.question.type });
    }
    const content: QuizContent = {
      userId: quiz.userId,
      noRound: quiz.noRound,
      scored: quiz.scored !== false,
      items: items,
      roundIndex: quiz.roundIndex,
      roundKind: quiz.roundKind
    };
    if (quiz.chainDay !== undefined && quiz.chainDay.length > 0) {
      content.chainDay = quiz.chainDay;
    }
    this.host.state.quizSnapshot = quizSnapshotText(content, Date.now());
    // 练习也算“刚学完”的延续：同步续期待练内容，避免中途退出后 Today 入口提前消失
    this.touchPracticeSeed(quiz.userId);
  }

  private touchPracticeSeed(userId: string): void {
    const snapshot = parsePracticeSnapshot(this.host.state.practiceSnapshot);
    if (snapshot === null || !canResumeSnapshot(snapshot.savedAt, Date.now())) {
      return;
    }
    if (snapshot.seed.userId !== userId) {
      return;
    }
    this.host.state.practiceSnapshot = practiceSnapshotText(snapshot.seed, Date.now());
  }

  dropSnapshotsOf(userId: string): void {
    const study = parseStudySnapshot(this.host.state.sessionSnapshot);
    if (study !== null && study.content.userId === userId) {
      this.host.state.sessionSnapshot = '';
    }
    const quiz = parseQuizSnapshot(this.host.state.quizSnapshot);
    if (quiz !== null && quiz.content.userId === userId) {
      this.host.state.quizSnapshot = '';
    }
    const practice = parsePracticeSnapshot(this.host.state.practiceSnapshot);
    if (practice !== null && practice.seed.userId === userId) {
      this.host.state.practiceSnapshot = '';
    }
  }

  // 恢复快照时只洗牌卡片顺序，不改动本轮词集
  private shuffleCards(cards: SessionCard[]): void {
    for (let i = cards.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      const tmp = cards[i];
      cards[i] = cards[j];
      cards[j] = tmp;
    }
  }

  // 恢复内容时进度一律从头：词集沿用快照不变，但卡片顺序重新洗牌，index/results/revealed 重新初始化
  private resumeStudy(userId: string, mode: string): boolean {
    const snapshot = parseStudySnapshot(this.host.state.sessionSnapshot);
    if (snapshot === null) {
      this.host.state.sessionSnapshot = '';
      return false;
    }
    if (!canResumeSnapshot(snapshot.savedAt, Date.now())) {
      this.host.state.sessionSnapshot = '';
      return false;
    }
    const content = snapshot.content;
    if (content.userId !== userId || content.mode !== mode) {
      return false;
    }
    this.host.session = sessionFromContent(content, Date.now());
    if (this.host.session !== null) {
      this.shuffleCards(this.host.session.cards);
      this.host.session.revealed = this.defaultRevealed();
    }
    this.host.lastStudyWords = content.words.slice();
    this.host.lastStudySounds = content.sounds.slice();
    this.roundKind = content.roundKind !== undefined && content.roundKind.length > 0
      ? content.roundKind
      : 'normal';
    this.roundIndex = content.roundIndex !== undefined && content.roundIndex > 0
      ? content.roundIndex
      : nextRoundIndex(this.host.state, userId, todayKey());
    const types: string[] = [];
    const frozen = content.wordTypes;
    if (frozen !== undefined && frozen.length === content.words.length) {
      for (const type of frozen) {
        types.push(type);
      }
    } else {
      // 旧快照没有冻结题型：按整轮均衡补分配，不能逐词按固定顺序落到同一个题型上
      for (const type of this.practiceTypes(userId, content.words)) {
        types.push(type);
      }
    }
    this.wordTypes = types;
    // 快照恢复的轮次没走 startRound：先把行补齐，否则练次与题型进度无处可记
    ensureRoundRows(this.host.state, userId, content.words, content.sounds, todayKey());
    this.host.markItemStatesDirty();
    this.host.markPhonemeStatesDirty();
    return true;
  }

  // 恢复题目内容时沿用冻结题型，作答进度清零
  private resumeQuiz(userId: string): boolean {
    const snapshot = parseQuizSnapshot(this.host.state.quizSnapshot);
    if (snapshot === null) {
      this.host.state.quizSnapshot = '';
      return false;
    }
    if (!this.canResumeQuizContent(snapshot.content, snapshot.savedAt, Date.now())) {
      this.host.state.quizSnapshot = '';
      return false;
    }
    const content = snapshot.content;
    if (content.userId !== userId) {
      return false;
    }
    // 轮次必须对得上：否则上一轮没清干净的题目会被当成「刚学完这一轮的练习」端上来
    // （实测：第 2 轮学习后点练习，恢复的是第 1 轮的 11 道具题）
    if (content.roundIndex !== undefined && content.roundIndex > 0 &&
      this.roundIndex > 0 && content.roundIndex !== this.roundIndex) {
      this.host.state.quizSnapshot = '';
      return false;
    }
    const questions: QuizQuestion[] = [];
    // 恢复时题型已冻结，只有素材不足的卡会降级：按本轮已重建的题型统计决定降到哪一个
    const used: Map<string, number> = new Map<string, number>();
    for (const seed of content.items) {
      if (seed.kind === ItemKind.PHONEME) {
        const seedType = seed.type !== undefined && PHONEME_QUIZ_TYPES.includes(seed.type)
          ? seed.type : PHONEME_SOUND_TYPE;
        const question = buildPhonemeQuestionOfType(this.host.state, userId, seed.key, seedType);
        if (question) {
          questions.push(question);
        }
        continue;
      }
      const frozen = seed.type === undefined ? '' : seed.type;
      const target = frozen.length > 0 ? frozen : this.typeFor(userId, seed.key);
      const question = this.wordQuestionFor(userId, seed.key, target, this.fallbackOrder(used));
      if (question) {
        questions.push(question);
        used.set(question.type, (used.get(question.type) || 0) + 1);
      }
    }
    // 词条缺失导致内容无法完整重建时，放弃恢复，交给入口重新出题
    if (questions.length !== content.items.length) {
      this.host.state.quizSnapshot = '';
      return false;
    }
    this.dedupeShadowQuestions(userId, questions);
    const index = content.roundIndex !== undefined && content.roundIndex > 0
      ? content.roundIndex
      : this.roundIndex;
    const kind = content.roundKind !== undefined && content.roundKind.length > 0
      ? content.roundKind
      : 'normal';
    this.host.quiz = this.newQuizSession(userId, shuffleAndSpace(questions), content.noRound, index, kind,
      content.chainDay === undefined ? '' : content.chainDay, content.scored !== false);
    this.host.quiz.resumable = true;
    // 恢复题目时同样要保行：同一天从快照接着练是常态，缺行就是整轮「Today ×0」
    const words: string[] = [];
    const sounds: string[] = [];
    for (const seed of content.items) {
      if (seed.kind === ItemKind.PHONEME) {
        sounds.push(seed.key);
      } else {
        words.push(seed.key);
      }
    }
    ensureRoundRows(this.host.state, userId, words, sounds, todayKey());
    this.host.markItemStatesDirty();
    this.host.markPhonemeStatesDirty();
    return true;
  }

  // 巩固会话跟着链活着：链还能练就允许恢复，不按日历天作废。
  // 普通学习/练习仍限当天，否则旧的待练内容会跨天冒出来。
  private canResumeQuizContent(content: QuizContent, savedAt: number, now: number): boolean {
    const chainDay = content.chainDay;
    const round = content.roundIndex;
    if (content.roundKind === 'consolidation' && chainDay !== undefined &&
      chainDay.length > 0 && round !== undefined && round > 0) {
      const chain = chainForRound(this.host.state, content.userId, chainDay, round);
      return chain !== undefined && chainActionable(chain);
    }
    return canResumeSnapshot(savedAt, now);
  }

  // 练习只允许出现本轮学过的词：学习卡没出过的词不能溜进练习
  private questionsWithinStudy(questions: QuizQuestion[]): boolean {
    const study = new Set<string>(this.host.lastStudyWords);
    for (const question of questions) {
      if (question.kind !== ItemKind.WORD) {
        continue;
      }
      if (!study.has(question.key)) {
        return false;
      }
    }
    return true;
  }

  // 学完那一轮后当天内再练习：沿用同一批单词与音标，不额外混入弱项词
  private validPracticeSeed(userId: string): PracticeSeed | null {
    const snapshot = parsePracticeSnapshot(this.host.state.practiceSnapshot);
    if (snapshot === null) {
      this.host.state.practiceSnapshot = '';
      return null;
    }
    if (!canResumeSnapshot(snapshot.savedAt, Date.now())) {
      this.host.state.practiceSnapshot = '';
      return null;
    }
    const seed = snapshot.seed;
    if (seed.userId !== userId) {
      return null;
    }
    if (seed.words.length === 0 && seed.sounds.length === 0) {
      return null;
    }
    // 轮次对不上说明这不是当前这一轮的待练内容（上一轮退出时没清干净），丢弃
    if (seed.roundIndex !== undefined && seed.roundIndex > 0 &&
      (seed.roundIndex !== this.roundIndex || seed.roundKind !== this.roundKind)) {
      this.host.state.practiceSnapshot = '';
      return null;
    }
    return seed;
  }

  private startPracticeFromSeed(userId: string, seed: PracticeSeed): string {
    this.host.lastStudyWords = seed.words.slice();
    this.host.lastStudySounds = seed.sounds.slice();
    this.roundKind = seed.roundKind !== undefined && seed.roundKind.length > 0 ? seed.roundKind : 'normal';
    this.roundIndex = seed.roundIndex !== undefined && seed.roundIndex > 0 ? seed.roundIndex : this.roundIndex;
    const questions: QuizQuestion[] = [];
    const frozenTypes = seed.wordTypes;
    const types = this.practiceTypes(userId, seed.words);
    const used: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < seed.words.length; i++) {
      const frozen = frozenTypes !== undefined && frozenTypes.length === seed.words.length
        ? frozenTypes[i]
        : '';
      const usable = frozen.length > 0 && !this.disabledTypes().includes(frozen);
      const target = usable
        ? frozen
        : (i < types.length ? types[i] : this.typeFor(userId, seed.words[i]));
      const question = this.wordQuestionFor(userId, seed.words[i], target, this.fallbackOrder(used));
      if (question) {
        questions.push(question);
        used.set(question.type, (used.get(question.type) || 0) + 1);
      }
    }
    for (const question of this.phonemeQuestionsOf(userId, seed.sounds)) {
      questions.push(question);
    }
    this.dedupeShadowQuestions(userId, questions);
    // 练习只允许出现本轮学过的词：出题路径一旦绕开 lastStudyWords，这里直接拦住
    if (questions.length === 0 || !this.questionsWithinStudy(questions)) {
      return REASON_NO_LEARNED;
    }
    // 从种子开练也是恢复类路径：先把行补齐，否则练次与题型进度无处可记
    ensureRoundRows(this.host.state, userId, seed.words, seed.sounds, todayKey());
    this.host.markItemStatesDirty();
    this.host.markPhonemeStatesDirty();
    this.host.quiz = this.newQuizSession(userId, shuffleAndSpace(questions), false,
      this.roundIndex, this.roundKind);
    this.host.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.host.save();
    return REASON_NONE;
  }

  // 弱项：毕业分为负的词，失败轮次多的优先
  private weakWordKeysOf(userId: string, limit: number): string[] {
    const keys: string[] = [];
    for (const key of weakWordKeys(this.host.state, userId, this.disabledTypes(), limit, todayKey())) {
      if (!findEntry(this.host.state, key)) {
        continue;
      }
      keys.push(key);
    }
    return keys;
  }

  // 弱项学习：毕业分为负的词，不限制学习次数，也不消耗每日轮次
  startWeakStudy(userId: string): number {
    if (this.resumeStudy(userId, 'weak') && this.host.session !== null) {
      return this.host.session.cards.length;
    }
    const cards: SessionCard[] = [];
    for (const key of this.weakWordKeysOf(userId, 10)) {
      const card = this.cardFor(ItemKind.WORD, key);
      if (card) {
        cards.push(card);
      }
    }
    if (cards.length === 0) {
      return 0;
    }
    this.host.session = {
      userId: userId,
      mode: 'weak',
      cards: cards,
      index: 0,
      revealed: false,
      results: [],
      startedAt: Date.now()
    };
    // 新开一轮学习内容，之前未完成的练习/待练内容都不再适用
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.host.save();
    return cards.length;
  }

  // 收藏夹学习：从选中单词开始的一段词做成学习卡，学完由调用方接着开练习，不计每日轮次
  startPinnedStudy(userId: string, keys: string[]): number {
    const cards: SessionCard[] = [];
    for (const key of keys) {
      const card = this.cardFor(ItemKind.WORD, key);
      if (card) {
        cards.push(card);
      }
    }
    if (cards.length === 0) {
      return 0;
    }
    this.host.session = {
      userId: userId,
      mode: 'weak',
      cards: cards,
      index: 0,
      revealed: this.defaultRevealed(),
      results: [],
      startedAt: Date.now()
    };
    this.host.lastStudyWords = [];
    this.host.lastStudySounds = [];
    for (const card of cards) {
      if (card.kind === ItemKind.WORD) {
        this.host.lastStudyWords.push(card.key);
      }
    }
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.host.save();
    return cards.length;
  }

  // 当天日初始化：先结算过去的学习天数，再定下当天音标集合；每轮与页面挂载都可重复调用
  beginDay(userId: string, now: number = Date.now()): void {
    if (this.host.demo) {
      return;
    }
    const state = this.host.state;
    const day = todayKey();
    const dayState = getDayState(state, userId, day);
    const cfg = dailySettings(state, userId);
    // 建池前先清掉源词库里已经不存在的词留下的进度行：
    // 它们出不了学习卡，却会被当成未毕业词反复排进轮次（实测一次带出了 11 个幽灵词）。
    // 幂等且只扫该用户的 item_state，不带「当天首次建池」的前置条件，否则今天已建池就再也不清。
    this.purgeMissingWords(userId);
    if (settlePhonemeDays(state, userId, day) > 0) {
      this.host.markPhonemeStatesDirty();
    }
    const count = cfg.phonemeEnabled ? Math.max(0, Math.floor(cfg.phonemesPerDay)) : 0;
    ensureDailyPhonemes(state, userId, dayState, count);
    // 当天固定学习池：进当天就定下来，之后每轮只从池里取
    const firstBuild = dayState.poolReady !== 1;
    const pool = ensureDailyPool(state, userId, day, now, this.disabledTypes());
    // 进池清零：只在当天第一次建好池时执行，且只清「今天新进池」的词，
    // 连续多日留在池中的词保留累计练次（否则每天都会从同一题型重新开始）
    if (firstBuild && this.resetEnteringPoolProgress(userId, day, pool.words) > 0) {
      this.host.markTypeScoresDirty();
    }
    this.host.save();
  }

  // 词从「不在池」变成「在池」时，把它的题型练次归零：返回被清零的词数。
  // 判定用的是上一个有池记录的日子，因此出池后再被抽回来的词会重新从 0 开始
  private resetEnteringPoolProgress(userId: string, day: string, pool: string[]): number {
    if (pool.length === 0) {
      return 0;
    }
    const state = this.host.state;
    let prevDate = '';
    for (const item of state.days) {
      if (item.userId !== userId || item.date >= day || item.poolWords === undefined) {
        continue;
      }
      if (item.date > prevDate) {
        prevDate = item.date;
      }
    }
    const prev: Set<string> = new Set<string>();
    if (prevDate.length > 0) {
      for (const item of state.days) {
        if (item.userId !== userId || item.date !== prevDate || item.poolWords === undefined) {
          continue;
        }
        for (const key of item.poolWords) {
          prev.add(key);
        }
      }
    }
    const entering: string[] = [];
    for (const key of pool) {
      if (!prev.has(key)) {
        entering.push(key);
      }
    }
    resetPoolTypeProgress(state, userId, entering);
    return entering.length;
  }

  // 清掉「源词库里找不到词条」的进度行：学习词库引用了缺词时，
  // 这些行出不了学习卡，但会被当成未毕业词排进轮次，造成「练习里出现没学过的词」。
  purgeMissingWords(userId: string): number {
    if (this.host.demo) {
      return 0;
    }
    const state = this.host.state;
    const missing: Set<string> = new Set<string>();
    for (const item of state.itemStates) {
      if (item.userId !== userId) {
        continue;
      }
      if (findEntry(state, item.wordKey) === undefined) {
        missing.add(item.wordKey);
      }
    }
    if (missing.size === 0) {
      return 0;
    }
    state.itemStates = state.itemStates.filter((item: ItemState) =>
      !(item.userId === userId && missing.has(item.wordKey)));
    state.typeScores = state.typeScores.filter((row: TypeScore) =>
      !(row.userId === userId && missing.has(row.wordKey)));
    this.host.markItemStatesDirty();
    this.host.markTypeScoresDirty();
    return missing.size;
  }

  // 一轮学习：按当前轮次生成内容并冻结题型，同时完成 show_count 与音标计数
  private startRound(userId: string, mode: string, includeNew: boolean): PlanResult {
    const now = Date.now();
    const state = this.host.state;
    const day = todayKey();
    // 跨天重置学习池之前先结算上一段：天数衰减必须在组卡之前完成，
    // 否则刚跨天的新一轮还会看到昨天没答对的词停在旧天数上
    this.settleToday(userId, now);
    this.beginDay(userId, now);
    const dayState = getDayState(state, userId, day);
    const cfg = dailySettings(state, userId);
    const roundIndex = nextRoundIndex(state, userId, day);
    // 当日轮次上限：用完就不再开新轮。巩固、弱项学习、列表练习不占轮次，不受此限
    if (roundIndex > cfg.maxSessionsPerDay) {
      return { cards: [], reason: REASON_ROUNDS_DONE };
    }
    const candidates: string[] = includeNew ? newWordCandidates(state, userId) : [];
    const plan = buildRoundPlan(state, userId, now, roundIndex, candidates, this.disabledTypes(),
      dayState.phonemes, undefined, dayState.newIntroduced);
    // 新一轮抽查周期：满 100 的词被抽进当天池子时才把分数归零。
    // 满 100 本身已在结算时升级并进入冷却，这里再把分数清掉。
    this.resetPoolSpotScores(userId, now);
    // 新词定额按已引入数推进：不累加的话下一轮会把同一批新词再引一次。
    // 先不累加：下面按「真正能出卡的词」重算，出不了卡的缺词不该占新词名额。
    if (plan.words.length === 0 && plan.phonemes.length === 0) {
      if (allUnitsGraduated(state, userId)) {
        return { cards: [], reason: REASON_ALL_DONE };
      }
      // 池内再排不出任何卡：就是今天的词练完了。轮次额度还有也不再开空轮。
      return { cards: [], reason: REASON_DAY_DONE };
    }
    // 整轮一次性分配题型：逐卡取本词 passCount 最少的题型，并避开本轮已抽得最多的题型
    const allowed = enabledTypes(this.disabledTypes());
    const types: string[] = this.practiceTypes(userId, plan.words);
    // 先算出真正能出卡的词与音标，再拿去记账：出不了卡的词不能建 item_state，
    // 否则它会变成「有进度却没学过」的幽灵词，被后续轮次当成未毕业词反复排进来。
    const cards: SessionCard[] = [];
    const shownWords: string[] = [];
    const shownTypes: string[] = [];
    for (let i = 0; i < plan.words.length; i++) {
      const key = plan.words[i];
      const card = this.cardFor(ItemKind.WORD, key);
      if (!card) {
        continue;
      }
      cards.push(card);
      shownWords.push(key);
      shownTypes.push(i < types.length ? types[i] : (allowed.length === 0 ? 'audio' : ''));
    }
    const shownSounds: string[] = [];
    for (const symbol of plan.phonemes) {
      const card = this.cardFor(ItemKind.PHONEME, symbol);
      if (!card) {
        continue;
      }
      cards.push(card);
      shownSounds.push(symbol);
    }
    if (cards.length === 0) {
      // 计划里有词但一个都出不了卡：当成今天没内容，不建行也不占轮次
      return { cards: [], reason: REASON_NO_LEARNED };
    }
    for (const key of shownWords) {
      for (const type of WORD_QUIZ_TYPES) {
        if (typeScoreOf(state, userId, key, type) === undefined) {
          ensureTypeScore(state, userId, key, type);
          this.host.markTypeScoresDirty();
        }
      }
    }
    const playableNew = plan.newWords.filter((key: string) => shownWords.includes(key));
    dayState.newIntroduced += playableNew.length;
    // 出题计数只做一次：放弃后重开同一轮不会重复加 show_count；建行不受此限制
    const countedRound = claimRoundCount(state, userId, day, roundIndex, 'normal', 'plan');
    markRoundWords(state, userId, shownWords, playableNew, day, now, countedRound);
    if (countedRound) {
      markPhonemeShown(state, userId, shownSounds, now);
      markPhonemeShownInDay(dayState, shownSounds);
      this.host.markPhonemeStatesDirty();
    }
    // markRoundWords 与 markPhonemeShown 都会建行或写 show_count/last_at
    this.host.markItemStatesDirty();
    this.host.session = {
      userId: userId,
      mode: mode,
      cards: cards,
      index: 0,
      revealed: this.defaultRevealed(),
      results: [],
      startedAt: now
    };
    // 练习只允许学本轮真正出过卡的内容：记录卡片而不是计划，
    // 计划里被丢掉的词不能溜进练习
    this.host.lastStudyWords = shownWords;
    this.host.lastStudySounds = shownSounds;
    this.roundIndex = roundIndex;
    this.roundKind = 'normal';
    this.wordTypes = shownTypes;
    // 新开一轮学习内容，之前未完成的练习/待练内容都不再适用
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.host.save();
    return { cards: cards, reason: REASON_NONE };
  }

  // allowResume=false 用于用户显式从某个单元进入：此时不应恢复上一轮的学习快照
  // 从某个单元直接进入学习：当天池若是别的词库/单元建的（与这个单元没有任何交集），
  // 就地重建，让「学习这个单元」真的只学这个单元。已作答成绩、进度与毕业状态都保留。
  prepareUnitStudy(userId: string, libraryId: string, unitId: string): void {
    if (this.host.demo) {
      return;
    }
    const dayState = getDayState(this.host.state, userId, todayKey());
    if (dayState.poolReady !== 1) {
      return;
    }
    const unit = findUnit(this.host.state, userId, libraryId, unitId);
    if (unit === undefined || unit.words.length === 0) {
      return;
    }
    const pool: Set<string> = new Set<string>();
    if (dayState.poolWords !== undefined) {
      for (const key of dayState.poolWords) {
        pool.add(key);
      }
    }
    for (const spelling of unit.words) {
      if (pool.has(normWord(spelling))) {
        return;
      }
    }
    // 池里一个本单元的词都没有：按新焦点重新组池，下次开轮时自动重建
    dayState.poolWords = [];
    dayState.poolPhonemes = [];
    dayState.poolReady = 0;
    // 新词名额一并回退：否则重建后新词定额已用完，池里不会再有新词
    dayState.newIntroduced = 0;
    this.host.markRoundsDirty();
    if (this.host.session && this.host.session.userId === userId) {
      this.host.session = null;
    }
    if (this.host.quiz && this.host.quiz.userId === userId) {
      this.host.quiz = null;
    }
    this.host.dropSnapshotsOf(userId);
  }

  startStudy(userId: string, allowResume: boolean = true): PlanResult {
    if (!allowResume) {
      // 即使新计划为空，也作废旧快照，避免之后从 Today 恢复上一单元内容
      this.host.state.sessionSnapshot = '';
      this.host.save();
    }
    if (allowResume && this.resumeStudy(userId, 'study') && this.host.session !== null) {
      return { cards: this.host.session.cards, reason: REASON_NONE };
    }
    return this.startRound(userId, 'study', true);
  }

  // 复习轮：只取旧词与抽查，不引入新词；与普通轮一样计入每日轮次
  startReview(userId: string): PlanResult {
    if (this.resumeStudy(userId, 'study') && this.host.session !== null) {
      return { cards: this.host.session.cards, reason: REASON_NONE };
    }
    return this.startRound(userId, 'study', false);
  }

  // 打开一张学习卡时释义是否已经展开，由「学习卡打开时默认显示释义」决定（按用户解析）
  private defaultRevealed(): boolean {
    return studyMeaningExpandedOf(this.host.state, this.host.state.activeUserId);
  }

  revealCard(): void {
    if (this.host.session) {
      this.host.session.revealed = true;
    }
  }

  // 收起释义：与 revealCard 对称，重新同步卡片时不会又变回已揭示
  unrevealCard(): void {
    if (this.host.session) {
      this.host.session.revealed = false;
    }
  }

  // 答对/答完一张学习卡后推进到下一张；一轮学完时才结算
  async advanceCard(): Promise<boolean> {
    const session = this.host.session;
    if (!session || session.index >= session.cards.length) {
      return true;
    }
    session.results.push(1);
    session.index += 1;
    session.revealed = this.defaultRevealed();
    const done = session.index >= session.cards.length;
    if (done) {
      // 学习完成不等于整轮完成：学习内容快照保留到练习结束，避免中途退出后换词
      this.savePracticeSeed(session);
      if (!this.host.demo) {
        this.host.state.quizSnapshot = '';
      }
      // 弱项学习只更新学习内容，不写入当日学习统计，也不影响每日轮次
      if (session.mode === 'weak') {
        await this.host.persist();
      } else {
        await this.finalizeStudy();
      }
    } else {
      this.saveStudySnapshot();
      await this.host.persist();
    }
    return done;
  }

  private async finalizeStudy(): Promise<void> {
    if (this.host.demo) {
      return;
    }
    const session = this.host.session;
    if (!session) {
      return;
    }
    advanceCursorIfGraduated(this.host.state, session.userId, Date.now());
    this.host.syncNotices();
    await this.host.persist();
    this.host.publishCard();
  }

  clearSession(): void {
    this.host.session = null;
  }

  // 刚学完那一轮的练习：单词与音标混成一个队列；再并进最多 5 个弱项词
  startPractice(userId: string): string {
    if (this.resumeQuiz(userId)) {
      return REASON_NONE;
    }
    const seed = this.validPracticeSeed(userId);
    if (seed !== null) {
      const reason = this.startPracticeFromSeed(userId, seed);
      if (reason === REASON_NONE) {
        return reason;
      }
      // 待练词条已不可用：丢弃快照，退回正常出题
      this.host.state.practiceSnapshot = '';
    }
    const words = this.host.lastStudyWords.slice();
    const sounds = this.host.lastStudySounds.slice();
    if (words.length === 0 && sounds.length === 0) {
      // 没有刚学完的那一轮时，不去拉取其它轮的已学词，保证练习对象只来自本轮
      return REASON_NO_LEARNED;
    }
    const questions: QuizQuestion[] = [];
    const types = this.practiceTypes(userId, words);
    const used: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < words.length; i++) {
      const target = i < types.length ? types[i] : this.typeFor(userId, words[i]);
      const question = this.wordQuestionFor(userId, words[i], target, this.fallbackOrder(used));
      if (question) {
        questions.push(question);
        used.set(question.type, (used.get(question.type) || 0) + 1);
      }
    }
    for (const question of this.phonemeQuestionsOf(userId, sounds)) {
      questions.push(question);
    }
    this.dedupeShadowQuestions(userId, questions);
    if (questions.length === 0 || !this.questionsWithinStudy(questions)) {
      return REASON_NO_LEARNED;
    }
    this.host.quiz = this.newQuizSession(userId, shuffleAndSpace(questions), false,
      this.roundIndex, this.roundKind);
    this.host.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.host.save();
    return REASON_NONE;
  }

  startQuiz(userId: string): string {
    if (this.resumeQuiz(userId)) {
      return REASON_NONE;
    }
    // 当日轮次上限：用完就不再开新轮（与 startRound 同口径）
    const quizRound = nextRoundIndex(this.host.state, userId, todayKey());
    if (quizRound > dailySettings(this.host.state, userId).maxSessionsPerDay) {
      return REASON_ROUNDS_DONE;
    }
    // 只练本轮学过的词：没有本轮内容就明确告知，不再回退到全库出题。
    // 毕业词少时本轮会固定追加抽查词，因此不再截前 10 个
    const recent = this.host.lastStudyWords.slice();
    if (recent.length === 0) {
      return REASON_NO_LEARNED;
    }
    const questions: QuizQuestion[] = [];
    const types = this.practiceTypes(userId, recent);
    const used: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < recent.length; i++) {
      const target = i < types.length ? types[i] : this.typeFor(userId, recent[i]);
      const question = this.wordQuestionFor(userId, recent[i], target, this.fallbackOrder(used));
      if (question) {
        questions.push(question);
        used.set(question.type, (used.get(question.type) || 0) + 1);
      }
    }
    this.dedupeShadowQuestions(userId, questions);
    if (questions.length === 0 || !this.questionsWithinStudy(questions)) {
      return REASON_NO_LEARNED;
    }
    this.roundIndex = quizRound;
    this.roundKind = 'normal';
    this.host.quiz = this.newQuizSession(userId, shuffleAndSpace(questions), false,
      this.roundIndex, this.roundKind);
    this.host.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.host.save();
    return REASON_NONE;
  }

  startWeakQuiz(userId: string): string {
    const keys = this.weakWordKeysOf(userId, 8);
    const built = buildQuizForKeys(this.host.state, userId, keys, this.disabledTypes());
    this.dedupeShadowQuestions(userId, built.questions);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 弱项练习每次重新出题，不写内容快照；顺序本身无意义，同样把相邻跟读拆开
    // 弱项练习属于轮次外的练习：不计入当日得分
    this.host.quiz = this.newQuizSession(userId, spaceShadowQuestions(built.questions), false, 1, 'normal',
      '', false);
    return REASON_NONE;
  }

  // 图表页的快捷复习：只练习选中日期到期的词，临时队列，不计入今日轮次
  startQuickReview(userId: string, keys: string[]): string {
    const built = buildQuizForKeys(this.host.state, userId, keys, this.disabledTypes());
    this.dedupeShadowQuestions(userId, built.questions);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 快捷复习每次重新出题，不写内容快照
    this.host.quiz = this.newQuizSession(userId, shuffleAndSpace(built.questions), true);
    return REASON_NONE;
  }

  // 记录页一键生成练习：从指定卡片往后的一段条目，单词与音标混在同一队列，不计入今日轮次
  startMixedPractice(userId: string, items: CardTarget[]): string {
    const built = buildMixedQuiz(this.host.state, userId, items, this.disabledTypes(),
      this.phonemeTypeFor(userId));
    this.dedupeShadowQuestions(userId, built.questions);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 保留传入顺序：用户期望“从这张卡往后”依次练习
    this.host.quiz = this.newQuizSession(userId, built.questions, true);
    return REASON_NONE;
  }

  private newQuizSession(userId: string, questions: QuizQuestion[], noRound: boolean = false,
    roundIndex: number = 1, roundKind: string = 'normal', chainDay: string = '',
    scored: boolean = true): QuizSession {
    // 新会话开始：上一轮没来得及展示的达标提示不能串到这一轮
    this.graduationHits = [];
    const items: QuizItem[] = [];
    for (const question of questions) {
      items.push({ question: question, attempts: 0, firstTry: -1, resolved: false });
    }
    const session: QuizSession = {
      userId: userId,
      items: items,
      index: 0,
      answered: false,
      picked: -1,
      typed: '',
      reviewing: null,
      roundDone: false,
      noRound: noRound,
      scored: scored,
      startedAt: Date.now(),
      roundIndex: roundIndex,
      roundKind: roundKind,
      practiceMark: Date.now() * 1000 + this.nextPracticeSeq()
    };
    if (chainDay.length > 0) {
      session.chainDay = chainDay;
    }
    return session;
  }

  private nextPracticeSeq(): number {
    this.practiceSeq += 1;
    return this.practiceSeq % 1000;
  }

  // 抽查词满 100 就完成了一轮巩固，分数不在结算时清零（否则刚答对就看到 0），
  // 而是在它下一次被抽进学习池时重置。冷却期内的词照旧保留满格，等 7 天后真正重新开始循环。
  private resetPoolSpotScores(userId: string, now: number): void {
    const state = this.host.state;
    const dayState = getDayState(state, userId, todayKey());
    const pool = dayState.poolWords === undefined ? [] : dayState.poolWords;
    if (resetSpotCycleScores(state, userId, pool, now)) {
      this.host.markGraduatedWordsDirty();
    }
  }

  async answerChoice(index: number): Promise<void> {
    const quiz = this.host.quiz;
    if (!quiz || quiz.answered || quiz.reviewing !== null || quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    quiz.picked = index;
    await this.recordQuizAttempt(quiz, item, index === item.question.correctIndex);
  }

  async answerSpelling(text: string): Promise<void> {
    const quiz = this.host.quiz;
    if (!quiz || quiz.answered || quiz.reviewing !== null || quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    quiz.typed = text;
    await this.recordQuizAttempt(quiz, item, normWord(text) === item.question.key);
  }

  // 每次作答都计分：答对加分、答错扣分，分数夹在 [-100,100]。
  // 不限于首次作答：答错后重答答对，两边抵消，等于没白练。
  private applyAnswerScore(userId: string, item: QuizItem, correct: boolean): void {
    if (item.question.kind !== ItemKind.WORD) {
      return;
    }
    const state = this.host.state;
    const key = item.question.key;
    const points = quizPointsOf(state, item.question.type);
    const graduated = graduatedOf(state, userId, key);
    if (graduated !== undefined && graduated.graduated === 1) {
      // 退役词不再计分：否则分数会卡在某个值，既不会满 100 也不会归零
      const level = graduated.graduateCount === undefined ? FIRST_GRADUATE_LEVEL : graduated.graduateCount;
      if (level >= SPOT_RETIRE_LEVEL) {
        return;
      }
      const before = graduated.graduationScore;
      graduated.graduationScore =
        nextGraduationScore(graduated.graduationScore, item.question.type, correct, points);
      this.noteGraduationHit(key, before, graduated.graduationScore, true);
      this.host.markGraduatedWordsDirty();
      return;
    }
    const row = itemStateOf(state, userId, key);
    if (row === undefined) {
      return;
    }
    const before = row.graduationScore;
    row.graduationScore = nextGraduationScore(row.graduationScore, item.question.type, correct, points);
    this.noteGraduationHit(key, before, row.graduationScore, false);
    // 作答过就不再是新词
    row.isNew = 0;
    this.host.markItemStatesDirty();
  }

  // 分数刚满 100：记一条提示事件，练习页答完这道题后立刻弹动画。
  // 已在满分的词不会重复触发（见 crossedScoreMax）
  private noteGraduationHit(word: string, prev: number | undefined, next: number | undefined,
    consolidated: boolean): void {
    if (crossedScoreMax(prev, next)) {
      this.graduationHits.push({ word: word, consolidated: consolidated });
      return;
    }
    // 巩固已经满 100 的毕业词时再答对也跨不了线：照样弹一次恭喜毕业，
    // 只弹提示不动数据（分数、等级、冷却时间都不改）
    if (consolidated) {
      const before = prev === undefined ? 0 : prev;
      const after = next === undefined ? 0 : next;
      if (before >= SCORE_MAX && after >= SCORE_MAX) {
        this.graduationHits.push({ word: word, consolidated: consolidated });
      }
    }
  }

  // 取走待展示的达标提示：练习页每答完一题调用一次
  takeGraduationHits(): GraduationHit[] {
    const hits = this.graduationHits;
    this.graduationHits = [];
    return hits;
  }

  // 逐次作答记入 day_score；音标同时更新掌握分，毕业词分数由 applyAnswerScore 更新
  private tallyDayScore(userId: string, item: QuizItem, correct: boolean, now: number): void {
    const state = this.host.state;
    const quiz = this.host.quiz;
    const roundIndex = quiz !== null && quiz.roundIndex !== undefined ? quiz.roundIndex : 0;
    // 一轮跨零点时整轮归开始那天：按「此刻的今天」拆到两天会让前一天的行永远不被结算
    const roundDay = quiz !== null ? dayKeyOf(quiz.startedAt) : todayKey();
    if (item.question.kind === ItemKind.PHONEME) {
      // 音标分立即更新；day_score 只用来统计当天各音标题型的出场次数
      applyPhonemeResult(state, userId, item.question.key, correct, now,
        quizPointsOf(state, item.question.type));
      tallyAttempt(state, userId, roundDay, 'phoneme', item.question.key, item.question.type, correct,
        roundIndex);
      this.host.markPhonemeStatesDirty();
      this.host.markDayScoresDirty();
      return;
    }
    const word = graduatedOf(state, userId, item.question.key);
    if (word && word.graduated === 1) {
      // 毕业词分数走毕业表，不进当日结算，避免重建 item_state
      return;
    }
    tallyAttempt(state, userId, roundDay, 'word', item.question.key, item.question.type, correct,
      roundIndex);
    // 题型完成量在 recordTypeVolume 统一记，这里不重复累加
    this.host.markDayScoresDirty();
  }

  // 结算页的「今日题型完成量」：轮末 settleDay 会把 day_score 的 correct/wrong 清零，
  // 因此累计量单独写进 DayState.typeVolumes，每次作答累加一次
  private countTypeVolume(state: AppState, userId: string, day: string, type: string): void {
    if (type.length === 0 || type === UNAVAILABLE_TYPE) {
      return;
    }
    const dayState = getDayState(state, userId, day);
    dayState.typeVolumes = bumpTypeVolume(dayState.typeVolumes, type);
  }

  // 当日题型量的唯一写入口：不分单词/音标、不分是否计分轮次、不分是否毕业词，
  // 每次作答都记一次，与「今日音标」口径一致；说明卡不算题，仍由 countTypeVolume 过滤
  private recordTypeVolume(userId: string, item: QuizItem): void {
    const quiz = this.host.quiz;
    const day = quiz !== null ? dayKeyOf(quiz.startedAt) : todayKey();
    const type = item.question.type;
    this.countTypeVolume(this.host.state, userId, day, type);
    // 词的作答次数按「词 + 题型」累计：答错、重试都算，进池时归零，
    // 结算页的题型统计直接汇总这份数据
    if (item.question.kind !== ItemKind.WORD || type.length === 0 || type === UNAVAILABLE_TYPE) {
      return;
    }
    const score = ensureTypeScore(this.host.state, userId, item.question.key, type);
    score.practiceCount = (score.practiceCount === undefined ? 0 : score.practiceCount) + 1;
    this.host.markTypeScoresDirty();
  }

  // 每天每词最多练 DAILY_PRACTICE_LIMIT 次：按会话记一次出场，抽卡时据此过滤。
  // 不计轮次的练习（记录页、弱项）不走日结算，但同样占这个额度；音标也算一份
  private countPractice(userId: string, item: QuizItem): void {
    const quiz = this.host.quiz;
    const day = quiz !== null ? dayKeyOf(quiz.startedAt) : todayKey();
    const mark = quiz !== null && quiz.practiceMark !== undefined ? quiz.practiceMark : 0;
    if (item.question.kind === ItemKind.PHONEME) {
      const current = phonemeStateOf(this.host.state, userId, item.question.key);
      if (current !== undefined) {
        countPhonemePractice(current, day, mark);
        this.host.markPhonemeStatesDirty();
      }
      return;
    }
    const state = this.host.state;
    const key = item.question.key;
    const word = graduatedOf(state, userId, key);
    if (word && word.graduated === 1) {
      countGraduatedPractice(word, day, mark);
      this.host.markGraduatedWordsDirty();
      return;
    }
    const wordItem = itemStateOf(state, userId, key);
    if (wordItem === undefined) {
      // 兜底自愈：正在练的词必须有一行，否则这一轮的练次被默默吞掉
      if (findEntry(state, key) === undefined) {
        return;
      }
      const created = materializeWord(state, userId, key, day);
      countDailyPractice(created, day, mark);
      this.host.markItemStatesDirty();
      return;
    }
    countDailyPractice(wordItem, day, mark);
    this.host.markItemStatesDirty();
  }

  // 出错计数唯一写入口：每题首次作答记一次，与 noRound 无关（记录页练习也要计入）
  private applyStatCount(userId: string, item: QuizItem, correct: boolean, first: boolean): void {
    if (!first) {
      return;
    }
    const state = this.host.state;
    const key = item.question.key;
    if (item.question.kind === ItemKind.PHONEME) {
      const row = phonemeStateOf(state, userId, key);
      if (row) {
        applyToPhonemeState(row, correct);
        this.host.markPhonemeStatesDirty();
      }
      return;
    }
    const graduated = graduatedOf(state, userId, key);
    if (graduated) {
      applyToGraduatedWord(graduated, correct);
      this.host.markGraduatedWordsDirty();
      return;
    }
    const row = itemStateOf(state, userId, key);
    if (!row) {
      // 池内练习时词条可能已被删除：静默跳过，不凭空造行
      return;
    }
    applyToItemState(row, correct);
    this.host.markItemStatesDirty();
  }

  // 进度清零写一条消息：分数掉到最低或断档退化，用户需要知道词回到了学习列表
  private logDowngrade(wordKey: string): void {
    const zh = this.host.state.settings.uiLanguage === 'zh';
    this.host.logMessage('progress',
      zh ? `「${wordKey}」进度已清零` : `"${wordKey}" was reset`,
      zh ? '这个词要重新走一遍题型与天数。'
        : 'This word starts over from the first type.');
  }

  // 抽查分数满 100 就是完成一轮巩固：等级 +1、分数归零、7 天后才会再抽到。
  // 不给这条消息的话，记录页上「刚答对却显示 0 分」看起来就像没加分。
  private logRegraduate(userId: string, wordKey: string): void {
    const zh = this.host.state.settings.uiLanguage === 'zh';
    const word = graduatedOf(this.host.state, userId, wordKey);
    const level = word === undefined || word.graduateCount === undefined ? 0 : word.graduateCount;
    const times = Math.max(1, level - 1);
    this.host.logMessage('progress',
      zh ? `「${wordKey}」完成第 ${times} 次巩固` : `"${wordKey}" · check ${times} done`,
      zh ? '抽查分数已从 0 重新累积，7 天后会再抽查。'
        : 'Spot-check score restarts from 0; it comes back in 7 days.');
  }

  // 每次作答都刷新「最近作答时间」：记录页按这个时间倒序排列。
  // 只靠开卡时间会让同一轮的卡片共享同一个时间戳，练习顺序在记录里体现不出来。
  private touchAnswerTime(userId: string, item: QuizItem, now: number): void {
    const state = this.host.state;
    const key = item.question.key;
    if (item.question.kind === ItemKind.PHONEME) {
      const row = phonemeStateOf(state, userId, key);
      if (row !== undefined) {
        row.lastAt = now;
        this.host.markPhonemeStatesDirty();
      }
      return;
    }
    const graduated = graduatedOf(state, userId, key);
    if (graduated !== undefined && graduated.graduated === 1) {
      // 毕业词有自己的 lastAt：不能动 lastCheckAt，那是抽查冷却的起算点
      graduated.lastAt = now;
      this.host.markGraduatedWordsDirty();
      return;
    }
    const row = itemStateOf(state, userId, key);
    if (row !== undefined) {
      row.lastAt = now;
      this.host.markItemStatesDirty();
    }
  }

  // 只有首次作答计入记忆；答错后进入学习卡复习，错题随机插回剩余题目中
  private async recordQuizAttempt(quiz: QuizSession, item: QuizItem, correct: boolean): Promise<void> {
    const now = Date.now();
    item.attempts += 1;
    if (item.attempts === 1) {
      item.firstTry = correct ? 1 : 0;
    }
    if (!this.host.demo) {
      // 只有轮次内的练习能改动分数与记忆曲线；记录页/错词本/弱项/收藏的练习只看题不改分
      const scored = !quiz.noRound && quiz.scored !== false;
      if (scored) {
        this.applyAnswerScore(quiz.userId, item, correct);
        this.applyStatCount(quiz.userId, item, correct, item.attempts === 1);
      }
      // 练次额度照记：否则轮次外练习可以无限刷同一批词
      this.countPractice(quiz.userId, item);
      this.touchAnswerTime(quiz.userId, item, now);
      // 答过就算一次当日题型量：记录页/错词本/弱项/快捷复习等轮次外练习同样计入
      this.recordTypeVolume(quiz.userId, item);
      if (scored) {
        this.tallyDayScore(quiz.userId, item, correct, now);
      }
    }
    if (correct) {
      item.resolved = true;
      quiz.answered = true;
      this.saveQuizSnapshot();
      await this.host.persist();
      // 最后一题处理完立即结算并落盘：之后即使直接退出，本轮也算完成
      await this.ensureRoundCompleted();
      return;
    }
    // 答错不自动跳学习卡：由结果层对照展示，卡链接由用户自己点
    quiz.answered = true;
    if (item.attempts >= 3) {
      // 第三次答错：不再入队，但保留在列表里用于最后的小结统计
      item.resolved = true;
    }
    // 重排与推进都交给 nextQuestion：答错后题目原地不动，反馈才能落在同一道题上
    this.saveQuizSnapshot();
    await this.host.persist();
    // 第三次答错也算这题处理完；若是最后一题，同样立即结算
    await this.ensureRoundCompleted();
  }

  // 学习卡复习结束，继续后面的练习；返回是否已经完成
  async continueQuizReview(): Promise<boolean> {
    const quiz = this.host.quiz;
    if (!quiz || quiz.reviewing === null) {
      return true;
    }
    quiz.reviewing = null;
    quiz.answered = false;
    quiz.picked = -1;
    quiz.typed = '';
    if (quiz.index >= quiz.items.length) {
      await this.finalizeQuiz(quiz);
      return true;
    }
    this.prepareQuizItem(quiz);
    this.saveQuizSnapshot();
    return false;
  }

  async nextQuestion(): Promise<boolean> {
    const quiz = this.host.quiz;
    if (!quiz) {
      return true;
    }
    const current = quiz.index < quiz.items.length ? quiz.items[quiz.index] : null;
    if (current !== null && current.question.type === UNAVAILABLE_TYPE) {
      // 说明卡只需读完：标成已处理，避免它卡住整轮结算
      current.resolved = true;
    }
    if (current !== null && awaitsRetry(quiz.answered, current)) {
      // 答错待重试：当前位置由后一题接手，错题随机插回后面
      quiz.items = requeueAfterWrong(quiz.items, quiz.index, Math.random);
    } else {
      quiz.index += 1;
    }
    quiz.answered = false;
    quiz.picked = -1;
    quiz.typed = '';
    if (quiz.index >= quiz.items.length) {
      await this.finalizeQuiz(quiz);
      return true;
    }
    this.prepareQuizItem(quiz);
    this.saveQuizSnapshot();
    return false;
  }

  // 重试的题沿用原题型，选项重新洗牌
  private prepareQuizItem(quiz: QuizSession): void {
    if (quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    if (item.attempts > 0) {
      item.question = rebuildQuestion(this.host.state, quiz.userId, item.question);
    }
  }

  // 记录本轮学过的条目，供记录页按轮次回看；同一用户只保留最近若干轮
  private recordRound(quiz: QuizSession): void {
    const items: CardTarget[] = [];
    const seen: Set<string> = new Set<string>();
    for (const item of quiz.items) {
      if (item.question.type === UNAVAILABLE_TYPE) {
        continue;
      }
      const id = `${item.question.kind}|${item.question.key}`;
      if (seen.has(id)) {
        continue;
      }
      seen.add(id);
      items.push({ kind: item.question.kind, key: item.question.key });
    }
    if (items.length === 0) {
      return;
    }
    const startedAt = quiz.startedAt > 0 ? quiz.startedAt : Date.now();
    this.host.state.roundLogs.push({
      id: `${quiz.userId}|${startedAt}`,
      userId: quiz.userId,
      startedAt: startedAt,
      items: items
    });
    const mine: RoundLog[] = this.host.state.roundLogs.filter((r: RoundLog) => r.userId === quiz.userId);
    // 每人只保留最近 200 轮，避免记录无限增长
    const limit = 200;
    if (mine.length > limit) {
      mine.sort((a: RoundLog, b: RoundLog) => b.startedAt - a.startedAt);
      const keep: Set<string> = new Set<string>();
      for (let i = 0; i < limit; i++) {
        keep.add(mine[i].id);
      }
      this.host.state.roundLogs = this.host.state.roundLogs.filter(
        (r: RoundLog) => r.userId !== quiz.userId || keep.has(r.id));
    }
    this.host.markRoundsDirty();
  }

  // 本轮条目去重后的卡片列表，用于第 1 轮结束后的整轮巩固
  private roundCardsOf(quiz: QuizSession): CardTarget[] {
    const cards: CardTarget[] = [];
    const seen: Set<string> = new Set<string>();
    for (const item of quiz.items) {
      // 说明卡不是本轮实际练过的内容，不能进巩固链
      if (item.question.type === UNAVAILABLE_TYPE) {
        continue;
      }
      const id = `${item.question.kind}|${item.question.key}`;
      if (seen.has(id)) {
        continue;
      }
      seen.add(id);
      cards.push({ kind: item.question.kind, key: item.question.key });
    }
    return cards;
  }

  // 本轮音标题型：巩固沿用同一题型，避免跟读轮变成辨音轮
  private quizPhonemeType(quiz: QuizSession): string {
    for (const item of quiz.items) {
      if (item.question.kind === ItemKind.PHONEME) {
        return item.question.type;
      }
    }
    return PHONEME_SOUND_TYPE;
  }

  private async finalizeQuiz(quiz: QuizSession): Promise<void> {
    if (this.host.demo) {
      quiz.roundDone = true;
      return;
    }
    // 小结与“最后一题即时结算”都会调用，结算过就不再重复写盘/推卡片
    if (quiz.roundDone) {
      return;
    }
    this.host.state.quizSnapshot = '';
    // 只有主练习消费待练内容；弱项/快捷复习不应删掉刚学完那一批的种子
    if (quiz.resumable === true) {
      this.host.state.practiceSnapshot = '';
      // 学习 + 练习都结束才算整轮完成：学习内容快照此时才失效
      this.host.state.sessionSnapshot = '';
    }
    if (quiz.noRound) {
      // 快捷复习是临时队列，不写入今日轮次；结算一次后刷新卡片到期数
      quiz.roundDone = true;
      this.host.syncNotices();
      await this.host.persist();
      this.host.publishCard();
      return;
    }
    const now = Date.now();
    const state = this.host.state;
    // 一轮跨零点时整轮归开始那天：轮次计数、净分、巩固链都落同一天
    const roundDay = dayKeyOf(quiz.startedAt);
    const kind = quiz.roundKind !== undefined && quiz.roundKind.length > 0 ? quiz.roundKind : 'normal';
    if (kind === 'consolidation') {
      // 必须按「日期 + 轮次」取链：每轮一条链后，「最近一条」不再等于「本次练习所属的那条」
      const chain = this.chainForQuiz(quiz);
      if (chain) {
        const step = stepOf(chain);
        const chainRound = chainRoundOf(chain);
        // 计数键必须带学习轮次：step 只有 1/2，单靠它会让同一天第二轮起全被判重复，
        // 表现就是「巩固做完了、提醒没了、次数不涨、也没有完成消息」。
        // 轮次 × 10 + step 既保持数字类型，又在 step ≤ 9 时不会撞车。
        const claimIndex = chainRound * 10 + step;
        // 巩固计数归链所属的日期，跨零点练巩固也不会记到新的一天
        const chainDay = chain.day;
        // 巩固完成只加总轮次，不占当日普通轮上限
        if (claimRoundCount(state, quiz.userId, chainDay, claimIndex, 'consolidation', 'done')) {
          getDayState(state, quiz.userId, chainDay).rounds += 1;
          this.logConsolidation(chainRound, step);
        }
        if (step === 1) {
          completeFirst(chain, now);
          // 第一次已经做完：+5 分钟那条不再需要，改排 +30 分钟的第二次
          this.dropChainReminder(chain, 1);
          this.scheduleChainReminder(chain, 2, now + SECOND_PROMPT_DELAY_MS);
        } else {
          completeSecond(chain);
          this.dropChainReminder(chain, 2);
        }
      }
    } else {
      const dayState = getDayState(state, quiz.userId, roundDay);
      const index = quiz.roundIndex !== undefined && quiz.roundIndex > 0
        ? quiz.roundIndex
        : nextRoundIndex(state, quiz.userId, roundDay);
      if (claimRoundCount(state, quiz.userId, roundDay, index, 'normal', 'done')) {
        dayState.studyRounds += 1;
        dayState.rounds += 1;
        dayState.sessions += 1;
        // 轮末按净分结算成功/失败轮次，必须在 settleDay 清零之前
        recordRoundOutcome(state, quiz.userId, roundDay, index);
        this.recordPhonemeRounds(quiz, roundDay);
      }
      // 每一轮都生成自己的巩固链；不同轮次共存，不再互相替换。
      // 链被裁掉时它的系统通知也要跟着取消，否则会在锁屏上弹一条已经没用的提醒
      const before = this.chainReminderIds(quiz.userId);
      const cfg = dailySettings(state, quiz.userId);
      const chain = startConsolidationAfterRound(state, quiz.userId, index, now, this.roundCardsOf(quiz),
        cfg.maxSessionsPerDay === 1, this.disabledTypes(), undefined, roundDay,
        this.quizPhonemeType(quiz));
      await this.dropOrphanReminders(quiz.userId, before);
      if (chain !== null) {
        this.logChainAssignment(chain, this.roundCardsOf(quiz));
        this.scheduleChainReminder(chain, 1, chain.roundEndAt + FIRST_PROMPT_DELAY_MS);
      }
    }
    quiz.roundDone = true;
    this.recordRound(quiz);
    this.settleToday(quiz.userId, now);
    advanceCursorIfGraduated(state, quiz.userId, now);
    this.host.syncNotices();
    await this.host.persist();
    this.host.publishCard();
  }

  // 轮末给这一轮取到的音标记一次当日轮数：同一音标一天最多两轮
  private recordPhonemeRounds(quiz: QuizSession, day: string): void {
    const state = this.host.state;
    for (const item of quiz.items) {
      if (item.question.kind !== ItemKind.PHONEME) {
        continue;
      }
      const current = ensurePhonemeState(state, quiz.userId, item.question.key);
      if (current.dayRoundDay !== day) {
        current.dayRoundDay = day;
        current.dayRoundCount = 0;
      }
      current.dayRoundCount = (current.dayRoundCount === undefined ? 0 : current.dayRoundCount) + 1;
    }
    this.host.markPhonemeStatesDirty();
  }

  // 日终结算（幂等）：完成一轮、巩固、启动/切用户/跨日时调用
  settleToday(userId: string, now: number = Date.now()): void {
    if (this.host.demo || userId.length === 0) {
      return;
    }
    // 当前轮还没收尾：settleDay 会清空本轮的 correct/wrong，
    // 轮末的 recordRoundOutcome 就读到 0，把满对的一轮记成失败。
    // 这一轮留到 finalizeQuiz 再结算；快照失效后由下一次 settleToday 补上。
    const activeQuiz = this.host.quiz;
    if (activeQuiz !== null && activeQuiz.userId === userId && !activeQuiz.noRound &&
      !activeQuiz.roundDone) {
      return;
    }
    const today = dayKeyOf(now);
    // 一轮可能跨零点：先补结算所有历史未结算日期，再结算今天。
    // 只结算「今天」会让前一天的行永久停在 settled = 0，那部分作答再也算不进分数。
    const pending: string[] = [];
    for (const row of this.host.state.dayScores) {
      if (row.userId !== userId || row.settled !== 0 || row.day === today) {
        continue;
      }
      if (!pending.includes(row.day)) {
        pending.push(row.day);
      }
    }
    pending.sort();
    for (const day of pending) {
      this.settleDayOf(userId, day, now);
    }
    this.settleDayOf(userId, today, now);
    this.host.save();
  }

  // 结算单日：给历史日期补结算时锚点必须跟着那天走，不能拿「今天」去算
  private settleDayOf(userId: string, day: string, now: number): void {
    const outcome = settleAndGraduate(this.host.state, userId, day, now, this.disabledTypes());
    for (const key of outcome.downgraded) {
      this.logDowngrade(key);
    }
    for (const key of outcome.regraduated) {
      this.logRegraduate(userId, key);
    }
    this.host.markDayScoresDirty();
    this.host.markTypeScoresDirty();
    this.host.markGraduatedWordsDirty();
    // settleDay 写 pass_days，syncGraduation 会在毕业时删除 item_state 行
    this.host.markItemStatesDirty();
  }

  // 只读判断：链还在就没完成，供消息中心决定提醒是否可点击。
  // 传了日期与轮次就精判那一条；不传时任意一条可练即可。
  // 链不再按天/按时间失效：用户什么时候看到就什么时候练。
  canResumeConsolidation(userId: string, day: string = '', roundIndex: number = -1): boolean {
    if (day.length > 0 && roundIndex >= 0) {
      const chain = chainForRound(this.host.state, userId, day, roundIndex);
      return chain !== undefined && chainActionable(chain);
    }
    return chainsOf(this.host.state, userId).some((chain) => chainActionable(chain));
  }

  // 本次练习属于哪条链。用会话自带的链日期，而不是 todayKey()，
  // 也不是 startedAt：跨零点开始时两者都会指到新的一天，查不到链所属的那天。
  private chainForQuiz(quiz: QuizSession): ConsolidationChain | undefined {
    const state = this.host.state;
    const day = resolveChainDay(quiz.chainDay, quiz.startedAt);
    const round = quiz.roundIndex;
    if (round !== undefined && round >= 0) {
      const exact = chainForRound(state, quiz.userId, day, round);
      // 精确命中但已 done/expired：本轮已经结算过，不能再记一次，也不能换一条链凑数
      return exact !== undefined && chainActionable(exact) ? exact : undefined;
    }
    // 老快照没有轮次：只在同一天恰好唯一一条可练的链时才认，避免把结算记到别的轮次
    const sameDay = chainsOf(state, quiz.userId).filter((chain: ConsolidationChain) =>
      chain.day === day && chainActionable(chain));
    return sameDay.length === 1 ? sameDay[0] : undefined;
  }

  // 巩固链名下还挂着的系统通知 id：链被裁掉后要按它把通知取消
  private chainReminderIds(userId: string): number[] {
    const ids: number[] = [];
    for (const chain of chainsOf(this.host.state, userId)) {
      if (chain.firstReminderId !== undefined && chain.firstReminderId > 0) {
        ids.push(chain.firstReminderId);
      }
      if (chain.secondReminderId !== undefined && chain.secondReminderId > 0) {
        ids.push(chain.secondReminderId);
      }
    }
    return ids;
  }

  // 仍被链引用的系统提醒 id：配额自愈时只能取消不在这个集合里的，
  // 否则会把其它轮次已排好的短时提醒一并干掉，而链上还留着旧 id，永远不会补发
  liveReminderIds(userId: string): number[] {
    return this.chainReminderIds(userId);
  }

  private async dropOrphanReminders(userId: string, before: number[]): Promise<void> {
    if (before.length === 0) {
      return;
    }
    const still: number[] = this.chainReminderIds(userId);
    for (const id of before) {
      if (!still.includes(id)) {
        await this.host.cancelReminder(id);
      }
    }
  }

  // 系统对单应用可持有的提醒数量有上限（超出后 publishReminder 报 1700002，
  // 之后所有提醒都会静默失败）。短时巩固每轮最多两条，不完成就会一路累积，
  // 所以只给最近的几轮留系统通知，更早的只在应用内提醒（消息中心 + 首页消息条）。
  // 上限是「每轮两条」：maxSessionsPerDay × 2，随设置变。
  // 不写死常量，也不留无上限：系统侧提醒槽位有限，超出后 publishReminder 报 1700002
  private trimChainReminders(userId: string): void {
    const limit = Math.max(2, dailySettings(this.host.state, userId).maxSessionsPerDay * 2);
    const chains = chainsOf(this.host.state, userId);
    let count = 0;
    for (const chain of chains) {
      if (chain.firstReminderId !== undefined && chain.firstReminderId > 0) {
        count += 1;
      }
      if (chain.secondReminderId !== undefined && chain.secondReminderId > 0) {
        count += 1;
      }
    }
    // chainsOf 是新的在前，所以从尾部（最老的轮次）开始砍
    for (let i = chains.length - 1; i >= 0 && count > limit; i--) {
      const chain = chains[i];
      if (chain.secondReminderId !== undefined && chain.secondReminderId > 0) {
        this.dropChainReminder(chain, 2);
        count -= 1;
      }
      if (count <= limit) {
        break;
      }
      if (chain.firstReminderId !== undefined && chain.firstReminderId > 0) {
        this.dropChainReminder(chain, 1);
        count -= 1;
      }
    }
  }

  // 排一条系统通知（锁屏可见）。应用内消息照发，这条只是让关掉应用的人也能被叫回来
  private scheduleChainReminder(chain: ConsolidationChain, step: number, at: number): void {
    const zh = this.host.state.settings.uiLanguage === 'zh';
    const title = consolidationTitle(chainRoundOf(chain), step, zh);
    this.host.scheduleReminder(title, consolidationBody(zh), at).then((id: number) => {
      if (id <= 0) {
        return;
      }
      if (step === 1) {
        chain.firstReminderId = id;
      } else {
        chain.secondReminderId = id;
      }
      this.trimChainReminders(chain.userId);
      this.host.save();
    }).catch((): void => {});
  }

  // 取消一条待发的系统通知，并立刻把 id 清零，避免被当成孤儿再取消一次
  private dropChainReminder(chain: ConsolidationChain, step: number): void {
    const id = step === 1 ? chain.firstReminderId : chain.secondReminderId;
    if (step === 1) {
      chain.firstReminderId = 0;
    } else {
      chain.secondReminderId = 0;
    }
    if (id !== undefined && id > 0) {
      this.host.cancelReminder(id).catch((): void => {});
    }
  }

  // 巩固完成写入消息中心（只记完成，不记未完成）：step = 第几次，round = 学习轮次
  private logConsolidation(round: number, step: number): void {
    const zh = this.host.state.settings.uiLanguage === 'zh';
    const title = zh
      ? `第${round}轮 · 巩固练习${step}完成`
      : `Round ${round} · consolidation ${step} done`;
    const body = zh ? '按时完成巩固，记忆会更牢。' : 'Consolidation finished. That helps the words stick.';
    this.host.logMessage(CONSOLIDATION_DONE_KIND, title, body);
  }

  // 点击巩固提示后开始巩固练习：题型沿用链里冻结的值。
  // day + roundIndex 来自提醒行；day 为空表示从其它入口进来，取最近一条可练的链。
  startConsolidationQuiz(userId: string, day: string = '', roundIndex: number = -1,
    now: number = Date.now()): string {
    const state = this.host.state;
    const chain = day.length > 0 && roundIndex >= 0
      ? chainForRound(state, userId, day, roundIndex)
      : chainsOf(state, userId).find((item: ConsolidationChain) => chainActionable(item));
    if (!chain || !chainActionable(chain)) {
      return REASON_NO_CARDS;
    }
    const questions: QuizQuestion[] = [];
    const used: Map<string, number> = new Map<string, number>();
    for (const item of chain.pack) {
      if (item.kind === ItemKind.PHONEME) {
        const type = item.type.length > 0 ? item.type : PHONEME_SOUND_TYPE;
        const question = buildPhonemeQuestionOfType(state, userId, item.key, type);
        if (question) {
          questions.push(question);
        }
        continue;
      }
      const target = item.type.length > 0 ? item.type : 'meaning';
      const question = this.wordQuestionFor(userId, item.key, target, this.fallbackOrder(used));
      if (question) {
        questions.push(question);
        used.set(question.type, (used.get(question.type) || 0) + 1);
      }
    }
    this.dedupeShadowQuestions(userId, questions);
    if (questions.length === 0) {
      return REASON_NO_CARDS;
    }
    // 点开始就锁定本次巩固：之后晚完成也都算完成。
    // 同时也把这一条待发的系统通知取消：人已经在做了，锁屏上再弹一次只是噪音
    const step = stepOf(chain);
    if (step === 1) {
      markFirstStarted(chain, now);
    } else {
      markSecondStarted(chain, now);
    }
    this.dropChainReminder(chain, step);
    this.host.quiz = this.newQuizSession(userId, shuffleAndSpace(questions), false, chainRoundOf(chain),
      'consolidation', chain.day);
    this.host.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.host.save();
    return REASON_NONE;
  }

  // 练习已经走到小结（所有题都处理完）时，确保本轮计入今日轮次；重复调用不会多记
  async ensureRoundCompleted(): Promise<void> {
    const quiz = this.host.quiz;
    if (!quiz || quiz.roundDone) {
      return;
    }
    // 最后一题处理完但还没点“下一题”：所有题都已 resolved 即视为本轮完成
    if (quiz.index < quiz.items.length && !allQuizItemsResolved(quiz.items)) {
      return;
    }
    await this.finalizeQuiz(quiz);
    // 今日轮次可能刚好完成，提醒要跳过今天
    this.host.refreshReminder();
  }

  quizFirstTryCorrect(): number {
    const quiz = this.host.quiz;
    if (!quiz) {
      return 0;
    }
    let count = 0;
    for (const item of quiz.items) {
      if (item.firstTry === 1) {
        count += 1;
      }
    }
    return count;
  }

  // 小结准确率的分母：出不了题的说明卡不计入
  quizScoredTotal(): number {
    const quiz = this.host.quiz;
    if (!quiz) {
      return 0;
    }
    let count = 0;
    for (const item of quiz.items) {
      if (item.question.type !== UNAVAILABLE_TYPE) {
        count += 1;
      }
    }
    return count;
  }

  // 小结点「本轮题型统计」：只数这一轮的题目，说明卡不算题
  quizTypeVolumes(): DayTypeVolume[] {
    const quiz = this.host.quiz;
    if (!quiz) {
      return [];
    }
    return quizTypeVolumesOf(quiz.items);
  }

  // 首次答错的卡片，用于小结里的需复习列表
  quizNeedsReviewCards(): SessionCard[] {
    const cards: SessionCard[] = [];
    const quiz = this.host.quiz;
    if (!quiz) {
      return cards;
    }
    for (const item of quiz.items) {
      if (item.firstTry !== 0) {
        continue;
      }
      const card = this.cardFor(item.question.kind, item.question.key);
      if (card) {
        cards.push(card);
      }
    }
    return cards;
  }

  // 复习卡内容：单词取释义，音标取说明
  cardFor(kind: ItemKind, key: string): SessionCard | undefined {
    if (kind === ItemKind.PHONEME) {
      return phonemeCard(key);
    }
    const entry = findEntry(this.host.state, key);
    if (!entry) {
      return undefined;
    }
    return this.toExample(entry, this.host.state.settings.ipaAccent);
  }

  clearQuiz(): void {
    if (this.host.demo) {
      return;
    }
    this.host.quiz = null;
    this.graduationHits = [];
  }

  // 音标答完即时计分，不进入日终结算；type 决定使用哪个题型的分值
  gradePhoneme(userId: string, symbol: string, correct: boolean,
    type: string = PHONEME_SOUND_TYPE): void {
    if (this.host.demo) {
      return;
    }
    const state = this.host.state;
    applyPhonemeResult(state, userId, symbol, correct, Date.now(), quizPointsOf(state, type));
    const row = phonemeStateOf(state, userId, symbol);
    if (row) {
      applyToPhonemeState(row, correct);
    }
    // 记录一次音标题型出场，供当天题型平衡使用
    tallyAttempt(state, userId, todayKey(), 'phoneme', symbol, type, correct, 0);
    this.host.markPhonemeStatesDirty();
    this.host.markDayScoresDirty();
    this.host.save();
  }

  // 跟读自评：按题型分值 × 自评比例推进毕业分/音标分；优/良/中算对，差算错
  async answerShadow(grade: string): Promise<void> {
    const quiz = this.host.quiz;
    if (!quiz || quiz.answered || quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    if (!isShadowType(item.question.type)) {
      return;
    }
    const correct = shadowCorrect(grade);
    const now = Date.now();
    item.attempts = 1;
    item.firstTry = correct ? 1 : 0;
    item.resolved = true;
    quiz.answered = true;
    if (!this.host.demo) {
      // 同理：轮次外的跟读也不推分数，只占练次额度
      const scored = !quiz.noRound && quiz.scored !== false;
      const state = this.host.state;
      const key = item.question.key;
      if (scored) {
        const delta = shadowDelta(quizPointsOf(state, item.question.type), grade);
        if (item.question.kind === ItemKind.PHONEME) {
          applyPhonemeDelta(state, quiz.userId, key, delta, correct, now);
          const row = phonemeStateOf(state, quiz.userId, key);
          if (row) {
            applyToPhonemeState(row, correct);
          }
          this.host.markPhonemeStatesDirty();
        } else {
          const graduated = graduatedOf(state, quiz.userId, key);
          if (graduated !== undefined && graduated.graduated === 1) {
            const before = graduated.graduationScore;
            graduated.graduationScore = Math.min(SCORE_MAX, Math.max(SCORE_MIN,
              (graduated.graduationScore === undefined ? 0 : graduated.graduationScore) + delta));
            this.noteGraduationHit(key, before, graduated.graduationScore, true);
            this.host.markGraduatedWordsDirty();
          } else {
            const row = itemStateOf(state, quiz.userId, key);
            if (row !== undefined) {
              const before = row.graduationScore;
              row.graduationScore = Math.min(SCORE_MAX, Math.max(SCORE_MIN,
                (row.graduationScore === undefined ? 0 : row.graduationScore) + delta));
              this.noteGraduationHit(key, before, row.graduationScore, false);
              row.isNew = 0;
              this.host.markItemStatesDirty();
            }
          }
          this.applyStatCount(quiz.userId, item, correct, true);
        }
      }
      this.countPractice(quiz.userId, item);
      this.touchAnswerTime(quiz.userId, item, now);
      this.recordTypeVolume(quiz.userId, item);
      if (scored) {
        const roundIndex = quiz.roundIndex === undefined ? 0 : quiz.roundIndex;
        tallyAttempt(state, quiz.userId, dayKeyOf(quiz.startedAt),
          item.question.kind === ItemKind.PHONEME ? 'phoneme' : 'word', key,
          item.question.type, correct, roundIndex);
        this.host.markDayScoresDirty();
      }
    }
    this.saveQuizSnapshot();
    await this.host.persist();
    await this.ensureRoundCompleted();
  }

  // 麦克风不可用/录音失败时的显式跳过：不写分数、不写练次，只把题目标成已处理
  async skipShadow(): Promise<void> {
    const quiz = this.host.quiz;
    if (!quiz || quiz.answered || quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    if (!isShadowType(item.question.type)) {
      return;
    }
    item.skipped = true;
    item.attempts = 0;
    item.resolved = true;
    quiz.answered = true;
    this.saveQuizSnapshot();
    await this.host.persist();
    await this.ensureRoundCompleted();
  }

  phonemeExamples(userId: string, symbol: string): SessionCard[] {
    const settingAccent = this.host.state.settings.ipaAccent === 'uk' ? 'uk' : 'us';
    const accent = exampleAccentFor(symbol, settingAccent);
    // 索引就绪时直接取预建好的例词：比逐条扫词典快，词也更简单
    const indexed = indexExampleWords(this.host.state.dictionary, symbol, 5, accent);
    if (indexed.length > 0) {
      const cards: SessionCard[] = [];
      for (const word of indexed) {
        const entry = findEntry(this.host.state, word);
        if (entry) {
          cards.push(this.toExample(entry, accent));
        }
      }
      if (cards.length > 0) {
        return cards;
      }
    }
    const libraryKeys: string[] = [];
    for (const library of userLibraries(this.host.state, userId)) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          const key = normWord(spelling);
          if (!libraryKeys.includes(key)) {
            libraryKeys.push(key);
          }
        }
      }
    }
    const result: SessionCard[] = [];
    const hasSymbol = (entry: DictEntry, byUs: boolean): boolean => {
      if (!byUs) {
        return exampleMatchesUk(entry.ipa, symbol);
      }
      // 美式音标已知有噪声的词不用，否则会显示成错误例词
      if (needsUsIpaReview(entry.word, entry.ipaUs)) {
        return false;
      }
      return exampleMatchesUs(entry.ipa, entry.ipaUs, symbol);
    };
    // 例词查找两段式：先看美式字段里有没有这个符号（录音只有美式，要对应），
    // 美式一个都找不到时才退回英式字段确认音素身份
    const collect = (byUs: boolean): SessionCard[] => {
      const out: SessionCard[] = [];
      for (const key of libraryKeys) {
        const entry = findEntry(this.host.state, key);
        if (entry && hasSymbol(entry, byUs)) {
          out.push(this.toExample(entry, accent));
        }
      }
      // 词典兜底要封顶：hasSymbol 要把整条音标串拆一遍，扫完 6 万词会卡死主线程
      let scanned = 0;
      for (const entry of this.host.state.dictionary) {
        if (out.length >= 5 || scanned >= EXAMPLE_SCAN_LIMIT) {
          break;
        }
        scanned += 1;
        if (!isExampleWord(entry.word)) {
          continue;
        }
        if (!hasSymbol(entry, byUs)) {
          continue;
        }
        let exists = false;
        for (const item of out) {
          if (item.key === normWord(entry.word)) {
            exists = true;
          }
        }
        if (!exists) {
          out.push(this.toExample(entry, accent));
        }
      }
      return out;
    };
    if (accent === 'uk') {
      result.push(...collect(false));
    } else {
      result.push(...collect(true));
      if (result.length === 0) {
        result.push(...collect(false));
      }
    }
    if (result.length < 3) {
      const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
      if (info) {
        const byUs = accent === 'us';
        for (const word of info.fallback) {
          const entry = findEntry(this.host.state, word);
          if (!entry || !hasSymbol(entry, byUs)) {
            continue;
          }
          let exists = false;
          for (const item of result) {
            if (item.key === normWord(entry.word)) {
              exists = true;
            }
          }
          if (!exists) {
            result.push(this.toExample(entry, accent));
          }
          if (result.length >= 5) {
            break;
          }
        }
      }
    }
    return result.slice(0, 5);
  }

  private toExample(entry: DictEntry, accent: string): SessionCard {
    return {
      kind: ItemKind.WORD,
      key: normWord(entry.word),
      word: entry.word,
      ipa: displayIpaByAccent(ipaFor(entry, accent), accent),
      pos: entry.pos,
      meaning: meaningFor(entry, cardShowsChinese(
        showMeaningCnOf(this.host.state, this.host.state.activeUserId),
        this.host.state.settings.uiLanguage))
    };
  }
}
