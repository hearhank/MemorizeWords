import { describe, expect, it } from '@ohos/hypium';
import { pastedLibraryName } from '../main/ets/logic/ImportName';

export default function importNameTest() {
  describe('ImportName', () => {
    it('uses_the_first_unit_title_as_library_name', 0, () => {
      expect(pastedLibraryName('### Unit 1\napple 苹果\nbanana 香蕉')).assertEqual('Unit 1');
    });

    // 标题只认第一行：第一行是词条时，后面的标题不能抢走词库名
    it('ignores_titles_after_the_first_line', 0, () => {
      expect(pastedLibraryName('apple 苹果\n### Unit 2\nbanana')).assertEqual('Pasted');
    });

    it('falls_back_when_title_is_empty_or_missing', 0, () => {
      expect(pastedLibraryName('###\napple')).assertEqual('Pasted');
      expect(pastedLibraryName('')).assertEqual('Pasted');
    });

    it('skips_leading_blank_lines', 0, () => {
      expect(pastedLibraryName('\n\n   \n### Food\r\napple')).assertEqual('Food');
    });
  });
}
