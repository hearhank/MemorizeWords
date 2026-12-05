import { AppState, CardTarget, DayState, ItemKind, QuizPlan, QuizQuestion, REASON_NO_LEARNED, REASON_NONE, TypeScore } from '../model/Models';
import { buildPhonemeQuestionOfType, buildWordQuestion } from './Scheduler';
import { PHONEME_SOUND_TYPE } from './Score';

// 记录页与卡片组共用的条目单位直接复用 CardTarget；轮次展示已改为学习池，
// 轮次排序函数随之删除（round_log 仍写入，供以后做历史回看）

// 近 7 天每日轮次；日期键由本地时间直接拼出，与 DayState.date 同格式
export function weekRounds(state: AppState, userId: string, now: number): number[] {
  const result: number[] = [];
  for (let offset = 6; offset >= 0; offset--) {
    const date = new Date(now - offset * 24 * 60 * 60 * 1000);
    const month = date.getMonth() + 1;
    const dayOfMonth = date.getDate();
    const monthText = month < 10 ? `0${month}` : `${month}`;
    const dayText = dayOfMonth < 10 ? `0${dayOfMonth}` : `${dayOfMonth}`;
    const key = `${date.getFullYear()}-${monthText}-${dayText}`;
    const day = state.days.find((d: DayState) => d.userId === userId && d.date === key);
    result.push(day ? day.rounds : 0);
  }
  return result;
}

// 当月每日轮次，缺失的日期补 0
export function monthRounds(state: AppState, userId: string, now: number): number[] {
  const date = new Date(now);
  const year = date.getFullYear();
  const month = date.getMonth();
  const daysInMonth = new Date(year, month + 1, 0).getDate();
  const monthText = month + 1 < 10 ? `0${month + 1}` : `${month + 1}`;
  const result: number[] = [];
  for (let day = 1; day <= daysInMonth; day++) {
    const dayText = day < 10 ? `0${day}` : `${day}`;
    const key = `${year}-${monthText}-${dayText}`;
    const item = state.days.find((d: DayState) => d.userId === userId && d.date === key);
    result.push(item ? item.rounds : 0);
  }
  return result;
}

// 弱项：负分（词条，题型）按绝对值排序，同一词只保留最差的一条
export function weakItems(typeScores: TypeScore[], userId: string): CardTarget[] {
  const negative = typeScores
    .filter((s: TypeScore) => s.userId === userId && s.score < 0)
    .sort((a: TypeScore, b: TypeScore) => a.score - b.score);
  const seen: Set<string> = new Set<string>();
  const items: CardTarget[] = [];
  for (const score of negative) {
    if (seen.has(score.wordKey)) {
      continue;
    }
    seen.add(score.wordKey);
    items.push({ kind: ItemKind.WORD, key: score.wordKey });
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
export function buildMixedQuiz(state: AppState, userId: string, items: CardTarget[],
  disabledTypes: string[] = [], phonemeType: string = PHONEME_SOUND_TYPE): QuizPlan {
  const questions: QuizQuestion[] = [];
  let wordIndex = 0;
  for (const item of items) {
    if (item.kind === ItemKind.PHONEME) {
      if (phonemeType.length === 0) {
        continue;
      }
      const sound = buildPhonemeQuestionOfType(state, userId, item.key, phonemeType);
      if (sound) {
        questions.push(sound);
      }
      continue;
    }
    if (item.kind !== ItemKind.WORD) {
      continue;
    }
    const word = buildWordQuestion(state, item.key, wordIndex, disabledTypes);
    wordIndex += 1;
    if (word) {
      questions.push(word);
    }
  }
  return { questions: questions, reason: questions.length > 0 ? REASON_NONE : REASON_NO_LEARNED };
}
