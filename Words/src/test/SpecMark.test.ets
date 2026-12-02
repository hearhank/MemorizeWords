import { describe, expect, it } from '@ohos/hypium';
import { AppState, DictEntry, createEmptyState } from '../main/ets/model/Models';
import {
  SPEC_DONE,
  SPEC_DONE_FROZEN,
  SPEC_NONE,
  SPEC_PENDING,
  SPEC_PENDING_FROZEN,
  isIpaReviewed,
  isWordFrozen,
  specStateNeedsFix,
  specStateOf
} from '../main/ets/logic/SpecMark';

function entryOf(word: string, ipa: string): DictEntry {
  return {
    word: word,
    ipa: ipa,
    ipaUs: '',
    pos: '',
    meaning: '',
    meaningCn: '',
    example: '',
    builtin: true
  };
}

function stateOf(): AppState {
  return createEmptyState();
}

export default function specMarkTest() {
  describe('SpecMark', () => {
    it('shows_nothing_for_clean_entries', 0, () => {
      const state = stateOf();
      expect(specStateOf(state, entryOf('cat', '/kæt/'))).assertEqual(SPEC_NONE);
    });

    it('flags_entries_that_need_review', 0, () => {
      const state = stateOf();
      // 裸 ɔ 属于无法自动判定的写法
      expect(specStateOf(state, entryOf('Boston', '/ˈbɔstən/'))).assertEqual(SPEC_PENDING);
      expect(specStateNeedsFix(SPEC_PENDING)).assertTrue();
    });

    it('keeps_the_mark_after_review', 0, () => {
      const state = stateOf();
      const entry = entryOf('Boston', '/ˈbɔstən/');
      state.ipaReviewed = ['boston'];
      expect(isIpaReviewed(state, 'Boston')).assertTrue();
      expect(specStateOf(state, entry)).assertEqual(SPEC_DONE);
      expect(specStateNeedsFix(SPEC_DONE)).assertFalse();
    });

    it('appends_frozen_to_the_mark', 0, () => {
      const state = stateOf();
      const entry = entryOf('Boston', '/ˈbɔstən/');
      state.frozenWords = ['Boston'];
      expect(isWordFrozen(state, 'boston')).assertTrue();
      expect(specStateOf(state, entry)).assertEqual(SPEC_PENDING_FROZEN);
      state.ipaReviewed = ['boston'];
      expect(specStateOf(state, entry)).assertEqual(SPEC_DONE_FROZEN);
    });

    // 改好的词条即使不再命中规则，也要因为「确认过」继续显示标记
    it('keeps_showing_after_the_data_is_fixed', 0, () => {
      const state = stateOf();
      state.ipaReviewed = ['boston'];
      expect(specStateOf(state, entryOf('Boston', '/ˈbɒstən/'))).assertEqual(SPEC_DONE);
    });
  });
}
