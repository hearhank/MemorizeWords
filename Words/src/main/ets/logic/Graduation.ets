import { AppState, GraduatedWord, ItemState, Settings } from '../model/Models';
import { allRequiredPassed, allTypesNA, ensureItemState, graduatedOf, itemStateOf, requiredTypes, settleDay, typeScoresOf } from './Score';

const DAY_MS = 24 * 60 * 60 * 1000;

// 毕业需要的答对天数（默认值）：当天答对 +1，连续断档超过宽容天数 -1，同一天只算一次
export const GRADUATE_STUDY_DAYS: number = 3;
export const GRADUATE_DAYS_MIN: number = 1;
export const GRADUATE_DAYS_MAX: number = 10;
export const GRADUATE_DAYS_STEP: number = 1;

// 毕业天数由用户在设置里调，越界取边界；旧存档读默认值
export function graduateDaysOf(settings: Settings): number {
  const value = settings.graduateDays;
  if (value === undefined) {
    return GRADUATE_STUDY_DAYS;
  }
  return Math.min(GRADUATE_DAYS_MAX, Math.max(GRADUATE_DAYS_MIN, Math.floor(value)));
}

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
    wrongStreak: 0,
    graduateCount: 0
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

// 日终结算后调用：required 题型齐 → 建/更新毕业行；天数够且当天练成功 → 毕业并删 item_state
// 返回本次是否"新毕业"
export function syncGraduation(
  state: AppState,
  userId: string,
  wordKey: string,
  disabled: string[],
  now: number,
  succeededToday: boolean = true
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
  const word = ensureGraduated(state, userId, wordKey);
  if (word.fiveTypesDoneAt === 0) {
    word.fiveTypesDoneAt = now;
  }
  // 题型齐全即毕业：不看天数，也不看当天是否净胜
  word.graduated = 1;
  word.graduatedAt = now;
  word.pendingRecheck = 0;
  word.graduateCount = 2;
  // 毕业会删掉 item_state，先把当日练次搬过来：否则刚刚答对的那一次当场归零
  const item = itemStateOf(state, userId, wordKey);
  if (item !== undefined) {
    word.dayPracticeDay = item.dayPracticeDay;
    word.dayPracticeCount = item.dayPracticeCount;
    word.dayPracticeMark = item.dayPracticeMark;
  }
  removeItemState(state, userId, wordKey);
  return true;
}

// 抽查候选：毕业满 7 天、距上次抽查满 7 天
export function spotCandidates(state: AppState, userId: string, now: number): GraduatedWord[] {
  const result: GraduatedWord[] = [];
  for (const word of state.graduatedWords) {
    if (word.userId !== userId || word.graduated !== 1) {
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

// 抽查排序：毕业等级低 → 抽查次数少 → 毕业早 → 上次抽查早
export function sortSpotCandidates(words: GraduatedWord[]): GraduatedWord[] {
  const sorted = words.slice();
  sorted.sort((a: GraduatedWord, b: GraduatedWord) => {
    const ga = a.graduateCount === undefined ? 2 : a.graduateCount;
    const gb = b.graduateCount === undefined ? 2 : b.graduateCount;
    if (ga !== gb) {
      return ga - gb;
    }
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
  // 本次结算降级为新词的词（天数归零后再断档，或归零当天答错）
  downgraded: string[];
}

// 昨天：直接从日期键推算。补结算历史日期时不能用「此刻」去算，否则锚点会错位。
function prevDayKeyOf(day: string): string {
  const parts = day.split('-');
  const d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
  d.setDate(d.getDate() - 1);
  const m = d.getMonth() + 1;
  const dd = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const ddd = dd < 10 ? `0${dd}` : `${dd}`;
  return `${d.getFullYear()}-${mm}-${ddd}`;
}

// 退化条件：连续 DEGRADE_IDLE_DAYS 天没有练成功（当天答对不多于答错，含当天完全没练），
// 或本轮学习起点起超过 DEGRADE_MAX_LEARN_DAYS 天仍未毕业
export const DEGRADE_IDLE_DAYS: number = 5;
export const DEGRADE_MAX_LEARN_DAYS: number = 15;

// 两个日期键相差的天数（用 UTC 算，避免夏令时干扰）
export function daysBetweenDays(from: string, to: string): number {
  if (from.length === 0 || to.length === 0) {
    return 0;
  }
  const a = from.split('-');
  const b = to.split('-');
  const start = Date.UTC(Number(a[0]), Number(a[1]) - 1, Number(a[2]));
  const end = Date.UTC(Number(b[0]), Number(b[1]) - 1, Number(b[2]));
  return Math.round((end - start) / DAY_MS);
}

// 结算完之后扫一遍：断档太久或学太久的词退化为新词。
// noPassStreak 记连续没练成功的天数：当天练成功清零，昨天成功置 1，其余累加。
// lastDecayDay 保证同一自然日只执行一次。
export function degradeStaleWords(state: AppState, userId: string, day: string, now: number): string[] {
  const prevDay = prevDayKeyOf(day);
  const downgraded: string[] = [];
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    if (item.lastDecayDay !== day) {
      if (item.lastPassDay === day) {
        item.noPassStreak = 0;
      } else if (item.lastPassDay === prevDay) {
        item.noPassStreak = 1;
      } else {
        item.noPassStreak = (item.noPassStreak === undefined ? 0 : item.noPassStreak) + 1;
      }
      item.lastDecayDay = day;
    }
    const streak = item.noPassStreak === undefined ? 0 : item.noPassStreak;
    // 学习起点在退化时被清空：旧存档与新周期都先不计 15 天，等下次练习重新起算
    const age = daysBetweenDays(item.learnStartDay === undefined ? '' : item.learnStartDay, day);
    if (streak >= DEGRADE_IDLE_DAYS || age >= DEGRADE_MAX_LEARN_DAYS) {
      downgradeToNewWord(state, userId, item.wordKey, now);
      downgraded.push(item.wordKey);
    }
  }
  return downgraded;
}

// 降级为新词：答题数据全部清零，词回到从零开始的状态。
// 天数跌破 0 与「补考再错」都走这里，保证两条路径口径一致。
// created_day 保留：它记录首次进入学习的日期，清掉会让词重新占用当天新词定额；
// learn_start_day 清空，15 天退化窗口从下一次练习重新起算（否则会天天被判退化）
export function downgradeToNewWord(state: AppState, userId: string, wordKey: string, now: number): void {
  for (const score of typeScoresOf(state, userId, wordKey)) {
    score.score = 0;
    score.passDay = '';
    score.passCount = 0;
    score.fallbackCount = 0;
    score.lastPassDay = '';
  }
  const item = ensureItemState(state, userId, wordKey, '');
  item.passDays = 0;
  item.lastPassDay = '';
  item.noPassStreak = 0;
  item.showCount = 0;
  item.lastAt = now;
  item.errorCount = 0;
  item.correctStreak = 0;
  item.correctCount = 0;
  item.wrongStreak = 0;
  item.roundSuccess = 0;
  item.roundFail = 0;
  item.learnStartDay = '';
  item.dayRoundDay = '';
  item.dayRoundCount = 0;
  item.dayRoundsWon = 0;
  item.dayRoundsLost = 0;
  item.dayLastRoundFailed = 0;
  const word = graduatedOf(state, userId, wordKey);
  if (word) {
    word.graduated = 0;
    word.graduatedAt = 0;
    word.fiveTypesDoneAt = 0;
    word.pendingRecheck = 0;
    word.checkCount = 0;
    word.lastCheckAt = 0;
    word.lastCheckType = '';
    word.failCount = 0;
    word.errorCount = 0;
    word.correctStreak = 0;
    word.correctCount = 0;
    word.wrongStreak = 0;
    word.graduateCount = 0;
    // 降级当天刚答过的那一次不能凭空消失：练次从毕业行搬到新建的这一行
    item.dayPracticeDay = word.dayPracticeDay;
    item.dayPracticeCount = word.dayPracticeCount;
    item.dayPracticeMark = word.dayPracticeMark;
  }
}

interface GraduatedDayStat {
  correct: number;
  wrong: number;
  // 当天答对过的题型
  typesCorrect: string[];
}

// 毕业词当天的作答统计：结算前扫一次，结算后 day_score 会被清零
function graduatedDayStats(state: AppState, userId: string, day: string): Map<string, GraduatedDayStat> {
  const map: Map<string, GraduatedDayStat> = new Map<string, GraduatedDayStat>();
  for (const row of state.dayScores) {
    if (row.userId !== userId || row.day !== day || row.settled !== 0 || row.kind !== 'word') {
      continue;
    }
    let stat = map.get(row.itemKey);
    if (stat === undefined) {
      stat = { correct: 0, wrong: 0, typesCorrect: [] };
      map.set(row.itemKey, stat);
    }
    stat.correct += row.correct;
    stat.wrong += row.wrong;
    if (row.correct > 0 && !stat.typesCorrect.includes(row.type)) {
      stat.typesCorrect.push(row.type);
    }
  }
  return map;
}

// 毕业词当天：答错多于答对掉一级，减到 0 退回旧词；
// 答对多于答错且当天把必选题型都重新答对过，升一级（像重新毕业一次）
function applyGraduatedLevel(state: AppState, userId: string, wordKey: string,
  stat: GraduatedDayStat, disabled: string[], now: number): boolean {
  const word = graduatedOf(state, userId, wordKey);
  if (word === undefined || word.graduated !== 1) {
    return false;
  }
  const current = word.graduateCount === undefined ? 2 : word.graduateCount;
  if (stat.wrong > stat.correct) {
    const next = current - 1;
    if (next <= 0) {
      downgradeToNewWord(state, userId, wordKey, now);
      return true;
    }
    word.graduateCount = next;
    return false;
  }
  if (stat.correct > stat.wrong) {
    const required = requiredTypes(typeScoresOf(state, userId, wordKey), disabled);
    let allCorrect = required.length > 0;
    for (const type of required) {
      if (!stat.typesCorrect.includes(type)) {
        allCorrect = false;
        break;
      }
    }
    if (allCorrect) {
      word.graduateCount = current + 1;
    }
  }
  return false;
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
  const graduatedStats = graduatedDayStats(state, userId, day);
  const settled = settleDay(state, userId, day);
  // 断档太久或学太久的词先回炉，再判毕业
  const downgraded: string[] = degradeStaleWords(state, userId, day, now);
  const graduated: string[] = [];
  for (const key of touched) {
    const succeededToday = settled.passedWords.includes(key);
    if (syncGraduation(state, userId, key, disabledTypes, now, succeededToday)) {
      graduated.push(key);
    }
  }
  // 毕业词等级：当天净负掉一级，重新通过全部题型且净胜升一级。
  // 本次刚毕业的词不参与，否则毕业当天就会 +1
  for (const key of graduatedStats.keys()) {
    if (graduated.includes(key)) {
      continue;
    }
    const stat = graduatedStats.get(key);
    if (stat !== undefined && applyGraduatedLevel(state, userId, key, stat, disabledTypes, now)) {
      downgraded.push(key);
    }
  }
  return { settled: settled.rows, graduated: graduated, downgraded: downgraded };
}

// 补考机制已取消：不再有待补考积压占额
export function spotBacklog(state: AppState, userId: string): number {
  return 0;
}

// 当天已抽查个数：以 last_check_at 是否落在当天为准
// 只统计"已完成抽查"（已毕业且不在补考中），待补考数另由 spotBacklog 计入
export function checksToday(state: AppState, userId: string, dayStart: number, dayEnd: number): number {
  let count = 0;
  for (const word of state.graduatedWords) {
    if (word.userId !== userId) {
      continue;
    }
    if (word.graduated !== 1) {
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
  // 不到抽查间隔的毕业词只是本轮补位占卡，不是抽查：不记次数，更不能挂补考。
  // 真实抽查在组卡时必然已满足这两个闸门，所以不会被误挡。
  if (now - word.graduatedAt < SPOT_INTERVAL_MS) {
    return;
  }
  if (word.lastCheckAt > 0 && now - word.lastCheckAt < SPOT_INTERVAL_MS) {
    return;
  }
  word.checkCount += 1;
  word.lastCheckType = type;
  word.lastCheckAt = now;
  if (!correct) {
    word.failCount += 1;
  }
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
  downgradeToNewWord(state, userId, wordKey, now);
}

// 补考冻结的题型；没有待补考时返回空串
export function recheckTypeOf(state: AppState, userId: string, wordKey: string): string {
  const word = graduatedOf(state, userId, wordKey);
  if (word && word.pendingRecheck === 1) {
    return word.lastCheckType;
  }
  return '';
}
