import { AppState, GraduatedWord, ItemState, PhonemeState, TypeScore } from '../model/Models';
import { dailySettings, dayEndOf, dayKeyOf, dayStartOf } from './Scheduler';
import { graduatedOf, itemStateOf, requiredTypes } from './Score';
import { nearingGraduation, nearingThresholdOf } from './TodayPool';
import { graduateDaysOf } from './Graduation';
import { frozenKeys } from './SpecMark';
import {
  SPOT_PER_ROUND,
  checksToday,
  dailySpotQuota,
  sortSpotCandidates,
  spotBacklog,
  spotCandidates
} from './Graduation';

// 每轮最多提前复现多少个「今天出过错」的词
const MISSED_FIRST_PER_ROUND: number = 2;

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
  // 今天已经引入过的新词数：决定本轮还能补多少，不按轮次硬编码
  newIntroducedToday: number;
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

// 0–max 的整数（含两端）；random 由调用方注入，便于测试
function randomIntInclusive(max: number, random?: () => number): number {
  if (max <= 0) {
    return 0;
  }
  const r = random ? random() : Math.random();
  const value = Math.floor(r * (max + 1));
  return value > max ? max : value;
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

// 今天所有「启用且非 N/A」的题型都答对了吗：答对即该题型 lastPassDay 是今天
export function allTypesPassedToday(scores: TypeScore[], disabled: string[], day: string): boolean {
  const required = requiredTypes(scores, disabled);
  if (required.length === 0) {
    return false;
  }
  for (const type of required) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || score.lastPassDay !== day) {
      return false;
    }
  }
  return true;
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
// scoresByKey 由调用方建一次传入：每次重扫全部 typeScores 会让池子大时退化成 O(词数 × 题型数)
function orderUnfinished(ctx: RoundContext, items: ItemState[],
  scoresByKey: Map<string, TypeScore[]>): ItemState[] {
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

// 一轮构成：补考 → 新词（仅第一轮）→ 今天没复习过的词 → 今天复习过的词 → 抽查 → 已毕业补位
// 音标：当天 N 个里随机取，一轮内不重复、跨轮可重复；前三轮至少 1
export function buildRound(ctx: RoundContext): RoundPlan {
  const state = ctx.state;
  const totalPhonemes = ctx.dailyPhonemes.length;
  let phonemeQuota = 0;
  if (ctx.phonemeEnabled && totalPhonemes > 0) {
    phonemeQuota = randomIntInclusive(totalPhonemes, ctx.random);
    // 前三轮保底一个，否则新学音标可能整天轮不到
    if (ctx.roundIndex <= 3 && phonemeQuota < 1) {
      phonemeQuota = 1;
    }
    phonemeQuota = Math.min(phonemeQuota, ctx.wordsPerSession);
  }
  const phonemes = shuffled(ctx.dailyPhonemes.slice(), ctx.random)
    .slice(0, Math.min(phonemeQuota, totalPhonemes));
  const wordSlots = Math.max(0, ctx.wordsPerSession - phonemes.length);
  const words: string[] = [];
  const recheckWords: string[] = [];
  const newWords: string[] = [];

  const items: ItemState[] = [];
  // 冻结的词退出抽卡：数据不可信，不能拿来出题
  const frozen = frozenKeys(state);
  for (const item of state.itemStates) {
    if (item.userId === ctx.userId && !frozen.has(item.wordKey)) {
      items.push(item);
    }
  }
  // 题型按词分组：判断「今天全对」与排序复用，避免逐词重扫全表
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

  // 1. 补考：每轮优先，题型沿用冻结的 last_check_type
  const rechecks: GraduatedWord[] = [];
  for (const word of state.graduatedWords) {
    if (word.userId === ctx.userId && word.pendingRecheck === 1 && !frozen.has(word.wordKey)) {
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

  // 2. 当天新词定额没用完就补：不能按「第 1 轮」硬编码，
  // 否则当天第一次是复习轮时它占掉 roundIndex = 1，新词一整天都进不来
  const wordCap = wordPoolCap(ctx.wordsPerSession, ctx.phonemesPerDay, ctx.phonemeEnabled);
  let newAllowance = Math.max(0, wordCap - items.length);
  const remainingNew = Math.max(0, Math.floor(ctx.newWordsPerDay) - ctx.newIntroducedToday);
  if (remainingNew > 0) {
    let preferred = remainingNew;
    for (const key of ctx.newCandidates) {
      if (preferred <= 0 || newAllowance <= 0) {
        break;
      }
      if (frozen.has(key)) {
        continue;
      }
      if (itemStateOf(state, ctx.userId, key) || graduatedOf(state, ctx.userId, key)) {
        continue;
      }
      newWords.push(key);
      preferred -= 1;
      newAllowance -= 1;
    }
    for (const key of newWords) {
      if (words.length >= wordSlots) {
        break;
      }
      pushUnique(words, key, wordSlots);
    }
  }

  // 3. 复习词：待满日词优先，其次今天没出现过的，最后今天已出现过的
  // 先给抽查预留卡位，否则复习词总能填满，抽查永远轮不到
  const minCap = minWordPoolSize(ctx.wordsPerSession, ctx.phonemesPerDay, ctx.phonemeEnabled);
  const thinPool = items.length < minCap;
  const spotLimit = roundSpotLimit(items.length, minCap, wordSlots);
  // 候选先算：没有候选时预留卡位要还给复习词，否则复习词被挤到补位段之后
  const candidates = sortSpotCandidates(spotCandidates(state, ctx.userId, ctx.now))
    .filter((candidate: GraduatedWord) => !frozen.has(candidate.wordKey));
  // 薄池放宽单轮名额，但仍然受当天总额约束：否则一天可能抽它几十次
  const dailyQuota = dailySpotQuota(ctx.wordsPerSession, ctx.maxSessionsPerDay, ctx.spotRatio);
  const quota = thinPool ? Math.max(dailyQuota, spotLimit * ctx.maxSessionsPerDay) : dailyQuota;
  let spotRemaining = Math.max(
    0,
    quota - checksToday(state, ctx.userId, ctx.dayStart, ctx.dayEnd) - spotBacklog(state, ctx.userId)
  );
  const spotReserve = Math.min(spotLimit, spotRemaining, candidates.length, wordSlots);
  const reviewSlots = Math.max(0, wordSlots - spotReserve);
  const untouched: ItemState[] = [];
  const touchedToday: ItemState[] = [];
  const allCorrectToday: ItemState[] = [];
  for (const item of items) {
    if (words.includes(item.wordKey)) {
      continue;
    }
    // 今天所有题型都答对的词不再进复习层，只在卡位不足时回来补位
    const wordScores = scoresByKey.get(item.wordKey);
    if (allTypesPassedToday(wordScores === undefined ? [] : wordScores, ctx.disabledTypes, ctx.day)) {
      allCorrectToday.push(item);
      continue;
    }
    if (item.lastAt >= ctx.dayStart && item.lastAt < ctx.dayEnd) {
      touchedToday.push(item);
    } else {
      untouched.push(item);
    }
  }
  // 待满日词必须每天出场才能推进天数，因此在「今天没出现过」层里再提到最前
  const pendingGraduation: ItemState[] = [];
  const restUntouched: ItemState[] = [];
  const nearingThreshold = nearingThresholdOf(state);
  const requiredDays = graduateDaysOf(state.settings);
  for (const item of untouched) {
    const wordScores = scoresByKey.get(item.wordKey);
    if (nearingGraduation(item, wordScores === undefined ? [] : wordScores, ctx.disabledTypes,
      nearingThreshold, requiredDays)) {
      pendingGraduation.push(item);
    } else {
      restUntouched.push(item);
    }
  }
  pendingGraduation.sort((a: ItemState, b: ItemState) => a.lastAt - b.lastAt);
  for (const item of pendingGraduation) {
    if (words.length >= reviewSlots) {
      break;
    }
    pushUnique(words, item.wordKey, reviewSlots);
  }
  // 今天出过错的词先提一轮：它们已经露过面，否则会被「今天没出现过」整层压到队尾。
  // 每轮最多 2 个，池子薄时不能把还没露面的词全挤掉。
  const missedPool: ItemState[] = [];
  for (const item of untouched) {
    if (item.errorCount > 0) {
      missedPool.push(item);
    }
  }
  for (const item of touchedToday) {
    if (item.errorCount > 0) {
      missedPool.push(item);
    }
  }
  // missedPool 为空时不要调 orderUnfinished：它每次都要重新扫 typeScores
  if (missedPool.length > 0) {
    const missedFirst = orderUnfinished(ctx, missedPool, scoresByKey).slice(0, MISSED_FIRST_PER_ROUND);
    for (const item of missedFirst) {
      if (words.length >= reviewSlots) {
        break;
      }
      pushUnique(words, item.wordKey, reviewSlots);
    }
  }
  for (const item of orderUnfinished(ctx, restUntouched, scoresByKey)) {
    if (words.length >= reviewSlots) {
      break;
    }
    pushUnique(words, item.wordKey, reviewSlots);
  }
  for (const item of orderUnfinished(ctx, touchedToday, scoresByKey)) {
    if (words.length >= reviewSlots) {
      break;
    }
    pushUnique(words, item.wordKey, reviewSlots);
  }

  // 4. 抽查：单轮最多 2 个，且受当天额度约束
  let spotCount = 0;
  for (const word of candidates) {
    if (words.length >= wordSlots || spotCount >= spotLimit || spotRemaining <= 0) {
      break;
    }
    if (pushUnique(words, word.wordKey, wordSlots)) {
      spotCount += 1;
      spotRemaining -= 1;
    }
  }

  // 5. 今天全对但还没毕业的词：只在卡位不足时回来补
  if (words.length < wordSlots) {
    for (const item of shuffled(allCorrectToday, ctx.random)) {
      if (words.length >= wordSlots) {
        break;
      }
      pushUnique(words, item.wordKey, wordSlots);
    }
  }

  // 6. 已毕业词随机补位，保证每轮卡位数。
  // 仍符合抽查条件的词不参与补位：它们该由抽查段按额度抽，
  // 混进补位会变成事实上的抽查，绕过 7 天闸门与当日额度。
  if (words.length < wordSlots) {
    const spotKeys: string[] = [];
    for (const candidate of candidates) {
      spotKeys.push(candidate.wordKey);
    }
    const graduated: GraduatedWord[] = [];
    for (const word of state.graduatedWords) {
      if (word.userId === ctx.userId && word.graduated === 1 && !words.includes(word.wordKey) &&
        !spotKeys.includes(word.wordKey) && !frozen.has(word.wordKey)) {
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

  // 7. 仍然不足（词库总量少于卡位）时允许同轮重复，确保每轮都有固定数量的内容。
  // 先重复本轮还没出现的词，提高单轮覆盖面
  if (words.length < wordSlots) {
    const pool: string[] = [];
    for (const item of shuffled(items, ctx.random)) {
      if (!words.includes(item.wordKey)) {
        pool.push(item.wordKey);
      }
    }
    for (const word of shuffled(state.graduatedWords, ctx.random)) {
      if (word.userId === ctx.userId && word.graduated === 1 && !words.includes(word.wordKey) &&
        !frozen.has(word.wordKey)) {
        pool.push(word.wordKey);
      }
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
  random?: () => number,
  newIntroducedToday: number = 0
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
    newIntroducedToday: newIntroducedToday,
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
