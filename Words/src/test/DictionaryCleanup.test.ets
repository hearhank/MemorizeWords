import { describe, expect, it } from '@ohos/hypium';
import {
  CLEANUP_CHINESE_MEANING,
  CLEANUP_NO_MEANING,
  CLEANUP_NONE,
  CLEANUP_NOT_IN_LIBRARY,
  cleanupReason,
  explanationNeedsWork
} from '../main/ets/logic/DictionaryCleanup';
import { DictEntry } from '../main/ets/model/Models';

function entry(meaning: string): DictEntry {
  return {
    word: 'cat',
    ipa: '/kæt/',
    ipaUs: '/kæt/',
    pos: 'n.',
    meaning: meaning,
    meaningCn: '猫',
    example: '',
    builtin: true
  };
}

export default function dictionaryCleanupTest() {
  describe('dictionaryCleanup', () => {
    it('empty_explanation_needs_work', 0, () => {
      expect(explanationNeedsWork(entry(''))).assertTrue();
      expect(cleanupReason(entry('  '), true)).assertEqual(CLEANUP_NO_MEANING);
    });

    it('chinese_explanation_needs_work', 0, () => {
      expect(explanationNeedsWork(entry('一只小动物'))).assertTrue();
      expect(cleanupReason(entry('一只小动物'), true)).assertEqual(CLEANUP_CHINESE_MEANING);
    });

    it('english_in_library_is_clean', 0, () => {
      expect(explanationNeedsWork(entry('a small animal'))).assertFalse();
      expect(cleanupReason(entry('a small animal'), true)).assertEqual(CLEANUP_NONE);
    });

    it('english_not_in_library_needs_work', 0, () => {
      expect(cleanupReason(entry('a small animal'), false)).assertEqual(CLEANUP_NOT_IN_LIBRARY);
    });

    it('explanation_issue_wins_over_library', 0, () => {
      expect(cleanupReason(entry(''), false)).assertEqual(CLEANUP_NO_MEANING);
    });
  });
}
