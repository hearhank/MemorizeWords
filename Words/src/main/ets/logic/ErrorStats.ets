// 出错计数：跨天累计的运行值，单词 / 音标 / 毕业词共用同一套规则。
// ArkTS 不支持结构化类型：ItemState 不能传给 (row: AttemptState)，
// 所以纯函数之外，三种宿主各包一层写回助手，不做跨类型复用。
import { GraduatedWord, ItemState, PhonemeState } from '../model/Models';

export interface AttemptState {
  errorCount: number;
  correctStreak: number;
  wrongStreak: number;
  correctCount: number;
}

// 连续答对多少次视为已消化；连错同理把累计答对数清掉
export const STREAK_CLEAR: number = 3;

function safeCount(value: number | undefined): number {
  return value === undefined || value < 0 ? 0 : value;
}

// 答对：错误 -1、连对 +1、连错归零、累计答对 +1；连对满 3 清空错误计数
// 答错：错误 +1、连对归零、连错 +1；连错满 3 清空累计答对数
export function attemptOutcome(current: AttemptState, correct: boolean): AttemptState {
  const errors = safeCount(current.errorCount);
  const streak = safeCount(current.correctStreak);
  const misses = safeCount(current.wrongStreak);
  const hits = safeCount(current.correctCount);
  if (!correct) {
    const nextMisses = misses + 1;
    if (nextMisses >= STREAK_CLEAR) {
      return { errorCount: errors + 1, correctStreak: 0, wrongStreak: 0, correctCount: 0 };
    }
    return { errorCount: errors + 1, correctStreak: 0, wrongStreak: nextMisses, correctCount: hits };
  }
  const nextErrors = errors - 1;
  const nextStreak = streak + 1;
  if (nextStreak >= STREAK_CLEAR) {
    return { errorCount: 0, correctStreak: 0, wrongStreak: 0, correctCount: hits + 1 };
  }
  return {
    errorCount: nextErrors > 0 ? nextErrors : 0,
    correctStreak: nextStreak,
    wrongStreak: 0,
    correctCount: hits + 1
  };
}

// 毕业、降级、重置进度时清零
export function clearedOutcome(): AttemptState {
  return { errorCount: 0, correctStreak: 0, wrongStreak: 0, correctCount: 0 };
}

export function isErrored(errorCount: number | undefined): boolean {
  return errorCount !== undefined && errorCount > 0;
}

export function applyToItemState(row: ItemState, correct: boolean): void {
  const next = attemptOutcome({
    errorCount: row.errorCount,
    correctStreak: row.correctStreak,
    wrongStreak: row.wrongStreak,
    correctCount: row.correctCount
  }, correct);
  row.errorCount = next.errorCount;
  row.correctStreak = next.correctStreak;
  row.wrongStreak = next.wrongStreak;
  row.correctCount = next.correctCount;
}

export function applyToGraduatedWord(row: GraduatedWord, correct: boolean): void {
  const next = attemptOutcome({
    errorCount: row.errorCount,
    correctStreak: row.correctStreak,
    wrongStreak: row.wrongStreak,
    correctCount: row.correctCount
  }, correct);
  row.errorCount = next.errorCount;
  row.correctStreak = next.correctStreak;
  row.wrongStreak = next.wrongStreak;
  row.correctCount = next.correctCount;
}

export function applyToPhonemeState(row: PhonemeState, correct: boolean): void {
  const next = attemptOutcome({
    errorCount: row.errorCount,
    correctStreak: row.correctStreak,
    wrongStreak: row.wrongStreak,
    correctCount: row.correctCount
  }, correct);
  row.errorCount = next.errorCount;
  row.correctStreak = next.correctStreak;
  row.wrongStreak = next.wrongStreak;
  row.correctCount = next.correctCount;
}

export function clearItemState(row: ItemState): void {
  row.errorCount = 0;
  row.correctStreak = 0;
  row.wrongStreak = 0;
  row.correctCount = 0;
}

export function clearGraduatedWord(row: GraduatedWord): void {
  row.errorCount = 0;
  row.correctStreak = 0;
  row.wrongStreak = 0;
  row.correctCount = 0;
}

export function clearPhonemeState(row: PhonemeState): void {
  row.errorCount = 0;
  row.correctStreak = 0;
  row.wrongStreak = 0;
  row.correctCount = 0;
}
