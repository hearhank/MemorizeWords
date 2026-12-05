import { describe, expect, it } from '@ohos/hypium';
import { createEmptyState } from '../main/ets/model/Models';
import { PHONEMES } from '../main/ets/data/PhonemeData';
import {
  PHONEME_MAX_SCORE,
  PHONEME_MODE_LEARN,
  PHONEME_MODE_QUIZ,
  allPhonemesMastered,
  applyPhonemeDelta,
  applyPhonemeResult,
  displayModeFor,
  ensurePhonemeState,
  countPhonemePractice,
  markPhonemeShown,
  phonemePracticeCountToday,
  phonemeStateOf,
  pickPhonemes
} from '../main/ets/logic/PhonemePlan';

const USER = 'u1';

export default function phonemePlanTest() {
  describe('PhonemePlan', () => {
    it('first_time_shows_learn_card_then_quiz', 0, () => {
      const state = createEmptyState();
      expect(displayModeFor(phonemeStateOf(state, USER, 'æ'))).assertEqual(PHONEME_MODE_LEARN);
      markPhonemeShown(state, USER, ['æ'], 100);
      applyPhonemeResult(state, USER, 'æ', true, 200);
      expect(displayModeFor(phonemeStateOf(state, USER, 'æ'))).assertEqual(PHONEME_MODE_QUIZ);
    });

    it('wrong_answer_returns_to_learn_card', 0, () => {
      const state = createEmptyState();
      markPhonemeShown(state, USER, ['æ'], 100);
      applyPhonemeResult(state, USER, 'æ', false, 200);
      expect(displayModeFor(phonemeStateOf(state, USER, 'æ'))).assertEqual(PHONEME_MODE_LEARN);
    });

    it('score_is_clamped_between_minus_100_and_100', 0, () => {
      const state = createEmptyState();
      const wrong = applyPhonemeResult(state, USER, 'p', false, 100);
      expect(wrong.score).assertEqual(-40);
      let last = applyPhonemeResult(state, USER, 'p', true, 200);
      expect(last.score).assertEqual(0);
      for (let i = 0; i < 6; i++) {
        last = applyPhonemeResult(state, USER, 'p', true, 300 + i);
      }
      expect(last.score).assertEqual(PHONEME_MAX_SCORE);
    });

    it('picks_by_study_days_ascending', 0, () => {
      const state = createEmptyState();
      for (const info of PHONEMES) {
        const current = ensurePhonemeState(state, USER, info.symbol);
        current.studyDays = 5;
        current.showCount = 9;
      }
      // 选题只看学习天数，同一天内被抽中多次（showCount）不再插队
      const fresh = ensurePhonemeState(state, USER, 'æ');
      fresh.studyDays = 0;
      fresh.showCount = 7;
      const once = ensurePhonemeState(state, USER, 'ɪ');
      once.studyDays = 1;
      const picked = pickPhonemes(state, USER, 2, () => 0.5);
      expect(picked.length).assertEqual(2);
      expect(picked.includes('æ')).assertTrue();
      expect(picked.includes('ɪ')).assertTrue();
    });

    it('shadow_delta_can_be_zero_without_dropping_the_score', 0, () => {
      const state = createEmptyState();
      const first = applyPhonemeDelta(state, USER, 'p', 36, true, 100);
      expect(first.score).assertEqual(36);
      const poor = applyPhonemeDelta(state, USER, 'p', 0, false, 200);
      expect(poor.score).assertEqual(36);
    });

    it('all_forty_eight_symbols_at_max_means_mastered', 0, () => {
      const state = createEmptyState();
      for (const info of PHONEMES) {
        const current = ensurePhonemeState(state, USER, info.symbol);
        current.score = PHONEME_MAX_SCORE;
      }
      expect(allPhonemesMastered(state, USER)).assertTrue();
      const one = ensurePhonemeState(state, USER, 'w');
      one.score = PHONEME_MAX_SCORE - 1;
      expect(allPhonemesMastered(state, USER)).assertFalse();
    });

    it('show_count_increases_only_when_marked', 0, () => {
      const state = createEmptyState();
      markPhonemeShown(state, USER, ['æ', 'ɪ'], 100);
      const a = phonemeStateOf(state, USER, 'æ');
      const b = phonemeStateOf(state, USER, 'ɪ');
      if (a) {
        expect(a.showCount).assertEqual(1);
      }
      if (b) {
        expect(b.showCount).assertEqual(1);
      }
      applyPhonemeResult(state, USER, 'æ', true, 200);
      const again = phonemeStateOf(state, USER, 'æ');
      if (again) {
        expect(again.showCount).assertEqual(1);
      }
    });

    // 卡片上的「今天练了几次」：同一次练习只算一次，跨天归零
    it('counts_daily_practice_once_per_session', 0, () => {
      const state = createEmptyState();
      const current = ensurePhonemeState(state, USER, 'æ');
      expect(phonemePracticeCountToday(current, '2026-01-01')).assertEqual(0);
      countPhonemePractice(current, '2026-01-01', 7);
      countPhonemePractice(current, '2026-01-01', 7);
      expect(phonemePracticeCountToday(current, '2026-01-01')).assertEqual(1);
      countPhonemePractice(current, '2026-01-01', 8);
      expect(phonemePracticeCountToday(current, '2026-01-01')).assertEqual(2);
      // 换天从零开始
      expect(phonemePracticeCountToday(current, '2026-01-02')).assertEqual(0);
      countPhonemePractice(current, '2026-01-02', 9);
      expect(phonemePracticeCountToday(current, '2026-01-02')).assertEqual(1);
    });
  });
}
