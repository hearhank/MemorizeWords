import { describe, expect, it } from '@ohos/hypium';
import { allDirty, copyDirty, emptyDirty, mergeDirty } from '../main/ets/data/DirtyFlags';

export default function dirtyFlagsTest() {
  describe('DirtyFlags', () => {
    it('copy_is_independent_from_source', 0, () => {
      const live = emptyDirty();
      live.dictionary = true;
      const snapshot = copyDirty(live);
      // flush 期间的新修改留在实时标记里，不影响本次写库的脏域副本
      live.dictionary = false;
      live.children = true;
      expect(snapshot.dictionary).assertTrue();
      expect(snapshot.children).assertFalse();
    });

    it('merge_keeps_flags_set_during_flush', 0, () => {
      const live = emptyDirty();
      const snapshot = emptyDirty();
      snapshot.dictionary = true;
      snapshot.reviews = true;
      // 模拟写库期间发生的修改
      live.days = true;
      mergeDirty(live, snapshot);
      expect(live.days).assertTrue();
      expect(live.dictionary).assertTrue();
      expect(live.reviews).assertTrue();
      expect(live.children).assertFalse();
      // 回填不得改写来源副本
      expect(snapshot.dictionary).assertTrue();
      expect(snapshot.days).assertFalse();
    });

    it('all_dirty_marks_every_domain', 0, () => {
      const flags = allDirty();
      const covered = flags.dictionary && flags.dictionaryEdits && flags.libraries && flags.children &&
        flags.reviews && flags.days && flags.cursors && flags.messages && flags.meta &&
        flags.cleanup && flags.milestones;
      expect(covered).assertTrue();
      expect(emptyDirty().dictionary).assertFalse();
    });
  });
}
