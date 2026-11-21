import { describe, it, expect } from '@ohos/hypium';
import {
  containsPhoneme,
  displayPhoneme,
  ipaSegments,
  ipaPhonemes,
  phonemeColorFor,
  phonemeGroupBg,
  phonemeGroupColor,
  phonemeBgFor
} from '../main/ets/data/PhonemeData';

export default function phonemeTest() {
  describe('phonemes', () => {
    it('splits_ipa_into_symbols', 0, () => {
      const symbols = ipaPhonemes('/kæt/');
      expect(symbols.length).assertEqual(3);
      expect(symbols.includes('k')).assertTrue();
      expect(symbols.includes('æ')).assertTrue();
      expect(symbols.includes('t')).assertTrue();
    });

    it('detects_a_sound', 0, () => {
      expect(containsPhoneme('/kæt/', 'æ')).assertTrue();
      expect(containsPhoneme('/kæt/', 'iː')).assertFalse();
    });

    it('keeps_ipa_punctuation_in_segments', 0, () => {
      const segments = ipaSegments('/kæt/');
      expect(segments.length).assertLarger(0);
      let joined = '';
      for (const segment of segments) {
        joined += segment.text;
      }
      expect(joined).assertEqual('/kæt/');
      let colored = 0;
      for (const segment of segments) {
        if (segment.symbol.length > 0) {
          colored += 1;
        }
      }
      expect(colored).assertEqual(3);
    });

    it('groups_get_light_theme_colors_by_default', 0, () => {
      expect(phonemeGroupColor('Long Vowels')).assertEqual('#2F5FD0');
      expect(phonemeGroupBg('Long Vowels')).assertEqual('#E9F1FF');
      expect(phonemeColorFor('iː')).assertEqual('#2F5FD0');
      expect(phonemeBgFor('iː')).assertEqual('#E9F1FF');
    });

    it('display_phoneme_has_slashes', 0, () => {
      expect(displayPhoneme('iː').startsWith('/')).assertTrue();
      expect(displayPhoneme('iː').endsWith('/')).assertTrue();
    });
  });
}
