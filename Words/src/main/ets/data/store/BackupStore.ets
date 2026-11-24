import { AppState, ChildProfile, DayState, Library, Unit, normWord } from '../../model/Models';
import { normalizeState } from '../../logic/StateNormalize';
import { seedDictionary } from '../../data/SeedData';
import { findEntry, findReview } from '../../logic/Scheduler';
import { DictionaryStore } from './DictionaryStore';
import { StoreHost } from './StoreHost';

export interface BackupStorePreview {
  children: number;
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
        children: parsed.children.length,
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
      if (!this.host.state.activeChildId && this.host.state.children.length > 0) {
        this.host.state.activeChildId = this.host.state.children[0].id;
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
    const childMap = new Map<string, string>();
    for (const child of parsed.children) {
      const existing = this.host.state.children.find((c: ChildProfile) =>
        c.id === child.id || c.name.toLowerCase() === child.name.toLowerCase());
      if (existing) {
        childMap.set(child.id, existing.id);
      } else {
        this.host.state.children.push(child);
        childMap.set(child.id, child.id);
      }
    }
    for (const entry of parsed.dictionary) {
      if (!findEntry(this.host.state, entry.word)) {
        this.host.state.dictionary.push(entry);
      }
    }
    for (const library of parsed.libraries) {
      const targetChildId = childMap.get(library.childId);
      if (!targetChildId) {
        continue;
      }
      const existing = this.host.state.libraries.find((l: Library) =>
        l.childId === targetChildId && l.name === library.name);
      if (!existing) {
        this.host.state.libraries.push({
          id: library.id,
          childId: targetChildId,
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
      const targetChildId = childMap.get(review.childId);
      if (!targetChildId) {
        continue;
      }
      if (!findReview(this.host.state, targetChildId, review.kind, review.key)) {
        review.childId = targetChildId;
        this.host.state.reviews.push(review);
      }
    }
    for (const day of parsed.days) {
      const targetChildId = childMap.get(day.childId);
      if (!targetChildId) {
        continue;
      }
      const key = `${targetChildId}|${day.date}`;
      if (!this.host.state.days.some((d: DayState) => d.key === key)) {
        day.childId = targetChildId;
        day.key = key;
        this.host.state.days.push(day);
      }
    }
    if (!this.host.state.activeChildId && this.host.state.children.length > 0) {
      this.host.state.activeChildId = this.host.state.children[0].id;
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
