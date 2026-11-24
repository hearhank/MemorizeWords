import { ItemKind, QuizItem, Session, SessionCard } from '../model/Models';

// 退出学习/练习后，这个时间窗口内重新进入沿用同一批内容（进度从头开始）
export const SESSION_RESUME_MS: number = 30 * 60 * 1000;

// 快照只存“内容”，不存 index/results/作答记录等进度
export interface StudyContent {
  childId: string;
  mode: string;
  cards: SessionCard[];
  words: string[];
  sounds: string[];
}

export interface StudySnapshot {
  savedAt: number;
  content: StudyContent;
}

export interface QuizItemSeed {
  kind: ItemKind;
  key: string;
}

export interface QuizContent {
  childId: string;
  noRound: boolean;
  items: QuizItemSeed[];
}

export interface QuizSnapshot {
  savedAt: number;
  content: QuizContent;
}

// 学完但还没开始练习时的待练内容，进程被杀后仍能练回同一批词
export interface PracticeSeed {
  childId: string;
  words: string[];
  sounds: string[];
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

export function canResumeSnapshot(savedAt: number, now: number): boolean {
  return savedAt > 0 && now >= savedAt && now - savedAt <= SESSION_RESUME_MS;
}

// 恢复内容时统一重建学习会话：卡片顺序沿用快照，进度全部归零
export function sessionFromContent(content: StudyContent, now: number): Session {
  return {
    childId: content.childId,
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
    if (typeof raw.content.childId !== 'string' || raw.content.childId.length === 0) {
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
    if (typeof raw.content.childId !== 'string' || raw.content.childId.length === 0) {
      return null;
    }
    for (const item of raw.content.items) {
      if (item.kind !== ItemKind.WORD && item.kind !== ItemKind.PHONEME) {
        return null;
      }
      if (typeof item.key !== 'string' || item.key.length === 0) {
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
    if (typeof raw.seed.childId !== 'string' || raw.seed.childId.length === 0) {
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
