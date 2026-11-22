import { DictEntry } from '../model/Models';

const CJK = /[\u4e00-\u9fff]/;

export const CLEANUP_NONE: string = '';
export const CLEANUP_NO_MEANING: string = 'no-meaning';
export const CLEANUP_CHINESE_MEANING: string = 'chinese-meaning';

// 英文释义为空，或释义里混入中文，需要人工补写
export function explanationNeedsWork(entry: DictEntry): boolean {
  const text = entry.meaning.trim();
  return text.length === 0 || CJK.test(text);
}

// 返回待整理原因；空串表示这条词已经不需要处理
// 有中文释义时卡片仍可正常显示，因此只标记「两种释义都没有」或「英文释义混入中文」
export function cleanupReason(entry: DictEntry): string {
  const english = entry.meaning.trim();
  if (english.length > 0) {
    return CJK.test(english) ? CLEANUP_CHINESE_MEANING : CLEANUP_NONE;
  }
  if (entry.meaningCn.trim().length === 0) {
    return CLEANUP_NO_MEANING;
  }
  return CLEANUP_NONE;
}
