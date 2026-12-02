import { describe, expect, it } from '@ohos/hypium';
import { DictEntry, ipaFor } from '../main/ets/model/Models';

function entryOf(ipa: string, ipaUs: string): DictEntry {
  return {
    word: 'test',
    ipa: ipa,
    ipaUs: ipaUs,
    pos: '',
    meaning: '',
    meaningCn: '',
    example: '',
    builtin: true
  };
}

export default function ipaDisplayTest() {
  describe('IpaDisplay', () => {
    // 音标与发音统一美式：有美式就取美式，缺美式才回退英式
    it('uses_american_ipa', 0, () => {
      expect(ipaFor(entryOf('/ˈbɒstən/', '/ˈbɔːstən/'), 'us')).assertEqual('/ˈbɔːstən/');
      expect(ipaFor(entryOf('/dɒɡ/', '/dɔːɡ/'), 'us')).assertEqual('/dɔːɡ/');
    });

    it('falls_back_to_british_when_american_is_missing', 0, () => {
      expect(ipaFor(entryOf('/kæt/', ''), 'us')).assertEqual('/kæt/');
      expect(ipaFor(entryOf('', '/kæt/'), 'us')).assertEqual('/kæt/');
      expect(ipaFor(entryOf('', ''), 'us')).assertEqual('');
    });
  });
}
