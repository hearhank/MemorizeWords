import { AppState, DictEntry, normWord } from '../model/Models';
import { ipaNeedsNotationReview } from '../data/PhonemeData';
import { needsUsIpaReview } from '../data/IpaUsReview';

// 学习卡上的音标状态；文案由视图层翻译，逻辑层只给状态码
export const SPEC_NONE: string = '';
export const SPEC_PENDING: string = 'pending';
export const SPEC_PENDING_FROZEN: string = 'pending-frozen';
export const SPEC_DONE: string = 'done';
export const SPEC_DONE_FROZEN: string = 'done-frozen';

function containsKey(list: string[], key: string): boolean {
  for (const value of list) {
    if (normWord(value) === key) {
      return true;
    }
  }
  return false;
}

export function isIpaReviewed(state: AppState, word: string): boolean {
  const key = normWord(word);
  return key.length > 0 && containsKey(state.ipaReviewed, key);
}

export function isWordFrozen(state: AppState, word: string): boolean {
  const key = normWord(word);
  return key.length > 0 && containsKey(state.frozenWords, key);
}

export function frozenKeys(state: AppState): Set<string> {
  const set = new Set<string>();
  for (const word of state.frozenWords) {
    set.add(normWord(word));
  }
  return set;
}

// 冻结优先于已规范：冻结的词即使改过也仍在停用中
export function specStateOf(state: AppState, entry: DictEntry): string {
  const key = normWord(entry.word);
  const frozen = isWordFrozen(state, key);
  const reviewed = isIpaReviewed(state, key);
  const pending = ipaNeedsNotationReview(entry.ipa, entry.word) ||
    ipaNeedsNotationReview(entry.ipaUs, entry.word, true) ||
    needsUsIpaReview(entry.word, entry.ipaUs);
  if (!pending && !reviewed && !frozen) {
    return SPEC_NONE;
  }
  if (frozen) {
    return reviewed ? SPEC_DONE_FROZEN : SPEC_PENDING_FROZEN;
  }
  return reviewed ? SPEC_DONE : SPEC_PENDING;
}

export function specStateNeedsFix(stateCode: string): boolean {
  return stateCode === SPEC_PENDING || stateCode === SPEC_PENDING_FROZEN;
}
