import { AppState, GraduatedWord, ItemState } from '../model/Models';
import { allTypesNA, ensureItemState, graduationScoreOf, graduatedOf, graduatedPracticeCountToday,
  itemStateOf, SCORE_MAX, SCORE_MIN, settleDay, typeScoresOf } from './Score';

const DAY_MS = 24 * 60 * 60 * 1000;

// 重新毕业后的冷却间隔：分数回到 100 算完成一次抽查，之后 7 天内不再抽到
export const SPOT_INTERVAL_MS: number = 7 * DAY_MS;

// 首次毕业等级；graduateCount 每次重新毕业 +1、降级 -1，减到 0 回炉重学
export const FIRST_GRADUATE_LEVEL: number = 2;

// 达到该等级即退役：之后不再抽查，分数是多少都不再关心
export const SPOT_RETIRE_LEVEL: number = 5;

// 当天抽查词上限：min(2 × 每天轮数, ceil(20% × 每轮卡位 × 每天轮数))。
// 组池与抽卡都受它约束，否则池子会被抽查词灌满，轮次全变成抽查。
export function dailySpotQuota(wordsPerSession: number, maxSessionsPerDay: number): number {
  const rounds = Math.max(1, Math.floor(maxSessionsPerDay));
  const width = Math.max(0, Math.floor(wordsPerSession));
  const share = Math.ceil(width * rounds / 5);
  return Math.max(1, Math.min(2 * rounds, share));
}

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

// 日终结算后调用：分数满 100 → 毕业并删除 item_state；已毕业的词不再回写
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
  const item = itemStateOf(state, userId, wordKey);
  // 分数满 100 即毕业；全部题型 N/A 时直接放行，避免数据质量把词锁死
  const allNA = allTypesNA(typeScoresOf(state, userId, wordKey), disabled);
  if (graduationScoreOf(item) < SCORE_MAX && !allNA) {
    return false;
  }
  const word = ensureGraduated(state, userId, wordKey);
  if (word.fiveTypesDoneAt === 0) {
    word.fiveTypesDoneAt = now;
  }
  word.graduated = 1;
  word.graduatedAt = now;
  word.pendingRecheck = 0;
  word.graduateCount = FIRST_GRADUATE_LEVEL;
  // 毕业保留满分：记录页「已毕业」按分数判定，清了分数当天就会掉回未毕业。
  // 清零只发生在抽查词被抽进当天学习池时（resetSpotCycleScores）。
  word.graduationScore = SCORE_MAX;
  word.checkCount = 0;
  // 记成毕业时刻：既让 spotDue 走「次日可抽」的首轮分支，又能挡住毕业当天的重复结算
  word.lastCheckAt = now;
  word.lastCheckType = '';
  // 毕业会删掉 item_state，先把当日练次搬过来：否则刚刚答对的那一次当场归零
  if (item !== undefined) {
    word.dayPracticeDay = item.dayPracticeDay;
    word.dayPracticeCount = item.dayPracticeCount;
    word.dayPracticeMark = item.dayPracticeMark;
  }
  removeItemState(state, userId, wordKey);
  return true;
}

// 毫秒时间戳的本地日期键。与 Scheduler.dayKeyOf 同格式；这里不能 import Scheduler，会成循环依赖
export function localDayKeyOf(ms: number): string {
  const d = new Date(ms);
  const m = d.getMonth() + 1;
  const day = d.getDate();
  return `${d.getFullYear()}-${m < 10 ? '0' : ''}${m}-${day < 10 ? '0' : ''}${day}`;
}

// 刚毕业、还没完成过抽查循环：checkCount 为 0，且 lastCheckAt 记的是毕业时刻本身。
// 这类词分数保留满格只是「已毕业」的标记，不能被当成完成了一轮抽查，
// 也不能拿它去算 7 天冷却——否则毕业当天就会被判升级，或者要等 7 天才重新进池。
export function isFreshGraduate(word: GraduatedWord): boolean {
  const checks = word.checkCount === undefined ? 0 : word.checkCount;
  if (checks > 0) {
    return false;
  }
  if (word.lastCheckAt <= 0) {
    return false;
  }
  return word.lastCheckAt === word.graduatedAt;
}

// 抽查到期：
//   首次毕业（等级 2，还没完成过抽查循环）→ **次日**起可抽，当天毕业当天不抽；
//   二次毕业起（等级 ≥ 3）→ 距上次完成 0 → 100 循环满 7 天；
//   等级达到退役线 → 永不抽查。
export function spotDue(word: GraduatedWord, now: number): boolean {
  if (word.graduated !== 1) {
    return false;
  }
  const level = word.graduateCount === undefined ? FIRST_GRADUATE_LEVEL : word.graduateCount;
  if (level >= SPOT_RETIRE_LEVEL) {
    return false;
  }
  // 首轮毕业（lastCheckAt 记的就是毕业时刻）走「次日可抽」，不能拿毕业时刻去算 7 天冷却
  if (isFreshGraduate(word)) {
    return localDayKeyOf(word.graduatedAt) < localDayKeyOf(now);
  }
  if (word.lastCheckAt > 0) {
    return now - word.lastCheckAt >= SPOT_INTERVAL_MS;
  }
  return localDayKeyOf(word.graduatedAt) < localDayKeyOf(now);
}

// 抽查候选：按 spotDue 的到期规则筛出未退役的毕业词
export function spotCandidates(state: AppState, userId: string, now: number): GraduatedWord[] {
  const result: GraduatedWord[] = [];
  for (const word of state.graduatedWords) {
    if (word.userId !== userId) {
      continue;
    }
    if (spotDue(word, now)) {
      result.push(word);
    }
  }
  return result;
}

// 抽查排序：毕业等级低 → 抽查次数少 → 毕业早 → 上次抽查早
export function sortSpotCandidates(words: GraduatedWord[]): GraduatedWord[] {
  const sorted = words.slice();
  sorted.sort((a: GraduatedWord, b: GraduatedWord) => {
    const ga = a.graduateCount === undefined ? FIRST_GRADUATE_LEVEL : a.graduateCount;
    const gb = b.graduateCount === undefined ? FIRST_GRADUATE_LEVEL : b.graduateCount;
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

// 抽查词被抽进当天学习池时把上一轮已满 100 的进度清掉，开始新一轮 0 → 100 循环。
// 冷却期只对「完成过抽查循环」的词生效：首轮毕业的满格词次日进池就该清零，
// 否则它会一直停在 100，永远进不了抽查。
export function resetSpotCycleScores(state: AppState, userId: string, poolWords: string[],
  now: number): boolean {
  let changed = false;
  const today = localDayKeyOf(now);
  for (const key of poolWords) {
    const word = graduatedOf(state, userId, key);
    if (word === undefined || word.graduated !== 1) {
      continue;
    }
    const score = word.graduationScore === undefined ? 0 : word.graduationScore;
    if (score < SCORE_MAX) {
      continue;
    }
    // 当天刚毕业的词保留满格：每个轮次开场都会重跑本函数，清早了记录页当天就看不到毕业项
    if (localDayKeyOf(word.graduatedAt) === today) {
      continue;
    }
    const checks = word.checkCount === undefined ? 0 : word.checkCount;
    if (checks > 0 && word.lastCheckAt > 0 && now - word.lastCheckAt < SPOT_INTERVAL_MS) {
      continue;
    }
    word.graduationScore = 0;
    // 清零即新一轮开始：lastCheckAt 归零后，满 100 结算才会被认成「再毕业」
    word.lastCheckAt = 0;
    changed = true;
  }
  return changed;
}

// 一次结算的结果：结算了多少行作答，哪些词因此新毕业
export interface SettleOutcome {
  settled: number;
  graduated: string[];
  // 本次结算降级为新词的词（天数归零后再断档，或归零当天答错）
  downgraded: string[];
  // 本次结算完成一轮抽查循环（0 → 100）的词：等级 +1、分数归零、进入 7 天冷却
  regraduated: string[];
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

// 归零重学：答题数据全部清零。
// asNewWord 决定退回哪一类：true = 新词（断档太久），false = 旧词（毕业次数掉到 0）。
// created_day 保留：它记录首次进入学习的日期，清掉会让词重新占用当天新词定额；
// learn_start_day 清空，15 天退化窗口从下一次练习重新起算（否则会天天被判退化）
export function downgradeToNewWord(state: AppState, userId: string, wordKey: string, now: number,
  asNewWord: boolean = true): void {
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
  item.graduationScore = 0;
  item.isNew = asNewWord ? 1 : 0;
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
    word.graduationScore = 0;
    // 降级当天刚答过的那一次不能凭空消失：练次从毕业行搬到新建的这一行
    item.dayPracticeDay = word.dayPracticeDay;
    item.dayPracticeCount = word.dayPracticeCount;
    item.dayPracticeMark = word.dayPracticeMark;
  }
}

// 已毕业词的分数结算：
//   满 100 → 重新毕业：等级 +1、分数**保留满格**、记录抽查时间（开始 7 天冷却）；
//   跌到 -100 → 降一级：分数归零，等级减到 0 退回旧词。
// 分数归零只在「被抽进当天学习池」时做（见 LearningStore.resetSpotCycleScores），
// 否则用户刚答对就看到 0，会以为没加分。
// 达标等级后不再参与结算，分数保持不变也不再抽查。
export function settleGraduatedWord(state: AppState, userId: string, wordKey: string,
  now: number): SettleLevelResult {
  const word = graduatedOf(state, userId, wordKey);
  if (word === undefined || word.graduated !== 1) {
    return 'none';
  }
  const level = word.graduateCount === undefined ? FIRST_GRADUATE_LEVEL : word.graduateCount;
  if (level >= SPOT_RETIRE_LEVEL) {
    return 'none';
  }
  // 首轮毕业、还没被抽进学习池清零：满格只代表「已毕业」，不代表完成了一轮抽查
  if (isFreshGraduate(word)) {
    return 'none';
  }
  // 已升级但分数还满格、仍在冷却期：不要再判一次，否则每次结算都会再升一级
  if (word.lastCheckAt > 0 && now - word.lastCheckAt < SPOT_INTERVAL_MS) {
    return 'none';
  }
  const score = graduationScoreOf(word);
  if (score >= SCORE_MAX) {
    // 升级必须由当天的真实作答产生：完成一轮后分数保留满格，
    // 只按分数判定的话，没被抽进池的词每过一个冷却窗口就会凭空再升一级（无需作答直至退役）
    if (graduatedPracticeCountToday(word, localDayKeyOf(now)) === 0) {
      return 'none';
    }
    const next = level + 1;
    word.graduateCount = next;
    // 统计口径：抽查次数 = graduateCount - 2
    word.checkCount = Math.max(0, next - FIRST_GRADUATE_LEVEL);
    // 完成一次 0 → 100 的抽查循环，从此刻开始冷却；分数留着，下次进池才清零
    word.lastCheckAt = now;
    return 'regraduated';
  }
  if (score <= SCORE_MIN) {
    word.graduationScore = 0;
    if (level <= 1) {
      downgradeToNewWord(state, userId, wordKey, now, false);
      return 'downgraded';
    }
    const next = level - 1;
    word.graduateCount = next;
    word.checkCount = Math.max(0, next - FIRST_GRADUATE_LEVEL);
  }
  return 'none';
}

export type SettleLevelResult = 'none' | 'regraduated' | 'downgraded';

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
  // 断档太久或学太久的词先回炉，再判毕业
  const downgraded: string[] = degradeStaleWords(state, userId, day, now);
  const graduated: string[] = [];
  for (const key of touched) {
    if (syncGraduation(state, userId, key, disabledTypes, now)) {
      graduated.push(key);
    }
  }
  // 毕业词的分数在每次作答时累加，结算时统一判定重新毕业 / 降级
  const regraduated: string[] = [];
  for (const word of state.graduatedWords) {
    if (word.userId !== userId || word.graduated !== 1) {
      continue;
    }
    // 本次刚毕业的词由 syncGraduation 处理，不再重复结算
    if (graduated.includes(word.wordKey)) {
      continue;
    }
    const result = settleGraduatedWord(state, userId, word.wordKey, now);
    if (result === 'downgraded') {
      downgraded.push(word.wordKey);
    } else if (result === 'regraduated') {
      regraduated.push(word.wordKey);
    }
  }
  return { settled: settled.rows, graduated: graduated, downgraded: downgraded, regraduated: regraduated };
}

// 当天完成的抽查数：以重新毕业时写入的 last_check_at 是否落在当天为准
export function checksToday(state: AppState, userId: string, dayStart: number, dayEnd: number): number {
  let count = 0;
  for (const word of state.graduatedWords) {
    if (word.userId !== userId) {
      continue;
    }
    if (word.graduated !== 1) {
      continue;
    }
    // 首轮毕业也把 lastCheckAt 记成毕业时刻：那是「今天毕业」，不是「今天抽查过一次」
    if (isFreshGraduate(word)) {
      continue;
    }
    if (word.lastCheckAt >= dayStart && word.lastCheckAt < dayEnd) {
      count += 1;
    }
  }
  return count;
}
