import {
  UserProfile,
  Cursor,
  DayState,
  Library,
  ReviewState,
  RoundLog,
  Settings,
  clampTtsRate,
  newId,
  recallSecondsOf,
  ttsPersonOf,
  ttsRateOf
} from '../../model/Models';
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
    this.host.createStarterLibrary(userId);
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
    this.host.state.reviews = this.host.state.reviews.filter((r: ReviewState) => r.userId !== userId);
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
    pauseNewRatio: number): Promise<void> {
    const user = this.host.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return;
    }
    user.wordsPerSession = wordsPerSession;
    user.maxSessionsPerDay = maxSessionsPerDay;
    user.pauseNewRatio = pauseNewRatio;
    this.host.markCardDirty();
    this.host.save();
    // 每轮最大轮次直接影响卡片进度，设置保存后同步一次
    this.host.publishCard();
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

  async resetUserProgress(userId: string): Promise<void> {
    this.host.state.reviews = this.host.state.reviews.filter((r: ReviewState) => r.userId !== userId);
    this.host.state.days = this.host.state.days.filter((d: DayState) => d.userId !== userId);
    this.host.state.roundLogs = this.host.state.roundLogs.filter((r: RoundLog) => r.userId !== userId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.userId !== userId);
    this.host.markReviewsDirty();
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
    this.host.state.users = [];
    this.host.state.libraries = [];
    this.host.state.reviews = [];
    this.host.state.days = [];
    this.host.state.roundLogs = [];
    this.host.state.cursors = [];
    this.host.state.activeUserId = '';
    this.host.markReviewsDirty();
    this.host.markRoundsDirty();
    this.host.session = null;
    this.host.quiz = null;
    this.host.state.sessionSnapshot = '';
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    await this.host.persist();
  }

  verifyPin(pin: string): boolean {
    const expected = this.host.state.parentPin.length > 0 ? this.host.state.parentPin : '1234';
    return pin === expected;
  }

  async updatePin(pin: string): Promise<void> {
    this.host.state.parentPin = pin;
    await this.host.persist();
  }
}
