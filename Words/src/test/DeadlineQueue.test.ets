import { describe, expect, it } from '@ohos/hypium';
import { DeadlineQueue } from '../main/ets/common/DeadlineQueue';

export default function deadlineQueueTest() {
  describe('DeadlineQueue', () => {
    it('schedules_queued_request_after_the_one_playing', 0, () => {
      const queue = new DeadlineQueue(3000);
      queue.add('a', 5000, 0);
      queue.add('b', 1000, 0);
      // 长句在播时，后面短句的截止时间必须包含长句的估算，而不是只有自己的 1 秒
      expect(queue.firstDeadline()).assertEqual(8000);
      expect(queue.deadlineOf('b')).assertEqual(9000);
    });

    it('recalculates_remaining_after_head_finishes', 0, () => {
      const queue = new DeadlineQueue(3000);
      queue.add('a', 5000, 0);
      queue.add('b', 1000, 0);
      expect(queue.remove('a', 2000)).assertTrue();
      expect(queue.firstId()).assertEqual('b');
      // 队首完成后按当前时刻重算，等待时间随进度收窄
      expect(queue.firstDeadline()).assertEqual(6000);
    });

    it('restarts_timing_when_speech_actually_starts', 0, () => {
      const queue = new DeadlineQueue(3000);
      queue.add('a', 5000, 0);
      queue.add('b', 1000, 0);
      // 引擎创建用了 6 秒才真正开口：从开口时刻重新计时，前面的创建耗时不算进朗读超时
      queue.restartFrom('a', 6000);
      expect(queue.firstDeadline()).assertEqual(14000);
      expect(queue.deadlineOf('b')).assertEqual(15000);
    });

    it('queues_new_request_without_extending_earlier_deadlines', 0, () => {
      const queue = new DeadlineQueue(3000);
      queue.add('a', 5000, 0);
      expect(queue.firstDeadline()).assertEqual(8000);
      // 队列里已有请求时再加一句：已有截止时间不变，新请求排在它后面
      queue.add('b', 1000, 1000);
      expect(queue.deadlineOf('a')).assertEqual(8000);
      expect(queue.deadlineOf('b')).assertEqual(9000);
    });

    it('ignores_unknown_and_clears', 0, () => {
      const queue = new DeadlineQueue(3000);
      expect(queue.remove('x', 0)).assertFalse();
      queue.add('a', 1000, 0);
      queue.clear();
      expect(queue.size()).assertEqual(0);
      expect(queue.firstId()).assertEqual('');
      expect(queue.firstDeadline()).assertEqual(0);
    });
  });
}
