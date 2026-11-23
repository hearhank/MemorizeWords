import { describe, expect, it } from '@ohos/hypium';
import { DictEntry } from '../main/ets/model/Models';
import { DictionaryIndex, dictionaryIndexFor, initialOf, markDictionaryIndexDirty } from '../main/ets/logic/DictionaryIndex';

function entry(word: string): DictEntry {
  return {
    word: word,
    ipa: '',
    ipaUs: '',
    pos: '',
    meaning: '',
    meaningCn: '',
    example: '',
    builtin: true
  };
}

export default function dictionaryIndexTest() {
  describe('DictionaryIndex', () => {
    it('finds_by_normalized_spelling', 0, () => {
      const index = new DictionaryIndex([entry('Apple'), entry('book')]);
      expect(index.size()).assertEqual(2);
      expect(index.find('apple') !== undefined).assertTrue();
      expect(index.find('  BOOK ') !== undefined).assertTrue();
      expect(index.find('pear') === undefined).assertTrue();
    });

    it('keeps_first_duplicate', 0, () => {
      const first = entry('Stand');
      const second = entry('stand');
      const index = new DictionaryIndex([first, second]);
      expect(index.size()).assertEqual(1);
      expect(index.find('stand') === first).assertTrue();
    });

    it('groups_buckets_by_initial', 0, () => {
      const index = new DictionaryIndex([entry('apple'), entry('ant'), entry('Book'), entry('1st'), entry('中文')]);
      expect(index.bucket('A').length).assertEqual(2);
      // 桶内保持词典原始顺序
      expect(index.bucket('A')[0].word).assertEqual('apple');
      expect(index.bucket('A')[1].word).assertEqual('ant');
      expect(index.bucket('B').length).assertEqual(1);
      expect(index.bucket('C').length).assertEqual(0);
      // 数字与非拉丁字符统一归入 '#'
      expect(index.bucket('#').length).assertEqual(2);
      expect(initialOf('  zebra')).assertEqual('Z');
      expect(initialOf('')).assertEqual('#');
    });

    it('shared_index_switches_between_arrays', 0, () => {
      const first: DictEntry[] = [entry('apple')];
      const second: DictEntry[] = [entry('banana')];
      expect(dictionaryIndexFor(first).find('apple') !== undefined).assertTrue();
      const switched = dictionaryIndexFor(second);
      expect(switched.find('banana') !== undefined).assertTrue();
      expect(switched.find('apple') === undefined).assertTrue();
      // 切回旧数组时也要重建，不能沿用后一次的内容
      expect(dictionaryIndexFor(first).find('apple') !== undefined).assertTrue();
    });

    it('shared_index_refreshes_on_change', 0, () => {
      const apple = entry('apple');
      const entries: DictEntry[] = [apple];
      const index = dictionaryIndexFor(entries);
      expect(index.find('apple') !== undefined).assertTrue();
      // 追加词条后长度变化，自动重建
      entries.push(entry('banana'));
      expect(dictionaryIndexFor(entries).find('banana') !== undefined).assertTrue();
      // 原地改名不会改变引用与长度，必须显式失效
      apple.word = 'apricot';
      markDictionaryIndexDirty();
      const rebuilt = dictionaryIndexFor(entries);
      expect(rebuilt.find('apple') === undefined).assertTrue();
      expect(rebuilt.find('apricot') === apple).assertTrue();
    });
  });
}
