import { DictEntry, normWord } from '../model/Models';

// 词典行的纯数据表示：与数据库列一一对应，便于在无设备环境下验证往返
export interface DictRow {
  word_key: string;
  word: string;
  ipa: string;
  ipa_us: string;
  pos: string;
  meaning: string;
  meaning_cn: string;
  example: string;
  builtin: number;
  origin: string;
}

const SEP: string = '\u0001';

// 与 user_word / dict_edit 两表 DDL 的列顺序一致；RowConsistency 会同时比对三边
export const DICT_COLUMNS: string[] = [
  'word_key', 'word', 'ipa', 'ipa_us', 'pos', 'meaning', 'meaning_cn', 'example', 'builtin', 'origin'
];

export function dictRowOf(entry: DictEntry): DictRow {
  return {
    word_key: normWord(entry.word),
    word: entry.word,
    ipa: entry.ipa,
    ipa_us: entry.ipaUs,
    pos: entry.pos,
    meaning: entry.meaning,
    meaning_cn: entry.meaningCn,
    example: entry.example,
    builtin: entry.builtin ? 1 : 0,
    origin: entry.origin === undefined ? '' : entry.origin
  };
}

export function dictEntryOf(row: DictRow): DictEntry {
  const entry: DictEntry = {
    word: row.word,
    ipa: row.ipa,
    ipaUs: row.ipa_us,
    pos: row.pos,
    meaning: row.meaning,
    meaningCn: row.meaning_cn,
    example: row.example,
    builtin: row.builtin === 1
  };
  if (row.origin.length > 0) {
    entry.origin = row.origin;
  }
  return entry;
}

// 字段签名用于判断行内容是否变化；固定字段顺序并显式区分 undefined，避免加载前后表示差异误判
export function dictSignature(e: DictEntry): string {
  return [e.word, e.ipa, e.ipaUs, e.pos, e.meaning, e.meaningCn, e.example,
    e.builtin ? '1' : '0', e.origin === undefined ? '' : e.origin].join(SEP);
}
