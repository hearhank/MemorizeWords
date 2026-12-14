import { describe, expect, it } from '@ohos/hypium';
import { Settings, copySettings, defaultSettings } from '../main/ets/model/Models';

export default function settingsCopyTest() {
  describe('SettingsCopy', () => {
    it('copy_is_independent_of_source', 0, () => {
      const source: Settings = defaultSettings();
      const copy: Settings = copySettings(source);
      copy.wordsPerSession = 99;
      copy.uiLanguage = 'zh';
      // 改副本不得影响原对象：否则 settings() 又会把活引用泄漏出去
      expect(source.wordsPerSession).assertEqual(12);
      expect(source.uiLanguage).assertEqual('en');
    });

    it('copy_carries_every_field', 0, () => {
      const source: Settings = defaultSettings();
      source.wordsPerSession = 7;
      source.maxSessionsPerDay = 3;
      source.consolidationMode = 'sample';
      source.consolidationSize = 9;
      source.uiLanguage = 'zh';
      source.studyMode = 'ipa';
      source.ipaAccent = 'us';
      source.showMeaningCn = true;
      source.cardFollowUiLanguage = false;
      source.autoSpeakOnCard = false;
      source.reminderEnabled = true;
      source.reminderHour = 8;
      source.reminderMinute = 45;
      source.reminderId = 42;
      source.pinSettings = false;
      source.pinDelete = false;
      source.pinReset = false;
      source.pinDisabled = true;
      source.lookupSource = 'cambridge';
      source.lookupUrl = 'https://example.com/{word}';
      source.lookupHosts = 'example.com';
      const copy: Settings = copySettings(source);
      expect(copy.wordsPerSession).assertEqual(7);
      expect(copy.maxSessionsPerDay).assertEqual(3);
      expect(copy.consolidationMode).assertEqual('sample');
      expect(copy.consolidationSize).assertEqual(9);
      expect(copy.uiLanguage).assertEqual('zh');
      expect(copy.studyMode).assertEqual('ipa');
      expect(copy.ipaAccent).assertEqual('us');
      expect(copy.showMeaningCn).assertTrue();
      expect(copy.cardFollowUiLanguage).assertFalse();
      expect(copy.autoSpeakOnCard).assertFalse();
      expect(copy.reminderEnabled).assertTrue();
      expect(copy.reminderHour).assertEqual(8);
      expect(copy.reminderMinute).assertEqual(45);
      expect(copy.reminderId).assertEqual(42);
      expect(copy.pinSettings).assertFalse();
      expect(copy.pinDelete).assertFalse();
      expect(copy.pinReset).assertFalse();
      expect(copy.pinDisabled).assertTrue();
      expect(copy.lookupSource).assertEqual('cambridge');
      expect(copy.lookupUrl).assertEqual('https://example.com/{word}');
      expect(copy.lookupHosts).assertEqual('example.com');
    });

    it('card_labels_default_to_following_language', 0, () => {
      const source: Settings = defaultSettings();
      expect(copySettings(source).cardFollowUiLanguage).assertTrue();
      // 旧数据缺这个字段时按跟随界面语言处理，而不是当成关闭
      const legacy: Settings = defaultSettings();
      legacy.cardFollowUiLanguage = undefined;
      expect(copySettings(legacy).cardFollowUiLanguage).assertTrue();
    });
  });
}
