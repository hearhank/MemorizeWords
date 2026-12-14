import { AppState, GraduatedWord, ItemState, PhonemeState, Settings, TypeScore } from '../model/Models';
import { dailySettings, dayEndOf, dayKeyOf, dayStartOf, findEntry, getDayState, newWordCandidates } from './Scheduler';
import { DAILY_PRACTICE_LIMIT, DAILY_PRACTICE_LIMIT_TAIL, dayRoundsOf, graduationScoreOf, graduatedOf,
  itemStateOf, materializeWord, nearingProgressOf, practiceCountToday, requiredTypes } from './Score';
import { phonemeStateOf, ensurePhonemeState } from './PhonemePlan';
import { frozenKeys } from './SpecMark';
import {
  checksToday,
  dailySpotQuota,
  sortSpotCandidates,
  spotCandidates
} from './Graduation';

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
  // 尚未学过的词，按课程顺序
  newCandidates: string[];
  // 当天选中的音标集合；空数组表示今天还没定下集合（不再临时从 48 池随机）
  dailyPhonemes: string[];
  // 当天固定学习池：由 ensureDailyPool 生成，轮次只从这个池里取
  poolWords: string[];
  poolPhonemes: string[];
  // 头天没有词毕业，或现存未毕业词已达池子上限：当天不追加新词与抽查词
  holdBack?: boolean;
  now: number;
  random?: () => number;
}

export interface RoundPlan {
  words: string[];
  // 补考词：上一轮失败的未毕业词，每轮最多 2 个，第一轮为空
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

// 建池时的排序：未通过题型数降序 → 最低分升序 → show_count 升序 → last_at 升序。
// scoresByKey 由调用方建一次传入：每次重扫全部 typeScores 会让池子大时退化成 O(词数 × 题型数)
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

// 当天是否已没有空位再引入新词/抽查词：只看现存未毕业词是否已达到池子上限。
// 旧词先占容量（未毕业词就是「池子里已有的词」），旧词填满就没有空位，当天不再加新词与抽查词；
// 还有空位就允许引入。不再用「头天没毕业」作为停止条件（第一天学习者同样可以引入新词）。
export function holdNewAndSpot(state: AppState, userId: string, now: number): boolean {
  const cfg = dailySettings(state, userId);
  const frozen = frozenKeys(state);
  let unfinished = 0;
  for (const item of state.itemStates) {
    if (item.userId === userId && !frozen.has(item.wordKey)) {
      unfinished += 1;
    }
  }
  const phonemeRoom = cfg.phonemeEnabled ? Math.max(0, Math.floor(cfg.phonemesPerDay)) : 0;
  const target = Math.max(0, learningPoolSize(cfg.wordsPerSession, poolMultiplierOf(state.settings)) - phonemeRoom);
  return unfinished >= target;
}

// 当天固定学习池：进入当天时生成一次，之后不再变化。
// 容量 = 每轮词数 × 10（默认 120），词与音标合起来算，是上限不是目标。
// 新池生成按「剩余空位」决定还能不能加：
//   1) 未毕业旧词先占容量（它们就是池子里已有的词）；
//   2) 还有空位才引入今日新词（≤每天新词）→ 抽查（≤当天抽查额度）；
//   3) 余下空位按「新词 : 抽查」比例分配；某一侧候选不足时余额转给另一侧，
//      两侧都取尽才留空（词库候选不够时池子装不满）。
// 旧词已填满容量时不再加新词/抽查。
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
  // 池子只收「源词库里有效」的词：学习词库引用了一个源词库没有的词条时，
  // 它出不了学习卡，也不该占容量、更不该建 item_state（否则会被当未毕业词反复排进轮次）。
  const add = (key: string): boolean => {
    if (picked.length >= target || key.length === 0 || seen.has(key) || frozen.has(key)) {
      return false;
    }
    if (findEntry(state, key) === undefined) {
      return false;
    }
    seen.add(key);
    picked.push(key);
    return true;
  };
  const isFresh = (key: string): boolean =>
    itemStateOf(state, userId, key) === undefined && graduatedOf(state, userId, key) === undefined;
  // 新词候选与入口无关：复习轮进当天也要把今天的新词装进池子
  const newCandidates = newCandidatesOverride === undefined
    ? newWordCandidates(state, userId) : newCandidatesOverride;
  const dueSpots = sortSpotCandidates(spotCandidates(state, userId, now));

  // 按预算加新词 / 加抽查词；两类各有保底与总量上限，候选不足就留空，不互相挪用。
  // 新词保底 = 每天新词数，抽查保底 = 当天抽查额度；
  // 剩余空位按设置里的「抽查占比 : 新词占比」分配（滑块 10%–90%）
  const newFloor = Math.max(0, Math.floor(cfg.newWordsPerDay));
  const spotFloor = dailySpotQuota(cfg.wordsPerSession, cfg.maxSessionsPerDay);
  let newPicked = 0;
  let spotPicked = 0;
  const addNewWords = (budget: number, totalCap: number): number => {
    let used = 0;
    for (const key of newCandidates) {
      if (used >= budget || picked.length >= target || newPicked >= totalCap) {
        break;
      }
      if (!isFresh(key)) {
        continue;
      }
      if (add(key)) {
        used += 1;
        newPicked += 1;
      }
    }
    return used;
  };
  const addSpotWords = (budget: number, totalCap: number): number => {
    let used = 0;
    for (const word of dueSpots) {
      if (used >= budget || picked.length >= target || spotPicked >= totalCap) {
        break;
      }
      if (add(word.wordKey)) {
        used += 1;
        spotPicked += 1;
      }
    }
    return used;
  };

  // 1. 未毕业旧词先占容量：池子里「已有」的词就是这些未毕业词，先按难度装入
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

  // 2. 保底：先补当天新词，再补当天抽查词；未毕业词已经占满容量时两者都不加。
  //    抽查候选不足时，保底余额让给新词：第一天没有抽查词，池子不能因此大量留空。
  if (picked.length < target) {
    addNewWords(newFloor, newFloor);
  }
  if (picked.length < target) {
    const spotUsed = addSpotWords(spotFloor, spotFloor);
    const spotShort = spotFloor - spotUsed;
    if (spotShort > 0 && picked.length < target) {
      addNewWords(spotShort, newPicked + spotShort);
    }
  }
  // 3. 剩余空位按「抽查 : 新词」= 设置里的抽查占比 : (100 − 该占比) 分配（10%–90%，步 10）。
  //    任一侧候选不足，余额转给另一侧，不留空；两侧都取尽才留空。
  const remaining = target - picked.length;
  if (remaining > 0) {
    const percent = state.settings.refillSpotPercent === undefined
      ? 70 : Math.min(90, Math.max(10, state.settings.refillSpotPercent));
    const spotBudget = Math.round(remaining * percent / 100);
    const newBudget = remaining - spotBudget;
    const newUsed = addNewWords(newBudget, newPicked + newBudget);
    const spotUsed = addSpotWords(spotBudget, spotPicked + spotBudget);
    if (spotBudget > spotUsed && picked.length < target) {
      const carry = spotBudget - spotUsed;
      addNewWords(carry, newPicked + carry);
    }
    if (newBudget > newUsed && picked.length < target) {
      const carry = newBudget - newUsed;
      addSpotWords(carry, spotPicked + carry);
    }
  }

  // 池子严格不超过设置容量：抽查词不够覆盖轮数时，由每轮卡位外固定追加，
  // 不再把毕业词硬塞进池子

  dayState.poolWords = picked;
  dayState.poolPhonemes = phonemes;
  dayState.poolReady = 1;
  return { words: picked, phonemes: phonemes };
}

// 负分词每轮最多拍几个
const WEAK_PER_ROUND: number = 2;
// 即将毕业每轮最多几个
const NEARING_PER_ROUND: number = 2;
// 补考（上一轮失败）每轮最多几个
const RECHECK_PER_ROUND: number = 2;
// 每轮卡位里「低练次词」的保底占比：至少 60% 的卡位留给当天练次最少的词，
// 抽查 / 即将毕业 / 负分词合计不超过 40%，避免少数词被反复练、别的词一次都排不上
const LOW_PRACTICE_SHARE: number = 0.6;
// 同一轮里同一个词最多出现几次：宁肯本轮短一点，也不要一个词铺满整轮
const MAX_DUPLICATE_PER_WORD: number = 2;

// 组卡候选：练习次数升序排序用
interface RoundCandidate {
  key: string;
  count: number;
  lastAt: number;
  fresh: boolean;
  // 今天新建的词：同练次时优先复现，保证当天新词不会第二天才见到第二面
  createdToday: boolean;
  // 累计出场次数：今天都没练过时，先补历史上练得最少的词
  showCount: number;
}

// 即将毕业：分数达到阈值（含阈值）的未毕业词，分数降序；同分久未出场的先
function orderByNearGraduation(list: ItemState[], threshold: number): ItemState[] {
  const sorted: ItemState[] = [];
  for (const item of list) {
    if (graduationScoreOf(item) >= threshold) {
      sorted.push(item);
    }
  }
  sorted.sort((a: ItemState, b: ItemState) => {
    const sa = graduationScoreOf(a);
    const sb = graduationScoreOf(b);
    if (sa !== sb) {
      return sb - sa;
    }
    if (a.lastAt !== b.lastAt) {
      return a.lastAt - b.lastAt;
    }
    return a.wordKey.localeCompare(b.wordKey);
  });
  return sorted;
}

// 按当天练习次数升序（练得少的先），其次上次出场早的先
function orderByPractice(ctx: RoundContext, list: ItemState[]): ItemState[] {
  const sorted = list.slice();
  sorted.sort((a: ItemState, b: ItemState) => {
    const ca = practiceCountToday(a, ctx.day);
    const cb = practiceCountToday(b, ctx.day);
    if (ca !== cb) {
      return ca - cb;
    }
    if (a.lastAt !== b.lastAt) {
      return a.lastAt - b.lastAt;
    }
    return a.wordKey.localeCompare(b.wordKey);
  });
  return sorted;
}

// 一轮构成（按新规则）：
// 卡位的 60% 保底给当天练次最少的词（同练次随机），其余 40% 给抽查 / 即将毕业 / 负分词。
// 第一轮额外优先今天的新词。卡位之外追加：上轮失败补考（≤2 个），所以一轮实际可多练 1–2 个。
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
    // 每轮 0~1 个音标
    phonemeQuota = randomIntInclusive(1, ctx.random);
    // 前三轮保底一个，否则新学音标可能整天轮不到
    if (ctx.roundIndex <= 3 && phonemeQuota < 1) {
      phonemeQuota = 1;
    }
    phonemeQuota = Math.min(phonemeQuota, ctx.wordsPerSession, phonemeCandidates.length);
  }
  const phonemes = shuffled(phonemeCandidates, ctx.random).slice(0, phonemeQuota);
  let wordSlots = Math.max(0, ctx.wordsPerSession - phonemes.length);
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

  // 池内分档：今日可抽查 / 未引入新词 / 未毕业词
  const spotSet: Set<string> = new Set<string>();
  for (const candidate of spotCandidates(state, ctx.userId, ctx.now)) {
    spotSet.add(candidate.wordKey);
  }
  const items: ItemState[] = [];
  // 今天已练满上限的未毕业词：尾局时会被放回来，其余情况不提
  const cappedItems: ItemState[] = [];
  const freshKeys: string[] = [];
  const weakItems: ItemState[] = [];
  const spots: GraduatedWord[] = [];
  for (const key of ctx.poolWords) {
    const graduated = graduatedOf(state, ctx.userId, key);
    if (graduated !== undefined && graduated.graduated === 1) {
      // 抽查词像普通词一样从池里出：只有仍在抽查循环里的词才进本轮
      if (spotSet.has(key)) {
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
    if (frozen.has(key)) {
      continue;
    }
    if (practiceCountToday(item, ctx.day) >= DAILY_PRACTICE_LIMIT) {
      cappedItems.push(item);
      continue;
    }
    items.push(item);
    if (graduationScoreOf(item) < 0) {
      weakItems.push(item);
    }
  }

  // 尾局：所有未毕业词一轮就能装下时，把今天已练满的词放回来（上限抬到 TAIL）。
  // 否则剩下这几个词当天再也进不了轮次，只能挂着毕不了业。
  const tailMode = items.length + cappedItems.length <= wordSlots;
  if (tailMode) {
    for (const item of cappedItems) {
      if (practiceCountToday(item, ctx.day) >= DAILY_PRACTICE_LIMIT_TAIL) {
        continue;
      }
      items.push(item);
      if (graduationScoreOf(item) < 0) {
        weakItems.push(item);
      }
    }
  }

  // 1. 补考：只取上一轮失败的未毕业词，每轮最多 2 个；第一轮没有上一轮，不补考。
  //    补考词占卡位之外的名额（与固定抽查合计最多 3 个），排在本轮最前
  const recheckKeys: string[] = [];
  if (ctx.roundIndex > 1) {
    for (const item of items) {
      if (recheckKeys.length >= RECHECK_PER_ROUND) {
        break;
      }
      if (dayRoundsOf(item, ctx.day).lastFailed) {
        recheckKeys.push(item.wordKey);
        recheckWords.push(item.wordKey);
      }
    }
  }
  // 补考词不占卡位：从常规填充的候选里剔除，最后统一前置，实际总数比设置多 1–2 个
  const recheckSet: Set<string> = new Set<string>();
  for (const key of recheckKeys) {
    recheckSet.add(key);
  }

  // 2. 第一轮：新加的词优先
  if (ctx.roundIndex <= 1) {
    for (const key of freshKeys) {
      if (words.length >= wordSlots) {
        break;
      }
      if (pushUnique(words, key, wordSlots)) {
        newWords.push(key);
      }
    }
  }

  // 3. 即将毕业 0~2 个：第一轮以外，分数达到阈值（可在设置里调到 50–99）的词优先回收，分数高的先。
  // 即将毕业 / 负分词 / 抽查三档合计不超过卡位的 40%，
  // 剩下的 60% 卡位必须留给练次最少的词（避免少数词反复练、别的词排不上）
  const lowReserve = Math.ceil(wordSlots * LOW_PRACTICE_SHARE);
  const bonusCap = Math.max(0, wordSlots - lowReserve);
  let bonusUsed = 0;
  const nearingProgress = nearingProgressOf(state.settings);
  if (ctx.roundIndex > 1) {
    let nearingQuota = NEARING_PER_ROUND;
    for (const item of orderByNearGraduation(items, nearingProgress)) {
      if (words.length >= wordSlots || nearingQuota <= 0 || bonusUsed >= bonusCap) {
        break;
      }
      if (recheckSet.has(item.wordKey)) {
        continue;
      }
      if (pushUnique(words, item.wordKey, wordSlots)) {
        nearingQuota -= 1;
        bonusUsed += 1;
      }
    }
  }

  // 4. 负分词 0~2 个：分数为负的先回炉，练得少的先
  let weakQuota = randomIntInclusive(WEAK_PER_ROUND, ctx.random);
  for (const item of orderByPractice(ctx, weakItems)) {
    if (words.length >= wordSlots || weakQuota <= 0 || bonusUsed >= bonusCap) {
      break;
    }
    if (recheckSet.has(item.wordKey)) {
      continue;
    }
    if (pushUnique(words, item.wordKey, wordSlots)) {
      weakQuota -= 1;
      bonusUsed += 1;
    }
  }

  // 5. 抽查：每轮上限 = 当天抽查词数 ÷ 一半轮数（至少 1 个），等级低、抽查少的先
  const daySpotWords = spots.length + checksToday(state, ctx.userId, ctx.dayStart, ctx.dayEnd);
  const halfRounds = Math.max(1, ctx.maxSessionsPerDay / 2);
  const spotPerRound = Math.max(1, Math.ceil(daySpotWords / halfRounds));
  let spotQuota = randomIntInclusive(spotPerRound, ctx.random);
  // 每轮至少 1 个抽查词：池内有可抽查词时，不再出现随机到 0 导致整轮没有抽查的情况
  if (spots.length > 0 && spotQuota < 1) {
    spotQuota = 1;
  }
  for (const word of sortSpotCandidates(spots)) {
    if (words.length >= wordSlots || spotQuota <= 0 || bonusUsed >= bonusCap) {
      break;
    }
    if (pushUnique(words, word.wordKey, wordSlots)) {
      spotQuota -= 1;
      bonusUsed += 1;
    }
  }

  // 6. 剩下至少 60% 的卡位按当天练习次数升序补满，今天都没练过时先补历史出场最少的词；
  // 同练次的词随机轮换。没引入过的新词次数视为 0，自然排在最前
  // 第一轮以外，高分词只能走「即将毕业」那一档，否则会绕过每轮 2 个的配额，
  // 让一轮里堆满差一点的词。库里全是这种词（或只剩新词）时不保护，否则没题可出。
  // 尾局（未毕业词一轮就能装下）同样不保护：此时没有常规复习可被挤掉。
  let nearingGuarded = ctx.roundIndex > 1 && !tailMode;
  if (nearingGuarded) {
    let others = 0;
    for (const item of items) {
      if (graduationScoreOf(item) < nearingProgress) {
        others += 1;
      }
    }
    if (others === 0 && freshKeys.length === 0) {
      nearingGuarded = false;
    }
  }
  const candidates: RoundCandidate[] = [];
  for (const key of freshKeys) {
    candidates.push({ key: key, count: 0, lastAt: 0, fresh: true, createdToday: true, showCount: 0 });
  }
  for (const item of items) {
    if (recheckSet.has(item.wordKey)) {
      continue;
    }
    if (nearingGuarded && graduationScoreOf(item) >= nearingProgress) {
      continue;
    }
    candidates.push({
      key: item.wordKey,
      count: practiceCountToday(item, ctx.day),
      lastAt: item.lastAt,
      fresh: false,
      createdToday: item.createdDay === ctx.day,
      showCount: item.showCount
    });
  }
  // 先洗牌再做稳定排序：练次与最近出场时间都相同的词（尤其是从没排上过的词）
  // 每轮随机轮换，而不是永远按字母序取同一批
  const rolled = shuffled(candidates, ctx.random);
  rolled.sort((a: RoundCandidate, b: RoundCandidate) => {
    if (a.count !== b.count) {
      return a.count - b.count;
    }
    if (a.createdToday !== b.createdToday) {
      return a.createdToday ? -1 : 1;
    }
    if (a.showCount !== b.showCount) {
      return a.showCount - b.showCount;
    }
    if (a.lastAt !== b.lastAt) {
      return a.lastAt - b.lastAt;
    }
    return 0;
  });
  for (const candidate of rolled) {
    if (words.length >= wordSlots) {
      break;
    }
    if (!pushUnique(words, candidate.key, wordSlots)) {
      continue;
    }
    if (candidate.fresh) {
      newWords.push(candidate.key);
    }
  }

  // 6.5 常规候选填不满卡位：放宽当日练次上限，把已练满的未毕业词按「练得少的先」补进来。
  // 补考与抽查的额度不变，这里只是在额度用完后把空着的卡位填上；
  // 卡位空着比让这些词多练一遍更浪费——它们当天可能再也进不了轮次。
  if (words.length < wordSlots && cappedItems.length > 0) {
    for (const item of orderByPractice(ctx, cappedItems)) {
      if (words.length >= wordSlots) {
        break;
      }
      if (recheckSet.has(item.wordKey)) {
        continue;
      }
      // 放宽也有硬上限：仍留出当天其余轮次的空间
      if (practiceCountToday(item, ctx.day) >= DAILY_PRACTICE_LIMIT_TAIL) {
        continue;
      }
      pushUnique(words, item.wordKey, wordSlots);
    }
  }

  // 6.6 卡位填不满：池内未毕业词全部进来。不再受各类每轮配额（即将毕业 / 负分词）
  //     与练次上限限制，否则用户会连着开「1 张卡」的轮次。同轮重复仍由第 8 步限制。
  if (words.length < wordSlots && (items.length > 0 || cappedItems.length > 0)) {
    const remaining = items.concat(cappedItems);
    for (const item of orderByPractice(ctx, remaining)) {
      if (words.length >= wordSlots) {
        break;
      }
      if (recheckSet.has(item.wordKey)) {
        continue;
      }
      pushUnique(words, item.wordKey, wordSlots);
    }
  }

  // 当天毕业的词不再进后续轮次：刚做完一轮就毕业的项已经“交付”了，
  // 当天又拉回来只会把卡位挤满。历史毕业、进入抽查周期的词照旧参与。
  const graduatedToday = (word: GraduatedWord): boolean => {
    return word.graduatedAt > 0 && dayKeyOf(word.graduatedAt) === ctx.day;
  };

  // 7. 轮次只用学习池里的词。已退役的毕业词不再参与补位：卡位不足就短轮，
  //    不再从池外拉词凑数；池内可抽查词的填充在第 7.6 步。

  // 7.5 单词填不满卡位时用音标补位：后面几轮只剩几个词时，音标明明还有当日额度
  // 却因为「每轮 0~1 个」进不来，整轮就只剩几个词反复出现
  if (ctx.phonemeEnabled && words.length + phonemes.length < ctx.wordsPerSession) {
    for (const symbol of shuffled(phonemeCandidates, ctx.random)) {
      if (words.length + phonemes.length >= ctx.wordsPerSession) {
        break;
      }
      if (phonemes.includes(symbol)) {
        continue;
      }
      phonemes.push(symbol);
    }
    // 补进来的音标占卡位，单词去重填充的目标同步缩小
    wordSlots = Math.max(0, ctx.wordsPerSession - phonemes.length);
    phonemeQuota = phonemes.length;
  }

  // 7.6 卡位还是填不满：把当天池里剩下的抽查词全放进来（放宽每轮抽查配额与半数上限）。
  //     候选只来自 spots（仍在抽查循环、不在冷却期、未退役），
  //     所以「二次毕业的词混进普通轮次」不会在这里复发。
  if (words.length < wordSlots && spots.length > 0) {
    for (const word of shuffled(spots, ctx.random)) {
      if (words.length >= wordSlots) {
        break;
      }
      if (graduatedToday(word)) {
        continue;
      }
      pushUnique(words, word.wordKey, wordSlots);
    }
  }

  // 6.7 池内可抽词用尽就到此为止：不再从池外拉毕业词凑卡位，
  //     宁可本轮短一点、或直接提示「今天练完了」。

  // 8. 仍然不足（词库总量少于卡位）时允许同轮重复，但每个词最多两份：
  // 宁可本轮短一点，也不要同一个词铺满整轮（尾局 3 个词铺 12 格就是这么来的）
  if (words.length < wordSlots) {
    const pool: string[] = [];
    for (const item of shuffled(items, ctx.random)) {
      if (recheckSet.has(item.wordKey)) {
        continue;
      }
      if (nearingGuarded && graduationScoreOf(item) >= nearingProgress) {
        continue;
      }
      if (!words.includes(item.wordKey)) {
        pool.push(item.wordKey);
      }
    }
    if (pool.length === 0) {
      for (const key of words) {
        pool.push(key);
      }
    }
    // 先按词轮转，每个词最多补到 MAX_DUPLICATE_PER_WORD 份；凑不够就让本轮短一点
    const counts: Map<string, number> = new Map<string, number>();
    for (const key of words) {
      const used = counts.get(key);
      counts.set(key, used === undefined ? 1 : used + 1);
    }
    let grown = true;
    while (words.length < wordSlots && grown && pool.length > 0) {
      grown = false;
      for (const key of pool) {
        if (words.length >= wordSlots) {
          break;
        }
        const current = counts.get(key);
        const used = current === undefined ? 0 : current;
        if (used >= MAX_DUPLICATE_PER_WORD) {
          continue;
        }
        words.push(key);
        counts.set(key, used + 1);
        grown = true;
      }
    }
  }
  // 卡位之外只剩补考词：不再从池外追加固定抽查，轮次内容一律来自学习池。
  // 池内没词就是真的没词了，直接让上层提示「今天练完了」。
  const ordered: string[] = [];
  for (const key of recheckKeys) {
    ordered.push(key);
  }
  for (const key of words) {
    ordered.push(key);
  }
  return {
    words: ordered,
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
    disabledTypes: disabledTypes,
    newCandidates: newCandidates,
    dailyPhonemes: dailyPhonemes,
    poolWords: pool.words,
    poolPhonemes: pool.phonemes,
    holdBack: holdNewAndSpot(state, userId, now),
    now: now,
    random: random
  };
  return buildRound(ctx);
}
