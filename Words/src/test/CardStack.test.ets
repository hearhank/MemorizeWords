import { describe, expect, it } from '@ohos/hypium';
import { ItemKind } from '../main/ets/model/Models';
import {
  CARD_STACK_LIMIT,
  CardStackState,
  cardAt,
  cardKindName,
  cardListStack,
  emptyCardStack,
  pushCardStack,
  singleCardStack
} from '../main/ets/logic/CardStack';

export default function cardStackTest() {
  describe('CardStack', () => {
    it('single_card_resets_stack_and_index', 0, () => {
      const state: CardStackState = singleCardStack(ItemKind.WORD, 'apple');
      expect(state.items.length).assertEqual(1);
      expect(state.index).assertEqual(0);
      expect(cardAt(state.items, 0)?.key).assertEqual('apple');
    });

    it('push_appends_and_points_at_the_new_card', 0, () => {
      let state: CardStackState = singleCardStack(ItemKind.WORD, 'apple');
      state = pushCardStack(state.items, state.index, ItemKind.PHONEME, 'aɪ');
      expect(state.items.length).assertEqual(2);
      expect(state.index).assertEqual(1);
      expect(cardAt(state.items, 1)?.key).assertEqual('aɪ');
    });

    // 回退到中间某张后再点进新卡，前进历史必须丢弃，否则返回会走到被替换掉的分支
    it('push_after_stepping_back_drops_forward_history', 0, () => {
      let state: CardStackState = singleCardStack(ItemKind.WORD, 'a');
      state = pushCardStack(state.items, state.index, ItemKind.WORD, 'b');
      state = pushCardStack(state.items, state.index, ItemKind.WORD, 'c');
      state = pushCardStack(state.items, 0, ItemKind.WORD, 'x');
      expect(state.items.length).assertEqual(2);
      expect(cardAt(state.items, 0)?.key).assertEqual('a');
      expect(cardAt(state.items, 1)?.key).assertEqual('x');
      expect(state.index).assertEqual(1);
    });

    it('push_caps_history_and_drops_the_oldest', 0, () => {
      let state: CardStackState = singleCardStack(ItemKind.WORD, 'w0');
      for (let i = 1; i <= CARD_STACK_LIMIT; i++) {
        state = pushCardStack(state.items, state.index, ItemKind.WORD, `w${i}`);
      }
      // 起始 1 张 + 50 次推入 = 51，封顶后只挤掉最早的一张
      expect(state.items.length).assertEqual(CARD_STACK_LIMIT);
      expect(state.index).assertEqual(CARD_STACK_LIMIT - 1);
      expect(cardAt(state.items, 0)?.key).assertEqual('w1');
      expect(cardAt(state.items, CARD_STACK_LIMIT - 1)?.key).assertEqual(`w${CARD_STACK_LIMIT}`);
    });

    it('push_on_empty_stack_still_yields_one_card', 0, () => {
      const state: CardStackState = pushCardStack([], 0, ItemKind.WORD, 'apple');
      expect(state.items.length).assertEqual(1);
      expect(state.index).assertEqual(0);
    });

    it('list_stack_clamps_out_of_range_index', 0, () => {
      const items = [cardAt(singleCardStack(ItemKind.WORD, 'a').items, 0)!,
        cardAt(singleCardStack(ItemKind.WORD, 'b').items, 0)!];
      expect(cardListStack(items, 9).index).assertEqual(1);
      expect(cardListStack(items, -3).index).assertEqual(0);
    });

    it('card_at_returns_undefined_outside_range', 0, () => {
      const state: CardStackState = singleCardStack(ItemKind.WORD, 'apple');
      expect(cardAt(state.items, -1) === undefined).assertTrue();
      expect(cardAt(state.items, 1) === undefined).assertTrue();
    });

    it('kind_name_maps_every_item_kind', 0, () => {
      expect(cardKindName(ItemKind.WORD)).assertEqual('word');
      expect(cardKindName(ItemKind.PHONEME)).assertEqual('phoneme');
      expect(cardKindName(ItemKind.LETTER)).assertEqual('letter');
    });

    it('empty_stack_has_no_items', 0, () => {
      const state: CardStackState = emptyCardStack();
      expect(state.items.length).assertEqual(0);
      expect(state.index).assertEqual(0);
    });
  });
}
