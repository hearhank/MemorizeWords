import { AppState, CardTarget, GraduatedWord, ItemKind, ItemState, PhonemeState, TypeScore } from '../model/Models';
import { normWord } from '../model/Models';
import { emptyRoundScore, roundScoreOf, requiredTypes, RoundScore } from './Score';
import { graduateDaysOf } from './Graduation';
import { PHONEME_MAX_SCORE } from './PhonemePlan';
import { userLibraries } from './Scheduler';

// 池内条目的来源，用于行内标识与排查
export const POOL_SOURCE_UNFINISHED: string = 'unfinished';
export const POOL_SOURCE_PHONEME: string = 'phoneme';
export const POOL_SOURCE_SPOT: string = 'spot';
export const POOL_SOURCE_RECHECK: string = 'recheck';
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
  // 完成度 0–1：单词为毕业进度，音标为掌握程度，毕业行恒为 1
  progress: number;
  // 失败轮次：该词整轮做砸过的次数
  roundFail: number;
  // 薄弱项：出过错，且进度没到「将毕业」阈值
  weak: boolean;
}

function clamp01(value: number): number {
  if (!(value > 0)) {
    return 0;
  }
  return value > 1 ? 1 : value;
}

// 进度的两段权重：题型 75%、天数 25%
const TYPE_WEIGHT: number = 0.75;
const DAY_WEIGHT: number = 0.25;
// 「将毕业」阈值默认 85%，可在设置页调整（70–95，步长 5）
export const NEARING_PERCENT_DEFAULT: number = 85;
export const NEARING_PERCENT_MIN: number = 70;
export const NEARING_PERCENT_MAX: number = 95;
export const NEARING_PERCENT_STEP: number = 5;

// 0–1 的阈值：缺省或越界时回落到 85%
export function nearingThresholdOf(state: AppState): number {
  const value = state.settings.nearingPercent;
  if (value === undefined || value < NEARING_PERCENT_MIN || value > NEARING_PERCENT_MAX) {
    return NEARING_PERCENT_DEFAULT / 100;
  }
  return value / 100;
}

// 毕业进度：题型部分占 75%，天数部分占 25%，两段各自归一后再加权。
// 不用「题型数 + 3 天」等权：那样未毕业时最高只能到 8/9 ≈ 88.9%，
// 「进度 > 90%」永远为空集。75/25 下真正全题型通过且只差最后一天 = 91.7%，
// 而差一天（只有 1 个通过日）只有 83.3%，于是「>90%」恰好等价于「只差最后一天」。
// scores 由调用方按词分组传入：逐条 filter 全表会让池子大时退化成 O(n²)
function wordProgress(item: ItemState | undefined, scores: TypeScore[], disabled: string[],
  threshold: number, requiredDays: number): number {
  const required = requiredTypes(scores, disabled);
  if (required.length === 0) {
    return 0;
  }
  let passed = 0;
  for (const type of required) {
    const score = scores.find((value: TypeScore) => value.type === type);
    if (score && score.passDay !== '') {
      passed += 1;
    }
  }
  const days = item && item.passDays > 0 ? item.passDays : 0;
  const typePart = passed / required.length;
  const dayPart = Math.min(1, days / requiredDays);
  const raw = clamp01(TYPE_WEIGHT * typePart + DAY_WEIGHT * dayPart);
  // 成功轮次不占优时封顶到阈值：保证这类词不会误入待满日。
  // 没有失败记录（fail = 0）不算不占优 —— 否则新字段上线后旧数据全部被封顶
  const rounds = item === undefined ? emptyRoundScore() : roundScoreOf(item);
  const capped = rounds.fail > 0 && rounds.success <= rounds.fail;
  return capped ? Math.min(raw, threshold) : raw;
}

// 「将毕业」判定：抽卡与首页指标共用这一个口径，避免两处阈值跑偏
export function nearingGraduation(item: ItemState, scores: TypeScore[], disabled: string[],
  threshold: number, requiredDays: number): boolean {
  return wordProgress(item, scores, disabled, threshold, requiredDays) > threshold;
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

// 记录页全集：未毕业词 + 当天音标集合 + 今天抽查过的词 + 待补考词 + 当天毕业的词
export function poolEntries(state: AppState, userId: string, dayPhonemes: string[],
  dayStart: number, dayEnd: number, disabled: string[] = []): PoolEntry[] {
  const entries: PoolEntry[] = [];
  const seen: Set<string> = new Set<string>();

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

  // 补考优先于抽查与毕业，同一词不会同时命中多个分支
  for (const word of state.graduatedWords) {
    if (word.userId !== userId) {
      continue;
    }
    const lastAt = word.lastCheckAt > 0 ? word.lastCheckAt : word.graduatedAt;
    if (word.pendingRecheck === 1) {
      push({
        kind: ItemKind.WORD, key: word.wordKey, source: POOL_SOURCE_RECHECK,
        errorCount: errorOf(word.errorCount), correctCount: errorOf(word.correctCount),
        lastAt: lastAt, graduatedAt: 0, progress: 1, roundFail: 0, weak: false
      });
      continue;
    }
    if (word.graduated === 1 && word.graduatedAt >= dayStart && word.graduatedAt < dayEnd) {
      push({
        kind: ItemKind.WORD, key: word.wordKey, source: POOL_SOURCE_GRAD_TODAY,
        errorCount: errorOf(word.errorCount), correctCount: errorOf(word.correctCount),
        lastAt: lastAt, graduatedAt: word.graduatedAt, progress: 1, roundFail: 0, weak: false
      });
      continue;
    }
    if (word.graduated === 1 && word.lastCheckAt >= dayStart && word.lastCheckAt < dayEnd) {
      push({
        kind: ItemKind.WORD, key: word.wordKey, source: POOL_SOURCE_SPOT,
        errorCount: errorOf(word.errorCount), correctCount: errorOf(word.correctCount),
        lastAt: lastAt, graduatedAt: 0, progress: 1, roundFail: 0, weak: false
      });
    }
  }

  for (const symbol of dayPhonemes) {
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
      roundFail: 0, weak: false
    });
  }

  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    const threshold = nearingThresholdOf(state);
    const requiredDays = graduateDaysOf(state.settings);
    const progress = wordProgress(item, scoresOfWord(scoresByKey, item.wordKey), disabled,
      threshold, requiredDays);
    push({
      kind: ItemKind.WORD, key: item.wordKey, source: POOL_SOURCE_UNFINISHED,
      errorCount: errorOf(item.errorCount), correctCount: errorOf(item.correctCount),
      lastAt: item.lastAt, graduatedAt: 0,
      progress: progress,
      roundFail: roundScoreOf(item).fail,
      weak: weakItemOf(item, progress, threshold)
    });
  }

  return entries;
}

// 待毕业进度分布的四档：0–25 / 25–50 / 50–75 / 75–100，左闭右开。
// 最后一档右端闭合：进度恰好 100% 但当天尚未结算的词不能从分布里消失，
// 否则四档之和会小于「未毕业」，两个数字就在同一张卡上互相打脸。
export const PROGRESS_BUCKET_COUNT: number = 4;

export interface ProgressSpread {
  // 四档的待毕业词数，索引 0..3 依次为 0–25 / 25–50 / 50–75 / 75–100
  buckets: number[];
  total: number;
  // 将毕业：必修题型已全部通过、距毕业只差最后一个自然日
  nearing: number;
}

export function emptyProgressSpread(): ProgressSpread {
  const buckets: number[] = [];
  for (let i = 0; i < PROGRESS_BUCKET_COUNT; i++) {
    buckets.push(0);
  }
  return { buckets: buckets, total: 0, nearing: 0 };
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

// 首页状态栏：一次扫描同时给出四档分布与「将毕业」数，口径与记录页进度条一致
export function pendingProgressSpread(state: AppState, userId: string, disabled: string[]): ProgressSpread {
  const spread = emptyProgressSpread();
  const scoresByKey = groupScoresByWord(state, userId);
  const threshold = nearingThresholdOf(state);
  const requiredDays = graduateDaysOf(state.settings);
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    const scores = scoresOfWord(scoresByKey, item.wordKey);
    const progress = wordProgress(item, scores, disabled, threshold, requiredDays);
    spread.buckets[progressBucketIndex(progress)] += 1;
    spread.total += 1;
    if (progress > threshold) {
      spread.nearing += 1;
    }
  }
  return spread;
}

// 薄弱项：出过错（残留错误计数或整轮失败过），且进度还没到「将毕业」阈值。
// 阈值与待满日同源，所以薄弱项与将毕业天然互斥。
function weakItemOf(item: ItemState, progress: number, threshold: number): boolean {
  const rounds: RoundScore = roundScoreOf(item);
  if (item.errorCount <= 0 && rounds.fail <= 0) {
    return false;
  }
  return progress < threshold;
}

export function isWeak(entry: PoolEntry): boolean {
  return entry.weak;
}

// 薄弱项计数：与记录页筛选同一口径
export function weakCount(state: AppState, userId: string, disabled: string[]): number {
  const scoresByKey = groupScoresByWord(state, userId);
  const threshold = nearingThresholdOf(state);
  const requiredDays = graduateDaysOf(state.settings);
  let count = 0;
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    const progress = wordProgress(item, scoresOfWord(scoresByKey, item.wordKey), disabled, threshold, requiredDays);
    if (weakItemOf(item, progress, threshold)) {
      count += 1;
    }
  }
  return count;
}

interface WeakPick {
  key: string;
  fail: number;
}

// 弱项练习的取词：失败轮次多的优先，其次按词形稳定排序
export function weakWordKeys(state: AppState, userId: string, disabled: string[], limit: number): string[] {
  const scoresByKey = groupScoresByWord(state, userId);
  const threshold = nearingThresholdOf(state);
  const requiredDays = graduateDaysOf(state.settings);
  const picked: WeakPick[] = [];
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    const rounds: RoundScore = roundScoreOf(item);
    const progress = wordProgress(item, scoresOfWord(scoresByKey, item.wordKey), disabled, threshold, requiredDays);
    if (!weakItemOf(item, progress, threshold)) {
      continue;
    }
    picked.push({ key: item.wordKey, fail: rounds.fail });
  }
  picked.sort((a: WeakPick, b: WeakPick) => {
    if (a.fail !== b.fail) {
      return b.fail - a.fail;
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

// 三个子集互斥且完备：毕业 ∪ 薄弱 ∪ 其它 = 全集
// 薄弱与其它必须共用 isWeak，否则条目会从两个过滤里同时消失
export function filterEntries(list: PoolEntry[], mode: string): PoolEntry[] {
  if (mode === POOL_GRADUATED) {
    return list.filter((entry: PoolEntry) => entry.source === POOL_SOURCE_GRAD_TODAY);
  }
  if (mode === POOL_ERROR) {
    return list.filter((entry: PoolEntry) => isWeak(entry));
  }
  if (mode === POOL_OTHER) {
    // 写成互补条件：即使计数被写成负数或 NaN，条目也不会从三个过滤里同时消失
    return list.filter((entry: PoolEntry) =>
      entry.source !== POOL_SOURCE_GRAD_TODAY && !isWeak(entry));
  }
  return list.slice();
}

// 出错按计数倒序；毕业按毕业时间倒序；其余按学练时间倒序，未学过的排尾并按库内顺序
// 全部模式下当天毕业的行整体沉底，组内仍按毕业时间倒序
export function sortEntries(list: PoolEntry[], mode: string, libraryOrder: string[]): PoolEntry[] {
  const sorted = list.slice();
  const rank: Map<string, number> = new Map<string, number>();
  for (let i = 0; i < libraryOrder.length; i++) {
    if (!rank.has(libraryOrder[i])) {
      rank.set(libraryOrder[i], i);
    }
  }
  const isError = mode === POOL_ERROR;
  const isOther = mode === POOL_OTHER;
  const isGraduated = mode === POOL_GRADUATED;
  sorted.sort((a: PoolEntry, b: PoolEntry) => {
    if (isGraduated) {
      if (a.graduatedAt !== b.graduatedAt) {
        return b.graduatedAt - a.graduatedAt;
      }
      return a.key.localeCompare(b.key);
    }
    if (isError) {
      if (a.errorCount !== b.errorCount) {
        return b.errorCount - a.errorCount;
      }
      if (a.lastAt !== b.lastAt) {
        return b.lastAt - a.lastAt;
      }
      return a.key.localeCompare(b.key);
    }
    if (!isOther) {
      const aGraduated = a.source === POOL_SOURCE_GRAD_TODAY;
      const bGraduated = b.source === POOL_SOURCE_GRAD_TODAY;
      if (aGraduated !== bGraduated) {
        return aGraduated ? 1 : -1;
      }
      if (aGraduated) {
        if (a.graduatedAt !== b.graduatedAt) {
          return b.graduatedAt - a.graduatedAt;
        }
        return a.key.localeCompare(b.key);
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
    const rankA = rank.get(a.key);
    const rankB = rank.get(b.key);
    const ra = rankA === undefined ? RANK_MISSING : rankA;
    const rb = rankB === undefined ? RANK_MISSING : rankB;
    if (ra !== rb) {
      return ra - rb;
    }
    return a.key.localeCompare(b.key);
  });
  return sorted;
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
