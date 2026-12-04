import { AppState, GraduatedWord, ItemState, PhonemeState, Settings, TypeScore } from '../model/Models';
import { dailySettings, dayEndOf, dayKeyOf, dayStartOf, findEntry, getDayState, newWordCandidates } from './Scheduler';
import { DAILY_PRACTICE_LIMIT, ROUNDS_PER_WORD_PER_DAY, dayRoundsOf, graduatedOf, itemStateOf,
  materializeWord, practiceCountToday, requiredTypes } from './Score';
import { awaitingDaysOf, phonemeCoveredToday, wordCoveredToday, wordProgressOf } from './TodayPool';
import { graduateDaysOf } from './Graduation';
import { phonemeStateOf, ensurePhonemeState } from './PhonemePlan';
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

// 池容量倍率：每轮词数 × 倍率，默认 10，可调 3–12
export const POOL_MULTIPLIER_MIN: number = 3;
export const POOL_MULTIPLIER_MAX: number = 12;
export const POOL_MULTIPLIER_DEFAULT: number = 10;

export function poolMultiplierOf(settings: Settings): number {
  const value = settings.poolMultiplier;
  if (value === undefined) {
    return POOL_MULTIPLIER_DEFAULT;
  }
  return Math.min(POOL_MULTIPLIER_MAX, Math.max(POOL_MULTIPLIER_MIN, Math.floor(value)));
}

// 可用学习池总量：每轮词数 × 倍率
export function learningPoolSize(wordsPerSession: number,
  multiplier: number = POOL_MULTIPLIER_DEFAULT): number {
  return Math.max(1, Math.floor(wordsPerSession)) * Math.max(1, Math.floor(multiplier));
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
  // 当天固定学习池：由 ensureDailyPool 生成，轮次只从这个池里取
  poolWords: string[];
  poolPhonemes: string[];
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

// 当天固定学习池
export interface DailyPool {
  words: string[];
  phonemes: string[];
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

// 轮次的行保障：缺 item_state / type_score / phoneme_state 就补齐，毕业词不建。
// 恢复快照的轮次不经过 startRound，这里是唯一保证行存在的入口；行缺了练次、
// 题型进度、错题统计全都没处可记，卡片上的「Today ×N」也恒为 0。
export function ensureRoundRows(state: AppState, userId: string, words: string[], phonemes: string[],
  day: string): void {
  for (const key of words) {
    const word = graduatedOf(state, userId, key);
    if (word !== undefined && word.graduated === 1) {
      continue;
    }
    // 词条已删除（导入覆盖、记录页历史）：不凭空造行
    if (findEntry(state, key) === undefined) {
      continue;
    }
    materializeWord(state, userId, key, day);
  }
  for (const symbol of phonemes) {
    ensurePhonemeState(state, userId, symbol);
  }
}

// 开卡时的行写入：先保行，再记一次出场。
// 重开同一轮（claim 返回 false）只跳过 show_count 自增，建行照做。
export function markRoundWords(state: AppState, userId: string, words: string[], newWords: string[],
  day: string, now: number, countShown: boolean): void {
  const keys: string[] = [];
  for (const key of newWords) {
    if (!keys.includes(key)) {
      keys.push(key);
    }
  }
  for (const key of words) {
    if (!keys.includes(key)) {
      keys.push(key);
    }
  }
  ensureRoundRows(state, userId, keys, [], day);
  if (!countShown) {
    return;
  }
  for (const key of keys) {
    const word = graduatedOf(state, userId, key);
    if (word !== undefined && word.graduated === 1) {
      continue;
    }
    markWordShown(state, userId, key, day, now);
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
// scoresByKey 由调用方建一次传入：每次重扫全部 typeScores 会让池子大时退化成 O(词数 × 题型数)
function orderUnfinished(ctx: RoundContext, items: ItemState[],
  scoresByKey: Map<string, TypeScore[]>): ItemState[] {
  return orderItems(items, scoresByKey, ctx.disabledTypes);
}

// 与 orderUnfinished 同一口径，但不依赖 RoundContext（建池子时要用）
function orderItems(items: ItemState[], scoresByKey: Map<string, TypeScore[]>,
  disabledTypes: string[]): ItemState[] {
  const profiles = new Map<string, PendingProfile>();
  for (const item of items) {
    const scores = scoresByKey.get(item.wordKey);
    profiles.set(item.wordKey, pendingProfile(scores === undefined ? [] : scores, disabledTypes));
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

// 同一个音标一天最多排进几轮普通轮
const PHONEME_ROUNDS_PER_DAY: number = 2;

function phonemeRoundsToday(state: AppState, userId: string, symbol: string, day: string): number {
  const current = phonemeStateOf(state, userId, symbol);
  if (current === undefined || current.dayRoundDay !== day) {
    return 0;
  }
  return current.dayRoundCount === undefined ? 0 : current.dayRoundCount;
}

// 池内每一项今天都至少练过一次？用来决定后续轮是不是该「全随机」
function poolCovered(state: AppState, ctx: RoundContext): boolean {
  const total = ctx.poolWords.length + ctx.poolPhonemes.length;
  if (total === 0) {
    return false;
  }
  for (const key of ctx.poolWords) {
    if (!wordCoveredToday(state, ctx.userId, key, ctx.day)) {
      return false;
    }
  }
  for (const symbol of ctx.poolPhonemes) {
    if (!phonemeCoveredToday(state, ctx.userId, symbol, ctx.day)) {
      return false;
    }
  }
  return true;
}

// 当天固定学习池：进入当天时生成一次，之后不再变化。
// 容量 = 每轮词数 × 10（默认 120），词与音标合起来算。
// 顺序：今日新词名额 → 补考 → 今日到期抽查 → 未毕业旧词按难度补齐 → 仍不满就多引新词。
// 池子只装「能被练到」的项：未到期、也不是补考的毕业词不当池子成员，只在卡位不足时补位。
export function ensureDailyPool(state: AppState, userId: string, day: string, now: number,
  disabledTypes: string[] = [], newCandidatesOverride?: string[]): DailyPool {
  const dayState = getDayState(state, userId, day);
  if (dayState.poolReady === 1) {
    return {
      words: dayState.poolWords === undefined ? [] : dayState.poolWords,
      phonemes: dayState.poolPhonemes === undefined ? [] : dayState.poolPhonemes
    };
  }
  const cfg = dailySettings(state, userId);
  const phonemes = cfg.phonemeEnabled
    ? dayState.phonemes.slice(0, Math.max(0, Math.floor(cfg.phonemesPerDay)))
    : [];
  const target = Math.max(0, learningPoolSize(cfg.wordsPerSession, poolMultiplierOf(state.settings)) - phonemes.length);
  const frozen = frozenKeys(state);
  const picked: string[] = [];
  const seen: Set<string> = new Set<string>();
  const add = (key: string): void => {
    if (picked.length >= target || key.length === 0 || seen.has(key) || frozen.has(key)) {
      return;
    }
    seen.add(key);
    picked.push(key);
  };
  const isFresh = (key: string): boolean =>
    itemStateOf(state, userId, key) === undefined && graduatedOf(state, userId, key) === undefined;
  // 新词候选与入口无关：复习轮进当天也要把今天的新词装进池子
  const newCandidates = newCandidatesOverride === undefined
    ? newWordCandidates(state, userId) : newCandidatesOverride;

  // 1. 今日新词名额：保证第一轮有新词
  let quota = Math.max(0, Math.floor(cfg.newWordsPerDay));
  for (const key of newCandidates) {
    if (quota <= 0 || picked.length >= target) {
      break;
    }
    if (!isFresh(key)) {
      continue;
    }
    const before = picked.length;
    add(key);
    if (picked.length > before) {
      quota -= 1;
    }
  }
  // 2. 补考（抽查失败挂起的词）
  for (const word of state.graduatedWords) {
    if (word.userId === userId && word.graduated === 1 && word.pendingRecheck === 1) {
      add(word.wordKey);
    }
  }
  // 3. 今日到期抽查（按当日额度）
  const spotQuota = dailySpotQuota(cfg.wordsPerSession, cfg.maxSessionsPerDay, cfg.spotRatio);
  const spotRoom = Math.max(0, spotQuota - spotBacklog(state, userId));
  for (const word of sortSpotCandidates(spotCandidates(state, userId, now)).slice(0, spotRoom)) {
    add(word.wordKey);
  }
  // 4. 未毕业旧词按难度补齐
  const scoresByKey = new Map<string, TypeScore[]>();
  for (const score of state.typeScores) {
    if (score.userId !== userId) {
      continue;
    }
    const bucket = scoresByKey.get(score.wordKey);
    if (bucket === undefined) {
      scoresByKey.set(score.wordKey, [score]);
    } else {
      bucket.push(score);
    }
  }
  const unfinished: ItemState[] = [];
  for (const item of state.itemStates) {
    if (item.userId === userId && !frozen.has(item.wordKey)) {
      unfinished.push(item);
    }
  }
  for (const item of orderItems(unfinished, scoresByKey, disabledTypes)) {
    add(item.wordKey);
  }
  // 5. 仍不满：多引新词（超出当日名额，池子装满了才算数）
  for (const key of newCandidates) {
    if (picked.length >= target) {
      break;
    }
    if (isFresh(key)) {
      add(key);
    }
  }

  dayState.poolWords = picked;
  dayState.poolPhonemes = phonemes;
  dayState.poolReady = 1;
  return { words: picked, phonemes: phonemes };
}

// 一轮构成：补考 → 新词 → 今天 0 轮的词 → 上轮失败的补考 → 兜底。
// 所有成员只从当天固定池里取；音标同理，且同一音标一天最多两轮。
export function buildRound(ctx: RoundContext): RoundPlan {
  const state = ctx.state;
  const frozen = frozenKeys(state);
  // 音标：只从当天池里取，同一音标一天最多两轮
  const phonemeCandidates: string[] = [];
  for (const symbol of ctx.poolPhonemes) {
    if (symbol.length > 0 && phonemeRoundsToday(state, ctx.userId, symbol, ctx.day) < PHONEME_ROUNDS_PER_DAY) {
      phonemeCandidates.push(symbol);
    }
  }
  let phonemeQuota = 0;
  if (ctx.phonemeEnabled && phonemeCandidates.length > 0) {
    phonemeQuota = randomIntInclusive(phonemeCandidates.length, ctx.random);
    // 前三轮保底一个，否则新学音标可能整天轮不到
    if (ctx.roundIndex <= 3 && phonemeQuota < 1) {
      phonemeQuota = 1;
    }
    phonemeQuota = Math.min(phonemeQuota, ctx.wordsPerSession, phonemeCandidates.length);
  }
  const phonemes = shuffled(phonemeCandidates, ctx.random).slice(0, phonemeQuota);
  const wordSlots = Math.max(0, ctx.wordsPerSession - phonemes.length);
  const words: string[] = [];
  const recheckWords: string[] = [];
  const newWords: string[] = [];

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

  // 池内分档：补考（抽查失败）→ 今日到期抽查 → 未引入新词 → 未毕业词
  const spotSet: Set<string> = new Set<string>();
  for (const candidate of spotCandidates(state, ctx.userId, ctx.now)) {
    spotSet.add(candidate.wordKey);
  }
  const items: ItemState[] = [];
  const freshKeys: string[] = [];
  const rechecks: GraduatedWord[] = [];
  const spots: GraduatedWord[] = [];
  for (const key of ctx.poolWords) {
    const graduated = graduatedOf(state, ctx.userId, key);
    if (graduated !== undefined && graduated.graduated === 1) {
      if (graduated.pendingRecheck === 1) {
        rechecks.push(graduated);
      } else if (spotSet.has(key)) {
        spots.push(graduated);
      }
      continue;
    }
    const item = itemStateOf(state, ctx.userId, key);
    if (item === undefined) {
      // 池内还没引入的新词
      if (!frozen.has(key)) {
        freshKeys.push(key);
      }
      continue;
    }
    // 冻结与当天练满上限的词不再进新轮
    if (frozen.has(key) || practiceCountToday(item, ctx.day) >= DAILY_PRACTICE_LIMIT) {
      continue;
    }
    items.push(item);
  }

  // 1. 补考：每轮优先，题型沿用冻结的 last_check_type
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

  // 2. 新词：池内还没引入的先引入，第一轮一定有新词
  for (const key of freshKeys) {
    if (words.length >= wordSlots) {
      break;
    }
    if (pushUnique(words, key, wordSlots)) {
      newWords.push(key);
    }
  }

  // 3. 池子已覆盖：剩下的卡位全随机（未毕业词），这是「继续练」的入口
  if (poolCovered(state, ctx)) {
    for (const item of shuffled(items, ctx.random)) {
      if (words.length >= wordSlots) {
        break;
      }
      pushUnique(words, item.wordKey, wordSlots);
    }
  } else {
    // 3a. 分档：上一轮失败的、今天 0 轮的、已用满轮数的
    const untouched: ItemState[] = [];
    const retry: ItemState[] = [];
    const exhausted: ItemState[] = [];
    for (const item of items) {
      const rounds = dayRoundsOf(item, ctx.day);
      if (rounds.count === 0) {
        untouched.push(item);
        continue;
      }
      // 当天已净胜的词收工：多练一次只会把胜局打成平局或负局
      if (rounds.won > rounds.lost) {
        continue;
      }
      if (rounds.lastFailed && rounds.count < ROUNDS_PER_WORD_PER_DAY) {
        retry.push(item);
        continue;
      }
      exhausted.push(item);
    }
    // 抽查先占住卡位：否则复习词总能填满，抽查永远轮不到
    const dailyQuota = dailySpotQuota(ctx.wordsPerSession, ctx.maxSessionsPerDay, ctx.spotRatio);
    let spotRemaining = Math.max(0, dailyQuota
      - checksToday(state, ctx.userId, ctx.dayStart, ctx.dayEnd) - spotBacklog(state, ctx.userId));
    const spotReserve = Math.min(SPOT_PER_ROUND, spotRemaining, spots.length, wordSlots);
    const reviewSlots = Math.max(0, wordSlots - spotReserve);
    // 3b. 上一轮失败的词：每轮最多两个
    for (const item of orderUnfinished(ctx, retry, scoresByKey).slice(0, MISSED_FIRST_PER_ROUND)) {
      if (words.length >= reviewSlots) {
        break;
      }
      pushUnique(words, item.wordKey, reviewSlots);
    }
    // 3c. 今天 0 轮的词：待满日优先，其余按难度排
    const pendingGraduation: ItemState[] = [];
    const restUntouched: ItemState[] = [];
    for (const item of untouched) {
      if (words.includes(item.wordKey)) {
        continue;
      }
      const wordScores = scoresByKey.get(item.wordKey);
      if (awaitingDaysOf(wordScores === undefined ? [] : wordScores, ctx.disabledTypes)) {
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
    const missedPool: ItemState[] = [];
    for (const item of restUntouched) {
      if (item.errorCount > 0) {
        missedPool.push(item);
      }
    }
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
    // 3d. 抽查：用预留的卡位，单轮最多两个，且受当天额度约束
    let spotCount = 0;
    for (const word of sortSpotCandidates(spots)) {
      if (words.length >= wordSlots || spotCount >= SPOT_PER_ROUND || spotRemaining <= 0) {
        break;
      }
      if (pushUnique(words, word.wordKey, wordSlots)) {
        spotCount += 1;
        spotRemaining -= 1;
      }
    }
    // 3e. 兜底：当天轮数用完但还没净胜的词，卡位不足时按进度倒序回填
    // 已净胜的词不回填（第 3a 步已排除），否则多练会把当天由胜转负
    if (words.length < wordSlots && exhausted.length > 0) {
      const requiredDays = graduateDaysOf(state.settings);
      const ranked = shuffled(exhausted, ctx.random);
      const progressOf = (item: ItemState): number => {
        const wordScores = scoresByKey.get(item.wordKey);
        return wordProgressOf(item, wordScores === undefined ? [] : wordScores, ctx.disabledTypes,
          requiredDays, false);
      };
      ranked.sort((a: ItemState, b: ItemState) => progressOf(b) - progressOf(a));
      for (const item of ranked) {
        if (words.length >= wordSlots) {
          break;
        }
        pushUnique(words, item.wordKey, wordSlots);
      }
    }
  }

  // 6. 已毕业词随机补位，保证每轮卡位数。
  // 仍符合抽查条件的词不参与补位：它们该由抽查段按额度抽，
  // 混进补位会变成事实上的抽查，绕过 7 天闸门与当日额度。
  const fillWithGraduated = (): void => {
    if (words.length >= wordSlots) {
      return;
    }
    const graduated: GraduatedWord[] = [];
    for (const word of state.graduatedWords) {
      if (word.userId === ctx.userId && word.graduated === 1 && !words.includes(word.wordKey) &&
        !spotSet.has(word.wordKey) && !frozen.has(word.wordKey)) {
        graduated.push(word);
      }
    }
    for (const word of shuffled(graduated, ctx.random)) {
      if (words.length >= wordSlots) {
        break;
      }
      pushUnique(words, word.wordKey, wordSlots);
    }
  };
  const graduatedFirst = state.settings.refillPreference !== 'new';
  if (graduatedFirst) {
    fillWithGraduated();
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
  // 优先补新词时，已毕业词放到最后才用来补位
  if (!graduatedFirst) {
    fillWithGraduated();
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
  const day = dayKeyOf(now);
  // 池子当天只建一次：之后每轮都从同一个池里取
  const pool = ensureDailyPool(state, userId, day, now, disabledTypes);
  const ctx: RoundContext = {
    state: state,
    userId: userId,
    day: day,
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
    poolWords: pool.words,
    poolPhonemes: pool.phonemes,
    now: now,
    random: random
  };
  return buildRound(ctx);
}
