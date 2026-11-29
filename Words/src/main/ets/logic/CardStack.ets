import { CardTarget, ItemKind } from '../model/Models';

// 卡片历史的上限：从卡片里一路点进去，最多回退这么多张
export const CARD_STACK_LIMIT: number = 50;

// 一次操作的结果：Index 把 items 与 index 一起赋给 @State，
// 避免只更新其中一个导致卡片内容与下标错位
export class CardStackState {
  items: CardTarget[] = [];
  index: number = 0;
}

function targetOf(kind: ItemKind, key: string): CardTarget {
  const target: CardTarget = { kind: kind, key: key };
  return target;
}

// 打开一张卡：整栈重置为只有这一张
export function singleCardStack(kind: ItemKind, key: string): CardStackState {
  const next = new CardStackState();
  next.items = [targetOf(kind, key)];
  next.index = 0;
  return next;
}

// 从卡片里再点进一张：丢弃当前下标之后的前进历史，超出上限时从最早的一张开始丢
export function pushCardStack(current: CardTarget[], index: number, kind: ItemKind,
  key: string): CardStackState {
  const safe = Math.max(0, Math.min(index, current.length - 1));
  const kept: CardTarget[] = current.slice(0, safe + 1);
  kept.push(targetOf(kind, key));
  while (kept.length > CARD_STACK_LIMIT) {
    kept.shift();
  }
  const next = new CardStackState();
  next.items = kept;
  next.index = kept.length - 1;
  return next;
}

// 整个列表当卡组（记录页点开、翻卡片列表）：越界下标夹到有效范围
export function cardListStack(items: CardTarget[], index: number): CardStackState {
  const next = new CardStackState();
  next.items = items.slice();
  next.index = Math.max(0, Math.min(items.length - 1, index));
  return next;
}

export function cardAt(items: CardTarget[], index: number): CardTarget | undefined {
  if (index < 0 || index >= items.length) {
    return undefined;
  }
  return items[index];
}

export function emptyCardStack(): CardStackState {
  return new CardStackState();
}

// 卡片类型的字符串形态，供 CardView 的 kind 属性使用
export function cardKindName(kind: ItemKind): string {
  if (kind === ItemKind.WORD) {
    return 'word';
  }
  if (kind === ItemKind.PHONEME) {
    return 'phoneme';
  }
  return 'letter';
}
