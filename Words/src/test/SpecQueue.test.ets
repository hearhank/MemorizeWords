import { describe, expect, it } from '@ohos/hypium';
import { SpecQueueItem } from '../main/ets/model/Models';
import { isQueued, parseSpecQueue, queueDesc, queueWord, unqueueWord } from '../main/ets/logic/SpecQueue';

function queue(): SpecQueueItem[] {
  return [
    { word: 'apple', addedAt: 1000 },
    { word: 'other', addedAt: 3000 },
    { word: 'water', addedAt: 2000 }
  ];
}

export default function specQueueTest() {
  describe('specQueue', () => {
    it('queue_again_moves_the_word_to_the_top', 0, () => {
      const first = queueWord([], 'Apple', 1000);
      expect(first.length).assertEqual(1);
      expect(first[0].word).assertEqual('apple');
      expect(first[0].addedAt).assertEqual(1000);
      const again = queueWord(first, 'apple', 5000);
      expect(again.length).assertEqual(1);
      expect(again[0].addedAt).assertEqual(5000);
      expect(isQueued(again, ' APPLE ')).assertTrue();
      // 已有三条时再点最早的那条：应排到最前
      const bumped = queueDesc(queueWord(queue(), 'apple', 4000));
      expect(bumped[0].word).assertEqual('apple');
      expect(bumped[1].word).assertEqual('other');
      expect(bumped[2].word).assertEqual('water');
    });

    it('queue_desc_shows_the_newest_first', 0, () => {
      const sorted = queueDesc(queue());
      expect(sorted.length).assertEqual(3);
      expect(sorted[0].word).assertEqual('other');
      expect(sorted[1].word).assertEqual('water');
      expect(sorted[2].word).assertEqual('apple');
    });

    it('empty_word_is_not_queued', 0, () => {
      expect(queueWord([], '   ', 1000).length).assertEqual(0);
      expect(isQueued(queue(), '')).assertFalse();
    });

    it('unqueue_removes_only_that_word', 0, () => {
      const next = unqueueWord(queue(), 'OTHER');
      expect(next.length).assertEqual(2);
      expect(isQueued(next, 'other')).assertFalse();
      expect(isQueued(next, 'apple')).assertTrue();
      expect(unqueueWord(next, 'missing').length).assertEqual(2);
    });

    it('parse_drops_broken_rows_and_duplicates', 0, () => {
      const raw = '[{"word":"Apple","addedAt":10},{"word":"apple","addedAt":20},' +
        '{"word":"","addedAt":30},{"word":"water"},{"word":7,"addedAt":40}]';
      const list = parseSpecQueue(raw);
      expect(list.length).assertEqual(2);
      expect(list[0].word).assertEqual('apple');
      expect(list[0].addedAt).assertEqual(10);
      expect(list[1].word).assertEqual('water');
      expect(list[1].addedAt).assertEqual(0);
      expect(parseSpecQueue('').length).assertEqual(0);
      expect(parseSpecQueue('not json').length).assertEqual(0);
    });
  });
}
