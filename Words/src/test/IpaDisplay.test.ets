import { describe, expect, it } from '@ohos/hypium';
import { DictEntry, ipaBothFor, ipaFor } from '../main/ets/model/Models';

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
    it('shows_both_accents_joined', 0, () => {
      // 标题展示统一「英·美」，只保留一对斜杠
      expect(ipaBothFor(entryOf('/ˈbɒstən/', '/ˈbɔːstən/'))).assertEqual('/ˈbɒstən·ˈbɔːstən/');
      expect(ipaBothFor(entryOf('/dɒɡ/', '/dɔːɡ/'))).assertEqual('/dɒɡ·dɔːɡ/');
    });

    it('collapses_when_accents_match', 0, () => {
      expect(ipaBothFor(entryOf('/kæt/', '/kæt/'))).assertEqual('/kæt/');
    });

    it('falls_back_to_the_only_accent', 0, () => {
      expect(ipaBothFor(entryOf('/kæt/', ''))).assertEqual('/kæt/');
      expect(ipaBothFor(entryOf('', '/kæt/'))).assertEqual('/kæt/');
      expect(ipaBothFor(entryOf('', ''))).assertEqual('');
    });

    it('keeps_accent_setting_for_listening', 0, () => {
      // 听力与朗读仍按设置取单一口音，只有标题并列显示
      expect(ipaFor(entryOf('/dɒɡ/', '/dɔːɡ/'), 'uk')).assertEqual('/dɒɡ/');
      expect(ipaFor(entryOf('/dɒɡ/', '/dɔːɡ/'), 'us')).assertEqual('/dɔːɡ/');
      expect(ipaFor(entryOf('/dɒɡ/', ''), 'us')).assertEqual('/dɒɡ/');
    });
  });
}
