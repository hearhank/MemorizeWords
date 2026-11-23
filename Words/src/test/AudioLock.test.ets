import { describe, expect, it } from '@ohos/hypium';
import { AudioLock } from '../main/ets/common/AudioLock';

export default function audioLockTest() {
  describe('AudioLock', () => {
    it('releases_only_after_all_holders_finish', 0, () => {
      const lock = new AudioLock();
      expect(lock.mark('tts', true)).assertTrue();
      expect(lock.mark('phoneme', true)).assertTrue();
      // 先结束的一路不能解锁
      expect(lock.mark('tts', false)).assertTrue();
      expect(lock.mark('phoneme', false)).assertFalse();
    });

    it('ignores_repeated_mark_and_unknown_release', 0, () => {
      const lock = new AudioLock();
      expect(lock.mark('tts', true)).assertTrue();
      expect(lock.mark('tts', true)).assertTrue();
      expect(lock.holdersOf().length).assertEqual(1);
      expect(lock.mark('other', false)).assertTrue();
      expect(lock.mark('tts', false)).assertFalse();
    });

    it('keeps_busy_until_last_request_finishes', 0, () => {
      const lock = new AudioLock();
      // TTS 每个朗读请求单独持锁：先完成的一句不能解除后一句的锁
      expect(lock.mark('tts:m1', true)).assertTrue();
      expect(lock.mark('tts:m2', true)).assertTrue();
      expect(lock.mark('tts:m1', false)).assertTrue();
      expect(lock.isBusy()).assertTrue();
      expect(lock.mark('tts:m2', false)).assertFalse();
    });

    it('reset_clears_all_holders', 0, () => {
      const lock = new AudioLock();
      lock.mark('tts', true);
      lock.mark('phoneme', true);
      expect(lock.isBusy()).assertTrue();
      expect(lock.reset()).assertFalse();
      expect(lock.isBusy()).assertFalse();
      expect(lock.holdersOf().length).assertEqual(0);
    });
  });
}
