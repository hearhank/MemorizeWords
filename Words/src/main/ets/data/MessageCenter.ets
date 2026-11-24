import { AppMessage, AppState, newId } from '../model/Models';

export const MESSAGE_TTL_MS: number = 24 * 60 * 60 * 1000;

// 只保留 24 小时内的消息；返回是否有变化
export function pruneMessages(state: AppState, now: number): boolean {
  const cutoff = now - MESSAGE_TTL_MS;
  const kept: AppMessage[] = [];
  for (const message of state.messages) {
    if (message.createdAt >= cutoff) {
      kept.push(message);
    }
  }
  if (kept.length === state.messages.length) {
    return false;
  }
  state.messages = kept;
  return true;
}

// 追加一条消息；同样内容（kind + title + body）在保留期内不重复添加
export function appendMessage(state: AppState, kind: string, title: string, body: string,
  now: number): boolean {
  pruneMessages(state, now);
  for (const message of state.messages) {
    if (message.kind === kind && message.title === title && message.body === body) {
      return false;
    }
  }
  state.messages.push({
    id: newId('msg'),
    kind: kind,
    title: title,
    body: body,
    createdAt: now,
    read: false
  });
  return true;
}

// 到期复习/备份提醒这类持续状态：有就更新为一条，解除时标记已读；返回是否有变化
export function upsertNotice(state: AppState, kind: string, active: boolean, title: string, body: string,
  doneTitle: string, doneBody: string, now: number): boolean {
  // 同 kind 只保留一条：旧版本或重复写入可能留下多条，这里顺手清掉
  let existing: AppMessage | undefined = undefined;
  let changed = false;
  const kept: AppMessage[] = [];
  for (const message of state.messages) {
    if (message.kind !== kind) {
      kept.push(message);
    } else if (existing === undefined) {
      existing = message;
      kept.push(message);
    } else {
      changed = true;
    }
  }
  if (changed) {
    state.messages = kept;
  }
  const nextTitle = active ? title : doneTitle;
  const nextBody = active ? body : doneBody;
  if (existing) {
    if (existing.title !== nextTitle || existing.body !== nextBody || (!active && !existing.read)) {
      existing.title = nextTitle;
      existing.body = nextBody;
      // 已解决的提醒不再算未读，避免消息条重复提示
      existing.read = !active ? true : existing.read;
      return true;
    }
    return changed;
  }
  // 没有到期/备份需求时不主动创建消息，只保留已有记录的更新
  if (!active) {
    return changed;
  }
  state.messages.push({
    id: newId('msg'),
    kind: kind,
    title: nextTitle,
    body: nextBody,
    createdAt: now,
    read: false
  });
  return true;
}

// 按时间倒序返回 24 小时内的消息（会顺手清理过期项）
export function sortedMessages(state: AppState, now: number): AppMessage[] {
  pruneMessages(state, now);
  const list = state.messages.slice();
  list.sort((a: AppMessage, b: AppMessage) => b.createdAt - a.createdAt);
  return list;
}

export function unreadCount(state: AppState, now: number): number {
  let count = 0;
  for (const message of sortedMessages(state, now)) {
    if (!message.read) {
      count += 1;
    }
  }
  return count;
}
