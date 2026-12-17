import { DictEntry } from '../model/Models';
import { PHONEMES, exampleMatchesUk, exampleMatchesUs } from '../data/PhonemeData';
import { needsUsIpaReview } from '../data/IpaUsReview';
import { dictionaryIndexFor } from './DictionaryIndex';

// 每种拼写目标留这么多个；某个拼写在本词库里凑不够时，缺额转给别的拼写，
// 但任何拼写最多不超过上限。每个音标的总量固定为「拼写组合数 × 总量系数」。
export const PER_SPELLING_TARGET: number = 6;
export const PER_SPELLING_MAX: number = 10;
export const TOTAL_FACTOR: number = 6;

export const INDEX_VERSION: number = 2;

// 音标 -> 拼写 -> 例词。词按「简单优先」（词短优先，同长按字母序）排好
export type PhonemeIndex = Map<string, Map<string, string[]>>;

export interface PhonemeIndexRow {
  symbol: string;
  spelling: string;
  words: string[];
}

export interface PhonemeIndexPayload {
  version: number;
  rows: PhonemeIndexRow[];
}

// 例词只取小写普通单词：跳过 "(be) bound to (do)"、"Alan Turing"
// 这类说明性短语与专有名词，它们在字母序里永远排在最前面
export function isExampleWord(word: string): boolean {
  if (word.length < 2 || word.length > 20) {
    return false;
  }
  for (let i = 0; i < word.length; i++) {
    const code = word.charCodeAt(i);
    if (code === 45 || code === 39) {
      continue;
    }
    if (code < 97 || code > 122) {
      return false;
    }
  }
  return true;
}

// 能进音标索引的词：比示例词更严，排掉 "-ish"、"a-f"、"o'" 这类词缀写法，
// 以及 qv / bmx 这种没元音字母的缩写
const VOWELS: string = 'aeiouy';

export function isIndexWord(word: string): boolean {
  if (!isExampleWord(word)) {
    return false;
  }
  let hasVowel = false;
  for (let i = 0; i < word.length; i++) {
    const ch = word.charAt(i);
    if (ch === '-') {
      return false;
    }
    if (ch === '\'') {
      return false;
    }
    if (VOWELS.indexOf(ch) >= 0) {
      hasVowel = true;
    }
  }
  return hasVowel;
}

// 拼写是否出现在这个词里；"i-e" 这种分写规则按顺序匹配
export function matchesSpelling(word: string, spelling: string): boolean {
  if (spelling.indexOf('-') < 0) {
    return word.indexOf(spelling) >= 0;
  }
  const parts: string[] = spelling.split('-');
  let at = 0;
  for (const part of parts) {
    const found = word.indexOf(part, at);
    if (found < 0) {
      return false;
    }
    at = found + part.length;
  }
  return true;
}

function compareText(a: string, b: string): number {
  const limit = Math.min(a.length, b.length);
  for (let i = 0; i < limit; i++) {
    const diff = a.charCodeAt(i) - b.charCodeAt(i);
    if (diff !== 0) {
      return diff;
    }
  }
  return a.length - b.length;
}

function simplerThan(a: string, b: string): boolean {
  if (a.length !== b.length) {
    return a.length < b.length;
  }
  return compareText(a, b) < 0;
}

// 桶内排序：教材层级优先，同级再按「词短优先、同长按字母序」
class IndexBuilder {
  private index: PhonemeIndex = emptyPhonemeIndex();
  private ranks: Map<string, number> | null = null;

  constructor(ranks: Map<string, number> | null) {
    this.ranks = ranks;
  }

  rankOf(word: string): number {
    if (this.ranks === null) {
      return 0;
    }
    const rank = this.ranks.get(word);
    return rank === undefined ? 99 : rank;
  }

  private better(a: string, b: string): boolean {
    const ra = this.rankOf(a);
    const rb = this.rankOf(b);
    if (ra !== rb) {
      return ra < rb;
    }
    return simplerThan(a, b);
  }

  private offer(bucket: string[], word: string): void {
    if (bucket.indexOf(word) >= 0) {
      return;
    }
    if (bucket.length >= PER_SPELLING_MAX) {
      if (!this.better(word, bucket[bucket.length - 1])) {
        return;
      }
      bucket.pop();
    }
    let at = bucket.length;
    for (let i = 0; i < bucket.length; i++) {
      if (this.better(word, bucket[i])) {
        at = i;
        break;
      }
    }
    bucket.splice(at, 0, word);
  }

  // 单条词条的贡献：美式或英式任一侧命中即可进候选池，取舍留给运行时的两段式校验
  offerEntry(entry: DictEntry): void {
    const word = entry.word;
    if (!isIndexWord(word)) {
      return;
    }
    for (const info of PHONEMES) {
      const usHit = !needsUsIpaReview(word, entry.ipaUs) &&
        exampleMatchesUs(entry.ipa, entry.ipaUs, info.symbol);
      if (!usHit && !exampleMatchesUk(entry.ipa, info.symbol)) {
        continue;
      }
      const per = this.index.get(info.symbol);
      if (per === undefined) {
        continue;
      }
      for (const spelling of info.spellings) {
        if (!matchesSpelling(word, spelling)) {
          continue;
        }
        const bucket = per.get(spelling);
        if (bucket !== undefined) {
          this.offer(bucket, word);
        }
      }
    }
  }

  finish(): PhonemeIndex {
    return finalizePhonemeIndex(this.index);
  }
}

export function emptyPhonemeIndex(): PhonemeIndex {
  const index: PhonemeIndex = new Map<string, Map<string, string[]>>();
  for (const info of PHONEMES) {
    const per: Map<string, string[]> = new Map<string, string[]>();
    for (const spelling of info.spellings) {
      per.set(spelling, []);
    }
    index.set(info.symbol, per);
  }
  return index;
}

// 按配额裁剪：每拼写先拿目标数，缺额按「当前最少者优先」补给还有余量的拼写
function pickForPhoneme(per: Map<string, string[]>, spellings: string[]): Map<string, string[]> {
  const quota: Map<string, number> = new Map<string, number>();
  let count = 0;
  for (const spelling of spellings) {
    const bucket = per.get(spelling);
    const available = bucket === undefined ? 0 : bucket.length;
    const want = Math.min(PER_SPELLING_TARGET, available);
    quota.set(spelling, want);
    count += want;
  }
  const total = spellings.length * TOTAL_FACTOR;
  while (count < total) {
    let best: string = '';
    let bestQuota = 0;
    for (const spelling of spellings) {
      const current = quota.get(spelling);
      const q = current === undefined ? 0 : current;
      if (q >= PER_SPELLING_MAX) {
        continue;
      }
      const bucket = per.get(spelling);
      const available = bucket === undefined ? 0 : bucket.length;
      if (q >= available) {
        continue;
      }
      if (best.length === 0 || q < bestQuota) {
        best = spelling;
        bestQuota = q;
      }
    }
    if (best.length === 0) {
      break;
    }
    quota.set(best, bestQuota + 1);
    count += 1;
  }
  // 跨拼写轮转输出：直接按拼写顺序排会让示例词全落在第一个拼写上
  const out: Map<string, string[]> = new Map<string, string[]>();
  const cursors: Map<string, number> = new Map<string, number>();
  for (const spelling of spellings) {
    out.set(spelling, []);
    cursors.set(spelling, 0);
  }
  let progressed = true;
  while (progressed) {
    progressed = false;
    for (const spelling of spellings) {
      const current = quota.get(spelling);
      const limit = current === undefined ? 0 : current;
      const cursor = cursors.get(spelling);
      const at = cursor === undefined ? 0 : cursor;
      if (at >= limit) {
        continue;
      }
      const bucket = per.get(spelling);
      if (bucket === undefined || at >= bucket.length) {
        continue;
      }
      const list = out.get(spelling);
      if (list !== undefined) {
        list.push(bucket[at]);
      }
      cursors.set(spelling, at + 1);
      progressed = true;
    }
  }
  return out;
}

export function finalizePhonemeIndex(index: PhonemeIndex): PhonemeIndex {
  const out: PhonemeIndex = new Map<string, Map<string, string[]>>();
  for (const info of PHONEMES) {
    const per = index.get(info.symbol);
    if (per === undefined) {
      continue;
    }
    out.set(info.symbol, pickForPhoneme(per, info.spellings));
  }
  return out;
}

export function buildPhonemeIndex(entries: DictEntry[], ranks: Map<string, number> | null = null): PhonemeIndex {
  const builder = new IndexBuilder(ranks);
  for (const entry of entries) {
    builder.offerEntry(entry);
  }
  return builder.finish();
}

// 分片构建这条路走不通：这个运行时下 setTimeout 不让出主线程，仍然是 THREAD_BLOCK。
// 索引改成构建期产物（scripts/build-phoneme-index.py），运行时只读 JSON。

// 跨拼写轮转展平，供出题和示例词直接取用。
// 同一个词可能同时落在多个拼写里（fish 的 s 和 sh），展平时去重
export function flatWordsForSymbol(index: PhonemeIndex, symbol: string): string[] {
  const per = index.get(symbol);
  if (per === undefined) {
    return [];
  }
  const order: string[] = [];
  per.forEach((words: string[], spelling: string) => {
    order.push(spelling);
  });
  const out: string[] = [];
  const seen: Set<string> = new Set<string>();
  let progressed = true;
  let round = 0;
  while (progressed) {
    progressed = false;
    for (const spelling of order) {
      const words = per.get(spelling);
      if (words === undefined || round >= words.length) {
        continue;
      }
      const word = words[round];
      if (seen.has(word)) {
        continue;
      }
      seen.add(word);
      out.push(word);
      progressed = true;
    }
    round += 1;
  }
  return out;
}

// 随包索引：候选由构建期脚本生成，运行时只做精确校验与配额裁剪。
// 两份实现不需要完全一致：生成器偏松的候选会被下面当场滤掉，偏严只是少几个例词
export function parsePhonemeIndexAsset(raw: string): PhonemeIndex | null {
  if (raw.length === 0) {
    return null;
  }
  let payload: PhonemeIndexPayload;
  try {
    payload = JSON.parse(raw) as PhonemeIndexPayload;
  } catch (error) {
    return null;
  }
  if (payload === null || payload === undefined || payload.version !== INDEX_VERSION) {
    return null;
  }
  const rows = payload.rows;
  if (rows === undefined || rows === null || !Array.isArray(rows)) {
    return null;
  }
  const index: PhonemeIndex = new Map<string, Map<string, string[]>>();
  for (const row of rows) {
    if (row === undefined || row === null) {
      continue;
    }
    let per = index.get(row.symbol);
    if (per === undefined) {
      per = new Map<string, string[]>();
      index.set(row.symbol, per);
    }
    per.set(row.spelling, row.words === undefined || row.words === null ? [] : row.words);
  }
  if (index.size === 0) {
    return null;
  }
  return index;
}

// 构建期索引本体：与词典数组解耦，词典增删改后用它重新挂载，避免索引永久失效
let parsedIndex: PhonemeIndex | null = null;
// 进程内共享索引，按词典数组的引用与长度失效
let sharedIndex: PhonemeIndex | null = null;
let sharedEntries: DictEntry[] | null = null;
let sharedLength: number = -1;
// 校验并裁剪后的结果，按音标缓存：每个音标只需校验几十个词
let validatedBySymbol: Map<string, string[]> = new Map<string, string[]>();
// 全部候选词的并集，给音标题当干扰项池：干扰项也得是教材级别的简单词
let poolCache: string[] | null = null;

export function installPhonemeIndex(entries: DictEntry[], index: PhonemeIndex): void {
  parsedIndex = index;
  sharedIndex = index;
  sharedEntries = entries;
  sharedLength = entries.length;
  validatedBySymbol = new Map<string, string[]>();
  poolCache = null;
}

export function clearPhonemeIndex(): void {
  parsedIndex = null;
  sharedIndex = null;
  sharedEntries = null;
  sharedLength = -1;
  validatedBySymbol = new Map<string, string[]>();
  poolCache = null;
}

export function phonemeIndexFor(entries: DictEntry[]): PhonemeIndex | null {
  if (sharedIndex === null) {
    return null;
  }
  if (entries !== sharedEntries || entries.length !== sharedLength) {
    // 词典被替换或增删：用同一份构建期索引重新挂载，
    // wordsForSymbol 的精确校验会排掉已改动的词，不会给出过期例词
    if (parsedIndex === null) {
      return null;
    }
    sharedEntries = entries;
    sharedLength = entries.length;
    validatedBySymbol = new Map<string, string[]>();
    poolCache = null;
  }
  return sharedIndex;
}

function spellingsFor(symbol: string): string[] {
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      return info.spellings;
    }
  }
  return [];
}

// 专用例词：PHONEMES.examples 里人工核对过的清单，只保留词库里还存在的词。
// 词条被删或改名时这里会自然过滤掉，不会给出查不到释义的例词
function curatedExamplesFor(entries: DictEntry[], symbol: string): string[] {
  let examples: string[] | undefined = undefined;
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      examples = info.examples;
      break;
    }
  }
  if (examples === undefined || examples.length === 0) {
    return [];
  }
  const dict = dictionaryIndexFor(entries);
  const out: string[] = [];
  for (const word of examples) {
    if (out.indexOf(word) >= 0 || dict.find(word) === undefined) {
      continue;
    }
    out.push(word);
  }
  return out;
}

// 取某个音标的例词：随包候选 → 按口音精确校验 → 按配额裁剪，结果按口音+音标缓存。
// 美式先收美式字段里真有这个符号的词，没有才退回英式；英式只认英式字段，
// 否则 ɒ 与 ɑː 会互相串词（hot 的英式是 ɒ，不是 ɑː）。
// 校验会排掉词典改过的词（词条被删、音标被修），所以附带的索引永远不会给出错误答案
export function wordsForSymbol(entries: DictEntry[], symbol: string, accent: string = 'us'): string[] {
  const source = phonemeIndexFor(entries);
  if (source === null) {
    return [];
  }
  const accentKey = accent === 'uk' ? 'uk' : 'us';
  const cacheKey = `${accentKey}|${symbol}`;
  const cached = validatedBySymbol.get(cacheKey);
  if (cached !== undefined) {
    return cached.slice();
  }
  // 专用例词优先：破擦音这类按拼写容易误判的音标直接走人工核对过的清单，
  // 也顺手绕开「每拼写 × 配额」的总量上限（tr / dr / ts / dz 只有一个拼写，配额只有 6 个）
  const curated = curatedExamplesFor(entries, symbol);
  if (curated.length > 0) {
    validatedBySymbol.set(cacheKey, curated);
    return curated.slice();
  }
  const per = source.get(symbol);
  if (per === undefined) {
    return [];
  }
  const dict = dictionaryIndexFor(entries);
  const spellings = spellingsFor(symbol);
  const collect = (byUs: boolean): Map<string, string[]> => {
    const buckets: Map<string, string[]> = new Map<string, string[]>();
    for (const spelling of spellings) {
      const candidates = per.get(spelling);
      const kept: string[] = [];
      if (candidates !== undefined) {
        for (const word of candidates) {
          if (!isIndexWord(word) || !matchesSpelling(word, spelling)) {
            continue;
          }
          const entry = dict.find(word);
          if (entry === undefined) {
            continue;
          }
          if (byUs) {
            // 美式音标已知有噪声的词不当例词，否则会显示成错误答案
            if (needsUsIpaReview(word, entry.ipaUs)) {
              continue;
            }
            if (!exampleMatchesUs(entry.ipa, entry.ipaUs, symbol)) {
              continue;
            }
          } else if (!exampleMatchesUk(entry.ipa, symbol)) {
            continue;
          }
          kept.push(word);
        }
      }
      buckets.set(spelling, kept);
    }
    return buckets;
  };
  const hasAny = (buckets: Map<string, string[]>): boolean => {
    let any = false;
    buckets.forEach((words: string[]) => {
      if (words.length > 0) {
        any = true;
      }
    });
    return any;
  };
  let buckets = accentKey === 'uk' ? collect(false) : collect(true);
  if (accentKey !== 'uk' && !hasAny(buckets)) {
    buckets = collect(false);
  }
  if (!hasAny(buckets)) {
    return [];
  }
  const single: PhonemeIndex = new Map<string, Map<string, string[]>>();
  single.set(symbol, buckets);
  const flat = flatWordsForSymbol(finalizePhonemeIndex(single), symbol);
  validatedBySymbol.set(cacheKey, flat);
  return flat.slice();
}

// 音标详情页示例词：索引没就绪时返回空数组交给调用方降级
export function indexExampleWords(entries: DictEntry[], symbol: string, count: number,
  accent: string = 'us'): string[] {
  const words = wordsForSymbol(entries, symbol, accent);
  if (words.length === 0) {
    return [];
  }
  return words.length > count ? words.slice(0, count) : words;
}

// 索引里出现过的全部词（未逐音标校验）。音标题的干扰项从这里抽，
// 避免选项里出现 "(be) bound to (do)" 这类词典开头的短语或生僻词
export function indexWordPool(entries: DictEntry[]): string[] {
  const source = phonemeIndexFor(entries);
  if (source === null) {
    return [];
  }
  if (poolCache !== null) {
    return poolCache;
  }
  const seen: Set<string> = new Set<string>();
  const out: string[] = [];
  source.forEach((per: Map<string, string[]>, symbol: string) => {
    per.forEach((words: string[], spelling: string) => {
      for (const word of words) {
        if (seen.has(word)) {
          continue;
        }
        seen.add(word);
        out.push(word);
      }
    });
  });
  poolCache = out;
  return out;
}
