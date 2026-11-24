import { describe, expect, it } from '@ohos/hypium';
import { AppMessage, AppState, createEmptyState } from '../main/ets/model/Models';
import { appendMessage, pruneMessages, sortedMessages, unreadCount, upsertNotice } from '../main/ets/data/MessageCenter';

function message(kind: string, createdAt: number, read: boolean = false): AppMessage {
  return { id: `m-${kind}-${createdAt}`, kind: kind, title: kind, body: kind, createdAt: createdAt, read: read };
}

function stateWith(messages: AppMessage[]): AppState {
  const state = createEmptyState();
  state.messages = messages;
  return state;
}

export default function messageCenterTest() {
  describe('MessageCenter', () => {
    it('prunes_messages_older_than_24h', 0, () => {
      const now = 1000000000;
      const state = stateWith([message('old', now - 25 * 3600 * 1000), message('fresh', now - 3600 * 1000)]);
      expect(pruneMessages(state, now)).assertTrue();
      expect(state.messages.length).assertEqual(1);
      expect(state.messages[0].kind).assertEqual('fresh');
      // 无过期项时返回 false
      expect(pruneMessages(state, now)).assertFalse();
    });

    it('appends_with_dedupe', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      expect(appendMessage(state, 'error', 'Title', 'Body', now)).assertTrue();
      expect(appendMessage(state, 'error', 'Title', 'Body', now)).assertFalse();
      expect(state.messages.length).assertEqual(1);
      expect(state.messages[0].read).assertFalse();
      expect(appendMessage(state, 'error', 'Title', 'Other', now)).assertTrue();
      expect(state.messages.length).assertEqual(2);
    });

    it('upserts_persistent_notice', 0, () => {
      const now = 1000000000;
      const state = stateWith([]);
      // 无需求且无历史记录时不创建
      expect(upsertNotice(state, 'review', false, 'Due', 'body', 'Done', 'done', now)).assertFalse();
      expect(state.messages.length).assertEqual(0);
      // 有需求时创建，内容变化时更新
      expect(upsertNotice(state, 'review', true, 'Due', 'body', 'Done', 'done', now)).assertTrue();
      expect(state.messages.length).assertEqual(1);
      expect(upsertNotice(state, 'review', true, 'Due', 'body', 'Done', 'done', now)).assertFalse();
      // 解除时改为完成文案并标记已读
      expect(upsertNotice(state, 'review', false, 'Due', 'body', 'Done', 'done', now)).assertTrue();
      expect(state.messages[0].title).assertEqual('Done');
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
      expect(upsertNotice(state, 'review', true, 'Due', 'body', 'Done', 'done', now)).assertTrue();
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

    it('sorts_and_counts_unread', 0, () => {
      const now = 1000000000;
      const state = stateWith([message('a', now - 2000), message('b', now - 1000, true), message('c', now - 3000)]);
      const list = sortedMessages(state, now);
      expect(list[0].kind).assertEqual('b');
      expect(list[2].kind).assertEqual('c');
      expect(unreadCount(state, now)).assertEqual(2);
    });
  });
}
