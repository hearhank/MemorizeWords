import { describe, expect, it } from '@ohos/hypium';
import { MEANING_MISSING, DictEntry, cardLabelsInChinese, cardShowsChinese, meaningFor } from '../main/ets/model/Models';

function entry(meaning: string, meaningCn: string): DictEntry {
  return {
    word: 'x',
    ipa: '',
    ipaUs: '',
    pos: '',
    meaning: meaning,
    meaningCn: meaningCn,
    example: '',
    builtin: true
  };
}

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

    // 中文优先 → 中文空退英文 → 英文也空给 N/A
    it('meaning_falls_back_to_english_then_na', 0, () => {
      expect(meaningFor(entry('en', ''), true)).assertEqual('en');
      expect(meaningFor(entry('en', '中文'), true)).assertEqual('中文');
      expect(meaningFor(entry('en', '中文'), false)).assertEqual('en');
      expect(meaningFor(entry('', '中文'), false)).assertEqual('中文');
      expect(meaningFor(entry('', ''), true)).assertEqual(MEANING_MISSING);
      expect(meaningFor(entry('', ''), false)).assertEqual(MEANING_MISSING);
    });
  });
}
