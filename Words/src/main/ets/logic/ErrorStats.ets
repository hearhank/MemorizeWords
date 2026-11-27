// 出错计数：跨天累计的运行值，单词 / 音标 / 毕业词共用同一套规则。
// ArkTS 不支持结构化类型，宿主的 errorCount / correctStreak 不能直接当参数传，
// 因此这里用值语义：算完由调用方写回字段。

export interface AttemptOutcome {
  errorCount: number;
  correctStreak: number;
  // 累计答对次数：连对清零不影响它
  correctCount: number;
}

// 连续答对多少次视为已消化
export const STREAK_CLEAR: number = 3;

function safeCount(value: number | undefined): number {
  return value === undefined || value < 0 ? 0 : value;
}

// 答错 +1 并打断连对；答对 -1（不低于 0）并累加连对；连对满 STREAK_CLEAR 整体清零
// correctCount 是累计答对次数，不参与清零
export function attemptOutcome(errorCount: number, correctStreak: number,
  correctCount: number, correct: boolean): AttemptOutcome {
  const errors = safeCount(errorCount);
  const streak = safeCount(correctStreak);
  const total = safeCount(correctCount);
  if (!correct) {
    return { errorCount: errors + 1, correctStreak: 0, correctCount: total };
  }
  const next = errors - 1;
  const grown = streak + 1;
  const hits = total + 1;
  if (grown >= STREAK_CLEAR) {
    return { errorCount: 0, correctStreak: 0, correctCount: hits };
  }
  return { errorCount: next > 0 ? next : 0, correctStreak: grown, correctCount: hits };
}

// 毕业、降级、重置进度时清零
export function clearedOutcome(): AttemptOutcome {
  return { errorCount: 0, correctStreak: 0, correctCount: 0 };
}

export function isErrored(errorCount: number | undefined): boolean {
  return errorCount !== undefined && errorCount > 0;
}
