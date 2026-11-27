import { DictEntry, normWord } from '../model/Models';

// 修改副本的归组键：有 origin 用 origin，否则用自身拼写
export function editOriginOf(entry: DictEntry): string {
  return entry.origin && entry.origin.length > 0 ? normWord(entry.origin) : normWord(entry.word);
}

export function copyAsEdit(entry: DictEntry, origin: string): DictEntry {
  return {
    word: entry.word,
    ipa: entry.ipa,
    ipaUs: entry.ipaUs,
    pos: entry.pos,
    meaning: entry.meaning,
    meaningCn: entry.meaningCn,
    example: entry.example,
    builtin: false,
    origin: origin
  };
}

// 需要写进数据库的词条：内置词条由随包 JSON 派生，修改副本存在编辑表，两者都不入库
export function persistedEntries(list: DictEntry[]): DictEntry[] {
  const rows: DictEntry[] = [];
  for (const entry of list) {
    if (entry.builtin) {
      continue;
    }
    if (entry.origin !== undefined && entry.origin.length > 0) {
      continue;
    }
    rows.push(entry);
  }
  return rows;
}

// 重新解析词典：随包词条按修改记录覆盖，随后保留自建词条与找不到原词的副本
export function mergeDictionaryEntries(bundled: DictEntry[], editsInput: DictEntry[],
  current: DictEntry[]): DictEntry[] {
  const edits = new Map<string, DictEntry>();
  for (const edit of editsInput) {
    const origin = editOriginOf(edit);
    edits.set(origin, copyAsEdit(edit, origin));
  }
  const used = new Set<string>();
  const next: DictEntry[] = [];
  for (const entry of bundled) {
    const origin = normWord(entry.word);
    if (used.has(origin)) {
      continue;
    }
    const edit = edits.get(origin);
    const effective = edit ? edit : entry;
    const key = normWord(effective.word);
    if (used.has(key)) {
      continue;
    }
    used.add(key);
    next.push(effective);
  }
  // 用户自建词条（副本由 editsInput 单独处理）
  for (const entry of current) {
    if (entry.builtin || (entry.origin && entry.origin.length > 0)) {
      continue;
    }
    const key = normWord(entry.word);
    if (used.has(key)) {
      continue;
    }
    used.add(key);
    next.push(entry);
  }
  // 找不到对应系统词条的副本也保留，避免修改记录丢失
  for (const edit of edits.values()) {
    const key = normWord(edit.word);
    if (used.has(key)) {
      continue;
    }
    used.add(key);
    next.push(edit);
  }
  return next;
}
