import { ipaPhonemes } from '../data/PhonemeData';

// 词形 → 原始音标；由调用方用词典实现，纯逻辑层不反向依赖词典数据
export interface IpaSource {
  ipaOf(word: string): string;
}

// 有可能跨音节被误合并的辅音簇。元音类多符号音标不存在这个问题：
// 短语在音标里带空格，复合词后半又多以辅音开头，凑不出相邻元音对
const CLUSTERS: string[] = ['tʃ', 'dʒ', 'tr', 'dr', 'ts', 'dz'];

// 弱读音节词尾：-tery / -tory 里 t 属前一音节；-try 才是真 onset（ge·om·e·try）
const WEAK_TAILS: string[] = ['tery', 'tory', 'tary', 'tury', 'tsy'];

// 拼写能切成两个词，但真实音节不是那回事：以音节为准，不拆
// cartridge = car|tridge、portray = por|tray、wardrobe = war|drobe
const KEEP_CLUSTER: string[] = ['cartridge', 'portray', 'wardrobe'];

// 拼写是复合词但后半不是词典词，无法靠切分证明边界
const FORCE_SPLIT: string[] = ['switzerland'];

function isCluster(symbol: string): boolean {
  return CLUSTERS.includes(symbol);
}

// 把簇展开成两个单符号，便于和分词后的切分结果逐位比对
function expandedOf(tokens: string[]): string[] {
  const out: string[] = [];
  for (const token of tokens) {
    if (isCluster(token)) {
      out.push(token.substring(0, 1));
      out.push(token.substring(1));
    } else {
      out.push(token);
    }
  }
  return out;
}

function matchesAt(part: string[], whole: string[], pos: number): boolean {
  if (pos + part.length > whole.length) {
    return false;
  }
  for (let i = 0; i < part.length; i++) {
    if (whole[pos + i] !== part[i]) {
      return false;
    }
  }
  return true;
}

// 把拼写切成若干已知词，只接受切出的音标序列与整词完全一致的方案。
// 一致才说明这条音标串确实是这几个词素的拼接，边界位置可信
class SegmentSearch {
  word: string;
  whole: string[];
  source: IpaSource;
  marks: Set<number> = new Set<number>();
  found: boolean = false;

  constructor(word: string, whole: string[], source: IpaSource) {
    this.word = word.toLowerCase();
    this.whole = whole;
    this.source = source;
  }

  run(): Set<number> {
    this.walk(0, 0, 0);
    return this.marks;
  }

  private walk(start: number, pos: number, depth: number): boolean {
    if (this.found || depth > 4) {
      return false;
    }
    for (let end = start + 2; end <= this.word.length; end++) {
      const part = this.word.substring(start, end);
      const ipa = this.source.ipaOf(part);
      if (ipa.length === 0) {
        continue;
      }
      const tokens = expandedOf(ipaPhonemes(ipa));
      if (!matchesAt(tokens, this.whole, pos)) {
        continue;
      }
      const next = pos + tokens.length;
      if (end === this.word.length) {
        // 至少要切成两段，否则等于没切
        if (depth >= 1 && next === this.whole.length) {
          this.found = true;
          return true;
        }
        continue;
      }
      if (this.walk(end, next, depth + 1)) {
        this.marks.add(next);
        return true;
      }
    }
    return false;
  }
}

// 弱读音节规则：词尾是 -tery/-tory 这类，簇后只剩一个元音时拆开
function weakTailSplit(word: string, cluster: string, index: number, total: number): boolean {
  const w = word.toLowerCase();
  if (FORCE_SPLIT.includes(w) && (cluster === 'tr' || cluster === 'ts')) {
    return true;
  }
  let tail = false;
  for (const suffix of WEAK_TAILS) {
    if (w.endsWith(suffix)) {
      tail = true;
    }
  }
  if (!tail || (cluster !== 'tr' && cluster !== 'ts')) {
    return false;
  }
  return index === total - 2;
}

// 分词后再按词素边界拆分被误合并的辅音簇；没有簇的词直接原样返回
export function phonemesForWord(word: string, ipa: string, source: IpaSource, usField: boolean = false): string[] {
  const tokens = ipaPhonemes(ipa, usField);
  if (KEEP_CLUSTER.includes(word.toLowerCase())) {
    return tokens;
  }
  let clustered = false;
  for (const token of tokens) {
    if (isCluster(token)) {
      clustered = true;
    }
  }
  if (!clustered) {
    return tokens;
  }
  const whole = expandedOf(tokens);
  const marks = new SegmentSearch(word, whole, source).run();
  const result: string[] = [];
  let offset = 0;
  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i];
    if (isCluster(token)) {
      if (marks.has(offset + 1) || weakTailSplit(word, token, i, tokens.length)) {
        result.push(token.substring(0, 1));
        result.push(token.substring(1));
        offset += 2;
        continue;
      }
      offset += 2;
      result.push(token);
      continue;
    }
    result.push(token);
    offset += 1;
  }
  return result;
}

export function wordHasPhoneme(word: string, ipa: string, symbol: string, source: IpaSource): boolean {
  return phonemesForWord(word, ipa, source).includes(symbol);
}
