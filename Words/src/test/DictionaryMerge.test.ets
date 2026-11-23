import { describe, expect, it } from '@ohos/hypium';
import { DictEntry } from '../main/ets/model/Models';
import { copyAsEdit, editOriginOf, mergeDictionaryEntries } from '../main/ets/logic/DictionaryMerge';

function entry(word: string, builtin: boolean = true, origin: string = ''): DictEntry {
  return {
    word: word,
    ipa: '',
    ipaUs: '',
    pos: '',
    meaning: word,
    meaningCn: '',
    example: '',
    builtin: builtin,
    origin: origin
  };
}

export default function dictionaryMergeTest() {
  describe('DictionaryMerge', () => {
    it('replaces_bundled_entry_in_place', 0, () => {
      const bundled = [entry('apple'), entry('banana'), entry('cherry')];
      const edit = entry('apricot', false, 'apple');
      const merged = mergeDictionaryEntries(bundled, [edit], bundled);
      expect(merged.length).assertEqual(3);
      expect(merged[0].word).assertEqual('apricot');
      expect(merged[1].word).assertEqual('banana');
      expect(merged[0].builtin).assertFalse();
      expect(merged[0].origin).assertEqual('apple');
    });

    it('appends_custom_entries_without_duplicates', 0, () => {
      const bundled = [entry('apple'), entry('banana')];
      const custom = [entry('zebra', false), entry('Apple', false), entry('yak', false)];
      const merged = mergeDictionaryEntries(bundled, [], custom);
      // Apple 与内置 apple 规范化后重复，被跳过
      expect(merged.length).assertEqual(4);
      expect(merged[2].word).assertEqual('zebra');
      expect(merged[3].word).assertEqual('yak');
      expect(merged[2].builtin).assertFalse();
    });

    it('keeps_orphan_edits', 0, () => {
      const bundled = [entry('apple')];
      const orphan = entry('ghost', false, 'missing');
      const merged = mergeDictionaryEntries(bundled, [orphan], []);
      expect(merged.length).assertEqual(2);
      expect(merged[1].word).assertEqual('ghost');
    });

    it('copies_edit_with_origin', 0, () => {
      const source = entry('apple');
      const copy = copyAsEdit(source, 'apple');
      expect(copy.builtin).assertFalse();
      expect(copy.origin).assertEqual('apple');
      expect(editOriginOf(copy)).assertEqual('apple');
      expect(editOriginOf(entry('apple'))).assertEqual('apple');
    });
  });
}
