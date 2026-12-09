import { describe, expect, it } from '@ohos/hypium';
import { audioFileName } from '../main/ets/service/WordAudioCache';

export default function wordAudioNameTest() {
  describe('WordAudioName', () => {
    it('file_name_is_the_word_itself', 0, () => {
      expect(audioFileName('Bear')).assertEqual('bear.mp3');
      expect(audioFileName('  give up ')).assertEqual('give up.mp3');
      // 中间空格保留，短语与单词用同一套规则反查
      expect(audioFileName('New York')).assertEqual('new york.mp3');
    });

    it('path_characters_are_replaced', 0, () => {
      expect(audioFileName('and/or')).assertEqual('and_or.mp3');
      expect(audioFileName('well:known')).assertEqual('well_known.mp3');
    });

    it('empty_word_has_no_file', 0, () => {
      expect(audioFileName('')).assertEqual('');
      expect(audioFileName('   ')).assertEqual('');
    });
  });
}
