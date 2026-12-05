import { describe, expect, it } from '@ohos/hypium';
import { staleReminderIds } from '../main/ets/service/ReminderService';

export default function reminderQuotaTest() {
  describe('reminder_quota', () => {
    // 配额自愈只能拆「没人引用」的，拆掉还在等触发的会让那几轮的提醒永远不响
    it('keeps_every_referenced_reminder', 0, () => {
      const valid = [101, 102, 103, 104];
      const keep = [102, 104];
      expect(staleReminderIds(valid, keep).join(',')).assertEqual('101,103');
    });

    it('nothing_to_cancel_when_all_referenced', 0, () => {
      expect(staleReminderIds([7, 8], [7, 8]).length).assertEqual(0);
    });

    // 链上的 id 在系统侧已经消失时，valid 里没有它：不能被当成需要保留而报错
    it('ignores_keep_ids_missing_from_system', 0, () => {
      expect(staleReminderIds([9], [9, 99]).length).assertEqual(0);
    });

    it('cancels_everything_when_no_chain_is_alive', 0, () => {
      expect(staleReminderIds([1, 2, 3], []).join(',')).assertEqual('1,2,3');
    });
  });
}
