import { AppState, UserProfile, DayState, Library, RoundLog, Unit, normWord } from '../../model/Models';
import { normalizeState } from '../../logic/StateNormalize';
import { seedDictionary } from '../../data/SeedData';
import { findEntry, findReview } from '../../logic/Scheduler';
import { DictionaryStore } from './DictionaryStore';
import { StoreHost } from './StoreHost';

export interface BackupStorePreview {
  users: number;
  libraries: number;
  dictionary: number;
  reviews: number;
  days: number;
}

// 备份导入导出：预览、整体替换/合并、导出 JSON
export class BackupStore {
  private host: StoreHost;
  private dictionary: DictionaryStore;

  constructor(host: StoreHost, dictionary: DictionaryStore) {
    this.host = host;
    this.dictionary = dictionary;
  }

  previewBackup(json: string): BackupStorePreview | null {
    try {
      const parsed = normalizeState(JSON.parse(json) as AppState);
      return {
        users: parsed.users.length,
        libraries: parsed.libraries.length,
        dictionary: parsed.dictionary.length,
        reviews: parsed.reviews.length,
        days: parsed.days.length
      };
    } catch (error) {
      return null;
    }
  }

  async applyBackup(json: string, replace: boolean): Promise<boolean> {
    let parsed: AppState;
    try {
      parsed = normalizeState(JSON.parse(json) as AppState);
    } catch (error) {
      return false;
    }
    if (replace) {
      if (parsed.dictionary.length === 0) {
        parsed.dictionary = this.host.state.dictionary;
      }
      this.host.state = parsed;
      this.host.state.dirtySinceBackup = true;
      if (this.dictionary.hasBundledEntries()) {
        this.dictionary.mergeBundledDictionary();
        this.host.state.dictionaryFingerprint = this.host.context === null
          ? this.host.state.dictionaryFingerprint
          : this.dictionary.bundledFingerprint(this.host.context);
      } else if (this.host.state.dictionary.length === 0) {
        this.host.state.dictionary = seedDictionary();
      }
      if (!this.host.state.activeUserId && this.host.state.users.length > 0) {
        this.host.state.activeUserId = this.host.state.users[0].id;
      }
      this.host.session = null;
      this.host.quiz = null;
      // 备份里可能带着导出时的未完成会话，导入后不再恢复
      this.host.state.sessionSnapshot = '';
      this.host.state.quizSnapshot = '';
      this.host.state.practiceSnapshot = '';
      await this.host.rebuildDatabase();
      this.host.publishCard();
      return true;
    }
    const userMap = new Map<string, string>();
    for (const user of parsed.users) {
      const existing = this.host.state.users.find((c: UserProfile) =>
        c.id === user.id || c.name.toLowerCase() === user.name.toLowerCase());
      if (existing) {
        userMap.set(user.id, existing.id);
      } else {
        this.host.state.users.push(user);
        userMap.set(user.id, user.id);
      }
    }
    for (const entry of parsed.dictionary) {
      if (!findEntry(this.host.state, entry.word)) {
        this.host.state.dictionary.push(entry);
      }
    }
    for (const library of parsed.libraries) {
      const targetUserId = userMap.get(library.userId);
      if (!targetUserId) {
        continue;
      }
      const existing = this.host.state.libraries.find((l: Library) =>
        l.userId === targetUserId && l.name === library.name);
      if (!existing) {
        this.host.state.libraries.push({
          id: library.id,
          userId: targetUserId,
          name: library.name,
          units: library.units
        });
        continue;
      }
      for (const unit of library.units) {
        const sameUnit = existing.units.find((u: Unit) => u.title === unit.title);
        if (sameUnit) {
          for (const spelling of unit.words) {
            if (!sameUnit.words.some((w: string) => normWord(w) === normWord(spelling))) {
              sameUnit.words.push(spelling);
            }
          }
        } else {
          existing.units.push({ id: unit.id, title: unit.title, words: unit.words.slice() });
        }
      }
    }
    for (const review of parsed.reviews) {
      const targetUserId = userMap.get(review.userId);
      if (!targetUserId) {
        continue;
      }
      if (!findReview(this.host.state, targetUserId, review.kind, review.key)) {
        review.userId = targetUserId;
        this.host.state.reviews.push(review);
      }
    }
    for (const day of parsed.days) {
      const targetUserId = userMap.get(day.userId);
      if (!targetUserId) {
        continue;
      }
      const key = `${targetUserId}|${day.date}`;
      if (!this.host.state.days.some((d: DayState) => d.key === key)) {
        day.userId = targetUserId;
        day.key = key;
        this.host.state.days.push(day);
      }
    }
    // 轮次记录按 userId|startedAt 去重后补入，重复导入不会产生双份
    for (const round of parsed.roundLogs) {
      const targetUserId = userMap.get(round.userId);
      if (!targetUserId) {
        continue;
      }
      const id = `${targetUserId}|${round.startedAt}`;
      if (!this.host.state.roundLogs.some((r: RoundLog) => r.id === id)) {
        this.host.state.roundLogs.push({
          id: id,
          userId: targetUserId,
          startedAt: round.startedAt,
          items: round.items
        });
      }
    }
    if (!this.host.state.activeUserId && this.host.state.users.length > 0) {
      this.host.state.activeUserId = this.host.state.users[0].id;
    }
    this.host.state.dirtySinceBackup = true;
    this.host.state.sessionSnapshot = '';
    this.host.state.quizSnapshot = '';
    this.host.state.practiceSnapshot = '';
    await this.host.rebuildDatabase();
    this.host.publishCard();
    return true;
  }

  exportJson(): string {
    return JSON.stringify(this.host.state, null, 2);
  }
}
