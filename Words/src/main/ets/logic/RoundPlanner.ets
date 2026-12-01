import { AppState, GraduatedWord, ItemState, PhonemeState, TypeScore } from '../model/Models';
import { dailySettings, dayEndOf, dayKeyOf, dayStartOf } from './Scheduler';
import { graduatedOf, itemStateOf, requiredTypes, typeScoresOf } from './Score';
import { nearingGraduation, nearingThresholdOf } from './TodayPool';
import {
  SPOT_PER_ROUND,
  checksToday,
  dailySpotQuota,
  sortSpotCandidates,
  spotBacklog,
  spotCandidates
} from './Graduation';

// 抽卡（轮次组卡）的唯一实现。入口是 buildRoundPlan，内部按固定顺序组卡。
// 这里只读 state、不写 state：show_count / last_at 由调用方在计数确认后写。

// 可用学习池总量：每轮词数的 10 倍
export function learningPoolSize(wordsPerSession: number): number {
  return Math.max(1, Math.floor(wordsPerSession)) * 10;
}

// 词语可用上限：总池的 10% 预留给音标；用户音标额度更少时，剩余名额由单词补足
export function wordPoolCap(wordsPerSession: number, phonemesPerDay: number,
  phonemeEnabled: boolean): number {
  const total = learningPoolSize(wordsPerSession);
  const reserved = Math.floor(total / 10);
  const phonemePart = phonemeEnabled
    ? Math.min(reserved, Math.max(0, Math.floor(phonemesPerDay)))
    : 0;
  return total - phonemePart;
}

// 学习列表下限：可用单词上限的 50%，低于它就算列表偏薄
export function minWordPoolSize(wordsPerSession: number, phonemesPerDay: number,
  phonemeEnabled: boolean): number {
  return Math.floor(wordPoolCap(wordsPerSession, phonemesPerDay, phonemeEnabled) / 2);
}

// 列表偏薄时放宽单轮抽查名额：最多占本轮一半卡位，保证仍有未毕业词可练
export function roundSpotLimit(poolSize: number, minPoolSize: number, wordSlots: number): number {
  if (poolSize >= minPoolSize) {
    return SPOT_PER_ROUND;
  }
  return Math.max(SPOT_PER_ROUND, Math.floor(wordSlots / 2));
}

// 一轮的输入：调用方负责日期边界、用户设置与候选新词
export interface RoundContext {
  state: AppState;
  userId: string;
  day: string;
  dayStart: number;
  dayEnd: number;
  // 当天第几个普通轮，从 1 开始
  roundIndex: number;
  wordsPerSession: number;
  maxSessionsPerDay: number;
  newWordsPerDay: number;
  phonemesPerDay: number;
  phonemeEnabled: boolean;
  disabledTypes: string[];
  // 抽查比例（百分比）：决定每天抽查额度，单轮仍封顶 2 个
  spotRatio: number;
  // 尚未学过的词，按课程顺序
  newCandidates: string[];
  // 当天选中的音标集合；空数组表示今天还没定下集合（不再临时从 48 池随机）
  dailyPhonemes: string[];
  now: number;
  random?: () => number;
}

export interface RoundPlan {
  words: string[];
  // 补考词，题型固定为 GraduatedWord.lastCheckType
  recheckWords: string[];
  newWords: string[];
  phonemes: string[];
  phonemeQuota: number;
  wordSlots: number;
}

// Fisher–Yates 洗牌；random 由调用方注入，便于测试
function shuffled<T>(list: T[], random?: () => number): T[] {
  const result = list.slice();
  for (let i = result.length - 1; i > 0; i--) {
    const r = random ? random() : Math.random();
    const j = Math.floor(r * (i + 1));
    const tmp = result[i];
    result[i] = result[j];
    result[j] = tmp;
  }
  return result;
}

// 当天集合里已经展示过的音标；统计范围限定在集合内，避免从音标 tab 单独练的音标挤占名额
export function shownInDailySet(state: AppState, userId: string, dayStart: number, dayEnd: number,
  dailyPhonemes: string[]): Set<string> {
  const shown: Set<string> = new Set<string>();
  for (const symbol of dailyPhonemes) {
    const item = state.phonemeStates.find(
      (row: PhonemeState) => row.userId === userId && row.symbol === symbol
    );
    if (item && item.lastAt >= dayStart && item.lastAt < dayEnd) {
      shown.add(symbol);
    }
  }
  return shown;
}

// 音标额度按剩余轮次均摊，单轮不超过 2
export function roundPhonemeQuota(
  roundIndex: number,
  maxSessionsPerDay: number,
  phonemesPerDay: number,
  shownToday: number,
  phonemeEnabled: boolean
): number {
  if (!phonemeEnabled || phonemesPerDay <= 0) {
    return 0;
  }
  const remaining = Math.max(0, phonemesPerDay - shownToday);
  if (remaining === 0) {
    return 0;
  }
  const roundsLeft = Math.max(1, maxSessionsPerDay - (roundIndex - 1));
  return Math.min(2, remaining, Math.ceil(remaining / roundsLeft));
}

// 词进入普通轮：show_count += 1，并刷新 last_at；一轮内学习与练习只记一次
export function markWordShown(
  state: AppState,
  userId: string,
  wordKey: string,
  day: string,
  now: number
): void {
  let item = itemStateOf(state, userId, wordKey);
  if (!item) {
    item = {
      userId: userId,
      wordKey: wordKey,
      passDays: 0,
      lastPassDay: '',
      showCount: 0,
      lastAt: 0,
      createdDay: day,
      errorCount: 0,
      correctStreak: 0,
      correctCount: 0,
      wrongStreak: 0
    };
    state.itemStates.push(item);
  }
  item.showCount += 1;
  item.lastAt = now;
}

// 答错不加 show_count，只刷新 last_at，靠难度与分数往前排
export function markWordMissed(state: AppState, userId: string, wordKey: string, now: number): void {
  const item = itemStateOf(state, userId, wordKey);
  if (item) {
    item.lastAt = now;
  }
}

function pushUnique(words: string[], key: string, limit: number): boolean {
  if (words.length >= limit || words.includes(key)) {
    return false;
  }
  words.push(key);
  return true;
}

// 未毕业词的难度画像：还差几个题型通过、未通过题型里的最低分
interface PendingProfile {
  pending: number;
  minScore: number;
}

const NO_PENDING_SCORE: number = Number.MAX_SAFE_INTEGER;

function pendingProfile(scores: TypeScore[], disabled: string[]): PendingProfile {
  const required = requiredTypes(scores, disabled);
  let pending = 0;
  let minScore = NO_PENDING_SCORE;
  for (const type of required) {
    const score = scores.find((item: TypeScore) => item.type === type);
    // 缺行按「未通过」处理，与 allRequiredPassed 同口径，分数按 0 算
    if (!score || score.passDay === '') {
      pending += 1;
      const value = score ? score.score : 0;
      if (value < minScore) {
        minScore = value;
      }
    }
  }
  return { pending: pending, minScore: minScore };
}

// ADR 0005 §2：未通过题型数降序 → 最低分升序 → show_count 升序 → last_at 升序。
// 不再用随机：只按展现次数排会让遗忘词被反复推迟，完全随机则难度信号全丢。
function orderUnfinished(state: AppState, ctx: RoundContext, items: ItemState[]): ItemState[] {
  const scoresByKey = new Map<string, TypeScore[]>();
  for (const score of state.typeScores) {
    if (score.userId !== ctx.userId) {
      continue;
    }
    const bucket = scoresByKey.get(score.wordKey);
    if (bucket === undefined) {
      scoresByKey.set(score.wordKey, [score]);
    } else {
      bucket.push(score);
    }
  }
  const profiles = new Map<string, PendingProfile>();
  for (const item of items) {
    const scores = scoresByKey.get(item.wordKey);
    profiles.set(item.wordKey, pendingProfile(scores === undefined ? [] : scores, ctx.disabledTypes));
  }
  return items.slice().sort((a: ItemState, b: ItemState) => {
    const pa = profiles.get(a.wordKey);
    const pb = profiles.get(b.wordKey);
    const na = pa === undefined ? 0 : pa.pending;
    const nb = pb === undefined ? 0 : pb.pending;
    if (na !== nb) {
      return nb - na;
    }
    const ma = pa === undefined ? NO_PENDING_SCORE : pa.minScore;
    const mb = pb === undefined ? NO_PENDING_SCORE : pb.minScore;
    if (ma !== mb) {
      return ma - mb;
    }
    if (a.showCount !== b.showCount) {
      return a.showCount - b.showCount;
    }
    if (a.lastAt !== b.lastAt) {
      return a.lastAt - b.lastAt;
    }
    return a.wordKey.localeCompare(b.wordKey);
  });
}

// 一轮构成：补考 → 当天新词复现 → 待满日保底 → 抽查 → 未毕业词（难度优先）→ 新词 → 已毕业补位
export function buildRound(ctx: RoundContext): RoundPlan {
  const state = ctx.state;
  // 音标只从当天集合里取：已展示的排除，额度按剩余轮次均摊且不超过可用量
  const shownSet = shownInDailySet(state, ctx.userId, ctx.dayStart, ctx.dayEnd, ctx.dailyPhonemes);
  const available: string[] = [];
  for (const symbol of ctx.dailyPhonemes) {
    if (!shownSet.has(symbol)) {
      available.push(symbol);
    }
  }
  const quotaByRounds = roundPhonemeQuota(
    ctx.roundIndex,
    ctx.maxSessionsPerDay,
    ctx.phonemesPerDay,
    shownSet.size,
    ctx.phonemeEnabled
  );
  const phonemeQuota = Math.min(quotaByRounds, available.length);
  const wordSlots = Math.max(0, ctx.wordsPerSession - phonemeQuota);
  const words: string[] = [];
  const recheckWords: string[] = [];
  const newWords: string[] = [];

  const items: ItemState[] = [];
  for (const item of state.itemStates) {
    if (item.userId === ctx.userId) {
      items.push(item);
    }
  }

  // 1. 补考：每轮优先，题型沿用冻结的 last_check_type
  const rechecks: GraduatedWord[] = [];
  for (const word of state.graduatedWords) {
    if (word.userId === ctx.userId && word.pendingRecheck === 1) {
      rechecks.push(word);
    }
  }
  rechecks.sort((a: GraduatedWord, b: GraduatedWord) => {
    if (a.lastCheckAt !== b.lastCheckAt) {
      return a.lastCheckAt - b.lastCheckAt;
    }
    return a.wordKey.localeCompare(b.wordKey);
  });
  for (const word of rechecks) {
    if (words.length >= wordSlots) {
      break;
    }
    if (pushUnique(words, word.wordKey, wordSlots)) {
      recheckWords.push(word.wordKey);
    }
  }

  // 2. 当天新词在后续轮次强制复现一次（ADR 0005 §1），不占新词定额
  if (ctx.roundIndex > 1) {
    for (const item of items) {
      if (words.length >= wordSlots) {
        break;
      }
      if (item.createdDay !== ctx.day) {
        continue;
      }
      pushUnique(words, item.wordKey, wordSlots);
    }
  }

  // 3. 待满日保底（ADR 0006 §4）：按毕业进度过滤（> 90%），不再用「题型全通过」
  // 进度含学习天数与成功轮次优势，因此断档后会自动退出待满日
  const pendingGraduation: ItemState[] = [];
  for (const item of items) {
    if (words.includes(item.wordKey)) {
      continue;
    }
    // 今天已经出现过就不再占位，避免每轮都被同一个词吃掉卡位
    if (item.lastAt >= ctx.dayStart && item.lastAt < ctx.dayEnd) {
      continue;
    }
    if (nearingGraduation(item, typeScoresOf(state, ctx.userId, item.wordKey), ctx.disabledTypes,
      nearingThresholdOf(state))) {
      pendingGraduation.push(item);
    }
  }
  pendingGraduation.sort((a: ItemState, b: ItemState) => a.lastAt - b.lastAt);
  for (const item of pendingGraduation) {
    if (words.length >= wordSlots) {
      break;
    }
    pushUnique(words, item.wordKey, wordSlots);
  }

  // 学习列表偏薄时放宽抽查：提高已毕业词的抽查覆盖率
  const wordCap = wordPoolCap(ctx.wordsPerSession, ctx.phonemesPerDay, ctx.phonemeEnabled);
  const minCap = minWordPoolSize(ctx.wordsPerSession, ctx.phonemesPerDay, ctx.phonemeEnabled);
  const thinPool = items.length < minCap;
  const spotLimit = roundSpotLimit(items.length, minCap, wordSlots);

  // 4. 抽查：正常每轮最多 2 个且受当天剩余额度约束；列表偏薄时改用本轮名额上限
  let spotRemaining = thinPool
    ? spotLimit
    : Math.max(
      0,
      dailySpotQuota(ctx.wordsPerSession, ctx.maxSessionsPerDay, ctx.spotRatio) -
        checksToday(state, ctx.userId, ctx.dayStart, ctx.dayEnd) -
        spotBacklog(state, ctx.userId)
    );
  let spotCount = 0;
  const candidates = sortSpotCandidates(spotCandidates(state, ctx.userId, ctx.now));
  for (const word of candidates) {
    if (words.length >= wordSlots || spotCount >= spotLimit || spotRemaining <= 0) {
      break;
    }
    if (pushUnique(words, word.wordKey, wordSlots)) {
      spotCount += 1;
      spotRemaining -= 1;
    }
  }

  // 5. 建立当天可用词列表：总量 = 每轮词数 × 10，音标占 10%，其余给单词
  let newAllowance = Math.max(0, wordCap - items.length);
  // 第一轮先按“每天新词”引入一批进入本轮
  if (ctx.roundIndex === 1) {
    let preferred = Math.max(0, Math.floor(ctx.newWordsPerDay));
    for (const key of ctx.newCandidates) {
      if (words.length >= wordSlots || preferred <= 0 || newAllowance <= 0) {
        break;
      }
      if (words.includes(key)) {
        continue;
      }
      if (itemStateOf(state, ctx.userId, key) || graduatedOf(state, ctx.userId, key)) {
        continue;
      }
      if (pushUnique(words, key, wordSlots)) {
        newWords.push(key);
        preferred -= 1;
        newAllowance -= 1;
      }
    }
  }

  // 6. 未毕业词按难度优先补位（ADR 0005 §2 的四键排序）
  const rest: ItemState[] = [];
  for (const item of items) {
    if (!words.includes(item.wordKey)) {
      rest.push(item);
    }
  }
  for (const item of orderUnfinished(state, ctx, rest)) {
    if (words.length >= wordSlots) {
      break;
    }
    pushUnique(words, item.wordKey, wordSlots);
  }

  // 7. 仍不足时增加新词进入本轮（后面轮次同样适用）
  for (const key of ctx.newCandidates) {
    if (words.length >= wordSlots || newAllowance <= 0) {
      break;
    }
    if (words.includes(key)) {
      continue;
    }
    if (itemStateOf(state, ctx.userId, key) || graduatedOf(state, ctx.userId, key)) {
      continue;
    }
    if (pushUnique(words, key, wordSlots)) {
      newWords.push(key);
      newAllowance -= 1;
    }
  }

  // 8. 补足当天可用词列表：第一轮建到上限；之后有词毕业腾出名额时补新词
  for (const key of ctx.newCandidates) {
    if (newAllowance <= 0) {
      break;
    }
    if (words.includes(key) || newWords.includes(key)) {
      continue;
    }
    if (itemStateOf(state, ctx.userId, key) || graduatedOf(state, ctx.userId, key)) {
      continue;
    }
    newWords.push(key);
    newAllowance -= 1;
  }

  // 9. 已毕业词随机补位，保证每轮卡位数
  if (words.length < wordSlots) {
    const graduated: GraduatedWord[] = [];
    for (const word of state.graduatedWords) {
      if (word.userId === ctx.userId && word.graduated === 1 && !words.includes(word.wordKey)) {
        graduated.push(word);
      }
    }
    for (const word of shuffled(graduated, ctx.random)) {
      if (words.length >= wordSlots) {
        break;
      }
      pushUnique(words, word.wordKey, wordSlots);
    }
  }

  // 10. 仍然不足（词库总量少于卡位）时允许同轮重复，确保每轮都有固定数量的内容
  if (words.length < wordSlots) {
    const pool: string[] = [];
    for (const item of shuffled(items, ctx.random)) {
      pool.push(item.wordKey);
    }
    for (const word of shuffled(state.graduatedWords, ctx.random)) {
      if (word.userId === ctx.userId && word.graduated === 1) {
        pool.push(word.wordKey);
      }
    }
    for (const key of ctx.newCandidates) {
      pool.push(key);
    }
    if (pool.length === 0) {
      for (const key of words) {
        pool.push(key);
      }
    }
    let index = 0;
    while (words.length < wordSlots && pool.length > 0) {
      words.push(pool[index % pool.length]);
      index += 1;
    }
  }

  const phonemes = available.slice(0, phonemeQuota);
  return {
    words: words,
    recheckWords: recheckWords,
    newWords: newWords,
    phonemes: phonemes,
    phonemeQuota: phonemeQuota,
    wordSlots: wordSlots
  };
}

// 抽卡唯一入口：把用户设置与日期边界打包成 RoundContext 后交给 buildRound
export function buildRoundPlan(
  state: AppState,
  userId: string,
  now: number,
  roundIndex: number,
  newCandidates: string[],
  disabledTypes: string[] = [],
  dailyPhonemes: string[] = [],
  random?: () => number
): RoundPlan {
  const cfg = dailySettings(state, userId);
  const ctx: RoundContext = {
    state: state,
    userId: userId,
    day: dayKeyOf(now),
    dayStart: dayStartOf(now),
    dayEnd: dayEndOf(now),
    roundIndex: roundIndex,
    wordsPerSession: cfg.wordsPerSession,
    maxSessionsPerDay: cfg.maxSessionsPerDay,
    newWordsPerDay: cfg.newWordsPerDay,
    phonemesPerDay: cfg.phonemesPerDay,
    phonemeEnabled: cfg.phonemeEnabled,
    spotRatio: cfg.spotRatio,
    disabledTypes: disabledTypes,
    newCandidates: newCandidates,
    dailyPhonemes: dailyPhonemes,
    now: now,
    random: random
  };
  return buildRound(ctx);
}
