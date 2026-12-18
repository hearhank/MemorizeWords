import { PHONICS_LEVELS } from '../data/PhonicsWords';
import { AppState } from '../model/Models';
import { PHONICS_SCORE_MAX, phonicsScoreOf } from './PhonicsScore';

// 自然拼读词条：词 + C/V 结构（如 CVC、CVCC）；级别只作词库分组，页面不再展示
export interface PhonicsWord {
  word: string;
  shape: string;
}

// 结构过滤：'' = 全部，其余按 C/V 串精确匹配，'OTHER' = 不属于前面几类的其它结构
export const SHAPE_ALL: string = '';
export const SHAPE_CV: string = 'CV';
export const SHAPE_CVC: string = 'CVC';
export const SHAPE_CVCV: string = 'CVCV';
export const SHAPE_OTHER: string = 'OTHER';

export const PHONICS_QUESTION_CHOICE: string = 'listen-word';
export const PHONICS_QUESTION_SPELL: string = 'listen-spell';

export function phonicsQuestionTypeAt(index: number): string {
  return index % 2 === 0 ? PHONICS_QUESTION_CHOICE : PHONICS_QUESTION_SPELL;
}

// 页面顶部按这组顺序渲染过滤按钮
export const SHAPE_FILTERS: string[] = [SHAPE_CV, SHAPE_CVC, SHAPE_CVCV, SHAPE_OTHER];

function isVowelLetter(letter: string): boolean {
  return 'aeiou'.indexOf(letter) >= 0;
}

// 把单词写成 C/V 串：y 一律按辅音处理，无需音标即可判定，规则与页面上的说明一致
export function shapeOf(word: string): string {
  const lower: string = word.toLowerCase();
  let shape: string = '';
  for (let i = 0; i < lower.length; i++) {
    const letter: string = lower.charAt(i);
    if (letter < 'a' || letter > 'z') {
      continue;
    }
    shape += isVowelLetter(letter) ? 'V' : 'C';
  }
  return shape;
}

export function allPhonicsWords(): PhonicsWord[] {
  const list: PhonicsWord[] = [];
  const seen: string[] = [];
  for (const level of PHONICS_LEVELS) {
    for (const word of level.words) {
      const key: string = word.toLowerCase();
      if (seen.includes(key)) {
        continue;
      }
      seen.push(key);
      list.push({
        word: word,
        shape: shapeOf(word)
      });
    }
  }
  return list;
}

// 只按 C/V 结构过滤
export function filterPhonics(list: PhonicsWord[], shape: string): PhonicsWord[] {
  const out: PhonicsWord[] = [];
  for (const item of list) {
    if (!matchShape(item.shape, shape)) {
      continue;
    }
    out.push(item);
  }
  return out;
}

function matchShape(shape: string, filter: string): boolean {
  if (filter.length === 0) {
    return true;
  }
  if (filter === SHAPE_OTHER) {
    return shape !== SHAPE_CV && shape !== SHAPE_CVC && shape !== SHAPE_CVCV;
  }
  return shape === filter;
}

// 当前筛选下还没满 100 的词，作为单轮拼读任务的候选池
export function phonicsTaskWords(state: AppState, userId: string, list: PhonicsWord[],
  shape: string): PhonicsWord[] {
  const out: PhonicsWord[] = [];
  for (const item of filterPhonics(list, shape)) {
    if (phonicsScoreOf(state, userId, item.word) < PHONICS_SCORE_MAX) {
      out.push(item);
    }
  }
  return out;
}
