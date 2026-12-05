import { describe, expect, it } from '@ohos/hypium';
import { AppMessage, AppState, createEmptyState } from '../main/ets/model/Models';
import { MESSAGE_KEEP_LIMIT, NoticeSpec, appendMessage, dropNotice, pruneMessages, sortedMessages,
  unreadCount, upsertNotice } from '../main/ets/data/MessageCenter';

const USER = 'u1';
const OTHER = 'u2';

function message(kind: string, createdAt: number, read: boolean = false, userId: string = USER): AppMessage {
  return {
    id: `m-${userId}-${kind}-${createdAt}`, kind: kind, userId: userId, title: kind, body: kind,
    createdAt: createdAt, read: read
  };
}

function stateWith(messages: AppMessage[]): AppState {
  const state = createEmptyState();
  state.messages = messages;
  return state;
}

function notice(kind: string, active: boolean, title: string, userId: string = USER,
  unreadWhenActivated: boolean = false, removeWhenResolved: boolean = false): NoticeSpec {
  return {
    kind: kind, userId: userId, active: active, title: title, body: 'b',
    doneTitle: 'D', doneBody: 'd', unreadWhenActivated: unreadWhenActivated,
    removeWhenResolved: removeWhenResolved
  };
}

export default function messageCenterTest() {
  describe('MessageCenter', () => {
    // 提醒不按时间失效：只留条数兜底，跨天也照旧保留
    it('keeps_messages_regardless_of_age', 0, () => {
      const now = 1000000000;
      const state = stateWith([message('old', now - 25 * 3600 * 1000), message('fresh', now - 3600 * 1000)]);
      expect(pruneMessages(state)).assertFalse();
      expect(state.messages.length).assertEqual(2);
      const yearsAgo = stateWith([message('ancient', now - 400 * 24 * 3600 * 1000)]);
      expect(pruneMessages(yearsAgo)).assertFalse();
      expect(yearsAgo.messages.length).assertEqual(1);
    });

    // 无界增长会拖慢每次落盘：超过条数上限时裁掉最老的
    it('trims_to_the_newest_when_over_the_limit', 0, () => {
      const list: AppMessage[] = [];
      for (let i = 0; i < MESSAGE_KEEP_LIMIT + 5; i++) {
        list.push(message(`m${i}`, 1000 + i));
      }
      const state = stateWith(list);
      expect(pruneMessages(state)).assertTrue();
      expect(state.messages.length).assertEqual(MESSAGE_KEEP_LIMIT);
      const kinds = state.messages.map((m: AppMessage) => m.kind);
      expect(kinds.includes('m0')).assertFalse();
      expect(kinds.includes(`m${MESSAGE_KEEP_LIMIT + 4}`)).assertTrue();
    });

    it('appends_with_dedupe', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      expect(appendMessage(state, 'error', USER, 'Title', 'Body', now)).assertTrue();
      expect(appendMessage(state, 'error', USER, 'Title', 'Body', now)).assertFalse();
      expect(state.messages.length).assertEqual(1);
      expect(state.messages[0].read).assertFalse();
      expect(state.messages[0].userId).assertEqual(USER);
      expect(appendMessage(state, 'error', USER, 'Title', 'Other', now)).assertTrue();
      expect(state.messages.length).assertEqual(2);
      // 同一个错误发生在另一个学习者身上不该被当成重复吞掉
      expect(appendMessage(state, 'error', OTHER, 'Title', 'Body', now)).assertTrue();
      expect(state.messages.length).assertEqual(3);
    });

    // 通知类错误（error-notify）与普通 error 一样按内容去重，否则会反复刷屏
    it('dedupes_both_error_kinds_by_content', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      expect(appendMessage(state, 'error-notify', USER, 'T', 'B', now)).assertTrue();
      expect(appendMessage(state, 'error-notify', USER, 'T', 'B', now)).assertFalse();
      expect(state.messages.length).assertEqual(1);
      // 两种 kind 是两条不同的记录（点击去向不同）
      expect(appendMessage(state, 'error', USER, 'T', 'B', now)).assertTrue();
      expect(state.messages.length).assertEqual(2);
    });

    // 进度消息的标题按天重复（「完成第 9 轮」），按内容去重会把今天的新记录吞掉
    it('progress_messages_are_never_deduped', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      expect(appendMessage(state, 'progress', USER, '完成第 9 轮', '今天已完成 9 / 20 轮。',
        now - 20 * 3600 * 1000)).assertTrue();
      expect(appendMessage(state, 'progress', USER, '完成第 9 轮', '今天已完成 9 / 20 轮。', now)).assertTrue();
      expect(state.messages.length).assertEqual(2);
    });

    // 巩固提醒：重新到期时文案会变，必须重新算未读，否则首页消息条再也不会显示它
    it('notice_reactivates_unread_and_refreshes_time', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      expect(upsertNotice(state, notice('consolidation', true, 'P1', USER, true), now)).assertTrue();
      expect(state.messages[0].read).assertFalse();
      // 用户看过并完成了这一次 → 解除并标读
      state.messages[0].read = true;
      expect(upsertNotice(state, notice('consolidation', false, 'P1', USER, true), now)).assertTrue();
      expect(state.messages[0].read).assertTrue();
      // 下一次到期（文案变了）→ 重新未读，时间刷新为本次触发时刻
      expect(upsertNotice(state, notice('consolidation', true, 'P2', USER, true), now + 5000)).assertTrue();
      expect(state.messages[0].read).assertFalse();
      expect(state.messages[0].title).assertEqual('P2');
      expect(state.messages[0].createdAt).assertEqual(now + 5000);
      // 内容没变且已读 → 保持已读，不在消息条里反复刷
      state.messages[0].read = true;
      expect(upsertNotice(state, notice('consolidation', true, 'P2', USER, true), now + 9000)).assertFalse();
      expect(state.messages[0].read).assertTrue();
    });

    // 巩固完成后删掉提醒行，避免和「第 N 轮 · 巩固练习完成」重复记两遍
    it('removes_notice_when_resolved', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      const spec = notice('consolidation', true, 'P1', USER, true, true);
      expect(upsertNotice(state, spec, now)).assertTrue();
      expect(state.messages.length).assertEqual(1);
      // 解决：提醒行被移除，且不再写成完成文案
      expect(upsertNotice(state, notice('consolidation', false, 'P1', USER, true, true), now + 1000))
        .assertTrue();
      expect(state.messages.length).assertEqual(0);
      // 没有该 kind 的行时返回 false，不反复算变化
      expect(upsertNotice(state, notice('consolidation', false, 'P1', USER, true, true), now + 2000))
        .assertFalse();
      // 其它提醒不受影响：仍保留完成行
      expect(upsertNotice(state, notice('review', true, 'R'), now + 3000)).assertTrue();
      expect(upsertNotice(state, notice('review', false, 'R'), now + 4000)).assertTrue();
      expect(state.messages.length).assertEqual(1);
      expect(state.messages[0].title).assertEqual('D');
    });

    it('upserts_persistent_notice', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      // 无需求且无历史记录时不创建
      expect(upsertNotice(state, notice('review', false, 'Due'), now)).assertFalse();
      expect(state.messages.length).assertEqual(0);
      // 有需求时创建，内容变化时更新
      expect(upsertNotice(state, notice('review', true, 'Due'), now)).assertTrue();
      expect(state.messages.length).assertEqual(1);
      expect(upsertNotice(state, notice('review', true, 'Due'), now)).assertFalse();
      // 解除时改为完成文案并标记已读
      expect(upsertNotice(state, notice('review', false, 'Due'), now)).assertTrue();
      expect(state.messages[0].title).assertEqual('D');
      expect(state.messages[0].read).assertTrue();
    });

    it('keeps_one_notice_per_kind', 0, () => {
      const now = 1000000000;
      const state = stateWith([
        message('review', now - 3000),
        message('review', now - 2000),
        message('backup', now - 1000)
      ]);
      // 清理重复的同 kind 提醒也算一次变化
      expect(upsertNotice(state, notice('review', true, 'Due'), now)).assertTrue();
      expect(state.messages.length).assertEqual(2);
      let reviews = 0;
      for (const item of state.messages) {
        if (item.kind === 'review') {
          reviews += 1;
          expect(item.title).assertEqual('Due');
        }
      }
      expect(reviews).assertEqual(1);
    });

    // 两个学习者同 kind 的提醒各存一行，互不覆盖、互不删除
    it('keeps_one_notice_per_kind_and_user', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      expect(upsertNotice(state, notice('consolidation', true, 'P1', USER), now)).assertTrue();
      expect(upsertNotice(state, notice('consolidation', true, 'P1', OTHER), now)).assertTrue();
      expect(state.messages.length).assertEqual(2);
      // 只解除一个人：另一行必须留着
      expect(dropNotice(state, 'consolidation', USER)).assertTrue();
      expect(state.messages.length).assertEqual(1);
      expect(state.messages[0].userId).assertEqual(OTHER);
      // 再删一次：没有可删的行，返回 false
      expect(dropNotice(state, 'consolidation', USER)).assertFalse();
    });

    it('sorts_and_counts_unread', 0, () => {
      const now = 1000000000;
      const state = stateWith([message('b', now - 2000), message('a', now - 1000, true), message('c', now - 3000)]);
      const list = sortedMessages(state, now);
      expect(list[0].kind).assertEqual('a');
      expect(list[2].kind).assertEqual('c');
      expect(unreadCount(state, now)).assertEqual(2);
    });
  });
}
