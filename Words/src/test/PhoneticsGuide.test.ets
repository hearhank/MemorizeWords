import { describe, it, expect } from '@ohos/hypium';
import { PHONEMES, PhonemeInfo } from '../main/ets/data/PhonemeData';
import { MINIMAL_PAIRS, MinimalPair, PairWord, PHONETICS_FAQ } from '../main/ets/data/PhoneticsGuide';

function known(symbol: string): boolean {
  return PHONEMES.some((info: PhonemeInfo) => info.symbol === symbol);
}

export default function phoneticsGuideTest() {
  describe('phoneticsGuide', () => {
    // 对比组的符号必须是音标表里真实存在的，否则界面上会出现空瓦片
    it('every_pair_uses_known_symbols', 0, () => {
      expect(MINIMAL_PAIRS.length).assertEqual(8);
      for (const pair of MINIMAL_PAIRS) {
        expect(known(pair.left)).assertTrue();
        expect(known(pair.right)).assertTrue();
        expect(pair.left === pair.right).assertFalse();
      }
    });

    it('every_pair_has_contrast_and_words', 0, () => {
      for (const pair of MINIMAL_PAIRS) {
        expect(pair.en.length).assertLarger(0);
        expect(pair.zh.length).assertLarger(0);
        expect(pair.words.length).assertLarger(1);
        for (const item of pair.words) {
          expect(item.left.length).assertLarger(0);
          expect(item.right.length).assertLarger(0);
          expect(item.left === item.right).assertFalse();
        }
      }
    });

    // 最小对立词对必须真的不同，否则这一组就白放了
    it('pair_words_are_distinct', 0, () => {
      const seen: Set<string> = new Set<string>();
      for (const pair of MINIMAL_PAIRS) {
        for (const item of pair.words) {
          const key = `${pair.left}|${pair.right}|${item.left}`;
          expect(seen.has(key)).assertFalse();
          seen.add(key);
        }
      }
    });

    it('faq_is_bilingual', 0, () => {
      expect(PHONETICS_FAQ.length).assertLarger(2);
      for (const item of PHONETICS_FAQ) {
        expect(item.questionEn.length).assertLarger(0);
        expect(item.questionZh.length).assertLarger(0);
        expect(item.answerEn.length).assertLarger(0);
        expect(item.answerZh.length).assertLarger(0);
        expect(item.questionZh === item.questionEn).assertFalse();
        expect(item.answerZh === item.answerEn).assertFalse();
      }
    });
  });
}
