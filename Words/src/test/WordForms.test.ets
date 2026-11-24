import { describe, expect, it } from '@ohos/hypium';
import { baseCandidates, deriveIpa, derivedEntryFor, formKindOf, resolveBaseForm,
  suffixFor } from '../main/ets/logic/WordForms';
import { DictEntry } from '../main/ets/model/Models';

function baseEntry(pos: string): DictEntry {
  return {
    word: 'study',
    ipa: '/ˈstʌdɪ/',
    ipaUs: '/ˈstʌdi/',
    pos: pos,
    meaning: 'a room used for work or study',
    meaningCn: '书房',
    example: 'We go to the study.',
    builtin: true
  };
}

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

  describe('resolveBaseForm', () => {
    const known = (w: string): boolean => ['study', 'use', 'box', 'child', 'good'].includes(w);

    it('resolves_regular_forms_to_existing_base', 0, () => {
      expect(resolveBaseForm('studies', known)).assertEqual('study');
      expect(resolveBaseForm('studied', known)).assertEqual('study');
      expect(resolveBaseForm('studying', known)).assertEqual('study');
      expect(resolveBaseForm('used', known)).assertEqual('use');
      expect(resolveBaseForm('boxes', known)).assertEqual('box');
    });

    it('resolves_irregular_forms', 0, () => {
      expect(resolveBaseForm('children', known)).assertEqual('child');
    });

    it('ignores_unknown_or_lookalike_words', 0, () => {
      expect(resolveBaseForm('his', known)).assertEqual('');
      expect(resolveBaseForm('zzz', known)).assertEqual('');
      expect(resolveBaseForm('went', known)).assertEqual('');
    });
  });

  describe('formKindOf', () => {
    it('uses_part_of_speech_for_s_ending', 0, () => {
      expect(formKindOf('studies', 'study', 'noun')).assertEqual('plural');
      expect(formKindOf('uses', 'use', 'verb')).assertEqual('verb');
      expect(formKindOf('used', 'use', 'verb')).assertEqual('past');
      expect(formKindOf('using', 'use', 'verb')).assertEqual('ing');
      expect(formKindOf('children', 'child', 'noun')).assertEqual('plural');
      expect(formKindOf('went', 'go', 'verb')).assertEqual('past');
    });
  });

  describe('derivedEntryFor', () => {
    it('builds_readonly_entry_from_base', 0, () => {
      const entry = derivedEntryFor(baseEntry('noun'), 'studies');
      expect(entry !== undefined).assertTrue();
      if (entry !== undefined) {
        expect(entry.word).assertEqual('studies');
        expect(entry.formOf === undefined ? '' : entry.formOf).assertEqual('study');
        expect(entry.formEn === undefined ? '' : entry.formEn).assertEqual('plural of study');
        expect(entry.formZh === undefined ? '' : entry.formZh).assertEqual('study 的复数形式');
        expect(entry.ipa).assertEqual('/ˈstʌdɪz/');
        expect(entry.example).assertEqual('');
        expect(entry.meaning).assertEqual('a room used for work or study');
      }
    });

    it('labels_verb_forms', 0, () => {
      const entry = derivedEntryFor(baseEntry('verb'), 'studied');
      expect(entry !== undefined).assertTrue();
      if (entry !== undefined) {
        expect(entry.formEn === undefined ? '' : entry.formEn).assertEqual('past tense of study');
      }
    });

    it('returns_undefined_for_unrelated_word', 0, () => {
      expect(derivedEntryFor(baseEntry('noun'), 'dog') === undefined).assertTrue();
    });
  });
}
