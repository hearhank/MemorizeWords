export enum ItemKind {
  WORD = 'word',
  PHONEME = 'phoneme'
}

export enum Grade {
  AGAIN = 0,
  HARD = 1,
  GOOD = 2
}

export interface ChildProfile {
  id: string;
  name: string;
  color: string;
  createdAt: number;
  wordsPerSession?: number;
  maxSessionsPerDay?: number;
  pauseNewRatio?: number;
}

export interface DictEntry {
  word: string;
  ipa: string;
  pos: string;
  meaning: string;
  example: string;
  builtin: boolean;
}

export interface Unit {
  id: string;
  title: string;
  words: string[];
}

export interface Library {
  id: string;
  childId: string;
  name: string;
  units: Unit[];
}

export interface ReviewState {
  childId: string;
  kind: ItemKind;
  key: string;
  ease: number;
  intervalDays: number;
  reps: number;
  dueAt: number;
  lastGrade: number;
  goodStreak: number;
  mastered: boolean;
  lastAt: number;
  lapses: number;
  weakScore?: number;
}

export interface DayState {
  key: string;
  childId: string;
  date: string;
  sessions: number;
  newIntroduced: number;
  lastUnmasteredRatio: number;
}

export interface Cursor {
  childId: string;
  libraryId: string;
  unitId: string;
  updatedAt: number;
}

export interface Settings {
  wordsPerSession: number;
  maxSessionsPerDay: number;
  pauseNewRatio: number;
  reviewBumpRatio: number;
  uiLanguage: string;
  studyMode: string;
}

export interface AppState {
  version: number;
  children: ChildProfile[];
  dictionary: DictEntry[];
  libraries: Library[];
  reviews: ReviewState[];
  days: DayState[];
  cursors: Cursor[];
  settings: Settings;
  activeChildId: string;
  parentPin: string;
}

export interface SessionCard {
  kind: ItemKind;
  key: string;
  word: string;
  ipa: string;
  pos: string;
  meaning: string;
}

export interface Session {
  childId: string;
  mode: string;
  cards: SessionCard[];
  index: number;
  revealed: boolean;
  results: number[];
  startedAt: number;
}

export interface QuizQuestion {
  type: string;
  key: string;
  prompt: string;
  hint: string;
  options: string[];
  correctIndex: number;
}

export interface QuizSession {
  childId: string;
  questions: QuizQuestion[];
  index: number;
  results: number[];
  answered: boolean;
  picked: number;
  typed: string;
  startedAt: number;
}

export interface PlanResult {
  cards: SessionCard[];
  reason: string;
}

export interface QuizPlan {
  questions: QuizQuestion[];
  reason: string;
}

export interface CardTarget {
  kind: ItemKind;
  key: string;
}

export const REASON_NONE = '';
export const REASON_NO_CHILD = 'no-child';
export const REASON_NO_LIBRARY = 'no-library';
export const REASON_ALL_DONE = 'all-done';
export const REASON_DAILY_LIMIT = 'daily-limit';
export const REASON_NO_CARDS = 'no-cards';
export const REASON_NO_LEARNED = 'no-learned';

export function defaultSettings(): Settings {
  return {
    wordsPerSession: 12,
    maxSessionsPerDay: 10,
    pauseNewRatio: 0.5,
    reviewBumpRatio: 0.3,
    uiLanguage: 'en',
    studyMode: 'mixed'
  };
}

export function createEmptyState(): AppState {
  return {
    version: 1,
    children: [],
    dictionary: [],
    libraries: [],
    reviews: [],
    days: [],
    cursors: [],
    settings: defaultSettings(),
    activeChildId: '',
    parentPin: '1234'
  };
}

export function normWord(word: string): string {
  return word.trim().toLowerCase();
}

export function todayKey(): string {
  const d = new Date();
  const m = d.getMonth() + 1;
  const day = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const dd = day < 10 ? `0${day}` : `${day}`;
  return `${d.getFullYear()}-${mm}-${dd}`;
}

export function newId(prefix: string): string {
  return `${prefix}_${Date.now().toString(36)}_${Math.floor(Math.random() * 100000).toString(36)}`;
}
