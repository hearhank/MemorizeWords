import { AppState, GraduatedWord, ItemState } from '../model/Models';
import { allRequiredPassed, allTypesNA, emptyRoundScore, graduatedOf, itemStateOf, roundScoreOf, settleDay, typeScoresOf } from './Score';

const DAY_MS = 24 * 60 * 60 * 1000;

// 毕业需要 4 个学习日：学过 +1，断档一天 -1，同一天只算一次
export const GRADUATE_STUDY_DAYS: number = 4;

// 毕业满 7 天且距上次抽查满 7 天才进入抽查候选
export const SPOT_INTERVAL_MS: number = 7 * DAY_MS;

// 抽查占每轮卡位的比例与单轮上限
export const SPOT_PER_ROUND: number = 2;
// 抽查比例的允许区间与默认值（百分比）
export const SPOT_RATIO_MIN: number = 5;
export const SPOT_RATIO_MAX: number = 60;
export const SPOT_RATIO_DEFAULT: number = 20;
// 设置页的调节步长：按 5% 一档
export const SPOT_RATIO_STEP: number = 5;

export function ensureGraduated(state: AppState, userId: string, wordKey: string): GraduatedWord {
  const existing = graduatedOf(state, userId, wordKey);
  if (existing) {
    return existing;
  }
  const created: GraduatedWord = {
    userId: userId,
    wordKey: wordKey,
    graduated: 0,
    fiveTypesDoneAt: 0,
    graduatedAt: 0,
    checkCount: 0,
    lastCheckAt: 0,
    lastCheckType: '',
    pendingRecheck: 0,
    failCount: 0,
    errorCount: 0,
    correctStreak: 0,
    correctCount: 0,
    wrongStreak: 0
  };
  state.graduatedWords.push(created);
  return created;
}

function removeItemState(state: AppState, userId: string, wordKey: string): void {
  for (let i = state.itemStates.length - 1; i >= 0; i--) {
    const item: ItemState = state.itemStates[i];
    if (item.userId === userId && item.wordKey === wordKey) {
      state.itemStates.splice(i, 1);
    }
  }
}

// 日终结算后调用：required 题型齐 → 建/更新毕业行；pass_days 到 3 → 毕业并删 item_state
// 返回本次是否"新毕业"
export function syncGraduation(
  state: AppState,
  userId: string,
  wordKey: string,
  disabled: string[],
  now: number
): boolean {
  const existing = graduatedOf(state, userId, wordKey);
  // 已毕业的词不再回写，避免重复结算把状态改回未毕业
  if (existing && existing.graduated === 1) {
    return false;
  }
  const scores = typeScoresOf(state, userId, wordKey);
  const complete = allRequiredPassed(scores, disabled);
  const allNA = allTypesNA(scores, disabled);
  if (!complete && !allNA) {
    return false;
  }
  const item = itemStateOf(state, userId, wordKey);
  const passDays = item ? item.passDays : 0;
  // 失败次数不占优就不毕业：即使题型齐、天数够也继续练
  const rounds = item === undefined ? emptyRoundScore() : roundScoreOf(item);
  const roundAdvantage = rounds.success > rounds.fail;
  const word = ensureGraduated(state, userId, wordKey);
  if (word.fiveTypesDoneAt === 0) {
    word.fiveTypesDoneAt = now;
  }
  // 全部题型 N/A 视为已通过，直接毕业；否则要满天数且成功轮次占优
  if (allNA || (passDays >= GRADUATE_STUDY_DAYS && roundAdvantage)) {
    word.graduated = 1;
    word.graduatedAt = now;
    word.pendingRecheck = 0;
    removeItemState(state, userId, wordKey);
    return true;
  }
  word.graduated = 0;
  return false;
}

// 抽查候选：毕业满 7 天、距上次抽查满 7 天、且没有待补考
export function spotCandidates(state: AppState, userId: string, now: number): GraduatedWord[] {
  const result: GraduatedWord[] = [];
  for (const word of state.graduatedWords) {
    if (word.userId !== userId || word.graduated !== 1) {
      continue;
    }
    if (word.pendingRecheck === 1) {
      continue;
    }
    if (now - word.graduatedAt < SPOT_INTERVAL_MS) {
      continue;
    }
    if (word.lastCheckAt > 0 && now - word.lastCheckAt < SPOT_INTERVAL_MS) {
      continue;
    }
    result.push(word);
  }
  return result;
}

// 抽查排序：次数少 → 毕业早 → 上次抽查早
export function sortSpotCandidates(words: GraduatedWord[]): GraduatedWord[] {
  const sorted = words.slice();
  sorted.sort((a: GraduatedWord, b: GraduatedWord) => {
    if (a.checkCount !== b.checkCount) {
      return a.checkCount - b.checkCount;
    }
    if (a.graduatedAt !== b.graduatedAt) {
      return a.graduatedAt - b.graduatedAt;
    }
    if (a.lastCheckAt !== b.lastCheckAt) {
      return a.lastCheckAt - b.lastCheckAt;
    }
    return a.wordKey.localeCompare(b.wordKey);
  });
  return sorted;
}

// 每天抽查额度 = min(2 × 普通轮数, ceil(比例 × 每轮卡位 × 每天轮数))；
// 比例由设置页可调（5–60%，默认 20），单轮 2 个的硬顶不变。
// 用整数百分比算，不乘 0.xx：浮点会让 0.2×6×10 变成 12.000000000000002，ceil 多进一位
export function dailySpotQuota(wordsPerSession: number, maxSessionsPerDay: number,
  ratioPercent: number = SPOT_RATIO_DEFAULT): number {
  const percent = Math.min(SPOT_RATIO_MAX, Math.max(SPOT_RATIO_MIN, Math.floor(ratioPercent)));
  const ratioQuota = Math.ceil((percent * wordsPerSession * maxSessionsPerDay) / 100);
  const roundQuota = SPOT_PER_ROUND * maxSessionsPerDay;
  return Math.min(roundQuota, ratioQuota);
}

// 一次结算的结果：结算了多少行作答，哪些词因此新毕业
export interface SettleOutcome {
  settled: number;
  graduated: string[];
}

// 学习天数衰减：自然日结算时，昨天没学过的词 pass_days −1（下限 0）。
// lastDecayDay 保证同一自然日只执行一次。
export function decayStudyDays(state: AppState, userId: string, day: string): void {
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    if (item.lastDecayDay === day) {
      continue;
    }
    if (item.lastPassDay !== day && item.passDays > 0) {
      item.passDays -= 1;
    }
    item.lastDecayDay = day;
  }
}

// 结算当天未结算的作答，并对涉及的词执行毕业判定。
// 从 Scheduler 搬入：它是「毕业判定」的对外入口，而非排程逻辑。
export function settleAndGraduate(
  state: AppState,
  userId: string,
  day: string,
  now: number,
  disabledTypes: string[] = []
): SettleOutcome {
  const touched: string[] = [];
  for (const row of state.dayScores) {
    if (row.userId !== userId || row.day !== day || row.settled !== 0 || row.kind !== 'word') {
      continue;
    }
    if (!touched.includes(row.itemKey)) {
      touched.push(row.itemKey);
    }
  }
  const settled = settleDay(state, userId, day);
  // 必须在 settleDay 之后：当天学过的词 lastPassDay 已更新，不会被误减
  decayStudyDays(state, userId, day);
  const graduated: string[] = [];
  for (const key of touched) {
    if (syncGraduation(state, userId, key, disabledTypes, now)) {
      graduated.push(key);
    }
  }
  return { settled: settled, graduated: graduated };
}

// 待补考存量：它也占当日抽查名额，先把欠账算进去
// 从抽卡模块搬入：它只读 graduation 表，属于毕业域
export function spotBacklog(state: AppState, userId: string): number {
  let count = 0;
  for (const word of state.graduatedWords) {
    if (word.userId === userId && word.pendingRecheck === 1) {
      count += 1;
    }
  }
  return count;
}

// 当天已抽查个数：以 last_check_at 是否落在当天为准
// 只统计"已完成抽查"（已毕业且不在补考中），待补考数另由 spotBacklog 计入
export function checksToday(state: AppState, userId: string, dayStart: number, dayEnd: number): number {
  let count = 0;
  for (const word of state.graduatedWords) {
    if (word.userId !== userId) {
      continue;
    }
    if (word.graduated !== 1 || word.pendingRecheck === 1) {
      continue;
    }
    if (word.lastCheckAt >= dayStart && word.lastCheckAt < dayEnd) {
      count += 1;
    }
  }
  return count;
}

// 抽查作答：答对只推进时间；答错挂补考并冻结题型
export function applySpotResult(
  state: AppState,
  userId: string,
  wordKey: string,
  type: string,
  correct: boolean,
  now: number
): void {
  const word = graduatedOf(state, userId, wordKey);
  if (!word || word.graduated !== 1) {
    return;
  }
  word.checkCount += 1;
  if (correct) {
    word.lastCheckAt = now;
    return;
  }
  word.failCount += 1;
  word.pendingRecheck = 1;
  word.lastCheckType = type;
  // 排序与当日名额判定需要一个"上次抽查作答"的时间锚；挂补考后不会再进抽查候选
  word.lastCheckAt = now;
}

// 补考作答：答对恢复；答错降级，清空分数与通过记录后重新走毕业流程
export function applyRecheckResult(
  state: AppState,
  userId: string,
  wordKey: string,
  correct: boolean,
  now: number
): void {
  const word = graduatedOf(state, userId, wordKey);
  if (!word || word.pendingRecheck !== 1) {
    return;
  }
  if (correct) {
    word.pendingRecheck = 0;
    word.lastCheckAt = now;
    return;
  }
  const scores = typeScoresOf(state, userId, wordKey);
  for (const score of scores) {
    score.score = 0;
    score.passDay = '';
    score.fallbackCount = 0;
  }
  let item = itemStateOf(state, userId, wordKey);
  // 毕业时 item_state 已删除，降级重建；created_day 留空，避免占用当天新词定额
  if (!item) {
    item = {
      userId: userId,
      wordKey: wordKey,
      passDays: 0,
      lastPassDay: '',
      showCount: 0,
      lastAt: 0,
      createdDay: '',
      errorCount: 0,
      correctStreak: 0,
      correctCount: 0,
      wrongStreak: 0
    };
    state.itemStates.push(item);
  }
  item.passDays = 0;
  item.lastPassDay = '';
  item.showCount = 0;
  item.lastAt = now;
  item.errorCount = 0;
  item.correctStreak = 0;
  word.graduated = 0;
  word.graduatedAt = 0;
  word.fiveTypesDoneAt = 0;
  word.pendingRecheck = 0;
  // 降级重置出错计数与累计答对数，重新从 0 开始
  word.errorCount = 0;
  word.correctStreak = 0;
  word.correctCount = 0;
  word.wrongStreak = 0;
  // check_count 与 fail_count 保留，便于统计抽查历史
}

// 补考冻结的题型；没有待补考时返回空串
export function recheckTypeOf(state: AppState, userId: string, wordKey: string): string {
  const word = graduatedOf(state, userId, wordKey);
  if (word && word.pendingRecheck === 1) {
    return word.lastCheckType;
  }
  return '';
}
