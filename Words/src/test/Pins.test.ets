import { describe, expect, it } from '@ohos/hypium';
import { ItemKind } from '../main/ets/model/Models';
import { canPin, parsePin, pinId, pinTargets } from '../main/ets/logic/Pins';

export default function pinsTest() {
  describe('Pins', () => {
    it('keeps_word_pins_as_plain_spelling_for_old_data', 0, () => {
      expect(pinId(ItemKind.WORD, 'Apple')).assertEqual('apple');
      expect(parsePin('apple').kind).assertEqual(ItemKind.WORD);
      expect(parsePin('apple').key).assertEqual('apple');
    });

    it('prefixes_phoneme_pins_so_they_never_collide_with_words', 0, () => {
      expect(pinId(ItemKind.PHONEME, 'aɪ')).assertEqual('phoneme|aɪ');
      const parsed = parsePin('phoneme|aɪ');
      expect(parsed.kind).assertEqual(ItemKind.PHONEME);
      expect(parsed.key).assertEqual('aɪ');
    });

    it('keeps_the_phoneme_prefix_when_parsing_the_same_key_as_a_word', 0, () => {
      // 同名字符串在两种 kind 下是两条收藏
      expect(pinId(ItemKind.WORD, 'aɪ')).assertEqual('aɪ');
      expect(pinId(ItemKind.PHONEME, 'aɪ') === pinId(ItemKind.WORD, 'aɪ')).assertFalse();
    });

    it('rejects_letter_pins', 0, () => {
      expect(canPin(ItemKind.WORD)).assertTrue();
      expect(canPin(ItemKind.PHONEME)).assertTrue();
      expect(canPin(ItemKind.LETTER)).assertFalse();
    });

    it('maps_ids_to_targets_and_skips_empty_entries', 0, () => {
      const targets = pinTargets(['apple', '', 'phoneme|æ']);
      expect(targets.length).assertEqual(2);
      expect(targets[0].kind).assertEqual(ItemKind.WORD);
      expect(targets[1].kind).assertEqual(ItemKind.PHONEME);
      expect(targets[1].key).assertEqual('æ');
    });
  });
}
