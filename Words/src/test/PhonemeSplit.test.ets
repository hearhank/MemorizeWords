import { describe, expect, it } from '@ohos/hypium';
import { IpaSource, phonemesForWord, wordHasPhoneme } from '../main/ets/logic/PhonemeSplit';

// 只提供测试需要的词形→音标，模拟词典查询
class StubIpaSource implements IpaSource {
  ipaOf(word: string): string {
    if (word === 'bed') return '/bed/';
    if (word === 'room') return '/ruːm/';
    if (word === 'hand') return '/hænd/';
    if (word === 'writing') return '/ˈraɪtɪŋ/';
    if (word === 'court') return '/kɔːt/';
    if (word === 'out') return '/aʊt/';
    if (word === 'set') return '/set/';
    if (word === 'sight') return '/saɪt/';
    if (word === 'seeing') return '/ˈsiːɪŋ/';
    if (word === 'what') return '/wɒt/';
    if (word === 'so') return '/səʊ/';
    if (word === 'ever') return '/ˈevə/';
    return '';
  }
}

function testSource(): IpaSource {
  return new StubIpaSource();
}

function has(word: string, ipa: string, symbol: string): boolean {
  return wordHasPhoneme(word, ipa, symbol, testSource());
}

export default function phonemeSplitTest() {
  describe('PhonemeSplit', () => {
    it('compound_tail_keeps_letters_separate', 0, () => {
      // bed|room：d 属前一音节 coda，r 属后一音节 onset
      expect(has('bedroom', '/ˈbedruːm/', 'd')).assertTrue();
      expect(has('bedroom', '/ˈbedruːm/', 'r')).assertTrue();
    });

    // 站点音标表没有 tr / dr / ts / dz，这四个音已从音标表删除，
    // 含它们的音标按 t + r 这类单音切分
    it('dropped_clusters_decompose_into_single_sounds', 0, () => {
      expect(has('train', '/treɪn/', 'tr')).assertFalse();
      expect(has('train', '/treɪn/', 't')).assertTrue();
      expect(has('train', '/treɪn/', 'r')).assertTrue();
      expect(has('cats', '/kæts/', 'ts')).assertFalse();
      expect(has('cats', '/kæts/', 's')).assertTrue();
    });

    // 还剩的簇音（tʃ / dʒ）保持整体，不会被词典拆词误切成 t + ʃ
    it('keeps_affricates_intact', 0, () => {
      expect(has('teacher', '/ˈtiːtʃə/', 'tʃ')).assertTrue();
      expect(has('teacher', '/ˈtiːtʃə/', 'ʃ')).assertFalse();
      expect(has('juice', '/dʒuːs/', 'dʒ')).assertTrue();
    });

    it('weak_tail_tery_has_no_tr', 0, () => {
      // battery = bat|ter|y，t 与 r 不在同一个音节首
      expect(has('battery', '/ˈbætri/', 't')).assertTrue();
      expect(has('dormitory', '/ˈdɔːmɪtri/', 't')).assertTrue();
    });

    it('words_without_clusters_are_untouched', 0, () => {
      const symbols = phonemesForWord('cat', '/kæt/', testSource());
      expect(symbols.join(' ')).assertEqual('k æ t');
    });
  });
}
