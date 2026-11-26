import {
  AppState, UserProfile, ConsolidationChain, DayScore, DayState, GraduatedWord, ItemState, Library, PhonemeState,
  RoundLog, TypeScore, Unit, normWord
} from '../../model/Models';
import { normalizeState } from '../../logic/StateNormalize';
import { seedDictionary } from '../../data/SeedData';
import { findEntry } from '../../logic/Scheduler';
import { DictionaryStore } from './DictionaryStore';
import { StoreHost } from './StoreHost';

export interface BackupStorePreview {
  users: number;
  libraries: number;
  dictionary: number;
  // 未毕业与已毕业的词条数，仅用于预览展示
  words: number;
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
        words: parsed.itemStates.length + parsed.graduatedWords.length,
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
    for (const item of parsed.itemStates) {
      const targetUserId = userMap.get(item.userId);
      if (!targetUserId) {
        continue;
      }
      const exists = this.host.state.itemStates.some((s: ItemState) =>
        s.userId === targetUserId && s.wordKey === item.wordKey);
      if (!exists) {
        item.userId = targetUserId;
        this.host.state.itemStates.push(item);
      }
    }
    for (const score of parsed.typeScores) {
      const targetUserId = userMap.get(score.userId);
      if (!targetUserId) {
        continue;
      }
      const exists = this.host.state.typeScores.some((s: TypeScore) =>
        s.userId === targetUserId && s.wordKey === score.wordKey && s.type === score.type);
      if (!exists) {
        score.userId = targetUserId;
        this.host.state.typeScores.push(score);
      }
    }
    for (const word of parsed.graduatedWords) {
      const targetUserId = userMap.get(word.userId);
      if (!targetUserId) {
        continue;
      }
      const exists = this.host.state.graduatedWords.some((g: GraduatedWord) =>
        g.userId === targetUserId && g.wordKey === word.wordKey);
      if (!exists) {
        word.userId = targetUserId;
        this.host.state.graduatedWords.push(word);
      }
    }
    for (const state of parsed.phonemeStates) {
      const targetUserId = userMap.get(state.userId);
      if (!targetUserId) {
        continue;
      }
      const exists = this.host.state.phonemeStates.some((s: PhonemeState) =>
        s.userId === targetUserId && s.symbol === state.symbol);
      if (!exists) {
        state.userId = targetUserId;
        this.host.state.phonemeStates.push(state);
      }
    }
    // 当日作答按（用户，日期，题型）去重；同一行再次导入时累加次数并保持未结算
    for (const score of parsed.dayScores) {
      const targetUserId = userMap.get(score.userId);
      if (!targetUserId) {
        continue;
      }
      const existing = this.host.state.dayScores.find((s: DayScore) => s.userId === targetUserId &&
        s.day === score.day && s.kind === score.kind && s.itemKey === score.itemKey && s.type === score.type);
      if (!existing) {
        score.userId = targetUserId;
        this.host.state.dayScores.push(score);
      } else {
        existing.correct += score.correct;
        existing.wrong += score.wrong;
        existing.settled = 0;
      }
    }
    for (const chain of parsed.consolidation) {
      const targetUserId = userMap.get(chain.userId);
      if (!targetUserId) {
        continue;
      }
      if (!this.host.state.consolidation.some((c: ConsolidationChain) => c.userId === targetUserId)) {
        chain.userId = targetUserId;
        this.host.state.consolidation.push(chain);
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
