import { describe, expect, it } from '@ohos/hypium';
import { dictEntryOf, dictRowOf, dictSignature } from '../main/ets/data/DictRow';
import { DictEntry } from '../main/ets/model/Models';

export default function dictRowTest() {
  describe('DictRow', () => {
    it('round_trip_keeps_all_fields', 0, () => {
      const entry: DictEntry = {
        word: 'Apple',
        ipa: '/ˈæp(ə)l/',
        ipaUs: '/ˈæp(ə)l/',
        pos: 'n.',
        meaning: 'a round fruit',
        meaningCn: '苹果',
        example: 'An apple a day.',
        builtin: true,
        origin: 'apple'
      };
      const back = dictEntryOf(dictRowOf(entry));
      expect(back.word).assertEqual(entry.word);
      expect(back.ipa).assertEqual(entry.ipa);
      expect(back.ipaUs).assertEqual(entry.ipaUs);
      expect(back.pos).assertEqual(entry.pos);
      expect(back.meaning).assertEqual(entry.meaning);
      expect(back.meaningCn).assertEqual(entry.meaningCn);
      expect(back.example).assertEqual(entry.example);
      expect(back.builtin).assertTrue();
      expect(back.origin).assertEqual('apple');
      // 往返前后签名一致，sync 不会误判为变化
      expect(dictSignature(back)).assertEqual(dictSignature(entry));
    });

    it('round_trip_sparse_entry', 0, () => {
      const entry: DictEntry = {
        word: 'cat',
        ipa: '',
        ipaUs: '',
        pos: '',
        meaning: '',
        meaningCn: '',
        example: '',
        builtin: false
      };
      const back = dictEntryOf(dictRowOf(entry));
      expect(back.builtin).assertFalse();
      // 空 origin 不落字段，但签名保持等价
      expect(back.origin === undefined).assertTrue();
      expect(dictSignature(back)).assertEqual(dictSignature(entry));
    });

    it('explicit_empty_origin_row', 0, () => {
      // 数据库里 origin 是空串（非 NULL）、builtin=0 的旧自建词条
      const entry = dictEntryOf({
        word_key: 'dog',
        word: 'dog',
        ipa: '/dɒɡ/',
        ipa_us: '/dɔːɡ/',
        pos: 'n.',
        meaning: 'a pet',
        meaning_cn: '狗',
        example: '',
        builtin: 0,
        origin: ''
      });
      expect(entry.builtin).assertFalse();
      expect(entry.origin === undefined).assertTrue();
      expect(entry.meaningCn).assertEqual('狗');
    });

    it('row_key_is_normalized_word', 0, () => {
      const row = dictRowOf({
        word: '  Apple ',
        ipa: '',
        ipaUs: '',
        pos: '',
        meaning: '',
        meaningCn: '',
        example: '',
        builtin: false
      });
      expect(row.word_key).assertEqual('apple');
      // 原拼写保留，便于展示
      expect(row.word).assertEqual('  Apple ');
    });
  });
}
