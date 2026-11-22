import { describe, it, expect } from '@ohos/hypium';
import {
  PHONEMES,
  canPlayPhoneme,
  containsPhoneme,
  displayPhoneme,
  ipaSegments,
  ipaPhonemes,
  phonemeAudioFile,
  phonemeColorFor,
  phonemeGroupBg,
  phonemeGroupColor,
  phonemeBgFor,
  phonemeSampleWord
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

    it('every_phoneme_has_type_and_spellings', 0, () => {
      for (const info of PHONEMES) {
        expect(info.type.length).assertLarger(0);
        expect(info.typeCn.length).assertLarger(0);
        expect(info.spellings.length).assertLarger(0);
      }
    });
  });

  describe('phonemeAudio', () => {
    it('maps_symbols_to_audio_files', 0, () => {
      expect(phonemeAudioFile('iː')).assertEqual('audio/vowel-i-long.mp3');
      expect(phonemeAudioFile('ɪ')).assertEqual('audio/vowel-i-short.mp3');
      expect(phonemeAudioFile('ɔː')).assertEqual('audio/vowel-aw-long.mp3');
      expect(phonemeAudioFile('əʊ')).assertEqual('audio/diphthong-ou.mp3');
      expect(phonemeAudioFile('eə')).assertEqual('audio/diphthong-air.mp3');
      expect(phonemeAudioFile('ʊə')).assertEqual('audio/diphthong-ure.mp3');
      expect(phonemeAudioFile('ə')).assertEqual('audio/vowel-schwa-short.mp3');
      expect(phonemeAudioFile('ɡ')).assertEqual('audio/consonant-g.mp3');
      expect(phonemeAudioFile('dʒ')).assertEqual('audio/consonant-j.mp3');
      expect(phonemeAudioFile('j')).assertEqual('audio/consonant-y.mp3');
      expect(phonemeAudioFile('ʒ')).assertEqual('audio/consonant-zh.mp3');
    });

    it('covers_the_previously_missing_sounds', 0, () => {
      expect(phonemeAudioFile('tr')).assertEqual('audio/consonant-tr.mp3');
      expect(phonemeAudioFile('dr')).assertEqual('audio/consonant-dr.mp3');
      expect(phonemeAudioFile('ts')).assertEqual('audio/consonant-ts.mp3');
      expect(phonemeAudioFile('dz')).assertEqual('audio/consonant-dz.mp3');
    });

    it('covers_every_phoneme_exactly_once', 0, () => {
      let withAudio = 0;
      for (const info of PHONEMES) {
        const file = phonemeAudioFile(info.symbol);
        expect(file.length).assertLarger(0);
        withAudio += 1;
      }
      expect(withAudio).assertEqual(48);
      expect(PHONEMES.length).assertEqual(48);
    });

    it('audio_paths_are_unique_and_rawfile_based', 0, () => {
      const files: string[] = [];
      for (const info of PHONEMES) {
        const file = phonemeAudioFile(info.symbol);
        expect(file.startsWith('audio/')).assertTrue();
        expect(file.endsWith('.mp3')).assertTrue();
        expect(files.includes(file)).assertFalse();
        files.push(file);
      }
      expect(files.length).assertEqual(48);
    });

    it('unknown_symbol_has_no_audio', 0, () => {
      expect(phonemeAudioFile('xyz')).assertEqual('');
      expect(phonemeSampleWord('xyz')).assertEqual('');
    });

    it('can_play_only_when_audio_exists', 0, () => {
      expect(canPlayPhoneme('ɪ')).assertTrue();
      expect(canPlayPhoneme('tr')).assertTrue();
      expect(canPlayPhoneme('dz')).assertTrue();
      expect(canPlayPhoneme('xyz')).assertFalse();
    });
  });

  describe('phonemeAudioFallback', () => {
    it('every_phoneme_has_a_sample_word', 0, () => {
      for (const info of PHONEMES) {
        expect(phonemeSampleWord(info.symbol).length).assertLarger(0);
      }
    });

    it('sample_words_stay_available_for_display', 0, () => {
      expect(phonemeSampleWord('tr')).assertEqual('tree');
      expect(phonemeSampleWord('dr')).assertEqual('draw');
      expect(phonemeSampleWord('ts')).assertEqual('cats');
      expect(phonemeSampleWord('dz')).assertEqual('beds');
    });
  });
}
