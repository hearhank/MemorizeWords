import { describe, expect, it } from '@ohos/hypium';
import { AttemptOutcome, STREAK_CLEAR, attemptOutcome, clearedOutcome, isErrored } from '../main/ets/logic/ErrorStats';

export default function errorStatsTest() {
  describe('ErrorStats', () => {
    it('wrong_increments_and_breaks_streak', 0, () => {
      const next = attemptOutcome(0, 2, 4, false);
      expect(next.errorCount).assertEqual(1);
      expect(next.correctStreak).assertEqual(0);
      // 答错不影响累计答对数
      expect(next.correctCount).assertEqual(4);
    });

    it('correct_decrements_and_grows_streak', 0, () => {
      const next = attemptOutcome(3, 0, 0, true);
      expect(next.errorCount).assertEqual(2);
      expect(next.correctStreak).assertEqual(1);
      expect(next.correctCount).assertEqual(1);
    });

    it('never_goes_negative', 0, () => {
      const next = attemptOutcome(0, 0, 0, true);
      expect(next.errorCount).assertEqual(0);
      expect(next.correctStreak).assertEqual(1);
      expect(next.correctCount).assertEqual(1);
    });

    it('three_corrects_in_a_row_clear_the_count', 0, () => {
      let outcome = attemptOutcome(5, 0, 0, true);
      outcome = attemptOutcome(outcome.errorCount, outcome.correctStreak, outcome.correctCount, true);
      expect(outcome.errorCount).assertEqual(3);
      expect(outcome.correctStreak).assertEqual(2);
      outcome = attemptOutcome(outcome.errorCount, outcome.correctStreak, outcome.correctCount, true);
      // 连对满 3 次直接清零出错计数，但累计答对数继续累加
      expect(outcome.errorCount).assertEqual(0);
      expect(outcome.correctStreak).assertEqual(0);
      expect(outcome.correctCount).assertEqual(3);
    });

    it('wrong_after_streak_requires_three_again', 0, () => {
      let outcome = attemptOutcome(2, 0, 0, true);
      outcome = attemptOutcome(outcome.errorCount, outcome.correctStreak, outcome.correctCount, true);
      expect(outcome.correctStreak).assertEqual(2);
      outcome = attemptOutcome(outcome.errorCount, outcome.correctStreak, outcome.correctCount, false);
      expect(outcome.correctStreak).assertEqual(0);
      outcome = attemptOutcome(outcome.errorCount, outcome.correctStreak, outcome.correctCount, true);
      expect(outcome.correctStreak).assertEqual(1);
      outcome = attemptOutcome(outcome.errorCount, outcome.correctStreak, outcome.correctCount, true);
      // 连对被打断后重新累加，不会因为之前到过 2 就提前清零
      expect(outcome.correctStreak).assertEqual(2);
      expect(outcome.errorCount).assertEqual(0);
      expect(outcome.correctCount).assertEqual(4);
    });

    it('clears_on_graduation', 0, () => {
      const next = clearedOutcome();
      expect(next.errorCount).assertEqual(0);
      expect(next.correctStreak).assertEqual(0);
      expect(next.correctCount).assertEqual(0);
      expect(STREAK_CLEAR).assertEqual(3);
    });

    it('treats_missing_values_as_zero', 0, () => {
      const legacy = JSON.parse('{"errorCount":5}') as AttemptOutcome;
      const next = attemptOutcome(legacy.errorCount, legacy.correctStreak, legacy.correctCount, true);
      expect(next.errorCount).assertEqual(4);
      expect(next.correctStreak).assertEqual(1);
      expect(next.correctCount).assertEqual(1);
      expect(isErrored(1)).assertTrue();
      expect(isErrored(0)).assertFalse();
    });
  });
}
