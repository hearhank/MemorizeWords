import { QuizItem } from '../model/Models';

// 已作答、未达三次、尚未结束：下一次推进时要把这道题重排回队列
export function awaitsRetry(quizAnswered: boolean, item: QuizItem): boolean {
  return quizAnswered && !item.resolved && item.attempts > 0 && item.attempts < 3;
}

// 摘掉当前位置的错题并随机插回后面；没有后段可插时留在原位等用户重答。
// 偏移量至少为 1，否则插回当前位置后 index 一推进就把它永久甩在身后。
export function requeueAfterWrong(items: QuizItem[], index: number, random: () => number): QuizItem[] {
  const result = items.slice();
  if (index < 0 || index >= result.length) {
    return result;
  }
  const item = result[index];
  result.splice(index, 1);
  const room = result.length - index;
  const offset = room > 0 ? 1 + Math.floor(random() * room) : 0;
  result.splice(index + offset, 0, item);
  return result;
}
