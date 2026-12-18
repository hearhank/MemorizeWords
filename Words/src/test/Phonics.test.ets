import { describe, expect, it } from '@ohos/hypium';
import { createEmptyState } from '../main/ets/model/Models';
import {
  PHONICS_QUESTION_CHOICE,
  PHONICS_QUESTION_SPELL,
  PhonicsWord,
  SHAPE_CVC,
  phonicsQuestionTypeAt,
  phonicsTaskWords
} from '../main/ets/logic/Phonics';
import {
  PHONICS_SCORE_MAX,
  PHONICS_SCORE_MIN,
  applyPhonicsResult,
  phonicsProgressOf,
  phonicsScoreOf
} from '../main/ets/logic/PhonicsScore';

const USER = 'u1';

function word(text: string, shape: string): PhonicsWord {
  return { word: text, shape: shape };
}

export default function phonicsTest() {
  describe('Phonics', () => {
    it('picks_pending_words_under_max_in_current_shape', 0, () => {
      const state = createEmptyState();
      state.phonicsScores.push({ userId: USER, wordKey: 'cat', score: 100, updatedAt: 0 });
      state.phonicsScores.push({ userId: USER, wordKey: 'bad', score: -20, updatedAt: 0 });
      const list: PhonicsWord[] = [
        word('cat', 'CVC'), word('bad', 'CVC'), word('dog', 'CVC'), word('blue', 'CCVV')
      ];
      const picked = phonicsTaskWords(state, USER, list, SHAPE_CVC);
      const names = picked.map((item: PhonicsWord) => item.word).join(',');
      expect(names).assertEqual('bad,dog');
      expect(phonicsTaskWords(state, USER, list, 'CCVV').length).assertEqual(1);
    });

    it('applies_configured_points_and_clamps', 0, () => {
      const state = createEmptyState();
      expect(applyPhonicsResult(state, USER, 'cat', true, 1, 20)).assertEqual(20);
      expect(phonicsScoreOf(state, USER, 'cat')).assertEqual(20);
      expect(applyPhonicsResult(state, USER, 'cat', false, 2, 30)).assertEqual(-10);
      expect(applyPhonicsResult(state, USER, 'cat', true, 3, 99)).assertEqual(89);
      expect(applyPhonicsResult(state, USER, 'cat', true, 4, 99)).assertEqual(PHONICS_SCORE_MAX);
      expect(applyPhonicsResult(state, USER, 'cat', false, 5, 99)).assertEqual(1);
      expect(applyPhonicsResult(state, USER, 'cat', false, 6, 99)).assertEqual(-98);
      expect(applyPhonicsResult(state, USER, 'cat', false, 7, 99)).assertEqual(PHONICS_SCORE_MIN);
    });

    it('maps_progress_and_question_types', 0, () => {
      expect(phonicsProgressOf(-20)).assertEqual(0);
      expect(phonicsProgressOf(50)).assertEqual(0.5);
      expect(phonicsProgressOf(100)).assertEqual(1);
      expect(phonicsQuestionTypeAt(0)).assertEqual(PHONICS_QUESTION_CHOICE);
      expect(phonicsQuestionTypeAt(1)).assertEqual(PHONICS_QUESTION_SPELL);
      expect(phonicsQuestionTypeAt(2)).assertEqual(PHONICS_QUESTION_CHOICE);
    });
  });
}
