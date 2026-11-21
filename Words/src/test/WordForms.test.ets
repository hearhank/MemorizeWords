import { describe, expect, it } from '@ohos/hypium';
import { baseCandidates, deriveIpa, suffixFor } from '../main/ets/logic/WordForms';

export default function wordFormsTest() {
  describe('baseCandidates', () => {
    it('finds_base_of_past_forms', 0, () => {
      expect(baseCandidates('used').includes('use')).assertTrue();
      expect(baseCandidates('stopped').includes('stop')).assertTrue();
      expect(baseCandidates('studied').includes('study')).assertTrue();
    });

    it('finds_base_of_plurals', 0, () => {
      expect(baseCandidates('books').includes('book')).assertTrue();
      expect(baseCandidates('boxes').includes('box')).assertTrue();
      expect(baseCandidates('cities').includes('city')).assertTrue();
    });

    it('finds_base_of_ing_forms', 0, () => {
      expect(baseCandidates('making').includes('make')).assertTrue();
      expect(baseCandidates('running').includes('run')).assertTrue();
    });

    it('returns_nothing_for_short_or_unknown', 0, () => {
      expect(baseCandidates('zzz').length).assertEqual(0);
      expect(baseCandidates('ok').length).assertEqual(0);
    });
  });

  describe('suffixFor', () => {
    it('detects_suffix_type', 0, () => {
      expect(suffixFor('books', 'book')).assertEqual('s');
      expect(suffixFor('cities', 'city')).assertEqual('s');
      expect(suffixFor('boxes', 'box')).assertEqual('es');
      expect(suffixFor('used', 'use')).assertEqual('ed');
      expect(suffixFor('studied', 'study')).assertEqual('ed');
      expect(suffixFor('making', 'make')).assertEqual('ing');
      expect(suffixFor('running', 'run')).assertEqual('ing');
    });

    it('returns_empty_when_unrelated', 0, () => {
      expect(suffixFor('dog', 'cat')).assertEqual('');
    });
  });

  describe('deriveIpa', () => {
    it('adds_plural_ending_by_last_sound', 0, () => {
      expect(deriveIpa('/bʊk/', 's')).assertEqual('/bʊks/');
      expect(deriveIpa('/dɒɡ/', 's')).assertEqual('/dɒɡz/');
      expect(deriveIpa('/bɒks/', 'es')).assertEqual('/bɒksɪz/');
    });

    it('adds_past_ending_by_last_sound', 0, () => {
      expect(deriveIpa('/juːz/', 'ed')).assertEqual('/juːzd/');
      expect(deriveIpa('/stɒp/', 'ed')).assertEqual('/stɒpt/');
      expect(deriveIpa('/wɒnt/', 'ed')).assertEqual('/wɒntɪd/');
    });

    it('adds_ing_ending', 0, () => {
      expect(deriveIpa('/meɪk/', 'ing')).assertEqual('/meɪkɪŋ/');
    });

    it('keeps_empty_when_base_missing', 0, () => {
      expect(deriveIpa('', 's')).assertEqual('');
      expect(deriveIpa('/bʊk/', '')).assertEqual('/bʊk/');
    });
  });
}
