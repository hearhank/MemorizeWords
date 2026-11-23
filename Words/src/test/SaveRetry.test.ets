import { describe, expect, it } from '@ohos/hypium';
import { SAVE_RETRY_LIMIT, retryDelayMs } from '../main/ets/data/SaveRetry';

export default function saveRetryTest() {
  describe('SaveRetry', () => {
    it('delay_doubles_until_cap', 0, () => {
      expect(retryDelayMs(1)).assertEqual(400);
      expect(retryDelayMs(2)).assertEqual(800);
      expect(retryDelayMs(3)).assertEqual(1600);
      expect(retryDelayMs(4)).assertEqual(3200);
      // 超过上限后不再增长，避免长时间不落地
      expect(retryDelayMs(5)).assertEqual(3200);
      expect(retryDelayMs(9)).assertEqual(3200);
    });

    it('delay_never_shrinks_below_base', 0, () => {
      expect(retryDelayMs(0)).assertEqual(400);
      expect(retryDelayMs(-1)).assertEqual(400);
    });

    it('limit_matches_plan', 0, () => {
      expect(SAVE_RETRY_LIMIT).assertEqual(5);
    });
  });
}
