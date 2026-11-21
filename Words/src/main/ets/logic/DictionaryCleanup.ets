import { DictEntry } from '../model/Models';

const CJK = /[\u4e00-\u9fff]/;

export const CLEANUP_NONE: string = '';
export const CLEANUP_NO_MEANING: string = 'no-meaning';
export const CLEANUP_CHINESE_MEANING: string = 'chinese-meaning';
export const CLEANUP_NOT_IN_LIBRARY: string = 'not-in-library';

// 英文释义为空，或释义里混入中文，需要人工补写
export function explanationNeedsWork(entry: DictEntry): boolean {
  const text = entry.meaning.trim();
  return text.length === 0 || CJK.test(text);
}

// 返回待整理原因；空串表示这条词已经不需要处理
export function cleanupReason(entry: DictEntry, inLibrary: boolean): string {
  if (explanationNeedsWork(entry)) {
    return entry.meaning.trim().length === 0 ? CLEANUP_NO_MEANING : CLEANUP_CHINESE_MEANING;
  }
  if (!inLibrary) {
    return CLEANUP_NOT_IN_LIBRARY;
  }
  return CLEANUP_NONE;
}
