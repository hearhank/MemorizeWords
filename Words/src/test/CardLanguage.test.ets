import { describe, expect, it } from '@ohos/hypium';
import { cardLabelsInChinese, cardShowsChinese } from '../main/ets/model/Models';

export default function cardLanguageTest() {
  describe('CardLanguage', () => {
    it('meaning_follows_its_own_switch', 0, () => {
      expect(cardShowsChinese(true, 'zh')).assertTrue();
      expect(cardShowsChinese(true, 'en')).assertFalse();
      expect(cardShowsChinese(false, 'zh')).assertFalse();
      // 释义开关不影响卡片文案：中文界面下标签照样跟随语言
      expect(cardLabelsInChinese(true, 'zh')).assertTrue();
    });

    it('labels_follow_language_switch', 0, () => {
      expect(cardLabelsInChinese(true, 'zh')).assertTrue();
      expect(cardLabelsInChinese(true, 'en')).assertFalse();
      expect(cardLabelsInChinese(false, 'zh')).assertFalse();
      expect(cardLabelsInChinese(false, 'en')).assertFalse();
    });

    it('two_switches_are_independent', 0, () => {
      // 释义中文 + 文案英文：沉浸式界面仍能看中文释义
      expect(cardShowsChinese(true, 'zh')).assertTrue();
      expect(cardLabelsInChinese(false, 'zh')).assertFalse();
      // 释义英文 + 文案中文：中文界面里读者要原版释义
      expect(cardShowsChinese(false, 'zh')).assertFalse();
      expect(cardLabelsInChinese(true, 'zh')).assertTrue();
    });
  });
}
