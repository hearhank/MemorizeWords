import { describe, it, expect } from '@ohos/hypium';
import { ItemKind, QuizItem, QuizQuestion } from '../main/ets/model/Models';
import { awaitsRetry, requeueAfterWrong, spaceShadowQuestions } from '../main/ets/logic/QuizQueue';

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

function keysOfItems(items: QuizQuestion[]): string {
  return items.map((item: QuizQuestion) => item.key).join(',');
}

function fixed(value: number): () => number {
  return () => value;
}

function qOf(key: string, type: string): QuizQuestion {
  return {
    kind: ItemKind.WORD,
    type: type,
    key: key,
    prompt: key,
    hint: '',
    options: [],
    correctIndex: -1
  };
}

function hasAdjacentShadow(items: QuizQuestion[]): boolean {
  for (let i = 0; i < items.length - 1; i++) {
    const a = items[i].type;
    const b = items[i + 1].type;
    if ((a === 'shadow' || a === 'sound-shadow') && (b === 'shadow' || b === 'sound-shadow')) {
      return true;
    }
  }
  return false;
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

    // 题型均衡每轮给跟读分两份，洗牌后可能落到相邻位置：12 题里约 17%
    it('separates_adjacent_shadow_cards', 0, () => {
      const items = [qOf('a', 'audio'), qOf('b', 'shadow'), qOf('c', 'shadow'),
        qOf('d', 'meaning'), qOf('e', 'spelling')];
      const spaced = spaceShadowQuestions(items);
      expect(spaced.length).assertEqual(5);
      expect(hasAdjacentShadow(spaced)).assertFalse();
      const seen = new Set<string>();
      for (const entry of spaced) {
        seen.add(entry.key);
      }
      expect(seen.size).assertEqual(5);
    });

    // 音标跟读与单词跟读都要开麦，两者相邻同样要拆
    it('treats_sound_shadow_as_shadow', 0, () => {
      const items = [qOf('a', 'audio'), qOf('ʌ', 'sound-shadow'), qOf('b', 'shadow'),
        qOf('c', 'spelling'), qOf('d', 'audio')];
      const spaced = spaceShadowQuestions(items);
      expect(spaced.length).assertEqual(5);
      expect(hasAdjacentShadow(spaced)).assertFalse();
    });

    it('leaves_a_lone_shadow_in_place', 0, () => {
      const items = [qOf('a', 'audio'), qOf('b', 'shadow'), qOf('c', 'audio')];
      expect(keysOfItems(spaceShadowQuestions(items))).assertEqual('a,b,c');
    });

    // 整轮都是跟读时无解，不能死循环
    it('all_shadow_round_is_returned_unchanged', 0, () => {
      const items = [qOf('a', 'shadow'), qOf('b', 'sound-shadow')];
      const spaced = spaceShadowQuestions(items);
      expect(spaced.length).assertEqual(2);
      expect(keysOfItems(spaced)).assertEqual('a,b');
    });

    it('spacing_never_loses_or_duplicates_cards', 0, () => {
      const items: QuizQuestion[] = [];
      for (let i = 0; i < 12; i++) {
        items.push(qOf(`w${i}`, i % 4 === 0 ? 'shadow' : 'audio'));
      }
      const spaced = spaceShadowQuestions(items);
      expect(spaced.length).assertEqual(12);
      const seen = new Set<string>();
      for (const entry of spaced) {
        seen.add(entry.key);
      }
      expect(seen.size).assertEqual(12);
      expect(hasAdjacentShadow(spaced)).assertFalse();
    });

    // 2026-12-05 真机快照：第 8、9 张连着两道单词跟读（it / back）
    it('real_round_keeps_shadow_cards_apart', 0, () => {
      const items = [qOf('ʌ', 'sound-shadow'), qOf('at', 'spelling'), qOf('because', 'listen-word'),
        qOf('as', 'audio'), qOf('also', 'listen-spell'), qOf('after', 'spelling'),
        qOf('have', 'listen-word'), qOf('all', 'audio'), qOf('it', 'shadow'),
        qOf('back', 'shadow'), qOf('about', 'meaning'), qOf('any', 'meaning')];
      expect(hasAdjacentShadow(items)).assertTrue();
      const spaced = spaceShadowQuestions(items);
      expect(spaced.length).assertEqual(12);
      expect(hasAdjacentShadow(spaced)).assertFalse();
      const seen = new Set<string>();
      for (const entry of spaced) {
        seen.add(entry.key);
      }
      expect(seen.size).assertEqual(12);
    });
  });
}
