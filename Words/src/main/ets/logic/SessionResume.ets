import { ItemKind, QuizItem, Session, SessionCard } from '../model/Models';

// 每轮开始时生成内容，整轮完成后失效；未完成的内容只保留到当天结束，第二天重新生成
// 允许轻微时钟回拨
const CLOCK_SKEW_MS: number = 60 * 60 * 1000;

// 快照只存“内容”，不存 index/results/作答记录等进度
export interface StudyContent {
  userId: string;
  mode: string;
  cards: SessionCard[];
  words: string[];
  sounds: string[];
  // 本轮序号与类型：恢复时沿用同一轮的计数与出题口径
  roundIndex?: number;
  roundKind?: string;
  // 与 words 对齐的冻结题型，恢复时不再随机重建
  wordTypes?: string[];
}

export interface StudySnapshot {
  savedAt: number;
  content: StudyContent;
}

export interface QuizItemSeed {
  kind: ItemKind;
  key: string;
  // 冻结的题型；音标固定为 phoneme
  type?: string;
}

export interface QuizContent {
  userId: string;
  noRound: boolean;
  items: QuizItemSeed[];
  roundIndex?: number;
  roundKind?: string;
  // 所属巩固链的日期，跨零点恢复后仍能回到同一条链
  chainDay?: string;
  // 是否计入当日得分；缺省视为计分，仅轮次外练习（弱项）显式置 false
  scored?: boolean;
}

export interface QuizSnapshot {
  savedAt: number;
  content: QuizContent;
}

// 学完但还没开始练习时的待练内容，进程被杀后仍能练回同一批词
export interface PracticeSeed {
  userId: string;
  words: string[];
  sounds: string[];
  roundIndex?: number;
  roundKind?: string;
  wordTypes?: string[];
}

export interface PracticeSnapshot {
  savedAt: number;
  seed: PracticeSeed;
}

interface RawStudySnapshot {
  savedAt?: number;
  content?: StudyContent;
}

interface RawQuizSnapshot {
  savedAt?: number;
  content?: QuizContent;
}

interface RawPracticeSnapshot {
  savedAt?: number;
  seed?: PracticeSeed;
}

function dayStartOf(now: number): number {
  const d = new Date(now);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

// 学习清单当天有效：第二天零点起重新生成，不按滞动 24 小时算
export function canResumeSnapshot(savedAt: number, now: number): boolean {
  if (savedAt <= 0) {
    return false;
  }
  // 明显来自未来的时间戳（时钟回拨）视为无效
  if (savedAt > now + CLOCK_SKEW_MS) {
    return false;
  }
  return dayStartOf(savedAt) === dayStartOf(now);
}

function isFrozenTypes(value: string[] | undefined, size: number): boolean {
  if (value === undefined) {
    return true;
  }
  if (!Array.isArray(value) || value.length !== size) {
    return false;
  }
  for (const type of value) {
    if (typeof type !== 'string' || type.length === 0) {
      return false;
    }
  }
  return true;
}

// 恢复内容时统一重建学习会话：卡片顺序沿用快照，进度全部归零
export function sessionFromContent(content: StudyContent, now: number): Session {
  return {
    userId: content.userId,
    mode: content.mode,
    cards: content.cards.slice(),
    index: 0,
    revealed: false,
    results: [],
    startedAt: now
  };
}

// 所有题都处理完（答对或三次答错）即本轮完成，与当前停在第几题无关
export function allQuizItemsResolved(items: QuizItem[]): boolean {
  if (items.length === 0) {
    return false;
  }
  for (const item of items) {
    if (!item.resolved) {
      return false;
    }
  }
  return true;
}

export function studySnapshotText(content: StudyContent, now: number): string {
  const snapshot: StudySnapshot = { savedAt: now, content: content };
  return JSON.stringify(snapshot);
}

export function quizSnapshotText(content: QuizContent, now: number): string {
  const snapshot: QuizSnapshot = { savedAt: now, content: content };
  return JSON.stringify(snapshot);
}

export function practiceSnapshotText(seed: PracticeSeed, now: number): string {
  const snapshot: PracticeSnapshot = { savedAt: now, seed: seed };
  return JSON.stringify(snapshot);
}

export function parseStudySnapshot(text: string): StudySnapshot | null {
  if (text.length === 0) {
    return null;
  }
  try {
    const raw = JSON.parse(text) as RawStudySnapshot;
    if (raw.savedAt === undefined || raw.content === undefined) {
      return null;
    }
    if (!Array.isArray(raw.content.cards) || raw.content.cards.length === 0) {
      return null;
    }
    if (!Array.isArray(raw.content.words) || !Array.isArray(raw.content.sounds)) {
      return null;
    }
    if (!isFrozenTypes(raw.content.wordTypes, raw.content.words.length)) {
      return null;
    }
    if (typeof raw.content.userId !== 'string' || raw.content.userId.length === 0) {
      return null;
    }
    for (const card of raw.content.cards) {
      if (card.kind !== ItemKind.WORD && card.kind !== ItemKind.PHONEME) {
        return null;
      }
      if (typeof card.key !== 'string' || card.key.length === 0) {
        return null;
      }
      if (typeof card.word !== 'string' || typeof card.ipa !== 'string' ||
        typeof card.pos !== 'string' || typeof card.meaning !== 'string') {
        return null;
      }
    }
    return { savedAt: raw.savedAt, content: raw.content };
  } catch (error) {
    return null;
  }
}

export function parseQuizSnapshot(text: string): QuizSnapshot | null {
  if (text.length === 0) {
    return null;
  }
  try {
    const raw = JSON.parse(text) as RawQuizSnapshot;
    if (raw.savedAt === undefined || raw.content === undefined) {
      return null;
    }
    if (!Array.isArray(raw.content.items) || raw.content.items.length === 0) {
      return null;
    }
    if (typeof raw.content.userId !== 'string' || raw.content.userId.length === 0) {
      return null;
    }
    if (raw.content.chainDay !== undefined &&
      (typeof raw.content.chainDay !== 'string' || raw.content.chainDay.length === 0)) {
      return null;
    }
    if (raw.content.scored !== undefined && typeof raw.content.scored !== 'boolean') {
      return null;
    }
    for (const item of raw.content.items) {
      if (item.kind !== ItemKind.WORD && item.kind !== ItemKind.PHONEME) {
        return null;
      }
      if (typeof item.key !== 'string' || item.key.length === 0) {
        return null;
      }
      if (item.type !== undefined && (typeof item.type !== 'string' || item.type.length === 0)) {
        return null;
      }
    }
    return { savedAt: raw.savedAt, content: raw.content };
  } catch (error) {
    return null;
  }
}

export function parsePracticeSnapshot(text: string): PracticeSnapshot | null {
  if (text.length === 0) {
    return null;
  }
  try {
    const raw = JSON.parse(text) as RawPracticeSnapshot;
    if (raw.savedAt === undefined || raw.seed === undefined) {
      return null;
    }
    if (!Array.isArray(raw.seed.words) || !Array.isArray(raw.seed.sounds)) {
      return null;
    }
    if (typeof raw.seed.userId !== 'string' || raw.seed.userId.length === 0) {
      return null;
    }
    if (!isFrozenTypes(raw.seed.wordTypes, raw.seed.words.length)) {
      return null;
    }
    for (const word of raw.seed.words) {
      if (typeof word !== 'string' || word.length === 0) {
        return null;
      }
    }
    for (const sound of raw.seed.sounds) {
      if (typeof sound !== 'string' || sound.length === 0) {
        return null;
      }
    }
    return { savedAt: raw.savedAt, seed: raw.seed };
  } catch (error) {
    return null;
  }
}
