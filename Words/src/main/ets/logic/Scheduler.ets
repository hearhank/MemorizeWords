import {
  AppState,
  ChildProfile,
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
  REASON_NO_CHILD,
  REASON_NO_LIBRARY,
  REASON_NO_LEARNED,
  ReviewState,
  Settings,
  SessionCard,
  Unit,
  ipaFor,
  meaningText,
  normWord,
  todayKey
} from '../model/Models';
import { PHONEMES, PhonemeInfo, containsPhoneme, displayPhoneme, ipaPhonemes } from '../data/PhonemeData';

const DAY_MS = 24 * 60 * 60 * 1000;

export function findReview(state: AppState, childId: string, kind: ItemKind, key: string): ReviewState | undefined {
  return state.reviews.find((r: ReviewState) => r.childId === childId && r.kind === kind && r.key === key);
}

export function ensureReview(state: AppState, childId: string, kind: ItemKind, key: string, now: number): ReviewState {
  const existing = findReview(state, childId, kind, key);
  if (existing) {
    return existing;
  }
  const created: ReviewState = {
    childId: childId,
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

export function getDayState(state: AppState, childId: string, date: string): DayState {
  const key = `${childId}|${date}`;
  let day = state.days.find((d: DayState) => d.key === key);
  if (!day) {
    day = {
      key: key,
      childId: childId,
      date: date,
      sessions: 0,
      newIntroduced: 0,
      lastUnmasteredRatio: 0
    };
    state.days.push(day);
  }
  return day;
}

export function childLibraries(state: AppState, childId: string): Library[] {
  return state.libraries.filter((l: Library) => l.childId === childId);
}

export function getCursor(state: AppState, childId: string): Cursor | undefined {
  return state.cursors.find((c: Cursor) => c.childId === childId);
}

export function ensureCursor(state: AppState, childId: string, now: number): Cursor | null {
  const libs = childLibraries(state, childId);
  if (libs.length === 0 || libs[0].units.length === 0) {
    return null;
  }
  let cursor = getCursor(state, childId);
  if (!cursor) {
    cursor = {
      childId: childId,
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

export function findUnit(state: AppState, childId: string, libraryId: string, unitId: string): Unit | undefined {
  const library = childLibraries(state, childId).find((l: Library) => l.id === libraryId);
  if (!library) {
    return undefined;
  }
  return library.units.find((u: Unit) => u.id === unitId);
}

export function currentLibrary(state: AppState, childId: string): Library | undefined {
  const cursor = getCursor(state, childId);
  if (!cursor) {
    return undefined;
  }
  return childLibraries(state, childId).find((l: Library) => l.id === cursor.libraryId);
}

export function currentUnit(state: AppState, childId: string): Unit | undefined {
  const cursor = getCursor(state, childId);
  if (!cursor) {
    return undefined;
  }
  return findUnit(state, childId, cursor.libraryId, cursor.unitId);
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

export function findEntry(state: AppState, spelling: string): DictEntry | undefined {
  const key = normWord(spelling);
  return state.dictionary.find((e: DictEntry) => normWord(e.word) === key);
}

export function isUnitMastered(state: AppState, childId: string, unit: Unit): boolean {
  if (unit.words.length === 0) {
    return true;
  }
  for (const spelling of unit.words) {
    const review = findReview(state, childId, ItemKind.WORD, normWord(spelling));
    if (!review || !review.mastered) {
      return false;
    }
  }
  return true;
}

export function masteredCount(state: AppState, childId: string, unit: Unit): number {
  let count = 0;
  for (const spelling of unit.words) {
    const review = findReview(state, childId, ItemKind.WORD, normWord(spelling));
    if (review && review.mastered) {
      count += 1;
    }
  }
  return count;
}

function nextUnit(state: AppState, childId: string, libraryId: string, unitId: string): Cursor | null {
  const libs = childLibraries(state, childId);
  const libIndex = libs.findIndex((l: Library) => l.id === libraryId);
  if (libIndex < 0) {
    return null;
  }
  const library = libs[libIndex];
  const unitIndex = library.units.findIndex((u: Unit) => u.id === unitId);
  for (let i = unitIndex + 1; i < library.units.length; i++) {
    return { childId: childId, libraryId: libraryId, unitId: library.units[i].id, updatedAt: Date.now() };
  }
  for (let i = libIndex + 1; i < libs.length; i++) {
    if (libs[i].units.length > 0) {
      return { childId: childId, libraryId: libs[i].id, unitId: libs[i].units[0].id, updatedAt: Date.now() };
    }
  }
  return null;
}

export function allDone(state: AppState, childId: string): boolean {
  const libs = childLibraries(state, childId);
  if (libs.length === 0) {
    return false;
  }
  for (const library of libs) {
    for (const unit of library.units) {
      if (!isUnitMastered(state, childId, unit)) {
        return false;
      }
    }
  }
  return true;
}

export function advanceIfComplete(state: AppState, childId: string, now: number): void {
  let cursor = ensureCursor(state, childId, now);
  if (!cursor) {
    return;
  }
  let guard = 0;
  while (guard < 500) {
    guard += 1;
    const unit = findUnit(state, childId, cursor.libraryId, cursor.unitId);
    if (!unit) {
      const next = nextUnit(state, childId, cursor.libraryId, cursor.unitId);
      if (!next) {
        return;
      }
      cursor.libraryId = next.libraryId;
      cursor.unitId = next.unitId;
      continue;
    }
    if (!isUnitMastered(state, childId, unit)) {
      return;
    }
    const next = nextUnit(state, childId, cursor.libraryId, cursor.unitId);
    if (!next) {
      return;
    }
    cursor.libraryId = next.libraryId;
    cursor.unitId = next.unitId;
    cursor.updatedAt = now;
  }
}

export function setCursor(state: AppState, childId: string, libraryId: string, unitId: string, now: number): void {
  let cursor = getCursor(state, childId);
  if (!cursor) {
    cursor = { childId: childId, libraryId: libraryId, unitId: unitId, updatedAt: now };
    state.cursors.push(cursor);
    return;
  }
  cursor.libraryId = libraryId;
  cursor.unitId = unitId;
  cursor.updatedAt = now;
}

export function dueWordKeys(state: AppState, childId: string, now: number): string[] {
  const libs = childLibraries(state, childId);
  const keys: string[] = [];
  const due = state.reviews
    .filter((r: ReviewState) =>
      r.childId === childId && r.kind === ItemKind.WORD && r.dueAt > 0 && r.dueAt <= now)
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

export function dueWordCount(state: AppState, childId: string, now: number): number {
  return dueWordKeys(state, childId, now).length;
}

export function duePhonemeSymbols(state: AppState, childId: string, now: number): string[] {
  return state.reviews
    .filter((r: ReviewState) =>
      r.childId === childId && r.kind === ItemKind.PHONEME && r.dueAt > 0 && r.dueAt <= now)
    .sort((a: ReviewState, b: ReviewState) => a.dueAt - b.dueAt)
    .map((r: ReviewState) => r.key);
}

export function newPhonemeSymbol(state: AppState, childId: string): string {
  for (const info of PHONEMES) {
    if (!findReview(state, childId, ItemKind.PHONEME, info.symbol)) {
      return info.symbol;
    }
  }
  return '';
}

export const PHONEME_RATIO = 0.7;

// 48 个音标是否都已引入过（音标优先模式下学完才解锁单词）
export function allPhonemesIntroduced(state: AppState, childId: string): boolean {
  const count = state.reviews.filter((r: ReviewState) =>
    r.childId === childId && r.kind === ItemKind.PHONEME).length;
  return count >= PHONEMES.length;
}

// 按名额收集音标卡：先到期复习，再补一个新音标
function collectSoundCards(state: AppState, childId: string, now: number, quota: number): SessionCard[] {
  const cards: SessionCard[] = [];
  for (const symbol of duePhonemeSymbols(state, childId, now)) {
    if (cards.length >= quota) {
      break;
    }
    cards.push(phonemeCard(symbol));
  }
  const freshSound = newPhonemeSymbol(state, childId);
  if (freshSound.length > 0 && cards.length < quota) {
    cards.push(phonemeCard(freshSound));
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

export function weakWordCards(state: AppState, childId: string, limit: number): SessionCard[] {
  const weak = state.reviews
    .filter((r: ReviewState) => r.childId === childId && r.kind === ItemKind.WORD &&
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

function dateKeyOffset(days: number): string {
  const d = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
  const m = d.getMonth() + 1;
  const day = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const dd = day < 10 ? `0${day}` : `${day}`;
  return `${d.getFullYear()}-${mm}-${dd}`;
}

export function streakDays(state: AppState, childId: string): number {
  const active = (offset: number): boolean =>
    state.days.some((d: DayState) => d.childId === childId && d.date === dateKeyOffset(offset) && d.sessions > 0);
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

function toCard(entry: DictEntry, state: AppState): SessionCard {
  return {
    kind: ItemKind.WORD,
    key: normWord(entry.word),
    word: entry.word,
    ipa: ipaFor(entry, state.settings.ipaAccent),
    pos: entry.pos,
    meaning: meaningText(entry)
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

export function effectiveSettings(state: AppState, childId: string): Settings {
  const base = state.settings;
  const result: Settings = {
    wordsPerSession: base.wordsPerSession,
    maxSessionsPerDay: base.maxSessionsPerDay,
    pauseNewRatio: base.pauseNewRatio,
    reviewBumpRatio: base.reviewBumpRatio,
    uiLanguage: base.uiLanguage,
    studyMode: base.studyMode,
    ipaAccent: base.ipaAccent
  };
  const child = state.children.find((c: ChildProfile) => c.id === childId);
  if (child) {
    if (child.wordsPerSession !== undefined) {
      result.wordsPerSession = child.wordsPerSession;
    }
    if (child.maxSessionsPerDay !== undefined) {
      result.maxSessionsPerDay = child.maxSessionsPerDay;
    }
    if (child.pauseNewRatio !== undefined) {
      result.pauseNewRatio = child.pauseNewRatio;
    }
  }
  return result;
}

export function buildStudyPlan(state: AppState, childId: string, now: number): PlanResult {
  if (!childId) {
    return { cards: [], reason: REASON_NO_CHILD };
  }
  const cfg = effectiveSettings(state, childId);
  const soundQuota = Math.max(1, Math.round(cfg.wordsPerSession * PHONEME_RATIO));
  const soundCards = collectSoundCards(state, childId, now, soundQuota);
  // 音标优先：48 个音标学完之前只安排音标卡
  if (cfg.studyMode === 'sounds' && !allPhonemesIntroduced(state, childId)) {
    const soundDay = getDayState(state, childId, todayKey());
    if (soundDay.sessions >= cfg.maxSessionsPerDay) {
      return { cards: [], reason: REASON_DAILY_LIMIT };
    }
    return { cards: soundCards, reason: soundCards.length > 0 ? REASON_NONE : REASON_NO_CARDS };
  }
  const libs = childLibraries(state, childId);
  if (libs.length === 0) {
    if (cfg.studyMode === 'sounds' && soundCards.length > 0) {
      return { cards: soundCards, reason: REASON_NONE };
    }
    return { cards: [], reason: REASON_NO_LIBRARY };
  }
  advanceIfComplete(state, childId, now);
  if (allDone(state, childId) && soundCards.length === 0) {
    return { cards: [], reason: REASON_ALL_DONE };
  }
  const day = getDayState(state, childId, todayKey());
  if (day.sessions >= cfg.maxSessionsPerDay) {
    return { cards: [], reason: REASON_DAILY_LIMIT };
  }
  const cursor = ensureCursor(state, childId, now);
  if (!cursor) {
    return { cards: soundCards, reason: soundCards.length > 0 ? REASON_NONE : REASON_NO_LIBRARY };
  }
  const unit = findUnit(state, childId, cursor.libraryId, cursor.unitId);
  if (!unit) {
    return { cards: soundCards, reason: soundCards.length > 0 ? REASON_NONE : REASON_ALL_DONE };
  }

  const due = dueWordKeys(state, childId, now);
  const newKeys: string[] = [];
  for (const spelling of unit.words) {
    const key = normWord(spelling);
    const review = findReview(state, childId, ItemKind.WORD, key);
    const entry = findEntry(state, spelling);
    if (!review && entry) {
      newKeys.push(key);
    }
  }

  const base = cfg.wordsPerSession;
  let limit = base;
  if (due.length > base) {
    limit = Math.max(base, Math.round(base * (1 + cfg.reviewBumpRatio)));
  }
  // 混合学习按 7:3 给音标留出名额，其余给单词；音标优先学完后单词占满整轮
  const soundReserve = cfg.studyMode === 'sounds' ? 0 : soundCards.length;
  const wordLimit = Math.max(1, limit - soundReserve);

  let picked: string[] = [];
  if (day.sessions === 0) {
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

  if (picked.length === 0) {
    return { cards: soundCards, reason: soundCards.length > 0 ? REASON_NONE : REASON_NO_CARDS };
  }
  const cards: SessionCard[] = [];
  for (const key of picked) {
    const entry = findEntry(state, key);
    if (entry) {
      cards.push(toCard(entry, state));
    }
  }
  const all = soundCards.concat(cards);
  return { cards: all, reason: all.length > 0 ? REASON_NONE : REASON_NO_CARDS };
}

function shuffle<T>(items: T[]): T[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

function practiceWordKeys(state: AppState, childId: string, now: number): string[] {
  const keys: string[] = [];
  const due = dueWordKeys(state, childId, now);
  for (const key of due) {
    if (!keys.includes(key)) {
      keys.push(key);
    }
  }
  const cursor = ensureCursor(state, childId, now);
  if (cursor) {
    const unit = findUnit(state, childId, cursor.libraryId, cursor.unitId);
    if (unit) {
      for (const spelling of unit.words) {
        const key = normWord(spelling);
        const review = findReview(state, childId, ItemKind.WORD, key);
        if (review && review.reps > 0 && !keys.includes(key)) {
          keys.push(key);
        }
      }
    }
  }
  return keys.slice(0, 10);
}

export function buildQuiz(state: AppState, childId: string, now: number): QuizPlan {
  if (!childId) {
    return { questions: [], reason: REASON_NO_CHILD };
  }
  if (childLibraries(state, childId).length === 0) {
    return { questions: [], reason: REASON_NO_LIBRARY };
  }
  const keys = practiceWordKeys(state, childId, now);
  if (keys.length === 0) {
    return { questions: [], reason: REASON_NO_LEARNED };
  }
  return buildQuizForKeys(state, childId, keys);
}

export function buildQuizForKeys(state: AppState, childId: string, keys: string[]): QuizPlan {
  if (keys.length === 0) {
    return { questions: [], reason: REASON_NO_LEARNED };
  }
  const questions: QuizQuestion[] = [];
  for (let i = 0; i < keys.length; i++) {
    const entry = findEntry(state, keys[i]);
    if (!entry) {
      continue;
    }
    const mode = i % 5;
    const pool = state.dictionary.filter((e: DictEntry) => normWord(e.word) !== normWord(entry.word));
    if (mode === 0) {
      const distractors = shuffle(pool).slice(0, 3);
      const correctText = meaningText(entry);
      const options = shuffle([correctText, meaningText(distractors[0]), meaningText(distractors[1]),
        meaningText(distractors[2])]);
      let correct = 0;
      for (let j = 0; j < options.length; j++) {
        if (options[j] === correctText) {
          correct = j;
        }
      }
      questions.push({
        type: 'audio',
        key: normWord(entry.word),
        prompt: entry.word,
        hint: ipaFor(entry, state.settings.ipaAccent),
        options: options,
        correctIndex: correct
      });
    } else if (mode === 1) {
      const distractors = shuffle(pool).slice(0, 3);
      const options = shuffle([entry.word, distractors[0].word, distractors[1].word, distractors[2].word]);
      let correct = 0;
      for (let j = 0; j < options.length; j++) {
        if (normWord(options[j]) === normWord(entry.word)) {
          correct = j;
        }
      }
      questions.push({
        type: 'meaning',
        key: normWord(entry.word),
        prompt: meaningText(entry),
        hint: entry.pos,
        options: options,
        correctIndex: correct
      });
    } else if (mode === 3) {
      const symbols = ipaPhonemes(ipaFor(entry, state.settings.ipaAccent));
      const others = symbols.length > 0
        ? shuffle(pool.filter((e: DictEntry) => !containsPhoneme(e.ipa, symbols[0])))
        : [];
      if (symbols.length > 0 && others.length >= 3) {
        const options = shuffle([entry.word, others[0].word, others[1].word, others[2].word]);
        let correct = 0;
        for (let j = 0; j < options.length; j++) {
          if (normWord(options[j]) === normWord(entry.word)) {
            correct = j;
          }
        }
        questions.push({
          type: 'sound',
          key: normWord(entry.word),
          prompt: displayPhoneme(symbols[0]),
          hint: '',
          options: options,
          correctIndex: correct
        });
      } else {
        questions.push({
          type: 'spelling',
          key: normWord(entry.word),
          prompt: meaningText(entry),
          hint: ipaFor(entry, state.settings.ipaAccent),
          options: [],
          correctIndex: -1
        });
      }
    } else if (mode === 4) {
      questions.push({
        type: 'listen-spell',
        key: normWord(entry.word),
        prompt: entry.word,
        hint: '',
        options: [],
        correctIndex: -1
      });
    } else {
      questions.push({
        type: 'spelling',
        key: normWord(entry.word),
        prompt: meaningText(entry),
        hint: ipaFor(entry, state.settings.ipaAccent),
        options: [],
        correctIndex: -1
      });
    }
  }
  return { questions: questions, reason: questions.length > 0 ? REASON_NONE : REASON_NO_LEARNED };
}
