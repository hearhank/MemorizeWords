import { describe, expect, it } from '@ohos/hypium';
import { diffRows } from '../main/ets/data/RowDiff';

export default function rowDiffTest() {
  describe('RowDiff', () => {
    it('detects_new_changed_and_unchanged', 0, () => {
      const previous = new Map<string, string>();
      previous.set('a', '1');
      previous.set('b', '2');
      const next = new Map<string, string>();
      next.set('a', '1');
      next.set('b', '3');
      next.set('c', '4');
      const diff = diffRows(previous, next);
      // a 未变不写；b 内容变化；c 新增
      expect(diff.upsertKeys.length).assertEqual(2);
      expect(diff.upsertKeys.indexOf('b') >= 0).assertTrue();
      expect(diff.upsertKeys.indexOf('c') >= 0).assertTrue();
      expect(diff.upsertKeys.indexOf('a') < 0).assertTrue();
      expect(diff.deleteKeys.length).assertEqual(0);
    });

    it('detects_deleted_keys', 0, () => {
      const previous = new Map<string, string>();
      previous.set('a', '1');
      previous.set('b', '2');
      const next = new Map<string, string>();
      next.set('a', '1');
      const diff = diffRows(previous, next);
      expect(diff.upsertKeys.length).assertEqual(0);
      expect(diff.deleteKeys.length).assertEqual(1);
      expect(diff.deleteKeys[0]).assertEqual('b');
    });

    it('rename_is_delete_plus_upsert', 0, () => {
      const previous = new Map<string, string>();
      previous.set('apple', 'sig');
      const next = new Map<string, string>();
      next.set('apples', 'sig');
      const diff = diffRows(previous, next);
      expect(diff.upsertKeys.length).assertEqual(1);
      expect(diff.upsertKeys[0]).assertEqual('apples');
      expect(diff.deleteKeys.length).assertEqual(1);
      expect(diff.deleteKeys[0]).assertEqual('apple');
    });

    it('empty_sides_produce_empty_diff', 0, () => {
      const empty = new Map<string, string>();
      const diff = diffRows(empty, empty);
      expect(diff.upsertKeys.length).assertEqual(0);
      expect(diff.deleteKeys.length).assertEqual(0);
      const next = new Map<string, string>();
      next.set('a', '1');
      // 首次写入：全部作为新增
      const first = diffRows(empty, next);
      expect(first.upsertKeys.length).assertEqual(1);
      // 清空：全部作为删除
      const cleared = diffRows(next, empty);
      expect(cleared.deleteKeys.length).assertEqual(1);
    });

    it('same_signature_is_not_rewritten', 0, () => {
      const previous = new Map<string, string>();
      previous.set('a', 'x');
      const next = new Map<string, string>();
      next.set('a', 'x');
      const diff = diffRows(previous, next);
      expect(diff.upsertKeys.length).assertEqual(0);
      expect(diff.deleteKeys.length).assertEqual(0);
    });
  });
}
