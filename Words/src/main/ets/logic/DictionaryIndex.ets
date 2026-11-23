import { DictEntry, normWord } from '../model/Models';

const LETTER_OTHER: string = '#';

// 首字母分桶：字母统一大写，数字、符号与空词归入 '#'
export function initialOf(word: string): string {
  const text = word.trim();
  if (text.length === 0) {
    return LETTER_OTHER;
  }
  const first = text.charAt(0).toUpperCase();
  if (first.length === 1 && first >= 'A' && first <= 'Z') {
    return first;
  }
  return LETTER_OTHER;
}

// 词典只读索引：规范化拼写 -> 词条，首字母 -> 词条列表；重复拼写保留首次出现的词条
export class DictionaryIndex {
  private byKey: Map<string, DictEntry> = new Map<string, DictEntry>();
  private byLetter: Map<string, DictEntry[]> = new Map<string, DictEntry[]>();

  constructor(entries: DictEntry[]) {
    this.rebuild(entries);
  }

  rebuild(entries: DictEntry[]): void {
    this.byKey.clear();
    this.byLetter.clear();
    for (const entry of entries) {
      const key = normWord(entry.word);
      if (key.length > 0 && !this.byKey.has(key)) {
        this.byKey.set(key, entry);
      }
      // 首字母桶保留全部条目（含重复拼写），与「全部词条」按字母筛选的结果保持一致
      const letter = initialOf(entry.word);
      const bucket = this.byLetter.get(letter);
      if (bucket === undefined) {
        this.byLetter.set(letter, [entry]);
      } else {
        bucket.push(entry);
      }
    }
  }

  size(): number {
    return this.byKey.size;
  }

  find(spelling: string): DictEntry | undefined {
    return this.byKey.get(normWord(spelling));
  }

  // 返回副本，避免调用方改动索引内部列表
  bucket(letter: string): DictEntry[] {
    const list = this.byLetter.get(letter);
    return list === undefined ? [] : list.slice();
  }
}

// 全局共享索引：按词典数组的引用与长度自动失效；词条对象原地改写（如改名）由
// markDictionaryIndexDirty() 通知，避免每次查询线性扫描整本词典
let sharedIndex: DictionaryIndex = new DictionaryIndex([]);
let sharedEntries: DictEntry[] | null = null;
let sharedLength: number = -1;
let sharedStale: boolean = true;

export function markDictionaryIndexDirty(): void {
  sharedStale = true;
}

export function dictionaryIndexFor(entries: DictEntry[]): DictionaryIndex {
  if (sharedStale || entries !== sharedEntries || entries.length !== sharedLength) {
    sharedIndex.rebuild(entries);
    sharedEntries = entries;
    sharedLength = entries.length;
    sharedStale = false;
  }
  return sharedIndex;
}
