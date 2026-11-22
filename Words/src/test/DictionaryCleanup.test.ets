import { describe, expect, it } from '@ohos/hypium';
import {
  CLEANUP_CHINESE_MEANING,
  CLEANUP_NO_MEANING,
  CLEANUP_NONE,
  cleanupReason,
  explanationNeedsWork
} from '../main/ets/logic/DictionaryCleanup';
import { DictEntry } from '../main/ets/model/Models';

function entry(meaning: string, meaningCn: string = '猫'): DictEntry {
  return {
    word: 'cat',
    ipa: '/kæt/',
    ipaUs: '/kæt/',
    pos: 'n.',
    meaning: meaning,
    meaningCn: meaningCn,
    example: '',
    builtin: true
  };
}

export default function dictionaryCleanupTest() {
  describe('dictionaryCleanup', () => {
    it('empty_english_with_chinese_is_usable', 0, () => {
      expect(explanationNeedsWork(entry(''))).assertTrue();
      expect(cleanupReason(entry(''))).assertEqual(CLEANUP_NONE);
    });

    it('no_explanation_at_all_needs_work', 0, () => {
      expect(cleanupReason(entry('', ''))).assertEqual(CLEANUP_NO_MEANING);
      expect(cleanupReason(entry('  ', '  '))).assertEqual(CLEANUP_NO_MEANING);
    });

    it('chinese_explanation_needs_work', 0, () => {
      expect(explanationNeedsWork(entry('一只小动物'))).assertTrue();
      expect(cleanupReason(entry('一只小动物'))).assertEqual(CLEANUP_CHINESE_MEANING);
    });

    it('english_explanation_is_clean', 0, () => {
      expect(explanationNeedsWork(entry('a small animal'))).assertFalse();
      expect(cleanupReason(entry('a small animal'))).assertEqual(CLEANUP_NONE);
    });
  });
}
