import {
  CardTarget,
  DictEntry,
  Grade,
  ItemKind,
  PlanResult,
  QuizItem,
  QuizQuestion,
  QuizSession,
  REASON_NONE,
  REASON_NO_LEARNED,
  ReviewState,
  RoundLog,
  Session,
  SessionCard,
  cardShowsChinese,
  ipaFor,
  meaningFor,
  normWord,
  todayKey
} from '../../model/Models';
import { PHONEMES, PhonemeInfo, containsPhoneme } from '../../data/PhonemeData';
import { buildMixedQuiz } from '../../logic/Records';
import {
  advanceIfComplete,
  applyGrade,
  buildQuiz,
  buildQuizForKeys,
  buildReviewPlan,
  buildSoundQuestion,
  buildStudyPlan,
  buildWordQuestion,
  userLibraries,
  completeRound,
  effectiveSettings,
  ensureReview,
  findEntry,
  findReview,
  getDayState,
  phonemeCard,
  rebuildQuestion,
  weakWordCards,
  withWeakWords,
  WORD_QUIZ_TYPES
} from '../../logic/Scheduler';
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

// 学习与练习域：会话/题目状态机、快照恢复、结算
export class LearningStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  // 快照只记录“这一轮有哪些内容”，不记录进度；每次操作刷新 30 分钟窗口起点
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
      sounds: this.host.lastStudySounds.slice()
    };
    this.host.state.sessionSnapshot = studySnapshotText(content, Date.now());
  }

  // 只有整轮学完才产生待练内容；学习途中退出不应出现“去练习”入口
  private savePracticeSeed(session: Session): void {
    if (this.host.demo) {
      return;
    }
    // 只有学习/复习轮次会进入练习；弱项学习不覆盖已有的待练内容
    if (session.mode !== 'study' && session.mode !== 'review') {
      return;
    }
    const seed: PracticeSeed = {
      userId: session.userId,
      words: this.host.lastStudyWords.slice(),
      sounds: this.host.lastStudySounds.slice()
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
      items.push({ kind: item.question.kind, key: item.question.key });
    }
    const content: QuizContent = { userId: quiz.userId, noRound: quiz.noRound, items: items };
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

  // 恢复内容时进度一律从头：卡片顺序沿用快照，index/results/revealed 重新初始化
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
    this.host.lastStudyWords = content.words.slice();
    this.host.lastStudySounds = content.sounds.slice();
    return true;
  }

  // 只恢复题目内容（单词/音标），题型与选项按当前词典重新生成，作答进度清零
  private resumeQuiz(userId: string): boolean {
    const snapshot = parseQuizSnapshot(this.host.state.quizSnapshot);
    if (snapshot === null) {
      this.host.state.quizSnapshot = '';
      return false;
    }
    if (!canResumeSnapshot(snapshot.savedAt, Date.now())) {
      this.host.state.quizSnapshot = '';
      return false;
    }
    const content = snapshot.content;
    if (content.userId !== userId) {
      return false;
    }
    const questions: QuizQuestion[] = [];
    for (const seed of content.items) {
      const question = seed.kind === ItemKind.PHONEME
        ? buildSoundQuestion(this.host.state, userId, seed.key)
        : buildWordQuestion(this.host.state, seed.key, Math.floor(Math.random() * WORD_QUIZ_TYPES.length));
      if (question) {
        questions.push(question);
      }
    }
    // 词条缺失导致内容无法完整重建时，放弃恢复，交给入口重新出题
    if (questions.length !== content.items.length) {
      this.host.state.quizSnapshot = '';
      return false;
    }
    this.host.quiz = this.newQuizSession(userId, questions, content.noRound);
    this.host.quiz.resumable = true;
    return true;
  }

  // 只读判断：是否有 30 分钟内可用的待练内容（供入口决定是否显示“继续练习”）
  hasPracticeSeed(userId: string): boolean {
    const snapshot = parsePracticeSnapshot(this.host.state.practiceSnapshot);
    if (snapshot === null || !canResumeSnapshot(snapshot.savedAt, Date.now())) {
      return false;
    }
    const seed = snapshot.seed;
    return seed.userId === userId && (seed.words.length > 0 || seed.sounds.length > 0);
  }

  // 学完那一轮后 30 分钟内再练习：沿用同一批单词与音标，不额外混入弱项词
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
    return seed;
  }

  private startPracticeFromSeed(userId: string, seed: PracticeSeed): string {
    this.host.lastStudyWords = seed.words.slice();
    this.host.lastStudySounds = seed.sounds.slice();
    const questions: QuizQuestion[] = [];
    for (let i = 0; i < seed.words.length; i++) {
      const question = buildWordQuestion(this.host.state, seed.words[i], i % WORD_QUIZ_TYPES.length);
      if (question) {
        questions.push(question);
      }
    }
    for (const symbol of seed.sounds) {
      const question = buildSoundQuestion(this.host.state, userId, symbol);
      if (question) {
        questions.push(question);
      }
    }
    if (questions.length === 0) {
      return REASON_NO_LEARNED;
    }
    this.host.quiz = this.newQuizSession(userId, shuffleQuiz(questions));
    this.host.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.host.save();
    return REASON_NONE;
  }

  // 弱项学习：按弱项分排序取前 10 个，不限制学习次数，也不消耗每日轮次
  startWeakStudy(userId: string): number {
    if (this.resumeStudy(userId, 'weak') && this.host.session !== null) {
      return this.host.session.cards.length;
    }
    const cards = weakWordCards(this.host.state, userId, 10);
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
      revealed: false,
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

  // allowResume=false 用于用户显式从某个单元进入：此时不应恢复上一轮的学习快照
  startStudy(userId: string, allowResume: boolean = true): PlanResult {
    if (!allowResume) {
      // 即使新计划为空，也作废旧快照，避免之后从 Today 恢复上一单元内容
      this.host.state.sessionSnapshot = '';
      this.host.save();
    }
    if (allowResume && this.resumeStudy(userId, 'study') && this.host.session !== null) {
      return { cards: this.host.session.cards, reason: REASON_NONE };
    }
    const now = Date.now();
    const plan = buildStudyPlan(this.host.state, userId, now);
    if (plan.cards.length === 0) {
      return plan;
    }
    const session: Session = {
      userId: userId,
      mode: 'study',
      cards: plan.cards,
      index: 0,
      revealed: false,
      results: [],
      startedAt: now
    };
    this.host.session = session;
    this.host.lastStudyWords = [];
    this.host.lastStudySounds = [];
    for (const card of plan.cards) {
      if (card.kind === ItemKind.WORD) {
        this.host.lastStudyWords.push(card.key);
      } else if (card.kind === ItemKind.PHONEME) {
        this.host.lastStudySounds.push(card.key);
      }
    }
    // 新开一轮学习内容，之前未完成的练习/待练内容都不再适用
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.host.save();
    return plan;
  }

  // 只复习到期内容：数量取用户设置的每轮学习个数，不引入新词
  startReview(userId: string): PlanResult {
    if (this.resumeStudy(userId, 'review') && this.host.session !== null) {
      return { cards: this.host.session.cards, reason: REASON_NONE };
    }
    const now = Date.now();
    const plan = buildReviewPlan(this.host.state, userId, now);
    if (plan.cards.length === 0) {
      return plan;
    }
    this.host.session = {
      userId: userId,
      mode: 'review',
      cards: plan.cards,
      index: 0,
      revealed: false,
      results: [],
      startedAt: now
    };
    this.host.lastStudyWords = [];
    this.host.lastStudySounds = [];
    for (const card of plan.cards) {
      if (card.kind === ItemKind.WORD) {
        this.host.lastStudyWords.push(card.key);
      } else if (card.kind === ItemKind.PHONEME) {
        this.host.lastStudySounds.push(card.key);
      }
    }
    // 新开一轮学习内容，之前未完成的练习/待练内容都不再适用
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.host.save();
    return plan;
  }

  revealCard(): void {
    if (this.host.session) {
      this.host.session.revealed = true;
    }
  }

  async gradeStudy(grade: Grade): Promise<boolean> {
    const session = this.host.session;
    if (!session || session.index >= session.cards.length) {
      return true;
    }
    const card = session.cards[session.index];
    if (!this.host.demo) {
      const review = ensureReview(this.host.state, session.userId, card.kind, card.key, Date.now());
      applyGrade(review, grade, Date.now());
      this.host.markReviewsDirty();
    }
    session.results.push(grade);
    session.index += 1;
    session.revealed = false;
    const done = session.index >= session.cards.length;
    if (done) {
      // 学习完成不等于整轮完成：学习内容快照保留到练习结束，避免中途退出后换词
      this.savePracticeSeed(session);
      if (!this.host.demo) {
        this.host.state.quizSnapshot = '';
        // 弱项学习不产生待练内容，不提示练习
        if (session.mode !== 'weak') {
          this.logPracticeReady();
        }
      }
      // 弱项学习和到期复习只更新记忆曲线，不写入当日学习统计，也不影响每日轮次
      if (session.mode === 'weak' || session.mode === 'review') {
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

  // 学完一轮后提示可以在 30 分钟内练习同一批单词，并记入消息中心
  private logPracticeReady(): void {
    const zh = this.host.state.settings.uiLanguage === 'zh';
    this.host.logMessage('progress',
      zh ? '学完一轮，可以练习了' : 'Round learned, ready to practice',
      zh ? '刚学完，30 分钟内可以练习同一批单词。' :
        'Just finished learning. Practice the same words within 30 minutes.');
  }

  private async finalizeStudy(): Promise<void> {
    if (this.host.demo) {
      return;
    }
    const session = this.host.session;
    if (!session) {
      return;
    }
    const day = getDayState(this.host.state, session.userId, todayKey());
    let bad = 0;
    for (const result of session.results) {
      if (result !== Grade.GOOD) {
        bad += 1;
      }
    }
    day.lastUnmasteredRatio = session.results.length > 0 ? bad / session.results.length : 0;
    advanceIfComplete(this.host.state, session.userId, Date.now());
    this.host.markReviewsDirty();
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
    const weak = weakWordCards(this.host.state, userId, 5);
    const words = withWeakWords(this.host.lastStudyWords.slice(), weak);
    const sounds = this.host.lastStudySounds.slice();
    if (words.length === 0 && sounds.length === 0) {
      return this.startQuiz(userId);
    }
    const questions: QuizQuestion[] = [];
    for (let i = 0; i < words.length; i++) {
      const question = buildWordQuestion(this.host.state, words[i], i % WORD_QUIZ_TYPES.length);
      if (question) {
        questions.push(question);
      }
    }
    for (const symbol of sounds) {
      const question = buildSoundQuestion(this.host.state, userId, symbol);
      if (question) {
        questions.push(question);
      }
    }
    if (questions.length === 0) {
      return REASON_NO_LEARNED;
    }
    this.host.quiz = this.newQuizSession(userId, shuffleQuiz(questions));
    this.host.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.host.save();
    return REASON_NONE;
  }

  startQuiz(userId: string): string {
    if (this.resumeQuiz(userId)) {
      return REASON_NONE;
    }
    const now = Date.now();
    // 优先考察刚才学过的那一轮单词
    const recent = this.host.lastStudyWords.slice(0, 10);
    const built = recent.length > 0
      ? buildQuizForKeys(this.host.state, userId, recent)
      : buildQuiz(this.host.state, userId, now);
    if (built.questions.length === 0) {
      return built.reason;
    }
    this.host.quiz = this.newQuizSession(userId, built.questions);
    this.host.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.host.save();
    return REASON_NONE;
  }

  startWeakQuiz(userId: string): string {
    const cards = weakWordCards(this.host.state, userId, 8);
    const keys: string[] = [];
    for (const card of cards) {
      keys.push(card.key);
    }
    const built = buildQuizForKeys(this.host.state, userId, keys);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 弱项练习每次重新出题，不写内容快照
    this.host.quiz = this.newQuizSession(userId, built.questions);
    return REASON_NONE;
  }

  // 图表页的快捷复习：只练习选中日期到期的词，临时队列，不计入今日轮次
  startQuickReview(userId: string, keys: string[]): string {
    const built = buildQuizForKeys(this.host.state, userId, keys);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 快捷复习每次重新出题，不写内容快照
    this.host.quiz = this.newQuizSession(userId, shuffleQuiz(built.questions), true);
    return REASON_NONE;
  }

  // 记录页一键生成练习：从指定卡片往后的一段条目，单词与音标混在同一队列，不计入今日轮次
  startMixedPractice(userId: string, items: CardTarget[]): string {
    const built = buildMixedQuiz(this.host.state, userId, items);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 保留传入顺序：用户期望“从这张卡往后”依次练习
    this.host.quiz = this.newQuizSession(userId, built.questions, true);
    return REASON_NONE;
  }

  private newQuizSession(userId: string, questions: QuizQuestion[], noRound: boolean = false): QuizSession {
    const items: QuizItem[] = [];
    for (const question of questions) {
      items.push({ question: question, attempts: 0, firstTry: -1, resolved: false });
    }
    return {
      userId: userId,
      items: items,
      index: 0,
      answered: false,
      picked: -1,
      typed: '',
      reviewing: null,
      roundDone: false,
      noRound: noRound,
      startedAt: Date.now()
    };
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

  // 只有首次作答计入记忆曲线；答错后进入学习卡复习，错题随机插回剩余题目中
  private async recordQuizAttempt(quiz: QuizSession, item: QuizItem, correct: boolean): Promise<void> {
    item.attempts += 1;
    if (item.attempts === 1) {
      item.firstTry = correct ? 1 : 0;
      if (!this.host.demo) {
        const review = ensureReview(this.host.state, quiz.userId, item.question.kind, item.question.key, Date.now());
        applyGrade(review, correct ? Grade.GOOD : Grade.AGAIN, Date.now());
        this.host.markReviewsDirty();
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
      quiz.index += 1;
    } else {
      quiz.items.splice(quiz.index, 1);
      const span = quiz.items.length - quiz.index;
      const offset = Math.floor(Math.random() * (span + 1));
      quiz.items.splice(quiz.index + offset, 0, item);
    }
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
    quiz.index += 1;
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
    completeRound(this.host.state, quiz.userId, todayKey());
    quiz.roundDone = true;
    this.recordRound(quiz);
    this.logProgress(quiz.userId);
    advanceIfComplete(this.host.state, quiz.userId, Date.now());
    this.host.syncNotices();
    await this.host.persist();
    this.host.publishCard();
  }

  // 完成一轮练习后记录学习进度
  private logProgress(userId: string): void {
    const day = getDayState(this.host.state, userId, todayKey());
    const zh = this.host.state.settings.uiLanguage === 'zh';
    const target = effectiveSettings(this.host.state, userId).maxSessionsPerDay;
    this.host.logMessage('progress',
      zh ? `完成第 ${day.rounds} 轮` : `Round ${day.rounds} complete`,
      day.rounds >= target
        ? (zh ? '今天的学习目标已完成，继续保持。' : 'Today\'s goal is done. Keep it up.')
        : (zh ? `今天已完成 ${day.rounds} / ${target} 轮。` : `${day.rounds} / ${target} rounds done today.`));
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
    return this.toExample(entry);
  }

  clearQuiz(): void {
    if (this.host.demo) {
      return;
    }
    this.host.quiz = null;
  }

  phonemeReview(userId: string, symbol: string): ReviewState | undefined {
    return findReview(this.host.state, userId, ItemKind.PHONEME, symbol);
  }

  gradePhoneme(userId: string, symbol: string, correct: boolean): void {
    if (this.host.demo) {
      return;
    }
    const review = ensureReview(this.host.state, userId, ItemKind.PHONEME, symbol, Date.now());
    applyGrade(review, correct ? Grade.GOOD : Grade.AGAIN, Date.now());
    this.host.markReviewsDirty();
    this.host.save();
  }

  phonemeExamples(userId: string, symbol: string): SessionCard[] {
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
    for (const key of libraryKeys) {
      const entry = findEntry(this.host.state, key);
      if (entry && containsPhoneme(entry.ipa, symbol)) {
        result.push(this.toExample(entry));
      }
    }
    for (const entry of this.host.state.dictionary) {
      if (result.length >= 5) {
        break;
      }
      if (containsPhoneme(entry.ipa, symbol)) {
        let exists = false;
        for (const item of result) {
          if (item.key === normWord(entry.word)) {
            exists = true;
          }
        }
        if (!exists) {
          result.push(this.toExample(entry));
        }
      }
    }
    if (result.length < 3) {
      const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
      if (info) {
        for (const word of info.fallback) {
          const entry = findEntry(this.host.state, word);
          if (entry) {
            result.push(this.toExample(entry));
          } else {
            result.push({
              kind: ItemKind.WORD,
              key: normWord(word),
              word: word,
              ipa: '',
              pos: '',
              meaning: ''
            });
          }
          if (result.length >= 5) {
            break;
          }
        }
      }
    }
    return result.slice(0, 5);
  }

  private toExample(entry: DictEntry): SessionCard {
    return {
      kind: ItemKind.WORD,
      key: normWord(entry.word),
      word: entry.word,
      ipa: ipaFor(entry, this.host.state.settings.ipaAccent),
      pos: entry.pos,
      meaning: meaningFor(entry, cardShowsChinese(this.host.state.settings.showMeaningCn,
        this.host.state.settings.uiLanguage))
    };
  }
}
