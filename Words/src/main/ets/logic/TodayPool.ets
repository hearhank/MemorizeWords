import { AppState, CardTarget, GraduatedWord, ItemKind, ItemState, PhonemeState, TypeScore } from '../model/Models';
import { normWord } from '../model/Models';
import { allRequiredPassed, graduationScoreOf, graduatedOf, graduatedPracticeCountToday, itemStateOf,
  practiceCountToday, requiredTypes, roundScoreOf, SCORE_MAX, scoreProgressOf } from './Score';
import { PHONEME_MAX_SCORE, phonemePracticeCountToday, phonemeStateOf } from './PhonemePlan';
import { dayKeyOf, getDayState, userLibraries } from './Scheduler';

// 池内条目的来源，用于行内标识与排查
export const POOL_SOURCE_UNFINISHED: string = 'unfinished';
export const POOL_SOURCE_PHONEME: string = 'phoneme';
export const POOL_SOURCE_SPOT: string = 'spot';
// 池子里还没进过学习卡的词：首页三档与记录页都按池子算，它们必须显形
export const POOL_SOURCE_NEW: string = 'new';
// 与过滤模式名隔开，避免自动补全误选后静默返回空列表
export const POOL_SOURCE_GRAD_TODAY: string = 'grad_today';

// 过滤模式
export const POOL_ALL: string = 'all';
export const POOL_ERROR: string = 'error';
export const POOL_OTHER: string = 'other';
export const POOL_GRADUATED: string = 'graduated';

// 库内顺序排尾用的哨兵，避免依赖 Number.MAX_SAFE_INTEGER
const RANK_MISSING: number = 1e9;

export interface PoolEntry {
  kind: ItemKind;
  key: string;
  source: string;
  errorCount: number;
  correctCount: number;
  lastAt: number;
  // 仅 POOL_SOURCE_GRAD_TODAY 非 0
  graduatedAt: number;
  // 完成度 0–1：单词为毕业分数，音标为掌握程度，毕业行恒为 1
  progress: number;
  // 单词的毕业分数 [-100, 100]；音标行恒为 0
  score: number;
  // 失败轮次：该词整轮做砸过的次数
  roundFail: number;
  // 薄弱项：出过错，且进度没到「将毕业」阈值
  weak: boolean;
  // 已达标题型 / 必修题型（只做展示，不再决定毕业）
  typesPassed: number;
  typesRequired: number;
}

function clamp01(value: number): number {
  if (!(value > 0)) {
    return 0;
  }
  return value > 1 ? 1 : value;
}

// 毕业进度：直接取分数映射，分数满 100 即 1。负分显示 0。
// 题型通过数与天数只做展示，不再参与进度计算。
export function wordProgressOf(item: ItemState | undefined): number {
  return scoreProgressOf(graduationScoreOf(item));
}

// 待满日：必修题型全过，只差天数或当日净胜——这类词必须每天出场才能推进
export function awaitingDaysOf(scores: TypeScore[], disabled: string[]): boolean {
  return allRequiredPassed(scores, disabled);
}

function entryId(kind: ItemKind, key: string): string {
  return `${kind}|${key}`;
}

// 一次分组：池内上百条时避免逐条扫 typeScores 全表
function groupScoresByWord(state: AppState, userId: string): Map<string, TypeScore[]> {
  const map: Map<string, TypeScore[]> = new Map<string, TypeScore[]>();
  for (const score of state.typeScores) {
    if (score.userId !== userId) {
      continue;
    }
    const bucket = map.get(score.wordKey);
    if (bucket === undefined) {
      map.set(score.wordKey, [score]);
    } else {
      bucket.push(score);
    }
  }
  return map;
}

function scoresOfWord(map: Map<string, TypeScore[]>, wordKey: string): TypeScore[] {
  const bucket = map.get(wordKey);
  return bucket === undefined ? [] : bucket;
}

function errorOf(value: number | undefined): number {
  return value === undefined || value < 0 ? 0 : value;
}

// 记录页全集：未毕业词 + 当天音标集合 + 今日池内/今天练过的抽查词 + 当天毕业的词
export function poolEntries(state: AppState, userId: string, dayPhonemes: string[],
  dayStart: number, dayEnd: number, disabled: string[] = []): PoolEntry[] {
  const entries: PoolEntry[] = [];
  const seen: Set<string> = new Set<string>();
  const day = dayKeyOf(dayStart);
  // 今天的固定池：毕业词只要进了池，就按「抽查」展示，不能落到下面的补位分支变成新词
  const dayState = getDayState(state, userId, day);
  const poolWords = dayState.poolReady === 1 && dayState.poolWords !== undefined ? dayState.poolWords : [];
  const poolWordSet: Set<string> = new Set<string>(poolWords);
  // 记录页口径 = 今日池内项：池子还没建（刚跨天/刚装好）时退回全部已引入词，页面不至于全空
  const poolReady = dayState.poolReady === 1 && dayState.poolWords !== undefined;
  const inPool = (key: string): boolean => !poolReady || poolWordSet.has(key);

  // 一次分组：池内上百条时避免逐条扫 typeScores 全表
  const scoresByKey: Map<string, TypeScore[]> = groupScoresByWord(state, userId);

  const push = (entry: PoolEntry): void => {
    const id = entryId(entry.kind, entry.key);
    if (seen.has(id)) {
      return;
    }
    seen.add(id);
    entries.push(entry);
  };

  // 毕业词：今天刚毕业的记为「毕业」，其余仍在抽查循环里的记为「抽查」。
  // 只收池内项：记录页总数 = 今日池，池外词不出现在这里。
  for (const word of state.graduatedWords) {
    if (word.userId !== userId || word.graduated !== 1 || !inPool(word.wordKey)) {
      continue;
    }
    const score = graduationScoreOf(word);
    // 最近作答时间优先（练习每答一题都会刷新）；没作答记录时退回抽查/毕业时间
    const answeredAt = word.lastAt === undefined ? 0 : word.lastAt;
    const lastAt = answeredAt > 0 ? answeredAt
      : (word.lastCheckAt > 0 ? word.lastCheckAt : word.graduatedAt);
    if (word.graduatedAt >= dayStart && word.graduatedAt < dayEnd) {
      push({
        kind: ItemKind.WORD, key: word.wordKey, source: POOL_SOURCE_GRAD_TODAY,
        errorCount: errorOf(word.errorCount), correctCount: errorOf(word.correctCount),
        lastAt: lastAt, graduatedAt: word.graduatedAt, progress: 1, score: score,
        roundFail: 0, weak: false,
        typesPassed: 0, typesRequired: 0
      });
      continue;
    }
    const checkedToday = word.lastCheckAt >= dayStart && word.lastCheckAt < dayEnd;
    const inTodayPool = poolWordSet.has(word.wordKey);
    const practicedToday = graduatedPracticeCountToday(word, day) > 0;
    if (checkedToday || inTodayPool || practicedToday) {
      push({
        kind: ItemKind.WORD, key: word.wordKey, source: POOL_SOURCE_SPOT,
        errorCount: errorOf(word.errorCount), correctCount: errorOf(word.correctCount),
        lastAt: lastAt, graduatedAt: 0, progress: scoreProgressOf(score), score: score, roundFail: 0, weak: false,
        typesPassed: 0, typesRequired: 0
      });
    }
  }

  // 池子建好后以池内音标为准：当天音标集合可能比每日上限多，两边口径会打架
  const phonemes = poolReady && dayState.poolPhonemes !== undefined ? dayState.poolPhonemes : dayPhonemes;
  for (const symbol of phonemes) {
    if (symbol.length === 0) {
      continue;
    }
    const current = state.phonemeStates.find(
      (item: PhonemeState) => item.userId === userId && item.symbol === symbol
    );
    push({
      kind: ItemKind.PHONEME, key: symbol, source: POOL_SOURCE_PHONEME,
      errorCount: current ? errorOf(current.errorCount) : 0,
      correctCount: current ? errorOf(current.correctCount) : 0,
      lastAt: current ? current.lastAt : 0,
      graduatedAt: 0, progress: current ? clamp01(current.score / PHONEME_MAX_SCORE) : 0,
      score: current ? current.score : 0,
      roundFail: 0, weak: current ? current.score < 0 : false,
      typesPassed: 0, typesRequired: 0
    });
  }

  for (const item of state.itemStates) {
    if (item.userId !== userId || !inPool(item.wordKey)) {
      continue;
    }
    const scores = scoresOfWord(scoresByKey, item.wordKey);
    const progress = wordProgressOf(item);
    push({
      kind: ItemKind.WORD, key: item.wordKey, source: POOL_SOURCE_UNFINISHED,
      errorCount: errorOf(item.errorCount), correctCount: errorOf(item.correctCount),
      lastAt: item.lastAt, graduatedAt: 0,
      progress: progress,
      score: graduationScoreOf(item),
      roundFail: roundScoreOf(item).fail,
      weak: weakItemOf(item),
      typesPassed: passedTypeCount(scores, disabled),
      typesRequired: requiredTypes(scores, disabled).length
    });
  }

  // 当天池子里还没引入的词：学习列表应当就是那个池子的全貌
  for (const key of poolWords) {
    push({
      kind: ItemKind.WORD, key: key, source: POOL_SOURCE_NEW,
      errorCount: 0, correctCount: 0, lastAt: 0, graduatedAt: 0,
      progress: 0, score: 0, roundFail: 0, weak: false,
      typesPassed: 0, typesRequired: requiredTypes([], disabled).length
    });
  }

  return entries;
}

// 已达到标题型数：题型通过 = 累计答对多于答错（与毕业判定同一口径）
function passedTypeCount(scores: TypeScore[], disabled: string[]): number {
  let passed = 0;
  for (const type of requiredTypes(scores, disabled)) {
    const score = scores.find((value: TypeScore) => value.type === type);
    if (score && score.passDay !== '') {
      passed += 1;
    }
  }
  return passed;
}

// 待毕业进度分布的四档：0–25 / 25–50 / 50–75 / 75–100，左闭右开。
// 最后一档右端闭合：进度恰好 100% 但当天尚未结算的词不能从分布里消失，
// 否则四档之和会小于「未毕业」，两个数字就在同一张卡上互相打脸。
export const PROGRESS_BUCKET_COUNT: number = 4;

export interface ProgressSpread {
  // 四档的待毕业词数，索引 0..3 依次为 0–25 / 25–50 / 50–75 / 75–100
  buckets: number[];
  total: number;
}

export function emptyProgressSpread(): ProgressSpread {
  const buckets: number[] = [];
  for (let i = 0; i < PROGRESS_BUCKET_COUNT; i++) {
    buckets.push(0);
  }
  return { buckets: buckets, total: 0 };
}

// 左闭右开；NaN 与负值归入第一档，超过 1 的脏数据归入最后一档
export function progressBucketIndex(progress: number): number {
  if (!(progress >= 0.75)) {
    if (!(progress >= 0.5)) {
      if (!(progress >= 0.25)) {
        return 0;
      }
      return 1;
    }
    return 2;
  }
  return 3;
}

// 按实际分数分档：0–25 / 25–50 / 50–75 / 75–100，左闭右开。
// 用分数而不是「进度比例」分档，边界与界面上「0-25」等标签一一对应；
// NaN 与负分归入第一档。
export function scoreBucketIndex(score: number): number {
  if (!(score >= 25)) {
    return 0;
  }
  if (!(score >= 50)) {
    return 1;
  }
  if (!(score >= 75)) {
    return 2;
  }
  return 3;
}

// 首页状态框的「真实进度」。
// 分母 = 当天固定学习池的大小（`DayState.poolWords` + `poolPhonemes`，由 ensureDailyPool 生成）。
// 分子 = 池子里今天「练过」的项：词看今天有没有作答，毕业词看当天是否完成抽查，音标看当天作答。
// 分母为 0（池子还没建或确实没内容）时返回全零，界面仍显示「未开始」。
export interface RealProgress {
  covered: number;
  total: number;
  percent: number;
  // 三圈按当日练次累计：索引 0 为练过至少 1 次、1 为至少 2 次、2 为至少 3 次
  rings: number[];
}

export function emptyRealProgress(): RealProgress {
  return { covered: 0, total: 0, percent: 0, rings: [0, 0, 0] };
}

// 池内一个词今天的练次：未毕业看 item_state，已毕业看毕业表
export function wordPracticeCountOf(state: AppState, userId: string, wordKey: string, day: string): number {
  const item = state.itemStates.find((row: ItemState) => row.userId === userId && row.wordKey === wordKey);
  if (item !== undefined) {
    return practiceCountToday(item, day);
  }
  const word = state.graduatedWords.find((row: GraduatedWord) => row.userId === userId && row.wordKey === wordKey);
  if (word !== undefined) {
    return graduatedPracticeCountToday(word, day);
  }
  return 0;
}

// 池内一个词今天是否练过；还没引入的新词自然为 false
export function wordCoveredToday(state: AppState, userId: string, wordKey: string, day: string): boolean {
  const item = state.itemStates.find((row: ItemState) => row.userId === userId && row.wordKey === wordKey);
  if (item !== undefined) {
    return practiceCountToday(item, day) > 0;
  }
  const word = state.graduatedWords.find((row: GraduatedWord) => row.userId === userId && row.wordKey === wordKey);
  if (word !== undefined) {
    return graduatedPracticeCountToday(word, day) > 0;
  }
  return false;
}

// 池内一个音标今天是否练过：练过就刷 last_at，完成过普通轮也有轮计数
export function phonemeCoveredToday(state: AppState, userId: string, symbol: string, day: string): boolean {
  const current = phonemeStateOf(state, userId, symbol);
  if (current === undefined) {
    return false;
  }
  if (current.dayRoundDay === day && (current.dayRoundCount === undefined ? 0 : current.dayRoundCount) > 0) {
    return true;
  }
  return current.lastAt > 0 && dayKeyOf(current.lastAt) === day;
}

export function realProgressOf(state: AppState, userId: string, day: string): RealProgress {
  const dayState = getDayState(state, userId, day);
  if (dayState.poolReady !== 1) {
    return emptyRealProgress();
  }
  const words = dayState.poolWords === undefined ? [] : dayState.poolWords;
  const phonemes = dayState.poolPhonemes === undefined ? [] : dayState.poolPhonemes;
  const counts: number[] = [];
  for (const key of words) {
    counts.push(wordPracticeCountOf(state, userId, key, day));
  }
  for (const symbol of phonemes) {
    counts.push(phonemePracticeCountToday(phonemeStateOf(state, userId, symbol), day));
  }
  const total = counts.length;
  let atLeastOnce = 0;
  let atLeastTwice = 0;
  let atLeastThree = 0;
  for (const count of counts) {
    if (count >= 1) {
      atLeastOnce += 1;
    }
    if (count >= 2) {
      atLeastTwice += 1;
    }
    if (count >= 3) {
      atLeastThree += 1;
    }
  }
  // 中间百分比按练次深化加权：至少 1 次 120%、至少 2 次 60%、至少 3 次 40%，
  // 三档合计最高 220%，中心百分比封顶 200%
  const weighted = atLeastOnce * 1.2 + atLeastTwice * 0.6 + atLeastThree * 0.4;
  const percent = total === 0 ? 0 : Math.min(200, Math.round((weighted / total) * 100));
  return {
    covered: atLeastOnce,
    total: total,
    percent: percent,
    rings: [atLeastOnce, atLeastTwice, atLeastThree]
  };
}

// 首页状态栏：四档分布与三档一样，只统计池内未满分项
// 待掌握进度分布：范围是当天池子（词 + 池内音标），按各项的「当前分数」分档，
// 满 100 分的项（已掌握）不进分布，所以分母就是「分数低于 100 的池内项」。
// 注意：已毕业词在抽查循环里同样有 0–100 的分数（可能 80 分），不能整类排除，
// 只有分数满 100 才算已掌握。
export function pendingProgressSpread(state: AppState, userId: string, disabled: string[],
  day: string = ''): ProgressSpread {
  const spread = emptyProgressSpread();
  const targetDay = day.length > 0 ? day : dayKeyOf(Date.now());
  const dayState = getDayState(state, userId, targetDay);
  const pool = dayState.poolReady === 1 && dayState.poolWords !== undefined ? dayState.poolWords : [];
  // 池子还没建时退回「已引入词」口径，避免整张图空白（这里不排除满分项，只把分数夹到 100 便于分档）
  if (dayState.poolReady !== 1 || dayState.poolWords === undefined) {
    for (const item of state.itemStates) {
      if (item.userId !== userId) {
        continue;
      }
      const score = graduationScoreOf(item);
      spread.buckets[scoreBucketIndex(score > SCORE_MAX ? SCORE_MAX : score)] += 1;
      spread.total += 1;
    }
    return spread;
  }
  for (const key of pool) {
    const graduated = graduatedOf(state, userId, key);
    let score = 0;
    if (graduated !== undefined && graduated.graduated === 1) {
      score = graduationScoreOf(graduated);
    } else {
      const item = itemStateOf(state, userId, key);
      score = item === undefined ? 0 : graduationScoreOf(item);
    }
    if (score >= SCORE_MAX) {
      continue;
    }
    spread.buckets[scoreBucketIndex(score)] += 1;
    spread.total += 1;
  }
  // 音标同样按当前分数分档；满分音标已经掌握，与三档一样不进分布
  const phonemes = dayState.poolPhonemes === undefined ? [] : dayState.poolPhonemes;
  for (const symbol of phonemes) {
    if (symbol.length === 0) {
      continue;
    }
    const current = phonemeStateOf(state, userId, symbol);
    const score = current === undefined ? 0 : current.score;
    if (score >= PHONEME_MAX_SCORE) {
      continue;
    }
    spread.buckets[scoreBucketIndex(score)] += 1;
    spread.total += 1;
  }
  return spread;
}

// 三档互斥：分数为负=薄弱项，否则今天答过=待复习，没答过=待学习。
// 池子容量是「词 + 音标」合起来算的，所以音标也要计进来，
// 否则首页三档之和会漏掉当天音标。满分词与满分音标都不进三档。
export interface WordStatusCounts {
  todo: number;
  review: number;
  weak: number;
}

export function statusCountsOf(state: AppState, userId: string, day: string): WordStatusCounts {
  const counts: WordStatusCounts = { todo: 0, review: 0, weak: 0 };
  const dayState = getDayState(state, userId, day);
  const pool = dayState.poolReady === 1 && dayState.poolWords !== undefined ? dayState.poolWords : [];
  // 池子还没建（刚跨天、还没进过学习页）时退回「已引入词」口径，
  // 否则首页会在建池前显示三个 0；已建池但词池为空时仍要继续统计音标
  if (dayState.poolReady !== 1 || dayState.poolWords === undefined) {
    for (const item of state.itemStates) {
      if (item.userId !== userId) {
        continue;
      }
      const score = graduationScoreOf(item);
      if (score >= SCORE_MAX) {
        continue;
      }
      // 每项只落一档：薄弱项优先级最高，命中就不再计入待学习/待复习
      if (score < 0) {
        counts.weak += 1;
        continue;
      }
      if (practiceCountToday(item, day) > 0) {
        counts.review += 1;
      } else {
        counts.todo += 1;
      }
    }
    return counts;
  }
  // 三档互斥：每项只落一档，薄弱项优先级最高。
  //   待学习 = 池内未满分 且 今天没练过
  //   待复习 = 池内未满分 且 今天练过至少 1 次
  //   薄弱项 = 池内未满分 且 分数为负；命中薄弱项即不再计入待学习/待复习
  // 三数之和 = 池内未满分项数。抽查词分数会清零，未重新满 100 之前同样算未满分。
  for (const key of pool) {
    let score = 0;
    let practiced = false;
    const graduated = graduatedOf(state, userId, key);
    if (graduated !== undefined && graduated.graduated === 1) {
      score = graduationScoreOf(graduated);
      practiced = graduatedPracticeCountToday(graduated, day) > 0;
    } else {
      const item = itemStateOf(state, userId, key);
      if (item !== undefined) {
        score = graduationScoreOf(item);
        practiced = practiceCountToday(item, day) > 0;
      }
    }
    if (score >= SCORE_MAX) {
      continue;
    }
    if (score < 0) {
      counts.weak += 1;
      continue;
    }
    if (practiced) {
      counts.review += 1;
    } else {
      counts.todo += 1;
    }
  }
  // 音标不毕业：始终算未毕业；已满分的不进三档，负分的只算薄弱
  const phonemes = dayState.poolPhonemes === undefined ? [] : dayState.poolPhonemes;
  for (const symbol of phonemes) {
    if (symbol.length === 0) {
      continue;
    }
    const current = phonemeStateOf(state, userId, symbol);
    if (current !== undefined && current.score >= PHONEME_MAX_SCORE) {
      continue;
    }
    if (current !== undefined && current.score < 0) {
      counts.weak += 1;
      continue;
    }
    if (phonemePracticeCountToday(current, day) > 0) {
      counts.review += 1;
    } else {
      counts.todo += 1;
    }
  }
  return counts;
}

// 学习池组成：新词（今天新引入或尚未引入）、旧词（以前学过仍未毕业）、抽查词（池内的已毕业词）
export interface PoolComposition {
  newWords: number;
  oldWords: number;
  spotWords: number;
}

// 池子还没建时退回「已引入词」口径，避免用户信息页在进过学习页之前显示三个 0
export function poolCompositionOf(state: AppState, userId: string, day: string): PoolComposition {
  const result: PoolComposition = { newWords: 0, oldWords: 0, spotWords: 0 };
  const dayState = getDayState(state, userId, day);
  const pool = dayState.poolReady === 1 && dayState.poolWords !== undefined ? dayState.poolWords : [];
  if (pool.length === 0) {
    for (const item of state.itemStates) {
      if (item.userId !== userId) {
        continue;
      }
      if (item.createdDay === day) {
        result.newWords += 1;
      } else {
        result.oldWords += 1;
      }
    }
    return result;
  }
  for (const key of pool) {
    const graduated = graduatedOf(state, userId, key);
    if (graduated !== undefined && graduated.graduated === 1) {
      result.spotWords += 1;
      continue;
    }
    const item = itemStateOf(state, userId, key);
    // 池内还没建行的词是今日待引入的新词；今天新建的也算新词，其余是旧词
    if (item === undefined || item.createdDay === day) {
      result.newWords += 1;
    } else {
      result.oldWords += 1;
    }
  }
  return result;
}

// 薄弱项：分数为负（未毕业的词）。分数为负优先级高于待学习/待复习。
function weakItemOf(item: ItemState): boolean {
  return graduationScoreOf(item) < 0;
}

// 薄弱项计数：与记录页筛选同一口径（分数为负）
export function weakCount(state: AppState, userId: string, disabled: string[], day: string = ''): number {
  let count = 0;
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    if (weakItemOf(item)) {
      count += 1;
    }
  }
  return count;
}

interface WeakPick {
  key: string;
  fail: number;
}

// 弱项练习的取词：分数最低（负得最多）的优先，其次按词形稳定排序。
// 已毕业但抽查分为负的词也算薄弱项（首页三档把它们计入薄弱），这里必须一起取，
// 否则会出现「显示有薄弱项、点进去却没有」的口径不一致。
export function weakWordKeys(state: AppState, userId: string, disabled: string[], limit: number,
  day: string = ''): string[] {
  const picked: WeakPick[] = [];
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    if (!weakItemOf(item)) {
      continue;
    }
    picked.push({ key: item.wordKey, fail: graduationScoreOf(item) });
  }
  for (const word of state.graduatedWords) {
    if (word.userId !== userId || word.graduated !== 1) {
      continue;
    }
    const score = graduationScoreOf(word);
    if (!(score < 0)) {
      continue;
    }
    picked.push({ key: word.wordKey, fail: score });
  }
  picked.sort((a: WeakPick, b: WeakPick) => {
    if (a.fail !== b.fail) {
      return a.fail - b.fail;
    }
    return a.key.localeCompare(b.key);
  });
  const keys: string[] = [];
  for (const pick of picked) {
    if (keys.length >= limit) {
      break;
    }
    keys.push(pick.key);
  }
  return keys;
}

// 三个子集按分数划分，不看毕业标记：
//   已毕业 = 词且分数 ≥ 100（音标不毕业，不参与）
//   未毕业 = 池内项 − 已毕业（含负分项，薄弱是它的子集）
//   薄弱   = 未毕业且分数 < 0
export function filterEntries(list: PoolEntry[], mode: string): PoolEntry[] {
  if (mode === POOL_GRADUATED) {
    return list.filter((entry: PoolEntry) => entry.kind !== ItemKind.PHONEME &&
      entry.score >= SCORE_MAX);
  }
  if (mode === POOL_ERROR) {
    return list.filter((entry: PoolEntry) => entry.score < 0);
  }
  if (mode === POOL_OTHER) {
    // 音标没有毕业一说，始终留在未毕业里
    return list.filter((entry: PoolEntry) => entry.kind === ItemKind.PHONEME ||
      entry.score < SCORE_MAX);
  }
  return list.slice();
}

// 练习时间倒序（记录页默认排序）：练过的在前、按 lastAt 降序，未学过的排尾，再按库内顺序。
// 全部模式下当天毕业的行整体沉底。
export function sortEntries(list: PoolEntry[], mode: string, libraryOrder: string[]): PoolEntry[] {
  const sorted = list.slice();
  const rank: Map<string, number> = rankMap(libraryOrder);
  const isAll = mode === POOL_ALL;
  sorted.sort((a: PoolEntry, b: PoolEntry) => {
    if (isAll) {
      const aGraduated = a.source === POOL_SOURCE_GRAD_TODAY;
      const bGraduated = b.source === POOL_SOURCE_GRAD_TODAY;
      if (aGraduated !== bGraduated) {
        return aGraduated ? 1 : -1;
      }
    }
    const aFresh = a.lastAt === 0;
    const bFresh = b.lastAt === 0;
    if (aFresh !== bFresh) {
      return aFresh ? 1 : -1;
    }
    if (!aFresh && a.lastAt !== b.lastAt) {
      return b.lastAt - a.lastAt;
    }
    return tieBreak(a, b, rank);
  });
  return sorted;
}

// 分数倒序（记录页排序开关选中时）：分数高的在前，同分按最近练习时间，再按库内顺序
export function sortByScoreDesc(list: PoolEntry[], libraryOrder: string[]): PoolEntry[] {
  const sorted = list.slice();
  const rank: Map<string, number> = rankMap(libraryOrder);
  sorted.sort((a: PoolEntry, b: PoolEntry) => {
    if (a.score !== b.score) {
      return b.score - a.score;
    }
    if (a.lastAt !== b.lastAt) {
      return b.lastAt - a.lastAt;
    }
    return tieBreak(a, b, rank);
  });
  return sorted;
}

// 库内顺序：词库按单元摊开后的位置，不在库里（如纯音标）排尾
function rankMap(libraryOrder: string[]): Map<string, number> {
  const rank: Map<string, number> = new Map<string, number>();
  for (let i = 0; i < libraryOrder.length; i++) {
    if (!rank.has(libraryOrder[i])) {
      rank.set(libraryOrder[i], i);
    }
  }
  return rank;
}

function tieBreak(a: PoolEntry, b: PoolEntry, rank: Map<string, number>): number {
  const rankA = rank.get(a.key);
  const rankB = rank.get(b.key);
  const ra = rankA === undefined ? RANK_MISSING : rankA;
  const rb = rankB === undefined ? RANK_MISSING : rankB;
  if (ra !== rb) {
    return ra - rb;
  }
  return a.key.localeCompare(b.key);
}

// 库内顺序：当前用户的词库按单元摊开，去重后保留首次出现的位置
// 用 Set 去重：词库上万词时 includes 是 O(n²)，渲染期调用会卡
export function libraryOrderOf(state: AppState, userId: string): string[] {
  const order: string[] = [];
  const seen: Set<string> = new Set<string>();
  for (const library of userLibraries(state, userId)) {
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        const key = normWord(spelling);
        if (key.length > 0 && !seen.has(key)) {
          seen.add(key);
          order.push(key);
        }
      }
    }
  }
  return order;
}

// 记录页搜索框的本地过滤：大小写不敏感的子串匹配；空查询（或纯空白）不过滤
export function matchesQuery(text: string, query: string): boolean {
  const needle = query.trim().toLowerCase();
  if (needle.length === 0) {
    return true;
  }
  return text.toLowerCase().indexOf(needle) >= 0;
}

// 无查询时直接返回原数组，避免每次 refresh 都复制一份万级列表
export function filterByQuery(entries: PoolEntry[], query: string): PoolEntry[] {
  if (query.trim().length === 0) {
    return entries;
  }
  return entries.filter((entry: PoolEntry) => matchesQuery(entry.key, query));
}

export function filterTargetsByQuery(items: CardTarget[], query: string): CardTarget[] {
  if (query.trim().length === 0) {
    return items;
  }
  return items.filter((item: CardTarget) => matchesQuery(item.key, query));
}
