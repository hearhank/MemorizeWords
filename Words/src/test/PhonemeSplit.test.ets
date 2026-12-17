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
    if (word === 'foot') return '/fʊt/';
    if (word === 'step') return '/step/';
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
    it('compound_tail_splits_dr', 0, () => {
      // bed|room：d 属前一音节 coda，r 属后一音节 onset
      expect(has('bedroom', '/ˈbedruːm/', 'dr')).assertFalse();
      expect(has('bedroom', '/ˈbedruːm/', 'd')).assertTrue();
      expect(has('bedroom', '/ˈbedruːm/', 'r')).assertTrue();
    });

    // foot|step 的 t 与 s 属不同词素，不能被最长匹配吃成破擦音 /ts/
    it('compound_boundary_splits_ts', 0, () => {
      expect(has('footstep', '/ˈfʊtstep/', 'ts')).assertFalse();
      expect(has('footstep', '/ˈfʊtstep/', 't')).assertTrue();
      expect(has('footstep', '/ˈfʊtstep/', 's')).assertTrue();
    });

    it('compound_with_consonant_between_splits_dr', 0, () => {
      // hand|writing：拼写中间隔着 w，音标里 d 与 r 仍然相邻
      expect(has('handwriting', '/ˈhændraɪtiŋ/', 'dr')).assertFalse();
    });

    it('real_onset_cluster_is_kept', 0, () => {
      // dream 的 dr 是音节首辅音丛，不能拆
      expect(has('dream', '/driːm/', 'dr')).assertTrue();
      // children = chil|dren，dr 是第二个音节的 onset
      expect(has('children', '/ˈtʃɪldrən/', 'dr')).assertTrue();
    });

    it('cuurts_courtroom_splits_tr', 0, () => {
      expect(has('courtroom', '/ˈkɔːtruːm/', 'tr')).assertFalse();
    });

    it('outset_and_sightseeing_split_ts', 0, () => {
      expect(has('outset', '/ˈaʊtset/', 'ts')).assertFalse();
      expect(has('sightseeing', '/ˈsaɪtsiːɪŋ/', 'ts')).assertFalse();
    });

    it('unmatched_part_ipa_keeps_cluster', 0, () => {
      // 整词写作 /hwɒt/ 而词典里 what 是 /wɒt/，两边分词序列对不上；
      // 无法证实词素边界时保持原样，宁可不拆也不误拆
      expect(has('whatsoever', '/hwɒtsəʊˈevə/', 'ts')).assertTrue();
    });

    it('parses_american_bare_ɔ_ipa', 0, () => {
      const tokens = phonemesForWord('draw', '/drɔ/', testSource(), true);
      expect(tokens.includes('ɔː')).assertTrue();
    });

    it('weak_tail_tery_has_no_tr', 0, () => {
      // battery = bat|ter|y，t 与 r 不在同一个音节首
      expect(has('battery', '/ˈbætri/', 'tr')).assertFalse();
      expect(has('dormitory', '/ˈdɔːmɪtri/', 'tr')).assertFalse();
    });

    it('weak_tail_tsy_has_no_ts', 0, () => {
      expect(has('curtsy', '/ˈkɜːtsɪ/', 'ts')).assertFalse();
    });

    it('try_ending_keeps_tr', 0, () => {
      // geometry = ge|om|e|try，try 是独立音节，tr 是真 onset
      expect(has('geometry', '/dʒɪˈɒmətri/', 'tr')).assertTrue();
    });

    it('etymological_split_does_not_override_syllable', 0, () => {
      // cartridge = car|tridge、portray = por|tray、wardrobe = war|drobe：
      // 拼写能切成两个词，但簇本身是真 onset，不能拆
      expect(has('cartridge', '/ˈkɑːtridʒ/', 'tr')).assertTrue();
      expect(has('portray', '/pɔːˈtreɪ/', 'tr')).assertTrue();
      expect(has('wardrobe', '/ˈwɔːdrəʊb/', 'dr')).assertTrue();
    });

    it('quartz_keeps_ts', 0, () => {
      // of /kwɔːts/ 的 ts 是词尾真簇，不能因为拼写含 tz 就拆
      expect(has('quartz', '/kwɔːts/', 'ts')).assertTrue();
    });

    it('force_split_word_without_part_entries', 0, () => {
      // Switzerland 的后半不是词典词，靠白名单补上音节边界
      expect(has('Switzerland', '/ˈswɪtsələnd/', 'ts')).assertFalse();
    });

    it('words_without_clusters_are_untouched', 0, () => {
      const symbols = phonemesForWord('cat', '/kæt/', testSource());
      expect(symbols.join(' ')).assertEqual('k æ t');
    });

    // 组词（tʃ / dʒ）同样走簇逻辑，不能被词典拆词误切成 t + ʃ
    it('keeps_affricates_intact', 0, () => {
      expect(has('teacher', '/ˈtiːtʃə/', 'tʃ')).assertTrue();
      expect(has('teacher', '/ˈtiːtʃə/', 'ʃ')).assertFalse();
      expect(has('juice', '/dʒuːs/', 'dʒ')).assertTrue();
    });
  });
}
