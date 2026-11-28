import { DictEntry, normWord } from '../model/Models';
import { LookupResult } from './DictionaryLookup';

// 搜索命中的来源
export const SEARCH_USER: string = 'user';
export const SEARCH_SYSTEM: string = 'system';
export const SEARCH_ONLINE: string = 'online';

export interface SearchHit {
  source: string;
  // 视图直接读，不再自己推一遍来源
  system: boolean;
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
}

// 内置词连同它的修改副本（带 origin）都算系统词条；
// 只按 builtin 判断会把「改过的内置词」错标成用户自建
export function isSystemEntry(entry: DictEntry): boolean {
  if (entry.builtin) {
    return true;
  }
  return entry.origin !== undefined && entry.origin.length > 0;
}

function hitOfEntry(entry: DictEntry, source: string): SearchHit {
  const system = isSystemEntry(entry);
  return {
    source: source,
    system: system,
    word: entry.word,
    ipa: entry.ipa,
    ipaUs: entry.ipaUs,
    pos: entry.pos,
    meaning: entry.meaning,
    meaningCn: entry.meaningCn,
    example: entry.example
  };
}

// 0 = 完全匹配，1 = 前缀，2 = 包含，-1 = 不匹配
function rankOf(key: string, query: string): number {
  if (key === query) {
    return 0;
  }
  if (key.indexOf(query) === 0) {
    return 1;
  }
  if (key.indexOf(query) >= 0) {
    return 2;
  }
  return -1;
}

// 本地检索：用户自建词在前、系统词条在后；各自内部按 完全匹配 > 前缀 > 包含，
// 同档保持词典原顺序。线性扫描（万条量级），调用方必须缓存结果，不要放进渲染期。
export function localSearch(entries: DictEntry[], query: string, limit: number): SearchHit[] {
  const q = normWord(query);
  const result: SearchHit[] = [];
  if (q.length === 0 || limit <= 0) {
    return result;
  }
  const userExact: SearchHit[] = [];
  const userPrefix: SearchHit[] = [];
  const userPart: SearchHit[] = [];
  const sysExact: SearchHit[] = [];
  const sysPrefix: SearchHit[] = [];
  const sysPart: SearchHit[] = [];
  for (const entry of entries) {
    const key = normWord(entry.word);
    if (key.length === 0) {
      continue;
    }
    const rank = rankOf(key, q);
    if (rank < 0) {
      continue;
    }
    const hit = hitOfEntry(entry, isSystemEntry(entry) ? SEARCH_SYSTEM : SEARCH_USER);
    if (rank === 0) {
      if (hit.system) {
        sysExact.push(hit);
      } else {
        userExact.push(hit);
      }
    } else if (rank === 1) {
      if (hit.system) {
        sysPrefix.push(hit);
      } else {
        userPrefix.push(hit);
      }
    } else {
      if (hit.system) {
        sysPart.push(hit);
      } else {
        userPart.push(hit);
      }
    }
  }
  const groups: SearchHit[][] = [userExact, userPrefix, userPart, sysExact, sysPrefix, sysPart];
  for (const group of groups) {
    for (const hit of group) {
      if (result.length >= limit) {
        return result;
      }
      result.push(hit);
    }
  }
  return result;
}

export function hitFromOnline(result: LookupResult): SearchHit {
  return {
    source: SEARCH_ONLINE,
    system: false,
    word: result.word,
    ipa: result.ipa,
    ipaUs: result.ipaUs,
    pos: result.pos,
    meaning: result.meaning,
    meaningCn: result.meaningCn,
    example: result.example
  };
}

// 在线结果是否够格直接落库：至少一个音标 + 至少一种释义，与 WordLookupDialog 的保存门槛一致
export function canAddDirectly(hit: SearchHit): boolean {
  const hasIpa = hit.ipa.trim().length > 0 || hit.ipaUs.trim().length > 0;
  const en = hit.meaning.trim();
  const hasMeaning = (en.length > 0 && en.toUpperCase() !== 'N/A') || hit.meaningCn.trim().length > 0;
  return hasIpa && hasMeaning;
}

// 本地命中但缺音标或缺释义时，值得再问一次在线
export function needsLookup(hit: SearchHit): boolean {
  const hasIpa = hit.ipa.trim().length > 0 || hit.ipaUs.trim().length > 0;
  const en = hit.meaning.trim();
  const hasMeaning = (en.length > 0 && en.toUpperCase() !== 'N/A') || hit.meaningCn.trim().length > 0;
  return !hasIpa || !hasMeaning;
}
