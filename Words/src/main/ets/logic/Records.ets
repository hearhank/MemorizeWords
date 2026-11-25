import { AppState, CardTarget, ItemKind, QuizPlan, QuizQuestion, REASON_NO_LEARNED, REASON_NONE, ReviewState } from '../model/Models';
import { buildSoundQuestion, buildWordQuestion } from './Scheduler';

// 记录页展示与卡片组共用的条目单位：直接复用 CardTarget，避免两套类型

export interface RoundRecord {
  userId: string;
  startedAt: number;
  items: CardTarget[];
}

export function recordId(item: CardTarget): string {
  return `${item.kind}|${item.key}`;
}

// 轮次按时间倒排；同一项只保留最近一次出现（后面的覆盖前面的），被完全覆盖的轮次不展示
export function orderRounds(rounds: RoundRecord[]): RoundRecord[] {
  const ordered = rounds.slice().sort((a: RoundRecord, b: RoundRecord) => b.startedAt - a.startedAt);
  const seen: Set<string> = new Set<string>();
  const result: RoundRecord[] = [];
  for (const round of ordered) {
    const kept: CardTarget[] = [];
    for (const item of round.items) {
      const id = recordId(item);
      if (seen.has(id)) {
        continue;
      }
      seen.add(id);
      kept.push(item);
    }
    if (kept.length > 0) {
      result.push({ userId: round.userId, startedAt: round.startedAt, items: kept });
    }
  }
  return result;
}

// 卡片组顺序必须与列表一致：按已排序的轮次依次摊平
export function flattenRounds(rounds: RoundRecord[]): CardTarget[] {
  const items: CardTarget[] = [];
  for (const round of rounds) {
    for (const item of round.items) {
      items.push(item);
    }
  }
  return items;
}

// 弱项：weakScore 高的在前，同分看练习失败次数；只收紧当前用户且仍有弱项分的条目
export function weakItems(reviews: ReviewState[], userId: string): CardTarget[] {
  const weak = reviews
    .filter((r: ReviewState) => r.userId === userId && (r.weakScore === undefined ? 0 : r.weakScore) > 0)
    .sort((a: ReviewState, b: ReviewState) => {
      const scoreA = a.weakScore === undefined ? 0 : a.weakScore;
      const scoreB = b.weakScore === undefined ? 0 : b.weakScore;
      if (scoreB !== scoreA) {
        return scoreB - scoreA;
      }
      return b.lapses - a.lapses;
    });
  const seen: Set<string> = new Set<string>();
  const items: CardTarget[] = [];
  for (const review of weak) {
    const item: CardTarget = { kind: review.kind, key: review.key };
    const id = recordId(item);
    if (seen.has(id)) {
      continue;
    }
    seen.add(id);
    items.push(item);
  }
  return items;
}

// 收藏：最后收进来的排最前
export function favoriteItems(pinned: CardTarget[]): CardTarget[] {
  const items: CardTarget[] = [];
  for (let i = pinned.length - 1; i >= 0; i--) {
    items.push(pinned[i]);
  }
  return items;
}

// 一键生成练习：从指定位置往后取用户一轮的数量，越界直接截断
export function sliceFrom(items: CardTarget[], start: number, count: number): CardTarget[] {
  const result: CardTarget[] = [];
  if (count <= 0 || start < 0 || start >= items.length) {
    return result;
  }
  const end = Math.min(items.length, start + count);
  for (let i = start; i < end; i++) {
    result.push(items[i]);
  }
  return result;
}

// 音标与字母卡不能进单词练习题，交给音标练习流程
export function wordItemsOnly(items: CardTarget[]): CardTarget[] {
  return items.filter((item: CardTarget) => item.kind === ItemKind.WORD);
}

export function phonemeItemsOnly(items: CardTarget[]): CardTarget[] {
  return items.filter((item: CardTarget) => item.kind === ItemKind.PHONEME);
}

// 混合练习：单词与短语走单词题，音标走音标题，题目顺序与卡片顺序一致；字母卡只浏览不生成题目
export function buildMixedQuiz(state: AppState, userId: string, items: CardTarget[]): QuizPlan {
  const questions: QuizQuestion[] = [];
  let wordIndex = 0;
  for (const item of items) {
    if (item.kind === ItemKind.PHONEME) {
      const sound = buildSoundQuestion(state, userId, item.key);
      if (sound) {
        questions.push(sound);
      }
      continue;
    }
    if (item.kind !== ItemKind.WORD) {
      continue;
    }
    const word = buildWordQuestion(state, item.key, wordIndex);
    wordIndex += 1;
    if (word) {
      questions.push(word);
    }
  }
  return { questions: questions, reason: questions.length > 0 ? REASON_NONE : REASON_NO_LEARNED };
}
