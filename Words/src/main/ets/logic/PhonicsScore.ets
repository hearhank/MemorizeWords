import { AppState, PhonicsScore, normWord } from '../model/Models';

// 自然拼读的独立分数：只服务拼读页的进度条与练习判定，
// 不写 item_state / type_scores，不参与毕业、今日池与首页统计。
export const PHONICS_SCORE_MAX: number = 100;
export const PHONICS_SCORE_MIN: number = -100;
// 与学练一致的单题幅度默认值；页面按设置里的题型分值传入
export const PHONICS_STEP: number = 10;

function rowOf(state: AppState, userId: string, word: string): PhonicsScore | undefined {
  const key: string = normWord(word);
  for (const row of state.phonicsScores) {
    if (row.userId === userId && row.wordKey === key) {
      return row;
    }
  }
  return undefined;
}

export function phonicsScoreOf(state: AppState, userId: string, word: string): number {
  const row = rowOf(state, userId, word);
  return row === undefined ? 0 : row.score;
}

// 一次作答：答对加分、答错扣分，夹在 ±100；返回本次变动后的分数
export function applyPhonicsResult(state: AppState, userId: string, word: string,
  correct: boolean, now: number, points: number = PHONICS_STEP): number {
  const key: string = normWord(word);
  let row = rowOf(state, userId, word);
  if (row === undefined) {
    row = { userId: userId, wordKey: key, score: 0, updatedAt: now };
    state.phonicsScores.push(row);
  }
  const step: number = points > 0 ? Math.floor(points) : 0;
  const delta: number = correct ? step : -step;
  row.score = Math.max(PHONICS_SCORE_MIN, Math.min(PHONICS_SCORE_MAX, row.score + delta));
  row.updatedAt = now;
  return row.score;
}

export function phonicsProgressOf(score: number): number {
  if (!(score > 0)) {
    return 0;
  }
  if (score >= PHONICS_SCORE_MAX) {
    return 1;
  }
  return score / PHONICS_SCORE_MAX;
}
