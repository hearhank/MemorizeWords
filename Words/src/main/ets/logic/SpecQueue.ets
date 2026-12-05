import { SpecQueueItem, normWord } from '../model/Models';

// 学习卡上点「编辑此词条」但不直接搜词时，把词排进「词条规范」等人工处理。
// 队列按加入时间倒序展示，同一个词只留一条，处理完由规范页移除。

export function isQueued(list: SpecQueueItem[], word: string): boolean {
  const key = normWord(word);
  if (key.length === 0) {
    return false;
  }
  for (const item of list) {
    if (normWord(item.word) === key) {
      return true;
    }
  }
  return false;
}

// 重复加入视为上浮：把时间刷新到现在，列表按时间倒序自然排到最前
export function queueWord(list: SpecQueueItem[], word: string, now: number): SpecQueueItem[] {
  const key = normWord(word);
  if (key.length === 0) {
    return list.slice();
  }
  const next: SpecQueueItem[] = [];
  let found = false;
  for (const item of list) {
    if (normWord(item.word) === key) {
      next.push({ word: key, addedAt: now });
      found = true;
    } else {
      next.push(item);
    }
  }
  if (!found) {
    next.push({ word: key, addedAt: now });
  }
  return next;
}

export function unqueueWord(list: SpecQueueItem[], word: string): SpecQueueItem[] {
  const key = normWord(word);
  const next: SpecQueueItem[] = [];
  for (const item of list) {
    if (normWord(item.word) !== key) {
      next.push(item);
    }
  }
  return next;
}

// 后加的在最前
export function queueDesc(list: SpecQueueItem[]): SpecQueueItem[] {
  const next = list.slice();
  next.sort((a: SpecQueueItem, b: SpecQueueItem) => {
    if (a.addedAt !== b.addedAt) {
      return b.addedAt - a.addedAt;
    }
    return a.word.localeCompare(b.word);
  });
  return next;
}

export function parseSpecQueue(raw: string | undefined): SpecQueueItem[] {
  const list: SpecQueueItem[] = [];
  if (raw === undefined || raw.length === 0) {
    return list;
  }
  try {
    const parsed = JSON.parse(raw) as SpecQueueItem[];
    if (!Array.isArray(parsed)) {
      return list;
    }
    for (const item of parsed) {
      if (item === null || item === undefined) {
        continue;
      }
      const word = typeof item.word === 'string' ? normWord(item.word) : '';
      const addedAt = typeof item.addedAt === 'number' && Number.isFinite(item.addedAt) ? item.addedAt : 0;
      if (word.length === 0 || isQueued(list, word)) {
        continue;
      }
      list.push({ word: word, addedAt: addedAt });
    }
  } catch (error) {
  }
  return list;
}
