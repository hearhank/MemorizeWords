import { describe, expect, it } from '@ohos/hypium';
import { DictEntry } from '../main/ets/model/Models';
import { LookupResult } from '../main/ets/logic/DictionaryLookup';
import {
  SEARCH_ONLINE,
  SEARCH_SYSTEM,
  SEARCH_USER,
  SearchHit,
  canAddDirectly,
  hitFromOnline,
  isSystemEntry,
  localSearch,
  needsLookup
} from '../main/ets/logic/WordSearch';

function entry(word: string, builtin: boolean, origin: string = ''): DictEntry {
  const row: DictEntry = {
    word: word,
    ipa: '/x/',
    ipaUs: '/x/',
    pos: 'n.',
    meaning: 'a meaning',
    meaningCn: '释义',
    example: '',
    builtin: builtin
  };
  if (origin.length > 0) {
    row.origin = origin;
  }
  return row;
}

function words(hits: SearchHit[]): string[] {
  return hits.map((hit: SearchHit) => hit.word);
}

export default function wordSearchTest() {
  describe('WordSearch', () => {
    it('puts_user_entries_before_system_entries', 0, () => {
      const entries: DictEntry[] = [
        entry('cats', true),
        entry('cat', false)
      ];
      const hits = localSearch(entries, 'cat', 10);
      expect(hits.length).assertEqual(2);
      expect(hits[0].word).assertEqual('cat');
      expect(hits[0].source).assertEqual(SEARCH_USER);
      expect(hits[1].source).assertEqual(SEARCH_SYSTEM);
    });

    it('ranks_exact_then_prefix_then_contains', 0, () => {
      const entries: DictEntry[] = [
        entry('bobcat', true),
        entry('cats', true),
        entry('cat', true)
      ];
      const hits = localSearch(entries, 'cat', 10);
      expect(words(hits).join(',')).assertEqual('cat,cats,bobcat');
    });

    it('normalizes_case_and_spaces', 0, () => {
      const entries: DictEntry[] = [entry('Apple', true)];
      const hits = localSearch(entries, '  aPPle  ', 10);
      expect(hits.length).assertEqual(1);
      expect(hits[0].word).assertEqual('Apple');
    });

    it('truncates_to_the_limit', 0, () => {
      const entries: DictEntry[] = [
        entry('cat', true),
        entry('cats', true),
        entry('catalog', true)
      ];
      expect(localSearch(entries, 'cat', 2).length).assertEqual(2);
    });

    it('returns_empty_when_nothing_matches', 0, () => {
      const entries: DictEntry[] = [entry('cat', true)];
      expect(localSearch(entries, 'zzzz', 10).length).assertEqual(0);
      expect(localSearch(entries, '', 10).length).assertEqual(0);
    });

    it('maps_online_result_to_a_hit', 0, () => {
      const result: LookupResult = {
        word: 'credenza',
        ipa: '/krɪˈdenzə/',
        ipaUs: '/krɪˈdenzə/',
        pos: 'n.',
        meaning: 'a sideboard',
        meaningCn: '餐具柜',
        example: ''
      };
      const hit = hitFromOnline(result);
      expect(hit.source).assertEqual(SEARCH_ONLINE);
      expect(hit.system).assertFalse();
      expect(hit.word).assertEqual('credenza');
      expect(hit.meaningCn).assertEqual('餐具柜');
      expect(canAddDirectly(hit)).assertTrue();
    });

    it('treats_edited_builtin_copies_as_system', 0, () => {
      expect(isSystemEntry(entry('cat', true))).assertTrue();
      // 内置词的修改副本：builtin 为 false，但带 origin
      expect(isSystemEntry(entry('cat', false, 'cat'))).assertTrue();
      // 用户自建：builtin 为 false 且没有 origin
      expect(isSystemEntry(entry('kitty', false))).assertFalse();
    });

    it('flags_incomplete_local_hits_for_lookup', 0, () => {
      const complete: SearchHit = {
        source: SEARCH_SYSTEM, system: true, word: 'cat', ipa: '/kæt/', ipaUs: '/kæt/',
        pos: 'n.', meaning: 'a pet', meaningCn: '猫', example: ''
      };
      expect(needsLookup(complete)).assertFalse();
      expect(canAddDirectly(complete)).assertTrue();
      const empty: SearchHit = {
        source: SEARCH_SYSTEM, system: true, word: 'credit card', ipa: '', ipaUs: '',
        pos: '', meaning: '', meaningCn: '', example: ''
      };
      expect(needsLookup(empty)).assertTrue();
      expect(canAddDirectly(empty)).assertFalse();
    });
  });
}
