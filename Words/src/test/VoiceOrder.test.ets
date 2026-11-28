import { describe, expect, it } from '@ohos/hypium';
import { TtsVoice, genderRank, sortVoices } from '../main/ets/logic/VoiceOrder';

function voice(person: number, gender: string, installed: boolean): TtsVoice {
  return { person: person, gender: gender, description: '', installed: installed };
}

export default function voiceOrderTest() {
  describe('VoiceOrder', () => {
    it('ranks_female_then_male_then_unknown', 0, () => {
      expect(genderRank('Female')).assertEqual(0);
      expect(genderRank('female')).assertEqual(0);
      expect(genderRank('Male')).assertEqual(1);
      expect(genderRank('')).assertEqual(2);
    });

    it('sorts_installed_first_then_gender_then_person', 0, () => {
      const list: TtsVoice[] = [
        voice(9, 'Male', false),
        voice(8, 'Female', false),
        voice(21, 'Male', true),
        voice(13, 'Female', true),
        voice(4, '', true)
      ];
      const sorted = sortVoices(list);
      const order = sorted.map((item: TtsVoice) => item.person).join(',');
      // 已安装（女 13 → 男 21 → 未知 4）在前，未安装（女 8 → 男 9）在后
      expect(order).assertEqual('13,21,4,8,9');
      expect(list[0].person).assertEqual(9);
    });
  });
}
