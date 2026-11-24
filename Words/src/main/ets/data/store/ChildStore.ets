import {
  ChildProfile,
  Cursor,
  DayState,
  Library,
  ReviewState,
  Settings,
  clampTtsRate,
  newId,
  recallSecondsOf,
  ttsPersonOf,
  ttsRateOf
} from '../../model/Models';
import { StoreHost } from './StoreHost';

const CHILD_COLORS: string[] = ['#4F7CFF', '#FF7A59', '#2FB380', '#8B5CF6', '#F2B705'];

function sanitizeName(raw: string): string {
  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : 'User';
}

// 孩子档案、全局/孩子设置、重置与家长 PIN
export class ChildStore {
  private host: StoreHost;

  constructor(host: StoreHost) {
    this.host = host;
  }

  async switchChild(childId: string): Promise<void> {
    this.host.state.activeChildId = childId;
    this.host.markCardDirty();
    await this.host.persist();
    this.host.publishCard();
  }

  async createChild(name: string): Promise<string> {
    const clean = sanitizeName(name);
    const existing = this.host.state.children.find((c: ChildProfile) =>
      c.name.toLowerCase() === clean.toLowerCase());
    if (existing) {
      this.host.state.activeChildId = existing.id;
      this.host.markCardDirty();
      await this.host.persist();
      this.host.publishCard();
      return existing.id;
    }
    const childId = newId('child');
    const color = CHILD_COLORS[this.host.state.children.length % CHILD_COLORS.length];
    const child: ChildProfile = {
      id: childId,
      name: clean,
      color: color,
      createdAt: Date.now()
    };
    this.host.state.children.push(child);
    this.host.state.activeChildId = childId;
    this.host.markCardDirty();
    this.host.createStarterLibrary(childId);
    await this.host.persist();
    this.host.publishCard();
    return childId;
  }

  async renameChild(childId: string, name: string): Promise<void> {
    const child = this.host.state.children.find((c: ChildProfile) => c.id === childId);
    if (child) {
      child.name = sanitizeName(name);
      this.host.markCardDirty();
      await this.host.persist();
      this.host.publishCard();
    }
  }

  async deleteChild(childId: string): Promise<void> {
    this.host.state.children = this.host.state.children.filter((c: ChildProfile) => c.id !== childId);
    this.host.state.libraries = this.host.state.libraries.filter((l: Library) => l.childId !== childId);
    this.host.state.reviews = this.host.state.reviews.filter((r: ReviewState) => r.childId !== childId);
    this.host.state.days = this.host.state.days.filter((d: DayState) => d.childId !== childId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.childId !== childId);
    if (this.host.state.activeChildId === childId) {
      this.host.state.activeChildId = this.host.state.children.length > 0 ? this.host.state.children[0].id : '';
    }
    this.host.dropSnapshotsOf(childId);
    this.host.markCardDirty();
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

  async updateChildSettings(childId: string, wordsPerSession: number, maxSessionsPerDay: number,
    pauseNewRatio: number): Promise<void> {
    const child = this.host.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    child.wordsPerSession = wordsPerSession;
    child.maxSessionsPerDay = maxSessionsPerDay;
    child.pauseNewRatio = pauseNewRatio;
    this.host.markCardDirty();
    this.host.save();
    // 每轮最大轮次直接影响卡片进度，设置保存后同步一次
    this.host.publishCard();
  }

  recallSecondsFor(childId: string): number {
    const child = this.host.state.children.find((c: ChildProfile) => c.id === childId);
    return recallSecondsOf(child);
  }

  async updateRecallSeconds(childId: string, seconds: number): Promise<void> {
    const child = this.host.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    child.recallSeconds = seconds;
    await this.host.persist();
  }

  ttsRateFor(childId: string): number {
    const child = this.host.state.children.find((c: ChildProfile) => c.id === childId);
    return ttsRateOf(child);
  }

  ttsPersonFor(childId: string): number {
    const child = this.host.state.children.find((c: ChildProfile) => c.id === childId);
    return ttsPersonOf(child);
  }

  async updateTtsSettings(childId: string, rate: number, person: number): Promise<void> {
    const child = this.host.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    child.ttsRate = clampTtsRate(rate);
    child.ttsPerson = person > 0 ? person : 0;
    await this.host.persist();
  }

  async resetChildProgress(childId: string): Promise<void> {
    this.host.state.reviews = this.host.state.reviews.filter((r: ReviewState) => r.childId !== childId);
    this.host.state.days = this.host.state.days.filter((d: DayState) => d.childId !== childId);
    this.host.state.cursors = this.host.state.cursors.filter((c: Cursor) => c.childId !== childId);
    this.host.markReviewsDirty();
    if (this.host.session && this.host.session.childId === childId) {
      this.host.session = null;
    }
    if (this.host.quiz && this.host.quiz.childId === childId) {
      this.host.quiz = null;
    }
    this.host.dropSnapshotsOf(childId);
    await this.host.persist();
  }

  async resetAllData(): Promise<void> {
    this.host.state.children = [];
    this.host.state.libraries = [];
    this.host.state.reviews = [];
    this.host.state.days = [];
    this.host.state.cursors = [];
    this.host.state.activeChildId = '';
    this.host.markReviewsDirty();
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
