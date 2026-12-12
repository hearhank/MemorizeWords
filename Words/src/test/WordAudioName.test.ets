import { describe, expect, it } from '@ohos/hypium';
import { audioFileName } from '../main/ets/service/WordAudioCache';

export default function wordAudioNameTest() {
  describe('WordAudioName', () => {
    it('file_name_is_the_word_itself', 0, () => {
      expect(audioFileName('Bear', 'us')).assertEqual('us_bear.mp3');
      expect(audioFileName('  give up ', 'us')).assertEqual('us_give up.mp3');
      // 中间空格保留，短语与单词用同一套规则反查
      expect(audioFileName('New York', 'us')).assertEqual('us_new york.mp3');
    });

    it('accent_prefix_keeps_the_two_recordings_apart', 0, () => {
      expect(audioFileName('car', 'uk')).assertEqual('uk_car.mp3');
      expect(audioFileName('car', 'us')).assertEqual('us_car.mp3');
      // 非法口音按美式
      expect(audioFileName('car', '')).assertEqual('us_car.mp3');
    });

    it('path_characters_are_replaced', 0, () => {
      expect(audioFileName('and/or', 'us')).assertEqual('us_and_or.mp3');
      expect(audioFileName('well:known', 'uk')).assertEqual('uk_well_known.mp3');
    });

    it('empty_word_has_no_file', 0, () => {
      expect(audioFileName('', 'us')).assertEqual('');
      expect(audioFileName('   ', 'uk')).assertEqual('');
    });
  });
}
