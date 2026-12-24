import {
  UserProfile,
  ConsolidationChain,
  Cursor,
  DayScore,
  DayState,
  GraduatedWord,
  ItemState,
  Library,
  PhonemeState,
  TypeScore,
  RoundLog,
  Settings,
  DEFAULT_PARENT_PIN,
  clampTtsRate,
  newId,
  recallSecondsOf,
  todayKey,
  ttsPersonOf,
  ttsRateOf
} from '../../model/Models';
import { dropCountedRoundsOf, dailySettings, dayEndOf, dayStartOf, getDayState } from '../../logic/Scheduler';
import { resetDailyPlan } from '../../logic/DailyReset';
import { repickDailyPhonemes } from '../../logic/PhonemePlan';
import { ALL_QUIZ_TYPES, clampQuizPoints } from '../../logic/Score';
import { FIRST_PACK_ID } from '../../logic/LibraryPacks';
import { StoreHost } from './StoreHost';

const USER_COLORS: string[] = ['#4F7CFF', '#FF7A59', '#2FB380', '#8B5CF6', '#F2B705'];

function sanitizeName(raw: string): string {
  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : 'User';
}

// 用户档案、全局/用户设置、重置与家长 PIN
export class UserStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  async switchUser(userId: string): Promise<void> {
    this.host.state.activeUserId = userId;
    this.host.markCardDirty();
    await this.host.persist();
    this.host.publishCard();
  }

  async createUser(name: string): Promise<string> {
    const clean = sanitizeName(name);
    const existing = this.host.state.users.find((c: UserProfile) =>
      c.name.toLowerCase() === clean.toLowerCase());
    if (existing) {
      this.host.state.activeUserId = existing.id;
      this.host.markCardDirty();
      await this.host.persist();
      this.host.publishCard();
      return existing.id;
    }
    const userId = newId('user');
    const color = USER_COLORS[this.host.state.users.length % USER_COLORS.length];
    const user: UserProfile = {
      id: userId,
      name: clean,
      color: color,
      createdAt: Date.now()
    };
    this.host.state.users.push(user);
    this.host.state.activeUserId = userId;
    this.host.markCardDirty();
    // 首次建档直接给「第 1 级」；随包词库不可用时退回内置的 Starter 词库
    if (!this.host.createBuiltinLibrary(userId, FIRST_PACK_ID)) {
      this.host.createStarterLibrary(userId);
    }
    await this.host.persist();
    this.host.publishCard();
    return userId;
  }

  async renameUser(userId: string, name: string): Promise<void> {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (user) {
      user.name = sanitizeName(name);
      this.host.markCardDirty();
      await this.host.persist();
      this.host.publishCard();
    }
  }

  async deleteUser(userId: string): Promise<void> {
    this.host.state.users = this.host.state.users.filter((c: UserProfile) => c.id !== userId);
    this.host.state.libraries = this.host.state.libraries.filter((l: Library) => l.userId !== userId);
    this.host.markLibrariesDirty();
    this.clearLearningRows(userId);
    dropCountedRoundsOf(this.host.state, userId);
    this.host.state.days = this.host.state.days.filter((d: DayState) => d.userId !== userId);
    this.host.state.roundLogs = this.host.state.roundLogs.filter((r: RoundLog) => r.userId !== userId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.userId !== userId);
    if (this.host.state.activeUserId === userId) {
      this.host.state.activeUserId = this.host.state.users.length > 0 ? this.host.state.users[0].id : '';
    }
    this.host.dropSnapshotsOf(userId);
    this.host.markCardDirty();
    this.host.markRoundsDirty();
    await this.host.persist();
    this.host.publishCard();
  }

  async updateSettings(next: Settings): Promise<void> {
    this.host.state.settings = next;
    this.host.markCardDirty();
    this.host.save();
    if (this.host.cardConfigChanged()) {
      this.host.publishCard();
    }
  }

  // 系统提醒发布后回写 id；没有变化时不重复写盘
  async setReminderId(id: number): Promise<void> {
    if (this.host.state.settings.reminderId === id) {
      return;
    }
    this.host.state.settings.reminderId = id;
    await this.host.persist();
  }

  async updateUserSettings(userId: string, wordsPerSession: number, maxSessionsPerDay: number,
    newWordsPerDay?: number, phonemeEnabled?: number, phonemesPerDay?: number): Promise<void> {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return;
    }
    user.wordsPerSession = wordsPerSession;
    user.maxSessionsPerDay = maxSessionsPerDay;
    // 新字段：undefined 表示不修改，-1 表示恢复未设置（读取时回退默认值）
    if (newWordsPerDay !== undefined) {
      user.newWordsPerDay = newWordsPerDay < 0 ? undefined : newWordsPerDay;
    }
    if (phonemeEnabled !== undefined) {
      user.phonemeEnabled = phonemeEnabled < 0 ? undefined : phonemeEnabled !== 0;
    }
    if (phonemesPerDay !== undefined) {
      user.phonemesPerDay = phonemesPerDay < 0 ? undefined : phonemesPerDay;
    }
    // 当天集合立即按新设置重选：已展示的保留，只补差额
    if (phonemesPerDay !== undefined || phonemeEnabled !== undefined) {
      const now = Date.now();
      const dayState = getDayState(this.host.state, userId, todayKey());
      const cfg = dailySettings(this.host.state, userId);
      const count = cfg.phonemeEnabled ? Math.max(0, Math.floor(cfg.phonemesPerDay)) : 0;
      repickDailyPhonemes(this.host.state, userId, dayState, count, dayStartOf(now), dayEndOf(now));
    }
    this.host.markCardDirty();
    this.host.save();
    // 每轮最大轮次直接影响卡片进度，设置保存后同步一次
    this.host.publishCard();
  }

  // 隐藏题型按用户存：只接受合法题型，顺序固定，写完立刻落库；
  // 空数组表示「一个都没隐藏」，与 undefined（未设置，回退设备级默认）区分开
  setDisabledQuizTypes(userId: string, types: string[]): void {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return;
    }
    const clean: string[] = [];
    for (const type of ALL_QUIZ_TYPES) {
      if (types.includes(type)) {
        clean.push(type);
      }
    }
    user.disabledQuizTypes = clean;
    this.host.markCardDirty();
    this.host.save();
  }

  // 题型单次分值：只接受合法题型，值夹在 1–99（满分 100 至少需要两次答对）
  async updateQuizPoints(type: string, value: number): Promise<void> {
    if (!ALL_QUIZ_TYPES.includes(type)) {
      return;
    }
    this.host.state.quizPoints[type] = clampQuizPoints(value);
    // markCardDirty 只影响卡片推送，不推 stateRev；界面重算靠调用方的 onChange → bump()
    this.host.markCardDirty();
    this.host.save();
  }

  recallSecondsFor(userId: string): number {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    return recallSecondsOf(user);
  }

  async updateRecallSeconds(userId: string, seconds: number): Promise<void> {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return;
    }
    user.recallSeconds = seconds;
    await this.host.persist();
  }

  ttsRateFor(userId: string): number {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    return ttsRateOf(user);
  }

  ttsPersonFor(userId: string): number {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    return ttsPersonOf(user);
  }

  async updateTtsSettings(userId: string, rate: number, person: number): Promise<void> {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return;
    }
    user.ttsRate = clampTtsRate(rate);
    user.ttsPerson = person > 0 ? person : 0;
    await this.host.persist();
  }

  // 学习卡默认状态：四项按用户各存一份，避免同一设备上多个学习者互相覆盖。
  // 写完立刻落库；不清成 undefined，用户显式选过的值优先于设备级默认
  setStudyDefaults(userId: string, meaningExpanded: boolean, ipaExpanded: boolean,
    autoSpeak: boolean, showMeaningCn: boolean): void {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return;
    }
    user.studyMeaningExpanded = meaningExpanded;
    user.studyIpaExpanded = ipaExpanded;
    user.autoSpeakOnCard = autoSpeak;
    user.showMeaningCn = showMeaningCn;
    this.host.markCardDirty();
    this.host.save();
  }

  // 学习策略五项按用户各存一份：巩固范围与数量、池容量倍率、即将毕业阈值、补位抽查占比。
  // 写完立刻落库；不清成 undefined，用户显式选过的值优先于设备级默认
  setLearningStrategy(userId: string, consolidationMode: string, consolidationSize: number,
    poolMultiplier: number, nearingProgress: number, refillSpotPercent: number): void {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return;
    }
    // 巩固范围只有 full / sample 两种合法取值，其余一律按 full 落库
    user.consolidationMode = consolidationMode === 'sample' ? 'sample' : 'full';
    user.consolidationSize = consolidationSize;
    user.poolMultiplier = poolMultiplier;
    user.nearingProgress = nearingProgress;
    user.refillSpotPercent = refillSpotPercent;
    this.host.markCardDirty();
    this.host.save();
  }

  // 清掉某用户在五张新表与巩固链里的行，避免删档后同步时被重新写回
  private clearLearningRows(userId: string): void {
    this.host.state.itemStates = this.host.state.itemStates.filter((s: ItemState) => s.userId !== userId);
    this.host.markItemStatesDirty();
    this.host.state.typeScores = this.host.state.typeScores.filter((s: TypeScore) => s.userId !== userId);
    this.host.markTypeScoresDirty();
    this.host.state.graduatedWords =
      this.host.state.graduatedWords.filter((g: GraduatedWord) => g.userId !== userId);
    this.host.markGraduatedWordsDirty();
    this.host.state.phonemeStates =
      this.host.state.phonemeStates.filter((s: PhonemeState) => s.userId !== userId);
    this.host.markPhonemeStatesDirty();
    this.host.state.dayScores = this.host.state.dayScores.filter((s: DayScore) => s.userId !== userId);
    this.host.state.consolidation =
      this.host.state.consolidation.filter((c: ConsolidationChain) => c.userId !== userId);
    this.host.markDayScoresDirty();
  }

  async resetUserProgress(userId: string): Promise<void> {
    this.clearLearningRows(userId);
    dropCountedRoundsOf(this.host.state, userId);
    this.host.state.days = this.host.state.days.filter((d: DayState) => d.userId !== userId);
    this.host.state.roundLogs = this.host.state.roundLogs.filter((r: RoundLog) => r.userId !== userId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.userId !== userId);
    this.host.markRoundsDirty();
    if (this.host.session && this.host.session.userId === userId) {
      this.host.session = null;
    }
    if (this.host.quiz && this.host.quiz.userId === userId) {
      this.host.quiz = null;
    }
    this.host.dropSnapshotsOf(userId);
    await this.host.persist();
  }

  // 重置当日学习计划：未毕业词状态清 0 并按条件重新建池，当天轮次、学习记录与报告还原。
  // 毕业词的毕业状态与抽查记录保留，仅清当日练次；历史日期的数据不受影响。
  async resetTodayPlan(userId: string): Promise<void> {
    resetDailyPlan(this.host.state, userId, todayKey());
    this.host.markItemStatesDirty();
    this.host.markTypeScoresDirty();
    this.host.markGraduatedWordsDirty();
    this.host.markPhonemeStatesDirty();
    this.host.markDayScoresDirty();
    this.host.markRoundsDirty();
    if (this.host.session && this.host.session.userId === userId) {
      this.host.session = null;
    }
    if (this.host.quiz && this.host.quiz.userId === userId) {
      this.host.quiz = null;
    }
    this.host.lastStudyWords = [];
    this.host.lastStudySounds = [];
    this.host.dropSnapshotsOf(userId);
    await this.host.persist();
  }

  // 重新生成当天学习池：丢壉当天池里的新词与抽查词，按当前设置重新组池。
  // 已作答的成绩、未毕业词进度、毕业状态全部保留；下次开轮时自动重建。
  async rebuildTodayPool(userId: string): Promise<void> {
    const dayState = getDayState(this.host.state, userId, todayKey());
    dayState.poolWords = [];
    dayState.poolPhonemes = [];
    dayState.poolReady = 0;
    // 当天新词名额一并回退：否则重建后新词定额已用完，池里不会再有新词
    dayState.newIntroduced = 0;
    this.host.markRoundsDirty();
    if (this.host.session && this.host.session.userId === userId) {
      this.host.session = null;
    }
    if (this.host.quiz && this.host.quiz.userId === userId) {
      this.host.quiz = null;
    }
    this.host.dropSnapshotsOf(userId);
    await this.host.persist();
  }

  async resetAllData(): Promise<void> {
    // 隐藏题型既存设备级默认，也存在每个用户档案里：两处一起清，避免旧值残留
    for (const user of this.host.state.users) {
      user.disabledQuizTypes = undefined;
    }
    this.host.state.users = [];
    this.host.state.libraries = [];
    this.host.markLibrariesDirty();
    this.host.state.itemStates = [];
    this.host.markItemStatesDirty();
    this.host.state.typeScores = [];
    this.host.markTypeScoresDirty();
    this.host.state.graduatedWords = [];
    this.host.markGraduatedWordsDirty();
    this.host.state.phonemeStates = [];
    this.host.markPhonemeStatesDirty();
    this.host.state.dayScores = [];
    this.host.markDayScoresDirty();
    this.host.state.consolidation = [];
    this.host.state.days = [];
    this.host.state.roundLogs = [];
    this.host.state.cursors = [];
    this.host.state.activeUserId = '';
    this.host.state.countedRounds = [];
    this.host.state.disabledQuizTypes = [];
    this.host.markRoundsDirty();
    this.host.session = null;
    this.host.quiz = null;
    this.host.state.sessionSnapshot = '';
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    await this.host.persist();
  }

  verifyPin(pin: string): boolean {
    const expected = this.host.state.parentPin.length > 0 ? this.host.state.parentPin : DEFAULT_PARENT_PIN;
    return pin === expected;
  }

  async updatePin(pin: string): Promise<void> {
    this.host.state.parentPin = pin;
    await this.host.persist();
  }
}
