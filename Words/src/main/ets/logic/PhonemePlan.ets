import { AppState, DayState, PhonemeState } from '../model/Models';
import { PHONEMES, PhonemeInfo, phonemeAvailableForAccent } from '../data/PhonemeData';
import { isErrored } from './ErrorStats';

// 音标分数上下限；音标不毕业，100 分视为掌握，负分视为薄弱
export const PHONEME_MAX_SCORE: number = 100;
export const PHONEME_MIN_SCORE: number = -100;

// 学习卡与练习卡两种形态
export const PHONEME_MODE_LEARN: string = 'learn';
export const PHONEME_MODE_QUIZ: string = 'quiz';

interface PhonemePick {
  symbol: string;
  studyDays: number;
  tie: number;
}

function defaultRandom(): number {
  return Math.random();
}

export function phonemeStateOf(state: AppState, userId: string, symbol: string): PhonemeState | undefined {
  return state.phonemeStates.find(
    (item: PhonemeState) => item.userId === userId && item.symbol === symbol
  );
}

export function ensurePhonemeState(state: AppState, userId: string, symbol: string): PhonemeState {
  const existing = phonemeStateOf(state, userId, symbol);
  if (existing) {
    return existing;
  }
  const created: PhonemeState = {
    userId: userId,
    symbol: symbol,
    score: 0,
    showCount: 0,
    lastAt: 0,
    lastResult: -1,
    errorCount: 0,
    correctStreak: 0,
    correctCount: 0,
    wrongStreak: 0,
    studyDays: 0
  };
  state.phonemeStates.push(created);
  return created;
}

// 全部音标全池，按已计入的学习天数升序（学得少的优先），同值随机
// showCount 仍由 markPhonemeShown 累加，但只作统计，不再参与选题
export function pickPhonemes(
  state: AppState,
  userId: string,
  count: number,
  random?: () => number
): string[] {
  if (count <= 0) {
    return [];
  }
  const rnd = random ? random : defaultRandom;
  const accent = state.settings.ipaAccent;
  const picks: PhonemePick[] = [];
  for (const info of PHONEMES) {
    if (!phonemeAvailableForAccent(info.symbol, accent)) {
      continue;
    }
    const current = phonemeStateOf(state, userId, info.symbol);
    picks.push({
      symbol: info.symbol,
      studyDays: current && current.studyDays ? current.studyDays : 0,
      tie: rnd()
    });
  }
  picks.sort((a: PhonemePick, b: PhonemePick) => {
    if (a.studyDays !== b.studyDays) {
      return a.studyDays - b.studyDays;
    }
    return a.tie - b.tie;
  });
  const result: string[] = [];
  for (let i = 0; i < picks.length && result.length < count; i++) {
    result.push(picks[i].symbol);
  }
  return result;
}

// 学习天数上限：达到后回绕到 0，避免 16 位整数溢出
export const STUDY_DAYS_WRAP: number = 65536;

export interface DayRange {
  start: number;
  end: number;
}

// 'YYYY-MM-DD' → 当天 [start, end) 区间，与 dayStartOf / dayEndOf 同一口径
export function dayRangeOf(dayText: string): DayRange {
  const parts = dayText.split('-');
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const day = Number(parts[2]);
  if (!(year > 0) || !(month > 0) || !(day > 0)) {
    return { start: 0, end: 0 };
  }
  const start = new Date(year, month - 1, day, 0, 0, 0, 0).getTime();
  return { start: start, end: start + 24 * 60 * 60 * 1000 };
}

export function nextStudyDays(current: number): number {
  const base = current === undefined || current < 0 ? 0 : current;
  return (base + 1) % STUDY_DAYS_WRAP;
}

// 当天集合为空时按学习天数升序选 count 个；非空直接返回，供每轮幂等调用
export function ensureDailyPhonemes(state: AppState, userId: string, day: DayState,
  count: number, random?: () => number): string[] {
  if (Array.isArray(day.phonemes) && day.phonemes.length > 0) {
    return day.phonemes;
  }
  const picked = count > 0 ? pickPhonemes(state, userId, count, random) : [];
  day.phonemes = picked;
  return picked;
}

// 设置变更后重选：今天已展示过的保留，只补差额；数量调小时不删已展示的
export function repickDailyPhonemes(state: AppState, userId: string, day: DayState, count: number,
  dayStart: number, dayEnd: number, random?: () => number): string[] {
  const want = count > 0 ? count : 0;
  const existing = Array.isArray(day.phonemes) ? day.phonemes : [];
  const next: string[] = [];
  for (const symbol of existing) {
    const current = phonemeStateOf(state, userId, symbol);
    if (current && current.lastAt >= dayStart && current.lastAt < dayEnd) {
      next.push(symbol);
    }
  }
  if (next.length < want) {
    const candidates = pickPhonemes(state, userId, want, random);
    for (const symbol of candidates) {
      if (next.length >= want) {
        break;
      }
      if (!next.includes(symbol)) {
        next.push(symbol);
      }
    }
  }
  day.phonemes = next;
  return next;
}

// 次日结算：过去未结算的日子里，被排进轮次且错误已消化的音标学习天数 +1
export function settlePhonemeDays(state: AppState, userId: string, today: string): number {
  let counted = 0;
  for (const day of state.days) {
    if (day.userId !== userId) {
      continue;
    }
    if (day.date >= today) {
      continue;
    }
    if (day.phonemesSettled === 1) {
      continue;
    }
    const shown = Array.isArray(day.phonemesShown) ? day.phonemesShown : [];
    for (const symbol of shown) {
      const current = ensurePhonemeState(state, userId, symbol);
      if (isErrored(current.errorCount)) {
        continue;
      }
      current.studyDays = nextStudyDays(current.studyDays);
      counted += 1;
    }
    day.phonemesSettled = 1;
  }
  return counted;
}

// 当天实际排进普通轮的音标并入当日集合，去重
export function markPhonemeShownInDay(day: DayState, symbols: string[]): void {
  if (!Array.isArray(day.phonemesShown)) {
    day.phonemesShown = [];
  }
  for (const symbol of symbols) {
    if (symbol.length > 0 && !day.phonemesShown.includes(symbol)) {
      day.phonemesShown.push(symbol);
    }
  }
}

// 首次学习或上次答错先出学习卡，其余直接出练习卡
export function displayModeFor(state: PhonemeState | undefined): string {
  if (!state || state.showCount <= 0) {
    return PHONEME_MODE_LEARN;
  }
  if (state.lastResult === 0) {
    return PHONEME_MODE_LEARN;
  }
  return PHONEME_MODE_QUIZ;
}

// 音标进入普通轮时计数；巩固不调用
export function markPhonemeShown(state: AppState, userId: string, symbols: string[], now: number): void {
  for (const symbol of symbols) {
    const current = ensurePhonemeState(state, userId, symbol);
    current.showCount += 1;
    current.lastAt = now;
  }
}

// 音标当天练了几次；跨天视为 0
export function phonemePracticeCountToday(current: PhonemeState | undefined, day: string): number {
  if (current === undefined || current.dayPracticeDay !== day) {
    return 0;
  }
  return current.dayPracticeCount === undefined ? 0 : current.dayPracticeCount;
}

// 记一次音标练习：同一天里同一次练习只算一次（与词的 countDailyPractice 同口径）
export function countPhonemePractice(current: PhonemeState, day: string, mark: number): void {
  if (current.dayPracticeDay !== day) {
    current.dayPracticeDay = day;
    current.dayPracticeCount = 0;
    current.dayPracticeMark = -1;
  }
  const last = current.dayPracticeMark === undefined ? -1 : current.dayPracticeMark;
  if (mark === last) {
    return;
  }
  current.dayPracticeMark = mark;
  current.dayPracticeCount = (current.dayPracticeCount === undefined ? 0 : current.dayPracticeCount) + 1;
}

// 音标即时计分：答对加该题型分值、答错扣同一个数，夹在 [-100,100]，不进日终结算
export function applyPhonemeResult(
  state: AppState,
  userId: string,
  symbol: string,
  correct: boolean,
  now: number,
  points: number = 40
): PhonemeState {
  return applyPhonemeDelta(state, userId, symbol, correct ? points : -points, correct, now);
}

// 跟读等非对错二分的题：按自评比例算出增量后直接写入，增量可以是 0
export function applyPhonemeDelta(
  state: AppState,
  userId: string,
  symbol: string,
  delta: number,
  correct: boolean,
  now: number
): PhonemeState {
  const current = ensurePhonemeState(state, userId, symbol);
  current.score = Math.min(PHONEME_MAX_SCORE, Math.max(PHONEME_MIN_SCORE, current.score + delta));
  current.lastResult = correct ? 1 : 0;
  current.lastAt = now;
  return current;
}

// 全部音标 5 分
export function allPhonemesMastered(state: AppState, userId: string): boolean {
  const accent = state.settings.ipaAccent;
  for (const info of PHONEMES) {
    if (!phonemeAvailableForAccent(info.symbol, accent)) {
      continue;
    }
    const current = phonemeStateOf(state, userId, info.symbol);
    if (!current || current.score < PHONEME_MAX_SCORE) {
      return false;
    }
  }
  return true;
}
