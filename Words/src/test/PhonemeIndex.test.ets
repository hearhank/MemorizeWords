import { describe, it, expect } from '@ohos/hypium';
import { DictEntry } from '../main/ets/model/Models';
import { PHONEMES, exampleMatchesUk, exampleMatchesUs } from '../main/ets/data/PhonemeData';
import {
  PER_SPELLING_MAX,
  PhonemeIndex,
  TOTAL_FACTOR,
  buildPhonemeIndex,
  clearPhonemeIndex,
  parsePhonemeIndexAsset,
  flatWordsForSymbol,
  indexExampleWords,
  indexWordPool,
  installPhonemeIndex,
  isExampleWord,
  matchesSpelling,
  wordsForSymbol
} from '../main/ets/logic/PhonemeIndex';

function entry(word: string, ipa: string): DictEntry {
  return {
    word: word, ipa: ipa, ipaUs: ipa, pos: 'n.', meaning: `meaning of ${word}`,
    meaningCn: '', example: '', builtin: true
  };
}

// 纯字母去重词形，isExampleWord 不接受数字
function wordOf(tag: string, i: number): string {
  let text = tag;
  let n = i;
  do {
    text += String.fromCharCode(97 + (n % 26));
    n = Math.floor(n / 26);
  } while (n > 0);
  return text;
}

function spellingsOf(symbol: string): string[] {
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      return info.spellings;
    }
  }
  return [];
}

function totalFor(symbol: string): number {
  return spellingsOf(symbol).length * TOTAL_FACTOR;
}

function bucketOf(index: PhonemeIndex, symbol: string, spelling: string): string[] {
  const per = index.get(symbol);
  if (per === undefined) {
    return [];
  }
  const bucket = per.get(spelling);
  return bucket === undefined ? [] : bucket;
}

const FIXTURE: DictEntry[] = [
  entry('ship', '/ʃɪp/'),
  entry('she', '/ʃiː/'),
  entry('fish', '/fɪʃ/'),
  entry('nation', '/ˈneɪʃn/'),
  entry('measure', '/ˈmeʒə/'),
  entry('cat', '/kæt/')
];

export default function phonemeIndexTest() {
  describe('phoneme_index', () => {
    it('rejects_phrases_and_proper_nouns', 0, () => {
      expect(isExampleWord('ship')).assertTrue();
      expect(isExampleWord('t-shirt')).assertTrue();
      expect(isExampleWord('Alan')).assertFalse();
      expect(isExampleWord('(be) bound to (do)')).assertFalse();
      expect(isExampleWord('thank you')).assertFalse();
      expect(isExampleWord('a')).assertFalse();
    });

    // "i-e" 是开音节分写规则，不能当成连续子串
    it('split_digraph_spelling_matches_in_order', 0, () => {
      expect(matchesSpelling('five', 'i-e')).assertTrue();
      expect(matchesSpelling('bite', 'i-e')).assertTrue();
      expect(matchesSpelling('fit', 'i-e')).assertFalse();
      expect(matchesSpelling('ship', 'sh')).assertTrue();
      expect(matchesSpelling('fish', 'ti')).assertFalse();
    });

    it('keeps_only_words_that_really_have_the_sound', 0, () => {
      const index = buildPhonemeIndex(FIXTURE);
      expect(flatWordsForSymbol(index, 'ʃ').includes('ship')).assertTrue();
      expect(flatWordsForSymbol(index, 'ʃ').includes('nation')).assertTrue();
      expect(flatWordsForSymbol(index, 'ʒ').includes('measure')).assertTrue();
      expect(flatWordsForSymbol(index, 'æ').includes('cat')).assertTrue();
    });

    // 单一拼写、词量充足时，总量正好等于「拼写数 × 6」
    it('fills_to_spellings_times_six', 0, () => {
      const words = ['cat', 'bag', 'hand', 'hat', 'map', 'jam', 'flag', 'sand'];
      const entries: DictEntry[] = [];
      for (const word of words) {
        entries.push(entry(word, '/kæt/'));
      }
      const index = buildPhonemeIndex(entries);
      expect(spellingsOf('æ').length).assertEqual(1);
      expect(bucketOf(index, 'æ', 'a').length).assertEqual(6);
      expect(flatWordsForSymbol(index, 'æ').length).assertEqual(Math.min(words.length, totalFor('æ')));
    });

    // 某个拼写没词时，缺额从别的拼写补，但单拼写不超过上限
    it('starved_spelling_borrows_from_siblings', 0, () => {
      const entries: DictEntry[] = [];
      for (let i = 0; i < 11; i++) {
        entries.push(entry(wordOf('oi', i), '/ɔɪ/'));
      }
      const index = buildPhonemeIndex(entries);
      expect(spellingsOf('ɔɪ').length).assertEqual(2);
      expect(bucketOf(index, 'ɔɪ', 'oy').length).assertEqual(0);
      expect(bucketOf(index, 'ɔɪ', 'oi').length).assertEqual(PER_SPELLING_MAX);
      expect(flatWordsForSymbol(index, 'ɔɪ').length).assertEqual(PER_SPELLING_MAX);
    });

    // 桶满后只留最短的：最长那个被挤出去
    it('prefers_shorter_words', 0, () => {
      const words = ['she', 'ship', 'fish', 'shampoo', 'shout', 'shark', 'shadow', 'shelter', 'shoulder',
        'shampooing', 'shell', 'shop'];
      const entries: DictEntry[] = [];
      for (const word of words) {
        entries.push(entry(word, '/ʃɪp/'));
      }
      const index = buildPhonemeIndex(entries);
      const bucket = bucketOf(index, 'ʃ', 'sh');
      expect(bucket.length).assertEqual(PER_SPELLING_MAX);
      expect(bucket[0]).assertEqual('she');
      expect(bucket.includes('shampooing')).assertFalse();
    });

    it('interleaves_spellings_in_flat_order', 0, () => {
      const index = buildPhonemeIndex(FIXTURE);
      const flat = flatWordsForSymbol(index, 'ʃ');
      expect(flat.length).assertEqual(4);
      // 前两个必须落在不同拼写上，否则示例词会全挤在第一个拼写
      expect(flat[0]).assertEqual('she');
      expect(flat[1]).assertEqual('nation');
    });

    // 教材层级优先：低级别词要压过更短的生词
    it('curriculum_rank_beats_shorter_words', 0, () => {
      const ranks: Map<string, number> = new Map<string, number>();
      ranks.set('ship', 0);
      ranks.set('ash', 3);
      const index = buildPhonemeIndex([entry('ash', '/æʃ/'), entry('ship', '/ʃɪp/')], ranks);
      expect(bucketOf(index, 'ʃ', 'sh')[0]).assertEqual('ship');
      const plain = buildPhonemeIndex([entry('ash', '/æʃ/'), entry('ship', '/ʃɪp/')]);
      expect(bucketOf(plain, 'ʃ', 'sh')[0]).assertEqual('ash');
    });

    it('encodes_and_decodes_round_trip', 0, () => {
      const payload = '{"version":2,"rows":[' +
        '{"symbol":"ʃ","spelling":"sh","words":["she","ship","fish"]},' +
        '{"symbol":"ʃ","spelling":"ti","words":["nation"]}]}';
      const parsed = parsePhonemeIndexAsset(payload);
      expect(parsed === null).assertFalse();
      if (parsed !== null) {
        expect(flatWordsForSymbol(parsed, 'ʃ').join(',')).assertEqual('she,nation,ship,fish');
      }
      // 版本不对、空串、非 JSON 都必须判废，不能拿脏数据出题
      expect(parsePhonemeIndexAsset('{"version":1,"rows":[]}') === null).assertTrue();
      expect(parsePhonemeIndexAsset('') === null).assertTrue();
      expect(parsePhonemeIndexAsset('not json') === null).assertTrue();
      expect(parsePhonemeIndexAsset('{"version":2,"rows":[]}') === null).assertTrue();
    });

    it('installed_index_survives_dictionary_changes', 0, () => {
      installPhonemeIndex(FIXTURE, buildPhonemeIndex(FIXTURE));
      expect(indexExampleWords(FIXTURE, 'ʃ', 5).length).assertEqual(4);
      // 词典数组换了：重挂同一份构建期索引，只保留新词典里仍然存在且音标对得上的词
      const other: DictEntry[] = [entry('ship', '/ʃɪp/')];
      expect(indexExampleWords(other, 'ʃ', 5).join(',')).assertEqual('ship');
      clearPhonemeIndex();
      expect(indexExampleWords(FIXTURE, 'ʃ', 5).length).assertEqual(0);
    });

    // 词典里的音标被改过、或词条被删，候选必须被当场滤掉
    it('drops_candidates_the_dictionary_no_longer_matches', 0, () => {
      const stale: DictEntry[] = [
        entry('ship', '/ʃɪp/'),
        entry('measure', '/ˈmeʒə/')
      ];
      installPhonemeIndex(stale, buildPhonemeIndex(FIXTURE));
      const kept = wordsForSymbol(stale, 'ʃ');
      const lost = wordsForSymbol(stale, 'ʒ');
      expect(kept.includes('ship')).assertTrue();
      // nation 与 she/fish 不在 stale 词典里，只能留 ship
      expect(kept.join(',')).assertEqual('ship');
      expect(lost.join(',')).assertEqual('measure');
      clearPhonemeIndex();
    });

    // 干扰项池：索引里出现过的全部词，不能含重复
    it('word_pool_covers_index_without_duplicates', 0, () => {
      installPhonemeIndex(FIXTURE, buildPhonemeIndex(FIXTURE));
      const pool = indexWordPool(FIXTURE);
      clearPhonemeIndex();
      expect(pool.length).assertLarger(0);
      const seen: Set<string> = new Set<string>();
      for (const word of pool) {
        expect(seen.has(word)).assertFalse();
        seen.add(word);
      }
      expect(pool.includes('ship')).assertTrue();
      expect(pool.includes('measure')).assertTrue();
    });

    // 每个音标都不能超过自己的总量上限，也不能超过单拼写上限
    it('respects_caps_for_every_symbol', 0, () => {
      const entries: DictEntry[] = [];
      for (let i = 0; i < 40; i++) {
        entries.push(entry(wordOf('sha', i), '/ʃɪp/'));
        entries.push(entry(wordOf('sia', i), '/ˈmeʒə/'));
      }
      const index = buildPhonemeIndex(entries);
      expect(bucketOf(index, 'ʃ', 'sh').length).assertEqual(PER_SPELLING_MAX);
      let total = 0;
      index.forEach((per: Map<string, string[]>, symbol: string) => {
        let sum = 0;
        per.forEach((words: string[], spelling: string) => {
          expect(words.length <= PER_SPELLING_MAX).assertTrue();
          sum += words.length;
        });
        expect(sum <= totalFor(symbol)).assertTrue();
        total += sum;
      });
      expect(total).assertLarger(0);
    });

    // 入桶的词必须满足拼写规则，且至少一侧音标命中
    it('every_indexed_word_passes_the_same_predicate_as_the_quiz', 0, () => {
      const index = buildPhonemeIndex(FIXTURE);
      let checked = 0;
      index.forEach((per: Map<string, string[]>, symbol: string) => {
        per.forEach((words: string[], spelling: string) => {
          for (const word of words) {
            let ipa = '';
            for (const item of FIXTURE) {
              if (item.word === word) {
                ipa = item.ipa;
              }
            }
            expect(matchesSpelling(word, spelling)).assertTrue();
            const hit = exampleMatchesUs(ipa, ipa, symbol) || exampleMatchesUk(ipa, symbol);
            expect(hit).assertTrue();
            checked += 1;
          }
        });
      });
      expect(checked).assertLarger(0);
    });

    // 两段式：美式先找；美式一个都没有时才退英式
    it('prefers_american_examples_and_falls_back_to_british', 0, () => {
      const hot: DictEntry = {
        word: 'hot', ipa: '/hɒt/', ipaUs: '/hɑːt/', pos: 'adj.', meaning: 'hot',
        meaningCn: '', example: '', builtin: true
      };
      const dog: DictEntry = {
        word: 'dog', ipa: '/dɒɡ/', ipaUs: '/dɔːɡ/', pos: 'n.', meaning: 'dog',
        meaningCn: '', example: '', builtin: true
      };
      // hot 的美式 /hɑːt/ 看得到 ɑ，dog 的美式 /dɔːɡ/ 看不到
      const car: DictEntry = {
        word: 'car', ipa: '/kɑː/', ipaUs: '/kɑːr/', pos: 'n.', meaning: 'car',
        meaningCn: '', example: '', builtin: true
      };
      const both: DictEntry[] = [hot, dog, car];
      installPhonemeIndex(both, buildPhonemeIndex(both));
      const mixed = wordsForSymbol(both, 'ɑː', 'us');
      expect(mixed.includes('hot')).assertTrue();
      expect(mixed.includes('dog')).assertFalse();
      expect(mixed.includes('car')).assertTrue();
      // 英式下 ɒ 与 ɑː 分开：hot/dog 只进 ɒ 卡，car 只进 ɑː 卡
      const ukShortO = wordsForSymbol(both, 'ɒ', 'uk');
      const ukLongA = wordsForSymbol(both, 'ɑː', 'uk');
      expect(ukShortO.includes('hot')).assertTrue();
      expect(ukShortO.includes('dog')).assertTrue();
      expect(ukShortO.includes('car')).assertFalse();
      expect(ukLongA.includes('hot')).assertFalse();
      expect(ukLongA.includes('dog')).assertFalse();
      expect(ukLongA.includes('car')).assertTrue();
      // 美式无 ɒ，默认/美式仍可回退英式拿到 ɒ 词
      expect(wordsForSymbol(both, 'ɒ', 'us').includes('hot')).assertTrue();
      // 只剩 dog 时，美式 ɑː 找不到、英式 ɑː 也不该命中 ɒ 词
      const only: DictEntry[] = [dog];
      installPhonemeIndex(only, buildPhonemeIndex(only));
      expect(wordsForSymbol(only, 'ɑː', 'us').includes('dog')).assertFalse();
      expect(wordsForSymbol(only, 'ɒ', 'uk').includes('dog')).assertTrue();
      clearPhonemeIndex();
    });

    it('keeps_rhotic_schwa_examples_strictly_us', 0, () => {
      const better: DictEntry = {
        word: 'better', ipa: '/ˈbetə/', ipaUs: '/ˈbetər/', pos: 'adj.', meaning: 'better',
        meaningCn: '', example: '', builtin: true
      };
      const prisoner: DictEntry = {
        word: 'prisoner', ipa: '/ˈprɪznə/', ipaUs: '/ˈprɪzənɚ/', pos: 'n.', meaning: 'prisoner',
        meaningCn: '', example: '', builtin: true
      };
      const entries: DictEntry[] = [better, prisoner];
      installPhonemeIndex(entries, buildPhonemeIndex(entries));
      const us = wordsForSymbol(entries, 'ɚ', 'us');
      expect(us.includes('prisoner')).assertTrue();
      expect(us.includes('better')).assertFalse();
      // 英式字段里没有 ɚ，按英式查不到；ɚ 卡片由 exampleAccentFor 固定走美式
      expect(wordsForSymbol(entries, 'ɚ', 'uk').length).assertEqual(0);
      clearPhonemeIndex();
    });
  });
}
