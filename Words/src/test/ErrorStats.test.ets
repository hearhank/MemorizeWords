import { describe, expect, it } from '@ohos/hypium';
import {
  AttemptState,
  STREAK_CLEAR,
  applyToItemState,
  attemptOutcome,
  clearedOutcome,
  isErrored
} from '../main/ets/logic/ErrorStats';
import { ItemState } from '../main/ets/model/Models';

function attempt(errors: number, streak: number, misses: number, hits: number,
  correct: boolean): AttemptState {
  return attemptOutcome({
    errorCount: errors,
    correctStreak: streak,
    wrongStreak: misses,
    correctCount: hits
  }, correct);
}

export default function errorStatsTest() {
  describe('ErrorStats', () => {
    it('wrong_increments_and_breaks_streak', 0, () => {
      const next = attempt(0, 2, 0, 4, false);
      expect(next.errorCount).assertEqual(1);
      expect(next.correctStreak).assertEqual(0);
      expect(next.wrongStreak).assertEqual(1);
      // 没到连错 3 次，累计答对数保留
      expect(next.correctCount).assertEqual(4);
    });

    it('correct_decrements_and_grows_streak', 0, () => {
      const next = attempt(3, 0, 2, 0, true);
      expect(next.errorCount).assertEqual(2);
      expect(next.correctStreak).assertEqual(1);
      // 答对打断连错
      expect(next.wrongStreak).assertEqual(0);
      expect(next.correctCount).assertEqual(1);
    });

    it('never_goes_negative', 0, () => {
      const next = attempt(0, 0, 0, 0, true);
      expect(next.errorCount).assertEqual(0);
      expect(next.correctStreak).assertEqual(1);
      expect(next.correctCount).assertEqual(1);
    });

    it('three_corrects_in_a_row_clear_the_error_count', 0, () => {
      let outcome = attempt(5, 0, 0, 0, true);
      outcome = attemptOutcome(outcome, true);
      expect(outcome.errorCount).assertEqual(3);
      expect(outcome.correctStreak).assertEqual(2);
      outcome = attemptOutcome(outcome, true);
      // 连对满 3 次直接清零出错计数，累计答对数继续累加
      expect(outcome.errorCount).assertEqual(0);
      expect(outcome.correctStreak).assertEqual(0);
      expect(outcome.correctCount).assertEqual(3);
    });

    it('three_wrongs_in_a_row_clear_the_correct_count', 0, () => {
      let outcome = attempt(0, 0, 0, 7, false);
      expect(outcome.correctCount).assertEqual(7);
      expect(outcome.wrongStreak).assertEqual(1);
      outcome = attemptOutcome(outcome, false);
      expect(outcome.correctCount).assertEqual(7);
      outcome = attemptOutcome(outcome, false);
      // 连错满 3 次清空累计答对数，出错计数照常累加
      expect(outcome.correctCount).assertEqual(0);
      expect(outcome.wrongStreak).assertEqual(0);
      expect(outcome.errorCount).assertEqual(3);
    });

    it('correct_resets_the_wrong_streak', 0, () => {
      let outcome = attempt(0, 0, 2, 5, true);
      expect(outcome.wrongStreak).assertEqual(0);
      outcome = attemptOutcome(outcome, false);
      // 打断后重新从 1 开始计连错
      expect(outcome.wrongStreak).assertEqual(1);
      expect(outcome.correctCount).assertEqual(6);
    });

    it('wrong_after_streak_requires_three_again', 0, () => {
      let outcome = attempt(2, 0, 0, 0, true);
      outcome = attemptOutcome(outcome, true);
      expect(outcome.correctStreak).assertEqual(2);
      outcome = attemptOutcome(outcome, false);
      expect(outcome.correctStreak).assertEqual(0);
      outcome = attemptOutcome(outcome, true);
      expect(outcome.correctStreak).assertEqual(1);
      outcome = attemptOutcome(outcome, true);
      // 连对被打断后重新累加，不会因为之前到过 2 就提前清零
      expect(outcome.correctStreak).assertEqual(2);
      expect(outcome.errorCount).assertEqual(0);
      expect(outcome.correctCount).assertEqual(4);
    });

    it('clears_on_graduation', 0, () => {
      const next = clearedOutcome();
      expect(next.errorCount).assertEqual(0);
      expect(next.correctStreak).assertEqual(0);
      expect(next.wrongStreak).assertEqual(0);
      expect(next.correctCount).assertEqual(0);
      expect(STREAK_CLEAR).assertEqual(3);
    });

    it('treats_missing_values_as_zero', 0, () => {
      const legacy = JSON.parse('{"errorCount":5}') as AttemptState;
      const next = attemptOutcome(legacy, true);
      expect(next.errorCount).assertEqual(4);
      expect(next.correctStreak).assertEqual(1);
      expect(next.correctCount).assertEqual(1);
      expect(isErrored(1)).assertTrue();
      expect(isErrored(0)).assertFalse();
    });

    it('writes_back_to_item_state', 0, () => {
      const row: ItemState = {
        userId: 'u1', wordKey: 'apple', passDays: 0, lastPassDay: '', showCount: 1, lastAt: 0,
        createdDay: '', errorCount: 2, correctStreak: 0, correctCount: 4, wrongStreak: 2
      };
      applyToItemState(row, false);
      // 连错第 3 次：清空累计答对数
      expect(row.correctCount).assertEqual(0);
      expect(row.wrongStreak).assertEqual(0);
      expect(row.errorCount).assertEqual(3);
      applyToItemState(row, true);
      expect(row.errorCount).assertEqual(2);
      expect(row.correctCount).assertEqual(1);
    });
  });
}
