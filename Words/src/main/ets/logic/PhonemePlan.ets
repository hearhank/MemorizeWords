import { AppState, PhonemeState } from '../model/Models';
import { PHONEMES, PhonemeInfo } from '../data/PhonemeData';

// 音标分数上限；48 个全部到 5 分视为全部掌握
export const PHONEME_MAX_SCORE: number = 5;

// 学习卡与练习卡两种形态
export const PHONEME_MODE_LEARN: string = 'learn';
export const PHONEME_MODE_QUIZ: string = 'quiz';

interface PhonemePick {
  symbol: string;
  showCount: number;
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
    studyDays: 0
  };
  state.phonemeStates.push(created);
  return created;
}

// 48 个音标全池，按练习次数升序，同值随机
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
  const picks: PhonemePick[] = [];
  for (const info of PHONEMES) {
    const current = phonemeStateOf(state, userId, info.symbol);
    picks.push({
      symbol: info.symbol,
      showCount: current ? current.showCount : 0,
      tie: rnd()
    });
  }
  picks.sort((a: PhonemePick, b: PhonemePick) => {
    if (a.showCount !== b.showCount) {
      return a.showCount - b.showCount;
    }
    return a.tie - b.tie;
  });
  const result: string[] = [];
  for (let i = 0; i < picks.length && result.length < count; i++) {
    result.push(picks[i].symbol);
  }
  return result;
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

// 音标即时计分：答对 +1、答错 −1，夹在 [0,5]，不进日终结算
export function applyPhonemeResult(
  state: AppState,
  userId: string,
  symbol: string,
  correct: boolean,
  now: number
): PhonemeState {
  const current = ensurePhonemeState(state, userId, symbol);
  const delta = correct ? 1 : -1;
  current.score = Math.min(PHONEME_MAX_SCORE, Math.max(0, current.score + delta));
  current.lastResult = correct ? 1 : 0;
  current.lastAt = now;
  return current;
}

// 48 个音标全部 5 分
export function allPhonemesMastered(state: AppState, userId: string): boolean {
  for (const info of PHONEMES) {
    const current = phonemeStateOf(state, userId, info.symbol);
    if (!current || current.score < PHONEME_MAX_SCORE) {
      return false;
    }
  }
  return true;
}
