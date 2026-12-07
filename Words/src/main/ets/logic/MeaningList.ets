// 释义条目拆分：中英文释义都可能用半角或全角分号分隔多条。
// 每条去掉首尾空白并合并中间连续空白，空条目丢弃。
export function splitMeanings(text: string): string[] {
  if (text.length === 0) {
    return [];
  }
  const parts: string[] = text.split(/[;；]/);
  const out: string[] = [];
  for (const part of parts) {
    const value: string = part.replace(/\s+/g, ' ').trim();
    if (value.length > 0) {
      out.push(value);
    }
  }
  return out;
}

// 卡片上的一行展示：多条用分号连接，每条已去掉多余空白
export function inlineMeanings(text: string): string {
  return splitMeanings(text).join('; ');
}

// 默认展示的释义：只取第一条，其余留给 more 弹窗
export function firstMeaning(text: string): string {
  const items: string[] = splitMeanings(text);
  return items.length > 0 ? items[0] : '';
}
