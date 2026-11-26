import {
  AppState,
  UserProfile,
  Cursor,
  DayState,
  DictEntry,
  Grade,
  ItemKind,
  Library,
  PlanResult,
  QuizPlan,
  QuizQuestion,
  REASON_ALL_DONE,
  REASON_DAILY_LIMIT,
  REASON_NONE,
  REASON_NO_CARDS,
  REASON_NO_USER,
  REASON_NO_LIBRARY,
  REASON_NO_LEARNED,
  ReviewState,
  Settings,
  SessionCard,
  Unit,
  cardShowsChinese,
  ipaFor,
  meaningFor,
  normWord,
  todayKey
} from '../model/Models';
import { PHONEMES, PhonemeInfo, containsPhoneme, displayPhoneme, ipaPhonemes } from '../data/PhonemeData';
import { dictionaryIndexFor } from './DictionaryIndex';
import { derivedEntryFor, resolveBaseForm } from './WordForms';

const DAY_MS = 24 * 60 * 60 * 1000;

export function findReview(state: AppState, userId: string, kind: ItemKind, key: string): ReviewState | undefined {
  return state.reviews.find((r: ReviewState) => r.userId === userId && r.kind === kind && r.key === key);
}

export function ensureReview(state: AppState, userId: string, kind: ItemKind, key: string, now: number): ReviewState {
  const existing = findReview(state, userId, kind, key);
  if (existing) {
    return existing;
  }
  const created: ReviewState = {
    userId: userId,
    kind: kind,
    key: key,
    ease: 2.5,
    intervalDays: 0,
    reps: 0,
    dueAt: 0,
    lastGrade: -1,
    goodStreak: 0,
    mastered: false,
    lastAt: 0,
    lapses: 0,
    weakScore: 0
  };
  state.reviews.push(created);
  return created;
}

export function applyGrade(review: ReviewState, grade: Grade, now: number): void {
  review.lastAt = now;
  review.lastGrade = grade;
  const weak = review.weakScore === undefined ? 0 : review.weakScore;
  if (grade === Grade.AGAIN) {
    review.ease = Math.max(1.3, review.ease - 0.2);
    review.reps = 0;
    review.intervalDays = 0;
    review.goodStreak = 0;
    review.mastered = false;
    review.lapses += 1;
    review.weakScore = Math.min(6, weak + 2);
    review.dueAt = now + 10 * 60 * 1000;
    return;
  }
  review.reps += 1;
  if (grade === Grade.HARD) {
    review.ease = Math.max(1.3, review.ease - 0.15);
    review.intervalDays = review.intervalDays <= 0 ? 1 : Math.max(1, Math.round(review.intervalDays * 1.2));
    review.goodStreak = 0;
    review.mastered = false;
    review.weakScore = Math.max(0, weak - 1);
  } else {
    if (review.reps === 1) {
      review.intervalDays = 1;
    } else if (review.reps === 2) {
      review.intervalDays = 3;
    } else {
      review.intervalDays = Math.max(1, Math.round(review.intervalDays * review.ease));
    }
    review.goodStreak += 1;
    review.lapses = Math.max(0, review.lapses - 1);
    review.weakScore = Math.max(0, weak - 2);
    if (review.goodStreak >= 2 && review.intervalDays >= 1) {
      review.mastered = true;
    }
  }
  review.dueAt = now + review.intervalDays * DAY_MS;
}

export function getDayState(state: AppState, userId: string, date: string): DayState {
  const key = `${userId}|${date}`;
  let day = state.days.find((d: DayState) => d.key === key);
  if (!day) {
    day = {
      key: key,
      userId: userId,
      date: date,
      sessions: 0,
      rounds: 0,
      newIntroduced: 0,
      lastUnmasteredRatio: 0
    };
    state.days.push(day);
  }
  return day;
}

// 完成一轮（学习 + 练习 + 小结）后计入当天轮次；调用方负责幂等
export function completeRound(state: AppState, userId: string, date: string): DayState {
  const day = getDayState(state, userId, date);
  day.rounds += 1;
  // sessions 继续保留给连续天数与周/月统计
  day.sessions += 1;
  return day;
}

export function userLibraries(state: AppState, userId: string): Library[] {
  return state.libraries.filter((l: Library) => l.userId === userId);
}

export function getCursor(state: AppState, userId: string): Cursor | undefined {
  return state.cursors.find((c: Cursor) => c.userId === userId);
}

export function ensureCursor(state: AppState, userId: string, now: number): Cursor | null {
  const libs = userLibraries(state, userId);
  if (libs.length === 0 || libs[0].units.length === 0) {
    return null;
  }
  let cursor = getCursor(state, userId);
  if (!cursor) {
    cursor = {
      userId: userId,
      libraryId: libs[0].id,
      unitId: libs[0].units[0].id,
      updatedAt: now
    };
    state.cursors.push(cursor);
    return cursor;
  }
  const current = cursor;
  let library: Library | undefined = undefined;
  for (const item of libs) {
    if (item.id === current.libraryId) {
      library = item;
      break;
    }
  }
  if (!library) {
    current.libraryId = libs[0].id;
    current.unitId = libs[0].units.length > 0 ? libs[0].units[0].id : '';
    return current;
  }
  let unit: Unit | undefined = undefined;
  for (const item of library.units) {
    if (item.id === current.unitId) {
      unit = item;
      break;
    }
  }
  if (!unit) {
    current.unitId = library.units.length > 0 ? library.units[0].id : '';
  }
  return current;
}

export function findUnit(state: AppState, userId: string, libraryId: string, unitId: string): Unit | undefined {
  const library = userLibraries(state, userId).find((l: Library) => l.id === libraryId);
  if (!library) {
    return undefined;
  }
  return library.units.find((u: Unit) => u.id === unitId);
}

export function currentLibrary(state: AppState, userId: string): Library | undefined {
  const cursor = getCursor(state, userId);
  if (!cursor) {
    return undefined;
  }
  return userLibraries(state, userId).find((l: Library) => l.id === cursor.libraryId);
}

export function currentUnit(state: AppState, userId: string): Unit | undefined {
  const cursor = getCursor(state, userId);
  if (!cursor) {
    return undefined;
  }
  return findUnit(state, userId, cursor.libraryId, cursor.unitId);
}

export function unitDictEntries(state: AppState, unit: Unit): DictEntry[] {
  const entries: DictEntry[] = [];
  for (const spelling of unit.words) {
    const entry = findEntry(state, spelling);
    if (entry) {
      entries.push(entry);
    }
  }
  return entries;
}

// 词典查询走共享索引（O(1)），索引按词典数组变化自动失效
// 未收录的变形词自动挂到词库里的原形（如 studies -> study），不要求把每个形态都建成词条
export function findEntry(state: AppState, spelling: string): DictEntry | undefined {
  const index = dictionaryIndexFor(state.dictionary);
  const exact = index.find(spelling);
  if (exact) {
    return exact;
  }
  const baseWord = resolveBaseForm(spelling, (candidate: string) => index.find(candidate) !== undefined);
  if (baseWord.length === 0) {
    return undefined;
  }
  const base = index.find(baseWord);
  return base ? derivedEntryFor(base, spelling) : undefined;
}

export function isUnitMastered(state: AppState, userId: string, unit: Unit): boolean {
  if (unit.words.length === 0) {
    return true;
  }
  for (const spelling of unit.words) {
    const review = findReview(state, userId, ItemKind.WORD, normWord(spelling));
    if (!review || !review.mastered) {
      return false;
    }
  }
  return true;
}

export function masteredCount(state: AppState, userId: string, unit: Unit): number {
  let count = 0;
  for (const spelling of unit.words) {
    const review = findReview(state, userId, ItemKind.WORD, normWord(spelling));
    if (review && review.mastered) {
      count += 1;
    }
  }
  return count;
}

function nextUnit(state: AppState, userId: string, libraryId: string, unitId: string): Cursor | null {
  const libs = userLibraries(state, userId);
  const libIndex = libs.findIndex((l: Library) => l.id === libraryId);
  if (libIndex < 0) {
    return null;
  }
  const library = libs[libIndex];
  const unitIndex = library.units.findIndex((u: Unit) => u.id === unitId);
  for (let i = unitIndex + 1; i < library.units.length; i++) {
    return { userId: userId, libraryId: libraryId, unitId: library.units[i].id, updatedAt: Date.now() };
  }
  for (let i = libIndex + 1; i < libs.length; i++) {
    if (libs[i].units.length > 0) {
      return { userId: userId, libraryId: libs[i].id, unitId: libs[i].units[0].id, updatedAt: Date.now() };
    }
  }
  return null;
}

// 判定标准是“所有单元都已掌握”，不是“全部学过且当前未到期”
export function allDone(state: AppState, userId: string): boolean {
  const libs = userLibraries(state, userId);
  if (libs.length === 0) {
    return false;
  }
  for (const library of libs) {
    for (const unit of library.units) {
      if (!isUnitMastered(state, userId, unit)) {
        return false;
      }
    }
  }
  return true;
}

export function advanceIfComplete(state: AppState, userId: string, now: number): void {
  let cursor = ensureCursor(state, userId, now);
  if (!cursor) {
    return;
  }
  let guard = 0;
  while (guard < 500) {
    guard += 1;
    const unit = findUnit(state, userId, cursor.libraryId, cursor.unitId);
    if (!unit) {
      const next = nextUnit(state, userId, cursor.libraryId, cursor.unitId);
      if (!next) {
        return;
      }
      cursor.libraryId = next.libraryId;
      cursor.unitId = next.unitId;
      continue;
    }
    if (!isUnitMastered(state, userId, unit)) {
      return;
    }
    const next = nextUnit(state, userId, cursor.libraryId, cursor.unitId);
    if (!next) {
      return;
    }
    cursor.libraryId = next.libraryId;
    cursor.unitId = next.unitId;
    cursor.updatedAt = now;
  }
}

export function setCursor(state: AppState, userId: string, libraryId: string, unitId: string, now: number): void {
  let cursor = getCursor(state, userId);
  if (!cursor) {
    cursor = { userId: userId, libraryId: libraryId, unitId: unitId, updatedAt: now };
    state.cursors.push(cursor);
    return;
  }
  cursor.libraryId = libraryId;
  cursor.unitId = unitId;
  cursor.updatedAt = now;
}

export function dueWordKeys(state: AppState, userId: string, now: number): string[] {
  const libs = userLibraries(state, userId);
  const keys: string[] = [];
  const due = state.reviews
    .filter((r: ReviewState) =>
      r.userId === userId && r.kind === ItemKind.WORD && r.dueAt > 0 && r.dueAt <= now)
    .sort((a: ReviewState, b: ReviewState) => a.dueAt - b.dueAt);
  for (const review of due) {
    let inLibrary = false;
    for (const library of libs) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          if (normWord(spelling) === review.key) {
            inLibrary = true;
            break;
          }
        }
        if (inLibrary) {
          break;
        }
      }
      if (inLibrary) {
        break;
      }
    }
    if (inLibrary && !keys.includes(review.key)) {
      keys.push(review.key);
    }
  }
  return keys;
}

export function dueWordCount(state: AppState, userId: string, now: number): number {
  return dueWordKeys(state, userId, now).length;
}

// 待巩固的弱项词，按弱项程度从高到低
export function weakWordKeys(state: AppState, userId: string): string[] {
  const weak = state.reviews
    .filter((r: ReviewState) => r.userId === userId && r.kind === ItemKind.WORD &&
      (r.weakScore === undefined ? 0 : r.weakScore) > 0 && findEntry(state, r.key) !== undefined)
    .sort((a: ReviewState, b: ReviewState) => {
      const scoreA = a.weakScore === undefined ? 0 : a.weakScore;
      const scoreB = b.weakScore === undefined ? 0 : b.weakScore;
      if (scoreB !== scoreA) {
        return scoreB - scoreA;
      }
      return b.lapses - a.lapses;
    });
  const keys: string[] = [];
  for (const review of weak) {
    if (!keys.includes(review.key)) {
      keys.push(review.key);
    }
  }
  return keys;
}

// 复习统计：到期单词 + 待巩固的弱项词，去重
export function reviewWordTotal(state: AppState, userId: string, now: number): number {
  const keys = dueWordKeys(state, userId, now);
  for (const key of weakWordKeys(state, userId)) {
    if (!keys.includes(key)) {
      keys.push(key);
    }
  }
  return keys.length;
}

export function duePhonemeSymbols(state: AppState, userId: string, now: number): string[] {
  return state.reviews
    .filter((r: ReviewState) =>
      r.userId === userId && r.kind === ItemKind.PHONEME && r.dueAt > 0 && r.dueAt <= now)
    .sort((a: ReviewState, b: ReviewState) => a.dueAt - b.dueAt)
    .map((r: ReviewState) => r.key);
}

export function newPhonemeSymbol(state: AppState, userId: string): string {
  for (const info of PHONEMES) {
    if (!findReview(state, userId, ItemKind.PHONEME, info.symbol)) {
      return info.symbol;
    }
  }
  return '';
}

export const WORD_RATIO = 0.7;

// 48 个音标是否都已掌握；音标优先模式下全部掌握后才解锁单词
export function allPhonemesMastered(state: AppState, userId: string): boolean {
  for (const info of PHONEMES) {
    const review = findReview(state, userId, ItemKind.PHONEME, info.symbol);
    if (!review || !review.mastered) {
      return false;
    }
  }
  return true;
}

// 取最多 limit 个尚未引入过的音标，用于一轮内引入多个新音标
export function newPhonemeSymbols(state: AppState, userId: string, limit: number): string[] {
  const result: string[] = [];
  for (const info of PHONEMES) {
    if (result.length >= limit) {
      break;
    }
    if (!findReview(state, userId, ItemKind.PHONEME, info.symbol)) {
      result.push(info.symbol);
    }
  }
  return result;
}

// 按名额收集音标卡：先到期复习，剩余名额用新音标补足
function collectSoundCards(state: AppState, userId: string, now: number, quota: number): SessionCard[] {
  const cards: SessionCard[] = [];
  for (const symbol of duePhonemeSymbols(state, userId, now)) {
    if (cards.length >= quota) {
      break;
    }
    cards.push(phonemeCard(symbol));
  }
  for (const symbol of newPhonemeSymbols(state, userId, quota - cards.length)) {
    cards.push(phonemeCard(symbol));
  }
  return cards;
}

export function phonemeCard(symbol: string): SessionCard {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return {
    kind: ItemKind.PHONEME,
    key: symbol,
    word: displayPhoneme(symbol),
    ipa: '',
    pos: 'sound',
    meaning: info ? info.description : 'Listen and say this sound.'
  };
}

export function weakWordCards(state: AppState, userId: string, limit: number): SessionCard[] {
  const weak = state.reviews
    .filter((r: ReviewState) => r.userId === userId && r.kind === ItemKind.WORD &&
      (r.weakScore === undefined ? 0 : r.weakScore) > 0)
    .sort((a: ReviewState, b: ReviewState) => {
      const scoreA = a.weakScore === undefined ? 0 : a.weakScore;
      const scoreB = b.weakScore === undefined ? 0 : b.weakScore;
      if (scoreB !== scoreA) {
        return scoreB - scoreA;
      }
      return b.lapses - a.lapses;
    });
  const cards: SessionCard[] = [];
  for (const review of weak) {
    if (cards.length >= limit) {
      break;
    }
    const entry = findEntry(state, review.key);
    if (entry) {
      cards.push(toCard(entry, state));
    }
  }
  return cards;
}

// 把弱项词并入本轮练习的单词队列，已存在的词不重复添加
export function withWeakWords(words: string[], weak: SessionCard[]): string[] {
  const result = words.slice();
  for (const card of weak) {
    if (!result.includes(card.key)) {
      result.push(card.key);
    }
  }
  return result;
}

// 额外轮次没有新词/到期词时，从当前词库补足已学但不该复习的旧词：最久没碰过的优先
export function oldLearnedWordCards(state: AppState, userId: string, libraryId: string,
  exclude: string[], limit: number, now: number): SessionCard[] {
  if (limit <= 0) {
    return [];
  }
  const library = userLibraries(state, userId).find((l: Library) => l.id === libraryId);
  if (!library) {
    return [];
  }
  const learned: ReviewState[] = [];
  for (const unit of library.units) {
    for (const spelling of unit.words) {
      const key = normWord(spelling);
      const review = findReview(state, userId, ItemKind.WORD, key);
      // 已学过、且现在不需要复习（到期时间在未来）
      if (!review || review.dueAt <= 0 || review.dueAt <= now) {
        continue;
      }
      if (exclude.includes(key)) {
        continue;
      }
      if (learned.some((r: ReviewState) => r.key === key)) {
        continue;
      }
      learned.push(review);
    }
  }
  learned.sort((a: ReviewState, b: ReviewState) => {
    if (a.lastAt !== b.lastAt) {
      return a.lastAt - b.lastAt;
    }
    const scoreA = a.weakScore === undefined ? 0 : a.weakScore;
    const scoreB = b.weakScore === undefined ? 0 : b.weakScore;
    return scoreB - scoreA;
  });
  const cards: SessionCard[] = [];
  for (const review of learned) {
    if (cards.length >= limit) {
      break;
    }
    const entry = findEntry(state, review.key);
    if (entry) {
      cards.push(toCard(entry, state));
    }
  }
  return cards;
}

// 图表分桶：0 已逾期，1 今天，2..15 对应未来 1..14 天；只统计选中词库里的单词
export function dueWordBuckets(state: AppState, userId: string, libraryIds: string[], now: number,
  days: number = 14): string[][] {
  const total = days + 2;
  const buckets: string[][] = [];
  for (let i = 0; i < total; i++) {
    buckets.push([]);
  }
  const allowed: string[] = [];
  for (const library of state.libraries) {
    if (library.userId !== userId) {
      continue;
    }
    if (libraryIds.length > 0 && !libraryIds.includes(library.id)) {
      continue;
    }
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        const key = normWord(spelling);
        if (!allowed.includes(key)) {
          allowed.push(key);
        }
      }
    }
  }
  const start = new Date(now);
  start.setHours(0, 0, 0, 0);
  const startOfToday = start.getTime();
  for (const review of state.reviews) {
    if (review.userId !== userId || review.kind !== ItemKind.WORD || review.dueAt <= 0) {
      continue;
    }
    if (!allowed.includes(review.key)) {
      continue;
    }
    const offset = Math.floor((review.dueAt - startOfToday) / DAY_MS);
    let bucket = offset < 0 ? 0 : offset + 1;
    if (bucket > total - 1) {
      continue;
    }
    if (!buckets[bucket].includes(review.key)) {
      buckets[bucket].push(review.key);
    }
  }
  return buckets;
}

function dateKeyOffset(days: number): string {
  const d = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
  const m = d.getMonth() + 1;
  const day = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const dd = day < 10 ? `0${day}` : `${day}`;
  return `${d.getFullYear()}-${mm}-${dd}`;
}

export function streakDays(state: AppState, userId: string): number {
  const active = (offset: number): boolean =>
    state.days.some((d: DayState) => d.userId === userId && d.date === dateKeyOffset(offset) && d.sessions > 0);
  let start = 0;
  if (!active(0)) {
    if (!active(1)) {
      return 0;
    }
    start = 1;
  }
  let count = 0;
  let offset = start;
  while (offset < 3650 && active(offset)) {
    count += 1;
    offset += 1;
  }
  return count;
}

export interface Milestone {
  // streak 连续天数，mastered 已掌握单词数
  type: string;
  value: number;
}

const STREAK_MILESTONES: number[] = [7, 30, 100];
const MASTERED_MILESTONES: number[] = [100, 500, 1000];

export function masteredWordTotal(state: AppState, userId: string): number {
  let count = 0;
  for (const library of userLibraries(state, userId)) {
    for (const unit of library.units) {
      count += masteredCount(state, userId, unit);
    }
  }
  return count;
}

// 当前已经达到的所有里程碑（含之前提示过的）
export function reachedMilestones(state: AppState, userId: string): Milestone[] {
  const result: Milestone[] = [];
  if (!userId) {
    return result;
  }
  const streak = streakDays(state, userId);
  for (const value of STREAK_MILESTONES) {
    if (streak >= value) {
      result.push({ type: 'streak', value: value });
    }
  }
  const mastered = masteredWordTotal(state, userId);
  for (const value of MASTERED_MILESTONES) {
    if (mastered >= value) {
      result.push({ type: 'mastered', value: value });
    }
  }
  return result;
}

export function milestoneKey(userId: string, milestone: Milestone): string {
  return `${userId}|${milestone.type}|${milestone.value}`;
}

// 过滤掉已经提示过的里程碑，保证同一档只弹一次
export function freshMilestones(state: AppState, userId: string): Milestone[] {
  const result: Milestone[] = [];
  for (const milestone of reachedMilestones(state, userId)) {
    if (!state.milestones.includes(milestoneKey(userId, milestone))) {
      result.push(milestone);
    }
  }
  return result;
}

const BACKUP_REMINDER_MS = 30 * DAY_MS;

// 导出成功后清除备份提醒；单独抽出便于测试
export function markBackupDone(state: AppState, now: number): void {
  state.lastBackupAt = now;
  state.dirtySinceBackup = false;
}

// 序列化备份内容：文件里记录本次导出时间，但不改变运行中的实时状态
export function serializeBackup(state: AppState, now: number): string {
  const prevAt = state.lastBackupAt;
  const prevDirty = state.dirtySinceBackup;
  state.lastBackupAt = now;
  state.dirtySinceBackup = false;
  const text = JSON.stringify(state, null, 2);
  state.lastBackupAt = prevAt;
  state.dirtySinceBackup = prevDirty;
  return text;
}

// 导入或恢复后有新数据，或超过 30 天没导出，或从未备份但已有学习记录时提醒
export function needsBackupReminder(state: AppState, now: number): boolean {
  if (state.users.length === 0) {
    return false;
  }
  if (state.dirtySinceBackup) {
    return true;
  }
  if (state.lastBackupAt === 0) {
    return state.days.some((d: DayState) => d.rounds > 0);
  }
  return now - state.lastBackupAt > BACKUP_REMINDER_MS;
}

// 当天的学习轮次是否已经完成，用于决定提醒是否跳过今天
export function roundsFinishedToday(state: AppState, userId: string, date: string): boolean {
  const key = `${userId}|${date}`;
  const day = state.days.find((d: DayState) => d.key === key);
  if (!day) {
    return false;
  }
  return day.rounds >= effectiveSettings(state, userId).maxSessionsPerDay;
}

// todayWeekday 用 JS 的 0=周日..6=周六；返回系统提醒用的 1=周一..7=周日
export function reminderDaysOfWeek(todayWeekday: number, skipToday: boolean): number[] {
  const isoToday = todayWeekday === 0 ? 7 : todayWeekday;
  const days: number[] = [];
  for (let day = 1; day <= 7; day++) {
    if (skipToday && day === isoToday) {
      continue;
    }
    days.push(day);
  }
  return days;
}

function toCard(entry: DictEntry, state: AppState): SessionCard {
  return {
    kind: ItemKind.WORD,
    key: normWord(entry.word),
    word: entry.word,
    ipa: ipaFor(entry, state.settings.ipaAccent),
    pos: entry.pos,
    meaning: meaningFor(entry, cardShowsChinese(state.settings.showMeaningCn, state.settings.uiLanguage))
  };
}

function interleave(a: string[], b: string[]): string[] {
  const out: string[] = [];
  const max = Math.max(a.length, b.length);
  for (let i = 0; i < max; i++) {
    if (i < a.length) {
      out.push(a[i]);
    }
    if (i < b.length) {
      out.push(b[i]);
    }
  }
  return out;
}

export function effectiveSettings(state: AppState, userId: string): Settings {
  const base = state.settings;
  const result: Settings = {
    wordsPerSession: base.wordsPerSession,
    maxSessionsPerDay: base.maxSessionsPerDay,
    pauseNewRatio: base.pauseNewRatio,
    reviewBumpRatio: base.reviewBumpRatio,
    uiLanguage: base.uiLanguage,
    studyMode: base.studyMode,
    ipaAccent: base.ipaAccent,
    showMeaningCn: base.showMeaningCn,
    autoSpeakOnCard: base.autoSpeakOnCard !== false,
    reminderEnabled: base.reminderEnabled,
    reminderHour: base.reminderHour,
    reminderMinute: base.reminderMinute,
    reminderId: base.reminderId,
    pinSettings: base.pinSettings,
    pinDelete: base.pinDelete,
    pinReset: base.pinReset,
    lookupUrl: base.lookupUrl,
    lookupHosts: base.lookupHosts
  };
  const user = state.users.find((c: UserProfile) => c.id === userId);
  if (user) {
    if (user.wordsPerSession !== undefined) {
      result.wordsPerSession = user.wordsPerSession;
    }
    if (user.maxSessionsPerDay !== undefined) {
      result.maxSessionsPerDay = user.maxSessionsPerDay;
    }
    if (user.pauseNewRatio !== undefined) {
      result.pauseNewRatio = user.pauseNewRatio;
    }
  }
  return result;
}

export function buildStudyPlan(state: AppState, userId: string, now: number): PlanResult {
  if (!userId) {
    return { cards: [], reason: REASON_NO_USER };
  }
  const cfg = effectiveSettings(state, userId);
  const base = cfg.wordsPerSession;
  const dueSoundCount = duePhonemeSymbols(state, userId, now).length;
  // 复习量偏大时单轮最多增加 30%，多出的名额只给到期复习卡
  const extraBudget = Math.floor(base * cfg.reviewBumpRatio);
  // 音标优先：音标全部掌握之前只安排音标卡；每轮数量不小于用户设置
  if (cfg.studyMode === 'sounds' && !allPhonemesMastered(state, userId)) {
    const target = dueSoundCount > base ? Math.min(dueSoundCount, base + extraBudget) : base;
    const cards = collectSoundCards(state, userId, now, target);
    const soundDay = getDayState(state, userId, todayKey());
    if (soundDay.rounds >= cfg.maxSessionsPerDay) {
      return { cards: [], reason: REASON_DAILY_LIMIT };
    }
    return { cards: cards, reason: cards.length > 0 ? REASON_NONE : REASON_NO_CARDS };
  }
  // 混合学习：单词 70%、音标 30%
  const wordQuota = cfg.studyMode === 'sounds' ? base : Math.max(1, Math.round(base * WORD_RATIO));
  const soundQuota = cfg.studyMode === 'sounds' ? base : Math.max(1, base - wordQuota);
  let soundTarget = soundQuota;
  if (dueSoundCount > soundQuota) {
    soundTarget = soundQuota + Math.min(dueSoundCount - soundQuota, extraBudget);
  }
  // 多收集一些音标，单词不足时用来补足每轮数量
  const soundPool = collectSoundCards(state, userId, now, Math.max(soundTarget, base));
  const soundCards = soundPool.slice(0, soundTarget);
  const libs = userLibraries(state, userId);
  if (libs.length === 0) {
    if (cfg.studyMode === 'sounds' && soundCards.length > 0) {
      return { cards: soundCards, reason: REASON_NONE };
    }
    return { cards: [], reason: REASON_NO_LIBRARY };
  }
  advanceIfComplete(state, userId, now);
  const day = getDayState(state, userId, todayKey());
  if (allDone(state, userId) && soundCards.length === 0 && day.rounds === 0) {
    return { cards: [], reason: REASON_ALL_DONE };
  }
  if (day.rounds >= cfg.maxSessionsPerDay) {
    return { cards: [], reason: REASON_DAILY_LIMIT };
  }
  const cursor = ensureCursor(state, userId, now);
  if (!cursor) {
    return { cards: soundCards, reason: soundCards.length > 0 ? REASON_NONE : REASON_NO_LIBRARY };
  }
  const unit = findUnit(state, userId, cursor.libraryId, cursor.unitId);
  if (!unit && day.rounds === 0) {
    return { cards: soundCards, reason: soundCards.length > 0 ? REASON_NONE : REASON_ALL_DONE };
  }

  const due = dueWordKeys(state, userId, now);
  const newKeys: string[] = [];
  if (unit) {
    for (const spelling of unit.words) {
      const key = normWord(spelling);
      const review = findReview(state, userId, ItemKind.WORD, key);
      const entry = findEntry(state, spelling);
      if (!review && entry) {
        newKeys.push(key);
      }
    }
  }

  // 单词名额 = 设置总数里单词应占的部分；音标卡不足的空位补给单词
  const soundDeficit = cfg.studyMode === 'sounds' ? 0 : Math.max(0, soundTarget - soundCards.length);
  let wordLimit = wordQuota + soundDeficit;
  // 到期单词多时扩张，但不超过本轮剩余的扩展名额
  if (due.length > wordQuota) {
    const remainingBudget = Math.max(0, extraBudget - (soundTarget - soundQuota));
    wordLimit += Math.min(due.length - wordQuota, remainingBudget);
  }
  wordLimit = Math.max(1, wordLimit);

  let picked: string[] = [];
  if (day.rounds === 0) {
    picked = newKeys.slice(0, wordLimit);
    if (picked.length < wordLimit) {
      for (const key of due) {
        if (picked.length >= wordLimit) {
          break;
        }
        if (!picked.includes(key)) {
          picked.push(key);
        }
      }
    }
  } else {
    const allowNew = day.lastUnmasteredRatio <= cfg.pauseNewRatio;
    const reviews = due.slice(0, wordLimit);
    picked = reviews.slice();
    if (allowNew && picked.length < wordLimit) {
      const fresh = newKeys.slice(0, wordLimit - picked.length);
      picked = interleave(picked, fresh);
    }
  }

  const cards: SessionCard[] = [];
  for (const key of picked) {
    const entry = findEntry(state, key);
    if (entry) {
      cards.push(toCard(entry, state));
    }
  }
  // 新词与到期词不足时，用最久未复习的旧词补足单词名额；
  // 每天第 0 轮同样适用，避免当前单元没有新词、也没有到期词时没有内容可学
  if (cards.length < wordLimit) {
    const oldCards = oldLearnedWordCards(state, userId, cursor.libraryId, picked, wordLimit - cards.length, now);
    for (const card of oldCards) {
      cards.push(card);
    }
  }
  // 单词不足时，用剩余音标卡补足到用户设置的每轮数量
  if (soundCards.length + cards.length < base) {
    const need = base - soundCards.length - cards.length;
    const extra = soundPool.slice(soundCards.length, soundCards.length + need);
    for (const card of extra) {
      soundCards.push(card);
    }
  }
  const all = soundCards.concat(cards);
  return { cards: all, reason: all.length > 0 ? REASON_NONE : REASON_NO_CARDS };
}

// 只复习到期内容：按遗忘曲线的到期时间从早到晚取，数量不超过每轮学习个数，不引入新词/新音标
export function buildReviewPlan(state: AppState, userId: string, now: number): PlanResult {
  if (!userId) {
    return { cards: [], reason: REASON_NO_USER };
  }
  const base = Math.max(1, effectiveSettings(state, userId).wordsPerSession);
  const dueWords = dueWordKeys(state, userId, now);
  const dueSounds = duePhonemeSymbols(state, userId, now);
  const due = state.reviews
    .filter((r: ReviewState) => r.userId === userId && r.dueAt > 0 && r.dueAt <= now)
    .sort((a: ReviewState, b: ReviewState) => a.dueAt - b.dueAt);
  const cards: SessionCard[] = [];
  for (const review of due) {
    if (cards.length >= base) {
      break;
    }
    if (review.kind === ItemKind.WORD) {
      if (!dueWords.includes(review.key)) {
        continue;
      }
      const entry = findEntry(state, review.key);
      if (entry) {
        cards.push(toCard(entry, state));
      }
    } else if (review.kind === ItemKind.PHONEME) {
      if (!dueSounds.includes(review.key)) {
        continue;
      }
      cards.push(phonemeCard(review.key));
    }
  }
  // 到期内容不足一轮时，用待巩固的弱项词补足，仍不引入新词
  if (cards.length < base) {
    const added: string[] = [];
    for (const card of cards) {
      if (card.kind === ItemKind.WORD) {
        added.push(card.key);
      }
    }
    for (const key of weakWordKeys(state, userId)) {
      if (cards.length >= base) {
        break;
      }
      if (added.includes(key)) {
        continue;
      }
      const entry = findEntry(state, key);
      if (entry) {
        cards.push(toCard(entry, state));
        added.push(key);
      }
    }
  }
  return { cards: cards, reason: cards.length > 0 ? REASON_NONE : REASON_NO_CARDS };
}

function shuffle<T>(items: T[]): T[] {
  return shuffleWith(items, Math.random);
}

function shuffleWith<T>(items: T[], random: () => number): T[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

// 字母填空：保留首字母，挖掉约一半字母，选项池 = 全部空缺字母 + 30%~50% 干扰字母
const FILL_MIN_LETTERS = 3;
const FILL_MAX_BLANKS = 6;
const FILL_MAX_DISTRACTORS = 6;
const FILL_ALPHABET = 'abcdefghijklmnopqrstuvwxyz';

export interface FillPlan {
  maskedWord: string;
  options: string[];
}

// 音标 → 常见字母组合，用于把单词按音标切块
function spellingsOf(symbol: string): string[] {
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      return info.spellings;
    }
  }
  return [];
}

// 近似音标：元音按长短元音/双元音互相混淆，辅音按同类发音找
function confusableSymbols(symbol: string): string[] {
  const pool: string[] = [];
  let base: PhonemeInfo | undefined = undefined;
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      base = info;
      break;
    }
  }
  if (!base) {
    return pool;
  }
  for (const other of PHONEMES) {
    if (other.symbol === symbol) {
      continue;
    }
    const vowelGroup = base.group === 'Short Vowels' || base.group === 'Long Vowels' ||
      base.group === 'Diphthongs';
    const same = vowelGroup ? other.group === base.group : other.type === base.type;
    const vowelPair = (base.group === 'Short Vowels' && other.group === 'Long Vowels') ||
      (base.group === 'Long Vowels' && other.group === 'Short Vowels');
    if (same || vowelPair) {
      pool.push(other.symbol);
    }
  }
  return pool;
}

// 递归尝试字母块切分，失败时回退到较短的拼写或跳过静音字母
function alignFrom(lower: string, symbols: string[], index: number, pos: number,
  pending: string, chunks: string[]): string[] | null {
  if (index >= symbols.length) {
    const tail = lower.substring(pos);
    if (tail.length > 2 || (tail.length > 0 && chunks.length === 0)) {
      return null;
    }
    const result = chunks.slice();
    if (tail.length > 0) {
      result[result.length - 1] = result[result.length - 1] + tail;
    }
    return result;
  }
  const spellings = spellingsOf(symbols[index]).slice()
    .sort((a: string, b: string) => b.length - a.length);
  if (spellings.length === 0) {
    return null;
  }
  for (const candidate of spellings) {
    if (!lower.startsWith(candidate, pos)) {
      continue;
    }
    const remainingLetters = lower.length - (pos + candidate.length);
    const remainingSymbols = symbols.length - index - 1;
    if (remainingLetters < remainingSymbols) {
      continue;
    }
    const next = chunks.slice();
    next.push(pending + candidate);
    const solved = alignFrom(lower, symbols, index + 1, pos + candidate.length, '', next);
    if (solved !== null) {
      return solved;
    }
  }
  // 没有匹配时把一个静音字母挂到下一块，最多连续两个
  if (pending.length < 2 && pos < lower.length) {
    return alignFrom(lower, symbols, index, pos + 1, pending + lower.charAt(pos), chunks);
  }
  return null;
}

// 按音标顺序把单词切成字母块；无法可靠对齐时返回 null
export function alignPhonemeChunks(word: string, symbols: string[]): string[] | null {
  const lower = word.toLowerCase();
  if (lower.length === 0 || symbols.length === 0 || symbols.length > 12) {
    return null;
  }
  for (let i = 0; i < lower.length; i++) {
    const code = lower.charCodeAt(i);
    if (code < 97 || code > 122) {
      return null;
    }
  }
  return alignFrom(lower, symbols, 0, 0, '', []);
}

// 音标分块填空：一个音标一个选项，另加近似音标的字母组合干扰项
export function buildPhonemeFillPlan(word: string, ipa: string,
  random: () => number = Math.random): FillPlan | null {
  const symbols = ipaPhonemes(ipa);
  const chunks = alignPhonemeChunks(word, symbols);
  if (chunks === null || chunks.length < 2) {
    return null;
  }
  const used = new Set<string>();
  for (const chunk of chunks) {
    used.add(chunk);
  }
  const pool: string[] = [];
  for (const symbol of symbols) {
    for (const similar of confusableSymbols(symbol)) {
      const spellings = spellingsOf(similar);
      for (const spelling of spellings) {
        if (spelling.length === 0 || used.has(spelling)) {
          continue;
        }
        used.add(spelling);
        pool.push(spelling);
      }
    }
  }
  const wanted = Math.min(4, Math.max(2, Math.round(chunks.length * 0.5)));
  const distractors = shuffleWith(pool, random).slice(0, Math.min(wanted, pool.length));
  const tiles: string[] = [];
  for (const chunk of chunks) {
    tiles.push(chunk);
  }
  for (const item of distractors) {
    tiles.push(item);
  }
  let masked = '';
  for (let i = 0; i < chunks.length; i++) {
    masked += '_';
  }
  return { maskedWord: masked, options: shuffleWith(tiles, random) };
}

function isFillLetter(ch: string): boolean {
  return ch >= 'a' && ch <= 'z';
}

// 词太短（少于 3 个字母）时返回 null，练习回退为键盘拼写
export function buildFillPlan(word: string, random: () => number = Math.random): FillPlan | null {
  const lower = word.toLowerCase();
  const letterIndexes: number[] = [];
  for (let i = 0; i < lower.length; i++) {
    if (isFillLetter(lower.charAt(i))) {
      letterIndexes.push(i);
    }
  }
  if (letterIndexes.length < FILL_MIN_LETTERS) {
    return null;
  }
  // 首字母始终显示，只在其后的字母里挖空
  const candidates: number[] = [];
  for (let i = 1; i < letterIndexes.length; i++) {
    candidates.push(letterIndexes[i]);
  }
  const wanted = Math.max(1, Math.round(letterIndexes.length * 0.5));
  const blanks = Math.min(wanted, FILL_MAX_BLANKS, candidates.length);
  const picked = shuffleWith(candidates, random).slice(0, blanks);
  const chars: string[] = [];
  const hidden: string[] = [];
  for (let i = 0; i < lower.length; i++) {
    const ch = lower.charAt(i);
    if (picked.includes(i)) {
      chars.push('_');
      hidden.push(ch);
    } else {
      chars.push(ch);
    }
  }
  const wantedDistractors = Math.round(hidden.length * (0.3 + random() * 0.2));
  const distractors = Math.min(FILL_MAX_DISTRACTORS, Math.max(1, wantedDistractors));
  const tiles: string[] = [];
  for (const letter of hidden) {
    tiles.push(letter);
  }
  for (let i = 0; i < distractors; i++) {
    tiles.push(FILL_ALPHABET.charAt(Math.floor(random() * FILL_ALPHABET.length)));
  }
  return { maskedWord: chars.join(''), options: shuffleWith(tiles, random) };
}

function practiceWordKeys(state: AppState, userId: string, now: number): string[] {
  const keys: string[] = [];
  const due = dueWordKeys(state, userId, now);
  for (const key of due) {
    if (!keys.includes(key)) {
      keys.push(key);
    }
  }
  // 已学过的词不限于当前单元：换单元或刚学完一轮后也能直接练习
  const learned = state.reviews
    .filter((r: ReviewState) =>
      r.userId === userId && r.kind === ItemKind.WORD && r.reps > 0)
    .sort((a: ReviewState, b: ReviewState) => b.lastAt - a.lastAt);
  for (const review of learned) {
    if (!keys.includes(review.key)) {
      keys.push(review.key);
    }
  }
  return keys.slice(0, 10);
}

export function buildQuiz(state: AppState, userId: string, now: number): QuizPlan {
  if (!userId) {
    return { questions: [], reason: REASON_NO_USER };
  }
  if (userLibraries(state, userId).length === 0) {
    return { questions: [], reason: REASON_NO_LIBRARY };
  }
  const keys = practiceWordKeys(state, userId, now);
  if (keys.length === 0) {
    return { questions: [], reason: REASON_NO_LEARNED };
  }
  return buildQuizForKeys(state, userId, keys);
}

export const WORD_QUIZ_TYPES: string[] = ['audio', 'meaning', 'spelling', 'sound', 'listen-spell'];

const QUIZ_SAMPLE_TRIES = 240;

// 从整本词典随机抽样干扰项，避免每道题都复制并全量遍历上万条词条
function sampleWordDistractors(dictionary: DictEntry[], correctKey: string, count: number,
  excludePhoneme: string): string[] {
  const picked: string[] = [];
  if (dictionary.length === 0) {
    return picked;
  }
  const seen = new Set<string>();
  for (let tries = 0; tries < QUIZ_SAMPLE_TRIES && picked.length < count; tries++) {
    const item = dictionary[Math.floor(Math.random() * dictionary.length)];
    const wordKey = normWord(item.word);
    if (wordKey === correctKey || seen.has(wordKey)) {
      continue;
    }
    if (excludePhoneme.length > 0 && containsPhoneme(item.ipa, excludePhoneme)) {
      continue;
    }
    seen.add(wordKey);
    picked.push(item.word);
  }
  if (picked.length < count) {
    for (const item of dictionary) {
      if (picked.length >= count) {
        break;
      }
      const wordKey = normWord(item.word);
      if (wordKey === correctKey || seen.has(wordKey)) {
        continue;
      }
      if (excludePhoneme.length > 0 && containsPhoneme(item.ipa, excludePhoneme)) {
        continue;
      }
      seen.add(wordKey);
      picked.push(item.word);
    }
  }
  return picked;
}

// 英文释义干扰项同样随机抽样，并用 Set 去重，避免 O(n²) 比较
function sampleMeaningDistractors(dictionary: DictEntry[], correctText: string, count: number): string[] {
  const picked: string[] = [];
  if (dictionary.length === 0 || correctText.length === 0) {
    return picked;
  }
  const seen = new Set<string>();
  seen.add(correctText);
  for (let tries = 0; tries < QUIZ_SAMPLE_TRIES && picked.length < count; tries++) {
    const item = dictionary[Math.floor(Math.random() * dictionary.length)];
    if (item.meaning.length === 0 || seen.has(item.meaning)) {
      continue;
    }
    seen.add(item.meaning);
    picked.push(item.meaning);
  }
  if (picked.length < count) {
    for (const item of dictionary) {
      if (picked.length >= count) {
        break;
      }
      if (item.meaning.length === 0 || seen.has(item.meaning)) {
        continue;
      }
      seen.add(item.meaning);
      picked.push(item.meaning);
    }
  }
  return picked;
}

// 按指定题型生成单词练习，选项每次重新洗牌，重试时保持一致题型
function wordQuestionOfType(state: AppState, entry: DictEntry, type: string): QuizQuestion {
  const key = normWord(entry.word);
  if (type === 'audio') {
    // 选项只用英文释义，避免出现中文；英文释义不足时改用选单词题型
    const correctText = entry.meaning;
    if (correctText.length > 0) {
      const extras = sampleMeaningDistractors(state.dictionary, correctText, 3);
      if (extras.length >= 1) {
        const texts: string[] = [correctText];
        for (const text of extras) {
          texts.push(text);
        }
        const options = shuffle(texts);
        let correct = 0;
        for (let j = 0; j < options.length; j++) {
          if (options[j] === correctText) {
            correct = j;
          }
        }
        return {
          kind: ItemKind.WORD,
          type: 'audio',
          key: key,
          prompt: entry.word,
          hint: ipaFor(entry, state.settings.ipaAccent),
          options: options,
          correctIndex: correct
        };
      }
    }
    return wordQuestionOfType(state, entry, 'meaning');
  }
  if (type === 'meaning') {
    const others = sampleWordDistractors(state.dictionary, key, 3, '');
    const words: string[] = [entry.word];
    for (const word of others) {
      words.push(word);
    }
    const options = shuffle(words);
    let correct = 0;
    for (let j = 0; j < options.length; j++) {
      if (normWord(options[j]) === key) {
        correct = j;
      }
    }
    return {
      kind: ItemKind.WORD,
      type: 'meaning',
      key: key,
      prompt: meaningFor(entry, cardShowsChinese(state.settings.showMeaningCn, state.settings.uiLanguage)),
      hint: entry.pos,
      options: options,
      correctIndex: correct
    };
  }
  if (type === 'sound') {
    const symbols = ipaPhonemes(ipaFor(entry, state.settings.ipaAccent));
    if (symbols.length > 0) {
      const others = sampleWordDistractors(state.dictionary, key, 3, symbols[0]);
      if (others.length >= 3) {
        const options = shuffle([entry.word, others[0], others[1], others[2]]);
        let correct = 0;
        for (let j = 0; j < options.length; j++) {
          if (normWord(options[j]) === key) {
            correct = j;
          }
        }
        return {
          kind: ItemKind.WORD,
          type: 'sound',
          key: key,
          prompt: displayPhoneme(symbols[0]),
          hint: '',
          options: options,
          correctIndex: correct,
          phoneme: symbols[0]
        };
      }
    }
    return wordQuestionOfType(state, entry, 'spelling');
  }
  if (type === 'listen-spell') {
    // 先按音标切块做选项；对齐不可靠时退回字母填空，仍不再要求键盘输入
    const phonemePlan = buildPhonemeFillPlan(entry.word, ipaFor(entry, state.settings.ipaAccent));
    const fill = phonemePlan !== null ? phonemePlan : buildFillPlan(entry.word);
    if (fill !== null) {
      return {
        kind: ItemKind.WORD,
        type: 'listen-spell',
        key: key,
        prompt: entry.word,
        hint: '',
        options: fill.options,
        correctIndex: -1,
        maskedWord: fill.maskedWord
      };
    }
    return {
      kind: ItemKind.WORD,
      type: 'listen-spell',
      key: key,
      prompt: entry.word,
      hint: '',
      options: [],
      correctIndex: -1
    };
  }
  const fill = buildFillPlan(entry.word);
  if (fill !== null) {
    return {
      kind: ItemKind.WORD,
      type: 'spelling',
      key: key,
      prompt: meaningFor(entry, cardShowsChinese(state.settings.showMeaningCn, state.settings.uiLanguage)),
      hint: ipaFor(entry, state.settings.ipaAccent),
      options: fill.options,
      correctIndex: -1,
      maskedWord: fill.maskedWord
    };
  }
  return {
    kind: ItemKind.WORD,
    type: 'spelling',
    key: key,
    prompt: meaningFor(entry, cardShowsChinese(state.settings.showMeaningCn, state.settings.uiLanguage)),
    hint: ipaFor(entry, state.settings.ipaAccent),
    options: [],
    correctIndex: -1
  };
}

export function buildWordQuestion(state: AppState, key: string, typeIndex: number): QuizQuestion | null {
  const entry = findEntry(state, key);
  if (!entry) {
    return null;
  }
  const size = WORD_QUIZ_TYPES.length;
  const offset = ((typeIndex % size) + size) % size;
  return wordQuestionOfType(state, entry, WORD_QUIZ_TYPES[offset]);
}

// 指定题型的单题生成：返回的 question.type 可能与请求的不同（缺数据时会降级）
export function buildWordQuestionOfType(state: AppState, entry: DictEntry, type: string): QuizQuestion {
  return wordQuestionOfType(state, entry, type);
}

// 音标练习：播放音标，从选项中选出含有该音标的单词
export function buildSoundQuestion(state: AppState, userId: string, symbol: string): QuizQuestion | null {
  const candidates: string[] = [];
  for (const library of userLibraries(state, userId)) {
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        const key = normWord(spelling);
        if (candidates.includes(key)) {
          continue;
        }
        const entry = findEntry(state, key);
        if (entry && containsPhoneme(entry.ipa, symbol)) {
          candidates.push(key);
        }
      }
    }
  }
  if (candidates.length === 0) {
    for (const entry of state.dictionary) {
      if (candidates.length >= 5) {
        break;
      }
      if (containsPhoneme(entry.ipa, symbol)) {
        const key = normWord(entry.word);
        if (!candidates.includes(key)) {
          candidates.push(key);
        }
      }
    }
  }
  if (candidates.length === 0) {
    const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
    if (info) {
      for (const word of info.fallback) {
        const entry = findEntry(state, word);
        if (entry && !candidates.includes(normWord(entry.word))) {
          candidates.push(normWord(entry.word));
        }
      }
    }
  }
  if (candidates.length === 0) {
    return null;
  }
  const correctEntry = findEntry(state, candidates[Math.floor(Math.random() * candidates.length)]);
  if (!correctEntry) {
    return null;
  }
  const correctKey = normWord(correctEntry.word);
  const distractors: string[] = [];
  for (const entry of state.dictionary) {
    if (distractors.length >= 3) {
      break;
    }
    const key = normWord(entry.word);
    if (key === correctKey || containsPhoneme(entry.ipa, symbol)) {
      continue;
    }
    if (!distractors.includes(entry.word)) {
      distractors.push(entry.word);
    }
  }
  const words: string[] = [correctEntry.word];
  for (const word of distractors) {
    words.push(word);
  }
  const options = shuffle(words);
  let correct = 0;
  for (let j = 0; j < options.length; j++) {
    if (normWord(options[j]) === correctKey) {
      correct = j;
    }
  }
  return {
    kind: ItemKind.PHONEME,
    type: 'phoneme',
    key: symbol,
    prompt: displayPhoneme(symbol),
    hint: '',
    options: options,
    correctIndex: correct
  };
}

// 答错重新入队时复用原题型，只重新洗牌选项
export function rebuildQuestion(state: AppState, userId: string, question: QuizQuestion): QuizQuestion {
  if (question.kind === ItemKind.PHONEME) {
    const rebuilt = buildSoundQuestion(state, userId, question.key);
    if (rebuilt) {
      return rebuilt;
    }
    return question;
  }
  // 填空题重试时沿用同一挖空位置，只重新洗牌选项
  if ((question.type === 'spelling' || question.type === 'listen-spell') &&
    question.maskedWord !== undefined && question.maskedWord.length > 0) {
    return {
      kind: question.kind,
      type: question.type,
      key: question.key,
      prompt: question.prompt,
      hint: question.hint,
      options: shuffle(question.options),
      correctIndex: question.correctIndex,
      maskedWord: question.maskedWord
    };
  }
  const entry = findEntry(state, question.key);
  if (!entry) {
    return question;
  }
  return wordQuestionOfType(state, entry, question.type);
}

export function buildQuizForKeys(state: AppState, userId: string, keys: string[]): QuizPlan {
  if (keys.length === 0) {
    return { questions: [], reason: REASON_NO_LEARNED };
  }
  const questions: QuizQuestion[] = [];
  for (let i = 0; i < keys.length; i++) {
    const question = buildWordQuestion(state, keys[i], i);
    if (question) {
      questions.push(question);
    }
  }
  return { questions: questions, reason: questions.length > 0 ? REASON_NONE : REASON_NO_LEARNED };
}
