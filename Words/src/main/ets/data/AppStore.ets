import { common } from '@kit.AbilityKit';
import { DictionaryImportResult } from '../logic/DictionaryCsv';
import {
  AppMessage,
  AppState,
  ChildProfile,
  DictEntry,
  DayState,
  Grade,
  ItemKind,
  Library,
  PlanResult,
  QuizSession,
  ReviewState,
  Session,
  SessionCard,
  Settings,
  Unit,
  createEmptyState,
  todayKey
} from '../model/Models';
import { seedDictionary } from '../data/SeedData';
import { AppDatabase } from './AppDatabase';
import { setErrorSink } from '../common/ErrorReporter';
import { normalizeState } from '../logic/StateNormalize';
import {
  archiveLegacyState,
  clearPendingMerge,
  discardStateFile,
  readLegacyState,
  readStateFile
} from './StateFiles';
import { CardStore } from './store/CardStore';
import { ChildStore } from './store/ChildStore';
import { DictionaryStore } from './store/DictionaryStore';
import { LearningStore } from './store/LearningStore';
import { LibraryImportReport, LibraryStore } from './store/LibraryStore';
import { MessageStore } from './store/MessageStore';
import { PersistenceStore } from './store/PersistenceStore';
import { StoreHost } from './store/StoreHost';
import { BackupStore, BackupStorePreview } from './store/BackupStore';
import {
  allDone,
  allPhonemesMastered,
  currentLibrary,
  currentUnit,
  dueWordCount,
  duePhonemeSymbols,
  reviewWordTotal,
  effectiveSettings,
  ensureCursor,
  freshMilestones,
  getDayState,
  milestoneKey,
  Milestone,
  markBackupDone,
  needsBackupReminder,
  setCursor,
  streakDays,
  weakWordCards
} from '../logic/Scheduler';

export type ImportReport = LibraryImportReport;

export type BackupPreview = BackupStorePreview;

export class AppStore implements StoreHost {
  private static instance: AppStore | null = null;

  static get(): AppStore {
    if (AppStore.instance === null) {
      AppStore.instance = new AppStore();
    }
    return AppStore.instance;
  }

  state: AppState = createEmptyState();
  session: Session | null = null;
  quiz: QuizSession | null = null;
  context: common.Context | null = null;
  lastStudyWords: string[] = [];
  lastStudySounds: string[] = [];
  private initialized: boolean = false;
  // SQLite 持久化：内存 state 作为读缓存，flush 时只提交变化的行
  private db: AppDatabase = new AppDatabase();
  private dictionaryStore: DictionaryStore = new DictionaryStore(this);
  private libraryStore: LibraryStore = new LibraryStore(this);
  private learningStore: LearningStore = new LearningStore(this);
  private childStore: ChildStore = new ChildStore(this);
  private cardStore: CardStore = new CardStore(this);
  private messageStore: MessageStore = new MessageStore(this);
  private backupStore: BackupStore = new BackupStore(this, this.dictionaryStore);
  private persistenceStore: PersistenceStore = new PersistenceStore(this, this.db);

  async init(context: common.Context): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.context = context;
    this.persistenceStore.configure(context.filesDir);
    const statePath = this.persistenceStore.path();
    const opened = await this.db.open(context);
    if (opened) {
      const loaded = await this.db.loadState();
      const merged = await this.persistenceStore.applyPendingMerge(loaded);
      if (merged !== null) {
        // 数据库里的 state 可能由旧版本写入，缺新字段（如 settings.lookupHosts），统一补默认值
        this.state = normalizeState(merged);
        // 数据库已是最新时清掉残留 JSON；合并失败时 JSON 仍是最新数据，必须保留
        if (!this.persistenceStore.isDegraded()) {
          discardStateFile(statePath);
        }
        this.persistenceStore.markMergeable();
      } else if (this.db.hadLoadError()) {
        // 读取失败时不要用空状态覆盖数据库，退回旧存档并停用本次会话写库
        this.db.close();
        const fallback = readLegacyState(statePath);
        if (fallback !== null) {
          this.state = fallback;
          // 保留已有标记：该文件可能正是上次降级会话写下的最新副本；
          // 本次状态不可信，不推进 lastSavedAt，下次启动仍按原时间戳比较
        } else {
          // 没有可用存档：清掉指向丢失文件的标记，避免空状态覆盖数据库
          clearPendingMerge(statePath);
        }
      } else {
        const legacy = readLegacyState(statePath);
        if (legacy !== null) {
          this.state = legacy;
          this.persistenceStore.markMergeable();
        }
        // 迁移旧存档或首次建库，都在合并内置词典后一次性写入
        this.persistenceStore.markPendingImport();
      }
    } else {
      // 数据库不可用时退回旧的单文件存档；状态不可信，本次不再新增标记
      const primary = readStateFile(statePath);
      if (primary) {
        this.state = primary;
      } else {
        const backup = readStateFile(`${statePath}.bak`);
        if (backup) {
          this.state = backup;
          await this.persist();
        } else {
          // 既无数据库也无存档：清掉指向丢失文件的标记
          clearPendingMerge(statePath);
        }
      }
    }
    // 二次启动：随包词典未变化时跳过 3 MB JSON 解析，直接用数据库中已合并的结果
    const fingerprint = this.dictionaryStore.bundledFingerprint(context);
    if (this.state.dictionary.length === 0 || this.state.dictionaryFingerprint !== fingerprint) {
      const bundled = this.dictionaryStore.loadBundled(context);
      if (bundled.length > 0) {
        this.dictionaryStore.mergeBundledDictionary();
        this.state.dictionaryFingerprint = fingerprint;
      } else if (this.state.dictionary.length === 0) {
        this.state.dictionary = seedDictionary();
      }
      // 合并完成后释放随包词典对象；编辑内置词条时再按需加载
      this.dictionaryStore.releaseBundled();
    }
    if (this.db.ready()) {
      if (this.persistenceStore.hasPendingImport()) {
        try {
          await this.db.importAll(this.state);
          this.persistenceStore.clearPendingImport();
          this.persistenceStore.markMergeable();
          clearPendingMerge(statePath);
          const filesDir = context.filesDir;
          archiveLegacyState(statePath, filesDir);
        } catch (error) {
          // 建库失败时保留待导入标记，下次 flush 仍走旧存档兜底
        }
      } else {
        // 内置词典可能随版本更新，启动后同步一次差异
        this.markDictionaryDirty();
        this.markDictionaryEditsDirty();
        this.persistenceStore.flushState();
        await this.persistenceStore.waitChain();
      }
    }
    this.initialized = true;
    this.syncNotices();
    this.publishCard();
    // 状态就绪后再接异常上报，避免初始化期间的失败触发空状态写盘
    setErrorSink((scope: string, code: string, detail: string) =>
      this.messageStore.reportError(scope, code, detail));
  }

  // 把当前进度同步给桌面卡片；每张卡按绑定孩子取快照，未绑定时跟随当前孩子
  publishCard(): void {
    this.cardStore.publishCard();
  }

  // 卡片设置页：读取与保存某张卡绑定的孩子，空字符串表示跟随当前孩子
  cardChildFor(formId: string): string {
    return this.cardStore.cardChildFor(formId);
  }

  // 只有影响卡片内容的设置变化才需要推送
  cardConfigChanged(): boolean {
    return this.cardStore.cardConfigChanged();
  }

  async bindCardChild(formId: string, childId: string): Promise<void> {
    return this.cardStore.bindCardChild(formId, childId);
  }

  // 合并写入：400ms 内的多次状态变化只落盘一次，界面立即使用内存状态
  async save(): Promise<void> {
    return this.persistenceStore.save();
  }

  // 立即落盘：回合结束、切换孩子、设置变更等关键节点
  saveNow(): void {
    this.persistenceStore.saveNow();
  }

  // 退到后台或退出时：有未落盘修改才写入并同步卡片，避免 onBackground 与 onDestroy 重复写
  async flushNow(): Promise<void> {
    if (!this.initialized) {
      return;
    }
    if (this.persistenceStore.hasPendingWork()) {
      this.persistenceStore.saveNow();
    }
    // 即使本轮没有新修改，也要等待已排队的写库任务完成
    await this.persistenceStore.waitIdle();
    // 只有影响卡片的数据变化过才重建快照，避免每次退后台都推送一遍；跨零点需重算到期数
    if (this.cardStore.needsPush()) {
      this.publishCard();
    }
  }

  // 关键节点真实落盘：取消节流、立即写入并等待写链结束，返回是否成功
  async persist(): Promise<boolean> {
    return this.persistenceStore.persist();
  }

  markCardDirty(): void {
    this.cardStore.markCardDirty();
  }

  markDictionaryDirty(): void {
    this.persistenceStore.markDictionaryDirty();
  }

  markDictionaryEditsDirty(): void {
    this.persistenceStore.markDictionaryEditsDirty();
  }

  markReviewsDirty(): void {
    this.persistenceStore.markReviewsDirty();
  }

  reportError(scope: string, code: string, detail: string): void {
    this.messageStore.reportError(scope, code, detail);
  }

  // 只读判断：是否有 30 分钟内可用的待练内容（供入口决定是否显示“继续练习”）
  hasPracticeSeed(childId: string): boolean {
    return this.learningStore.hasPracticeSeed(childId);
  }

  dropSnapshotsOf(childId: string): void {
    this.learningStore.dropSnapshotsOf(childId);
  }

  activeChild(): ChildProfile | undefined {
    return this.state.children.find((c: ChildProfile) => c.id === this.state.activeChildId);
  }

  async switchChild(childId: string): Promise<void> {
    return this.childStore.switchChild(childId);
  }

  async createChild(name: string): Promise<string> {
    return this.childStore.createChild(name);
  }

  async renameChild(childId: string, name: string): Promise<void> {
    return this.childStore.renameChild(childId, name);
  }

  async deleteChild(childId: string): Promise<void> {
    return this.childStore.deleteChild(childId);
  }

  createStarterLibrary(childId: string): string {
    return this.libraryStore.createStarterLibrary(childId);
  }

  async addStarterLibrary(childId: string): Promise<void> {
    return this.libraryStore.addStarterLibrary(childId);
  }

  async deleteLibrary(libraryId: string): Promise<void> {
    return this.libraryStore.deleteLibrary(libraryId);
  }

  async renameLibrary(libraryId: string, name: string): Promise<void> {
    return this.libraryStore.renameLibrary(libraryId, name);
  }

  async addUnit(libraryId: string, title: string): Promise<void> {
    return this.libraryStore.addUnit(libraryId, title);
  }

  async renameUnit(libraryId: string, unitId: string, title: string): Promise<void> {
    return this.libraryStore.renameUnit(libraryId, unitId, title);
  }

  async deleteUnit(libraryId: string, unitId: string): Promise<void> {
    return this.libraryStore.deleteUnit(libraryId, unitId);
  }

  async addWordsToUnit(libraryId: string, unitId: string, words: string[]): Promise<number> {
    return this.libraryStore.addWordsToUnit(libraryId, unitId, words);
  }

  async removeWordFromUnit(libraryId: string, unitId: string, spelling: string): Promise<void> {
    return this.libraryStore.removeWordFromUnit(libraryId, unitId, spelling);
  }

  async copyLibrary(libraryId: string): Promise<void> {
    return this.libraryStore.copyLibrary(libraryId);
  }

  async mergeLibrary(sourceId: string, targetId: string): Promise<void> {
    return this.libraryStore.mergeLibrary(sourceId, targetId);
  }

  missingWordsFor(libraryId: string): string[] {
    return this.libraryStore.missingWordsFor(libraryId);
  }

  // 所有用户词库中出现、但词典还没收录的词和短语，跨词库与跨用户去重
  missingWordsForAllLibraries(): string[] {
    return this.libraryStore.missingWordsForAllLibraries();
  }

  focusUnit(childId: string, libraryId: string, unitId: string): void {
    setCursor(this.state, childId, libraryId, unitId, Date.now());
    this.markCardDirty();
    this.save();
  }

  todaySessions(childId: string): number {
    const day = getDayState(this.state, childId, todayKey());
    return day.sessions;
  }

  todayRounds(childId: string): number {
    const day = getDayState(this.state, childId, todayKey());
    return day.rounds;
  }

  settings(): Settings {
    return this.state.settings;
  }

  async updateSettings(next: Settings): Promise<void> {
    return this.childStore.updateSettings(next);
  }

  // 系统提醒发布后回写 id；没有变化时不重复写盘
  async setReminderId(id: number): Promise<void> {
    return this.childStore.setReminderId(id);
  }

  settingsFor(childId: string): Settings {
    return effectiveSettings(this.state, childId);
  }

  async updateChildSettings(childId: string, wordsPerSession: number, maxSessionsPerDay: number,
    pauseNewRatio: number): Promise<void> {
    return this.childStore.updateChildSettings(childId, wordsPerSession, maxSessionsPerDay, pauseNewRatio);
  }

  recallSecondsFor(childId: string): number {
    return this.childStore.recallSecondsFor(childId);
  }

  async updateRecallSeconds(childId: string, seconds: number): Promise<void> {
    return this.childStore.updateRecallSeconds(childId, seconds);
  }

  ttsRateFor(childId: string): number {
    return this.childStore.ttsRateFor(childId);
  }

  ttsPersonFor(childId: string): number {
    return this.childStore.ttsPersonFor(childId);
  }

  async updateTtsSettings(childId: string, rate: number, person: number): Promise<void> {
    return this.childStore.updateTtsSettings(childId, rate, person);
  }

  async resetChildProgress(childId: string): Promise<void> {
    return this.childStore.resetChildProgress(childId);
  }

  async resetAllData(): Promise<void> {
    return this.childStore.resetAllData();
  }

  verifyPin(pin: string): boolean {
    return this.childStore.verifyPin(pin);
  }

  async updatePin(pin: string): Promise<void> {
    return this.childStore.updatePin(pin);
  }

  dueCount(childId: string): number {
    return dueWordCount(this.state, childId, Date.now());
  }

  duePhonemeCount(childId: string): number {
    return duePhonemeSymbols(this.state, childId, Date.now()).length;
  }

  // 复习统计：到期单词 + 待巩固的弱项词
  reviewWordCount(childId: string): number {
    return reviewWordTotal(this.state, childId, Date.now());
  }

  // 复习紧迫度 0..1：到期数量越多、逾期越久越接近 1，用于 Today 页数字渐变着色
  reviewUrgency(childId: string): number {
    const now = Date.now();
    let overdueMs = 0;
    for (const review of this.state.reviews) {
      if (review.childId !== childId || review.dueAt <= 0 || review.dueAt > now) {
        continue;
      }
      const late = now - review.dueAt;
      if (late > overdueMs) {
        overdueMs = late;
      }
    }
    // 弱项词也计入复习总量
    const count = reviewWordTotal(this.state, childId, now) +
      duePhonemeSymbols(this.state, childId, now).length;
    if (count === 0) {
      return 0;
    }
    const perRound = Math.max(1, this.settingsFor(childId).wordsPerSession);
    const countScore = Math.min(1, count / (perRound * 3));
    const day = 24 * 60 * 60 * 1000;
    const overdueScore = Math.min(1, overdueMs / (day * 3));
    return Math.min(1, countScore * 0.6 + overdueScore * 0.4);
  }

  // ---- 应用内消息：只在 24 小时内保留 ----
  messagesIn24h(): AppMessage[] {
    return this.messageStore.messagesIn24h();
  }

  unreadMessageCount(): number {
    return this.messageStore.unreadMessageCount();
  }

  markMessagesRead(): void {
    this.messageStore.markMessagesRead();
  }

  // 当前应用包名：提醒等系统服务从这里取，避免业务代码硬编码
  bundleName(): string {
    const context = this.context;
    return context === null ? '' : context.applicationInfo.name;
  }

  logMessage(kind: string, title: string, body: string): void {
    this.messageStore.logMessage(kind, title, body);
  }

  syncNotices(): void {
    this.messageStore.syncNotices();
  }

  soundsComplete(childId: string): boolean {
    return allPhonemesMastered(this.state, childId);
  }

  weakCards(childId: string, limit: number): SessionCard[] {
    return weakWordCards(this.state, childId, limit);
  }

  pinnedWords(childId: string): string[] {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    return child && child.pinnedWords ? child.pinnedWords.slice() : [];
  }

  isPinned(childId: string, key: string): boolean {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    return child !== undefined && child.pinnedWords !== undefined && child.pinnedWords.includes(key);
  }

  togglePinned(childId: string, key: string): void {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    const list = child.pinnedWords ? child.pinnedWords.slice() : [];
    const index = list.indexOf(key);
    if (index >= 0) {
      list.splice(index, 1);
    } else {
      list.push(key);
    }
    child.pinnedWords = list;
    this.save();
  }

  // 弱项学习：按弱项分排序取前 10 个，不限制学习次数，也不消耗每日轮次
  startWeakStudy(childId: string): number {
    return this.learningStore.startWeakStudy(childId);
  }

  streak(childId: string): number {
    return streakDays(this.state, childId);
  }

  // 完成过至少一轮的天数
  completedDays(childId: string): number {
    let count = 0;
    for (const day of this.state.days) {
      if (day.childId === childId && day.rounds > 0) {
        count += 1;
      }
    }
    return count;
  }

  // 取一次新达到的里程碑并记为已提示，同一档不会重复弹
  takeMilestones(childId: string): Milestone[] {
    const fresh = freshMilestones(this.state, childId);
    for (const milestone of fresh) {
      this.state.milestones.push(milestoneKey(childId, milestone));
    }
    if (fresh.length > 0) {
      this.save();
    }
    return fresh;
  }

  needsBackupReminder(now: number): boolean {
    return needsBackupReminder(this.state, now);
  }

  async markBackupExported(): Promise<void> {
    // 备份完成是低频关键操作，立即落盘，避免合并保存尚未写入就重启导致提醒复现
    markBackupDone(this.state, Date.now());
    this.syncNotices();
    await this.persist();
    this.publishCard();
  }

  currentUnitFor(childId: string): Unit | undefined {
    return currentUnit(this.state, childId);
  }

  currentLibraryFor(childId: string): Library | undefined {
    return currentLibrary(this.state, childId);
  }

  allDoneFor(childId: string): boolean {
    return allDone(this.state, childId);
  }

  ensureCursorFor(childId: string): void {
    ensureCursor(this.state, childId, Date.now());
  }

  // allowResume=false 用于用户显式从某个单元进入：此时不应恢复上一轮的学习快照
  startStudy(childId: string, allowResume: boolean = true): PlanResult {
    return this.learningStore.startStudy(childId, allowResume);
  }

  // 只复习到期内容：数量取用户设置的每轮学习个数，不引入新词
  startReview(childId: string): PlanResult {
    return this.learningStore.startReview(childId);
  }

  revealCard(): void {
    this.learningStore.revealCard();
  }

  async gradeStudy(grade: Grade): Promise<boolean> {
    return this.learningStore.gradeStudy(grade);
  }

  clearSession(): void {
    this.learningStore.clearSession();
  }

  // 刚学完那一轮的练习：单词与音标混成一个队列；再并进最多 5 个弱项词
  startPractice(childId: string): string {
    return this.learningStore.startPractice(childId);
  }

  startQuiz(childId: string): string {
    return this.learningStore.startQuiz(childId);
  }

  startWeakQuiz(childId: string): string {
    return this.learningStore.startWeakQuiz(childId);
  }

  // 图表页的快捷复习：只练习选中日期到期的词，临时队列，不计入今日轮次
  startQuickReview(childId: string, keys: string[]): string {
    return this.learningStore.startQuickReview(childId, keys);
  }

  weekSessions(childId: string): number[] {
    const result: number[] = [];
    const now = Date.now();
    for (let offset = 6; offset >= 0; offset--) {
      const date = new Date(now - offset * 24 * 60 * 60 * 1000);
      const month = date.getMonth() + 1;
      const dayOfMonth = date.getDate();
      const monthText = month < 10 ? `0${month}` : `${month}`;
      const dayText = dayOfMonth < 10 ? `0${dayOfMonth}` : `${dayOfMonth}`;
      const key = `${date.getFullYear()}-${monthText}-${dayText}`;
      const day = this.state.days.find((d: DayState) => d.childId === childId && d.date === key);
      result.push(day ? day.sessions : 0);
    }
    return result;
  }

  monthSessions(childId: string): number[] {
    const now = new Date();
    const year = now.getFullYear();
    const month = now.getMonth();
    const daysInMonth = new Date(year, month + 1, 0).getDate();
    const monthText = month + 1 < 10 ? `0${month + 1}` : `${month + 1}`;
    const result: number[] = [];
    for (let day = 1; day <= daysInMonth; day++) {
      const dayText = day < 10 ? `0${day}` : `${day}`;
      const key = `${year}-${monthText}-${dayText}`;
      const item = this.state.days.find((d: DayState) => d.childId === childId && d.date === key);
      result.push(item ? item.sessions : 0);
    }
    return result;
  }

  async answerChoice(index: number): Promise<void> {
    return this.learningStore.answerChoice(index);
  }

  async answerSpelling(text: string): Promise<void> {
    return this.learningStore.answerSpelling(text);
  }

  // 学习卡复习结束，继续后面的练习；返回是否已经完成
  async continueQuizReview(): Promise<boolean> {
    return this.learningStore.continueQuizReview();
  }

  async nextQuestion(): Promise<boolean> {
    return this.learningStore.nextQuestion();
  }

  // 练习已经走到小结（所有题都处理完）时，确保本轮计入今日轮次；重复调用不会多记
  async ensureRoundCompleted(): Promise<void> {
    return this.learningStore.ensureRoundCompleted();
  }

  quizFirstTryCorrect(): number {
    return this.learningStore.quizFirstTryCorrect();
  }

  // 首次答错的卡片，用于小结里的需复习列表
  quizNeedsReviewCards(): SessionCard[] {
    return this.learningStore.quizNeedsReviewCards();
  }

  // 复习卡内容：单词取释义，音标取说明
  cardFor(kind: ItemKind, key: string): SessionCard | undefined {
    return this.learningStore.cardFor(kind, key);
  }

  clearQuiz(): void {
    this.learningStore.clearQuiz();
  }

  phonemeReview(childId: string, symbol: string): ReviewState | undefined {
    return this.learningStore.phonemeReview(childId, symbol);
  }

  gradePhoneme(childId: string, symbol: string, correct: boolean): void {
    this.learningStore.gradePhoneme(childId, symbol, correct);
  }

  phonemeExamples(childId: string, symbol: string): SessionCard[] {
    return this.learningStore.phonemeExamples(childId, symbol);
  }

  async addWord(word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    return this.dictionaryStore.addWord(word, ipa, pos, meaning, example, meaningCn, ipaUs);
  }

  async addDerivedWord(word: string, ipa: string, ipaUs: string, base: DictEntry): Promise<boolean> {
    return this.dictionaryStore.addDerivedWord(word, ipa, ipaUs, base);
  }

  exportDictionaryCsv(): string {
    return this.dictionaryStore.exportDictionaryCsv();
  }

  async importDictionaryCsv(text: string): Promise<DictionaryImportResult> {
    return this.dictionaryStore.importDictionaryCsv(text);
  }

  canEditEntry(word: string): boolean {
    return this.dictionaryStore.canEditEntry(word);
  }

  async updateWord(original: string, word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    return this.dictionaryStore.updateWord(original, word, ipa, pos, meaning, example, meaningCn, ipaUs);
  }

  async markCleanupDone(word: string): Promise<void> {
    return this.dictionaryStore.markCleanupDone(word);
  }

  async deleteWord(word: string): Promise<boolean> {
    return this.dictionaryStore.deleteWord(word);
  }

  parseImport(text: string, fileName: string, childId: string, appendLibraryId: string): ImportReport {
    return this.libraryStore.parseImport(text, fileName, childId, appendLibraryId);
  }

  async applyImport(report: ImportReport): Promise<void> {
    return this.libraryStore.applyImport(report);
  }

  previewBackup(json: string): BackupPreview | null {
    return this.backupStore.previewBackup(json);
  }

  async applyBackup(json: string, replace: boolean): Promise<boolean> {
    return this.backupStore.applyBackup(json, replace);
  }

  // 整库重建：恢复备份或整体替换状态后，重置快照并一次写回
  async rebuildDatabase(): Promise<void> {
    return this.persistenceStore.rebuildDatabase();
  }

  exportJson(): string {
    return this.backupStore.exportJson();
  }
}
