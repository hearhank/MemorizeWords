import { QuizItem, QuizQuestion } from '../model/Models';
import { isShadowType } from './Score';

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

// 跟读要开麦录音，两张连着出等于让用户连录两次。题型均衡每轮会给跟读分两份，
// 洗牌后它们可能落到相邻位置（12 题 2 份时约 17%），所以洗牌之后再拆一次。
// 音标跟读与单词跟读都算，因为两者都要录。无解时原样返回：
// 整轮都是跟读，或跟读数量超过「非跟读 + 1」，必然有相邻。
export function spaceShadowQuestions(items: QuizQuestion[]): QuizQuestion[] {
  const result = items.slice();
  const total = result.length;
  if (total < 2) {
    return result;
  }
  let shadows = 0;
  for (const item of result) {
    if (isShadowType(item.type)) {
      shadows += 1;
    }
  }
  if (shadows === 0 || shadows > total - shadows + 1) {
    return result;
  }
  for (let guard = 0; guard <= total; guard++) {
    let pairAt = -1;
    for (let i = 0; i < result.length - 1; i++) {
      if (isShadowType(result[i].type) && isShadowType(result[i + 1].type)) {
        pairAt = i;
        break;
      }
    }
    if (pairAt < 0) {
      return result;
    }
    const moved = result.splice(pairAt + 1, 1)[0];
    let placed = false;
    for (let p = 0; p <= result.length; p++) {
      const prevShadow = p > 0 && isShadowType(result[p - 1].type);
      const nextShadow = p < result.length && isShadowType(result[p].type);
      if (!prevShadow && !nextShadow) {
        result.splice(p, 0, moved);
        placed = true;
        break;
      }
    }
    // 找不到合法空位就放回原位收工，避免在死循环里打转
    if (!placed) {
      result.splice(pairAt + 1, 0, moved);
      return result;
    }
  }
  return result;
}
