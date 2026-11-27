import { describe, expect, it } from '@ohos/hypium';
import { DictEntry } from '../main/ets/model/Models';
import { copyAsEdit, editOriginOf, mergeDictionaryEntries, persistedEntries } from '../main/ets/logic/DictionaryMerge';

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

    it('persists_only_user_words', 0, () => {
      const list = [entry('apple'), entry('zebra', false), entry('apricot', false, 'apple')];
      const rows = persistedEntries(list);
      // 内置词条由随包 JSON 重建，修改副本存在编辑表，两者都不入库
      expect(rows.length).assertEqual(1);
      expect(rows[0].word).assertEqual('zebra');
    });

    it('persists_nothing_from_bundled_dictionary', 0, () => {
      const bundled = [entry('apple'), entry('banana')];
      const merged = mergeDictionaryEntries(bundled, [], []);
      expect(merged.length).assertEqual(2);
      expect(persistedEntries(merged).length).assertEqual(0);
    });

    it('persists_user_words_surviving_merge', 0, () => {
      const bundled = [entry('apple')];
      const custom = entry('zebra', false);
      const merged = mergeDictionaryEntries(bundled, [], [custom]);
      const rows = persistedEntries(merged);
      expect(rows.length).assertEqual(1);
      expect(rows[0] === custom).assertTrue();
    });
  });
}
