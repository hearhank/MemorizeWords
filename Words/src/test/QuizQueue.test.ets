import { describe, it, expect } from '@ohos/hypium';
import { ItemKind, QuizItem, QuizQuestion } from '../main/ets/model/Models';
import { awaitsRetry, requeueAfterWrong } from '../main/ets/logic/QuizQueue';

function itemOf(key: string, attempts: number, resolved: boolean): QuizItem {
  const question: QuizQuestion = {
    kind: ItemKind.WORD,
    type: 'spelling',
    key: key,
    prompt: key,
    hint: '',
    options: [],
    correctIndex: -1
  };
  return { question: question, attempts: attempts, firstTry: -1, resolved: resolved };
}

function keysOf(items: QuizItem[]): string {
  return items.map((item: QuizItem) => item.question.key).join(',');
}

function fixed(value: number): () => number {
  return () => value;
}

export default function quizQueueTest() {
  describe('quizQueue', () => {
    it('awaits_retry_needs_an_answered_unresolved_item', 0, () => {
      expect(awaitsRetry(false, itemOf('a', 1, false))).assertFalse();
      expect(awaitsRetry(true, itemOf('a', 0, false))).assertFalse();
      expect(awaitsRetry(true, itemOf('a', 1, true))).assertFalse();
      expect(awaitsRetry(true, itemOf('a', 3, false))).assertFalse();
      expect(awaitsRetry(true, itemOf('a', 1, false))).assertTrue();
      expect(awaitsRetry(true, itemOf('a', 2, false))).assertTrue();
    });

    it('wrong_item_moves_strictly_behind_the_current_slot', 0, () => {
      const items = [itemOf('a', 1, false), itemOf('b', 0, false), itemOf('c', 0, false)];
      const moved = requeueAfterWrong(items, 0, fixed(0));
      // 最小偏移 0 也要隔开一题，否则 index 一推进它就再也回不来
      expect(keysOf(moved)).assertEqual('b,a,c');
      expect(keysOf(requeueAfterWrong(items, 0, fixed(0.99)))).assertEqual('b,c,a');
    });

    it('last_item_stays_in_place_when_nothing_follows', 0, () => {
      const items = [itemOf('a', 0, false), itemOf('b', 1, false)];
      const moved = requeueAfterWrong(items, 1, fixed(0.5));
      expect(keysOf(moved)).assertEqual('a,b');
      expect(moved.length).assertEqual(2);
    });

    it('requeue_never_loses_or_duplicates_items', 0, () => {
      const items = [itemOf('a', 1, false), itemOf('b', 0, false), itemOf('c', 0, false),
        itemOf('d', 0, false), itemOf('e', 0, false)];
      for (let step = 0; step <= 10; step++) {
        const moved = requeueAfterWrong(items, 1, fixed(step / 10));
        expect(moved.length).assertEqual(items.length);
        const seen = new Set<string>();
        for (const item of moved) {
          seen.add(item.question.key);
        }
        expect(seen.size).assertEqual(items.length);
        expect(moved.some((entry: QuizItem) => entry === items[1])).assertTrue();
      }
    });

    it('same_random_gives_the_same_queue', 0, () => {
      const items = [itemOf('a', 1, false), itemOf('b', 0, false), itemOf('c', 0, false),
        itemOf('d', 0, false)];
      expect(keysOf(requeueAfterWrong(items, 0, fixed(0.4))))
        .assertEqual(keysOf(requeueAfterWrong(items, 0, fixed(0.4))));
    });

    it('out_of_range_index_is_a_no_op', 0, () => {
      const items = [itemOf('a', 1, false)];
      expect(keysOf(requeueAfterWrong(items, 5, fixed(0)))).assertEqual('a');
      expect(keysOf(requeueAfterWrong(items, -1, fixed(0)))).assertEqual('a');
      expect(keysOf(requeueAfterWrong([], 0, fixed(0)))).assertEqual('');
    });
  });
}
