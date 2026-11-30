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

// 追加一条消息。只对 error 做内容去重：自动上报的同一错误会反复触发，
// 而 progress / 巩固这类消息的标题会按天重复（「完成第 9 轮」），
// 按内容去重会把今天的新记录当成重复吞掉 —— 表现就是“丢了一轮记录”。
export function appendMessage(state: AppState, kind: string, title: string, body: string,
  now: number): boolean {
  pruneMessages(state, now);
  if (kind === 'error') {
    for (const message of state.messages) {
      if (message.kind === kind && message.title === title && message.body === body) {
        return false;
      }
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

// 到期复习/备份提醒这类持续状态：有就更新为一条，解除时标记已读；返回是否有变化。
// unreadWhenActivated：提醒重新生效且文案变了时重新标为未读。
// 巩固提醒必须开这个：否则它第一次被解决时就永久 read=true，
// 以后再到期也不会出现在首页消息条里（用户只会觉得“提醒没发生”）。
// removeWhenResolved：解决后直接删掉这条行。巩固用得上——它的完成已经有一条
// 「第 N 轮 · 巩固练习 X 完成」的独立记录，再留一条「已完成」就是同一件事记两遍。
export function upsertNotice(state: AppState, kind: string, active: boolean, title: string, body: string,
  doneTitle: string, doneBody: string, now: number, unreadWhenActivated: boolean = false,
  removeWhenResolved: boolean = false): boolean {
  const dropResolved = !active && removeWhenResolved;
  // 同 kind 只保留一条：旧版本或重复写入可能留下多条，这里顺手清掉
  let existing: AppMessage | undefined = undefined;
  let changed = false;
  const kept: AppMessage[] = [];
  for (const message of state.messages) {
    if (message.kind !== kind) {
      kept.push(message);
      continue;
    }
    if (dropResolved || existing !== undefined) {
      changed = true;
      continue;
    }
    existing = message;
    kept.push(message);
  }
  if (changed) {
    state.messages = kept;
  }
  // 已解决且要求不保留残留行：删完就结束，不再写成完成文案
  if (dropResolved) {
    return changed;
  }
  const nextTitle = active ? title : doneTitle;
  const nextBody = active ? body : doneBody;
  if (existing) {
    if (existing.title !== nextTitle || existing.body !== nextBody || (!active && !existing.read)) {
      const contentChanged = existing.title !== nextTitle || existing.body !== nextBody;
      existing.title = nextTitle;
      existing.body = nextBody;
      if (!active) {
        // 已解决的提醒不再算未读，避免消息条重复提示
        existing.read = true;
      } else if (unreadWhenActivated && contentChanged) {
        // 新一次到期：重新算未读，并把时间更新为本次触发时刻，否则列表里永远是最早那一次的时间
        existing.read = false;
        existing.createdAt = now;
      }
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
