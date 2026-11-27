import { AppState, CardTarget, GraduatedWord, ItemKind, PhonemeState } from '../model/Models';
import { normWord } from '../model/Models';
import { userLibraries } from './Scheduler';

// 池内条目的来源，用于行内标识与排查
export const POOL_SOURCE_UNFINISHED: string = 'unfinished';
export const POOL_SOURCE_PHONEME: string = 'phoneme';
export const POOL_SOURCE_SPOT: string = 'spot';
export const POOL_SOURCE_RECHECK: string = 'recheck';

// 过滤模式
export const POOL_ALL: string = 'all';
export const POOL_ERROR: string = 'error';
export const POOL_OTHER: string = 'other';

// 库内顺序排尾用的哨兵，避免依赖 Number.MAX_SAFE_INTEGER
const RANK_MISSING: number = 1e9;

export interface PoolEntry {
  kind: ItemKind;
  key: string;
  source: string;
  errorCount: number;
  correctCount: number;
  lastAt: number;
}

function entryId(kind: ItemKind, key: string): string {
  return `${kind}|${key}`;
}

function errorOf(value: number | undefined): number {
  return value === undefined || value < 0 ? 0 : value;
}

// 学习池：未毕业词 + 当天音标集合 + 今天抽查过的词 + 待补考词
export function poolEntries(state: AppState, userId: string, dayPhonemes: string[],
  dayStart: number, dayEnd: number): PoolEntry[] {
  const entries: PoolEntry[] = [];
  const seen: Set<string> = new Set<string>();

  const push = (entry: PoolEntry): void => {
    const id = entryId(entry.kind, entry.key);
    if (seen.has(id)) {
      return;
    }
    seen.add(id);
    entries.push(entry);
  };

  // 补考优先于抽查，同一词不会同时是两者
  for (const word of state.graduatedWords) {
    if (word.userId !== userId) {
      continue;
    }
    const lastAt = word.lastCheckAt > 0 ? word.lastCheckAt : word.graduatedAt;
    if (word.pendingRecheck === 1) {
      push({
        kind: ItemKind.WORD, key: word.wordKey, source: POOL_SOURCE_RECHECK,
        errorCount: errorOf(word.errorCount), correctCount: errorOf(word.correctCount), lastAt: lastAt
      });
      continue;
    }
    if (word.graduated === 1 && word.lastCheckAt >= dayStart && word.lastCheckAt < dayEnd) {
      push({
        kind: ItemKind.WORD, key: word.wordKey, source: POOL_SOURCE_SPOT,
        errorCount: errorOf(word.errorCount), correctCount: errorOf(word.correctCount), lastAt: lastAt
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
      lastAt: current ? current.lastAt : 0
    });
  }

  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    push({
      kind: ItemKind.WORD, key: item.wordKey, source: POOL_SOURCE_UNFINISHED,
      errorCount: errorOf(item.errorCount), correctCount: errorOf(item.correctCount), lastAt: item.lastAt
    });
  }

  return entries;
}

// 供上面的 find 复用的最小形状

export function filterEntries(list: PoolEntry[], mode: string): PoolEntry[] {
  if (mode === POOL_ERROR) {
    return list.filter((entry: PoolEntry) => entry.errorCount > 0);
  }
  if (mode === POOL_OTHER) {
    return list.filter((entry: PoolEntry) => entry.errorCount === 0);
  }
  return list.slice();
}

function libraryRank(libraryOrder: string[], key: string): number {
  const index = libraryOrder.indexOf(key);
  return index < 0 ? RANK_MISSING : index;
}

// 出错模式按计数倒序；其余按学练时间倒序，未学过的排尾并按库内顺序
export function sortEntries(list: PoolEntry[], mode: string, libraryOrder: string[]): PoolEntry[] {
  const sorted = list.slice();
  sorted.sort((a: PoolEntry, b: PoolEntry) => {
    if (mode === POOL_ERROR) {
      if (a.errorCount !== b.errorCount) {
        return b.errorCount - a.errorCount;
      }
      if (a.lastAt !== b.lastAt) {
        return b.lastAt - a.lastAt;
      }
      return a.key.localeCompare(b.key);
    }
    const aFresh = a.lastAt === 0;
    const bFresh = b.lastAt === 0;
    if (aFresh !== bFresh) {
      return aFresh ? 1 : -1;
    }
    if (!aFresh && a.lastAt !== b.lastAt) {
      return b.lastAt - a.lastAt;
    }
    const ra = libraryRank(libraryOrder, a.key);
    const rb = libraryRank(libraryOrder, b.key);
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

// 当天毕业的词，按毕业时间倒序
export function graduatedToday(state: AppState, userId: string,
  dayStart: number, dayEnd: number): CardTarget[] {
  const rows = state.graduatedWords.filter((word: GraduatedWord) => word.userId === userId &&
    word.graduated === 1 && word.graduatedAt >= dayStart && word.graduatedAt < dayEnd);
  rows.sort((a: GraduatedWord, b: GraduatedWord) => {
    if (a.graduatedAt !== b.graduatedAt) {
      return b.graduatedAt - a.graduatedAt;
    }
    return a.wordKey.localeCompare(b.wordKey);
  });
  const items: CardTarget[] = [];
  for (const word of rows) {
    items.push({ kind: ItemKind.WORD, key: word.wordKey });
  }
  return items;
}
