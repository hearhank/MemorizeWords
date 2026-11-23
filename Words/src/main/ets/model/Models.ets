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
  // 学完后闭眼回想的倒计时秒数，默认 30
  recallSeconds?: number;
  // TTS 朗读速度，默认 1.0；ttsPerson 为 0 表示自动选择系统英文音色
  ttsRate?: number;
  ttsPerson?: number;
  // 固定到首页的错词，按添加顺序保存
  pinnedWords?: string[];
}

export const DEFAULT_RECALL_SECONDS: number = 30;
export const DEFAULT_TTS_RATE: number = 1.0;
export const MIN_TTS_RATE: number = 0.6;
export const MAX_TTS_RATE: number = 1.4;

export function recallSecondsOf(child: ChildProfile | undefined): number {
  if (child && child.recallSeconds !== undefined && child.recallSeconds > 0) {
    return child.recallSeconds;
  }
  return DEFAULT_RECALL_SECONDS;
}

export function clampTtsRate(rate: number): number {
  if (!Number.isFinite(rate) || rate <= 0) {
    return DEFAULT_TTS_RATE;
  }
  return Math.min(MAX_TTS_RATE, Math.max(MIN_TTS_RATE, Math.round(rate * 100) / 100));
}

export function ttsRateOf(child: ChildProfile | undefined): number {
  if (child && child.ttsRate !== undefined && child.ttsRate > 0) {
    return clampTtsRate(child.ttsRate);
  }
  return DEFAULT_TTS_RATE;
}

export function ttsPersonOf(child: ChildProfile | undefined): number {
  if (child && child.ttsPerson !== undefined && child.ttsPerson > 0) {
    return child.ttsPerson;
  }
  return 0;
}

export interface DictEntry {
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
  builtin: boolean;
  // 修改内置词条时生成的副本，指向被覆盖的系统词条；删除副本后恢复原词条
  origin?: string;
}

// accent 为 us 时优先美式音标，没有美式时退回英式
export function ipaFor(entry: DictEntry, accent: string): string {
  if (accent === 'us' && entry.ipaUs.length > 0) {
    return entry.ipaUs;
  }
  return entry.ipa;
}

// 英文释义为空时退回中文释义；都没有时显示 N/A，避免卡片释义空白
export function meaningText(entry: DictEntry): string {
  if (entry.meaning.length > 0) {
    return entry.meaning;
  }
  return entry.meaningCn.length > 0 ? entry.meaningCn : 'N/A';
}

// 卡片释义：开启中文时优先用中文释义，否则一律英文
export function meaningFor(entry: DictEntry, showCn: boolean): string {
  if (showCn && entry.meaningCn.length > 0) {
    return entry.meaningCn;
  }
  return meaningText(entry);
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
  // 兼容旧数据：历史完成次数，用于连续天数与周/月统计
  sessions: number;
  // 今日已完成的完整轮次（学习 + 练习 + 小结）
  rounds: number;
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
  ipaAccent: string;
  // 卡片释义是否显示中文；关闭时全部显示英文
  showMeaningCn: boolean;
  // 每日学习提醒
  reminderEnabled: boolean;
  reminderHour: number;
  reminderMinute: number;
  // 已发布到系统的提醒 id，0 表示没有
  reminderId: number;
  // PIN 保护范围
  pinSettings: boolean;
  pinDelete: boolean;
  pinReset: boolean;
  // 在线查词地址模板，用 {word} 作为单词占位符
  lookupUrl: string;
  // 用户显式登记的自建查词域名，逗号分隔；内置有道域名始终允许
  lookupHosts: string;
}

// 应用内消息：只在 24 小时内保留，用于 Today 页消息条和消息中心
export interface AppMessage {
  id: string;
  // review / backup / progress / result / error
  kind: string;
  title: string;
  body: string;
  createdAt: number;
  read: boolean;
}

export interface AppState {
  version: number;
  children: ChildProfile[];
  dictionary: DictEntry[];
  // 对内置词条的本地修改，启动合并时覆盖随包数据
  dictionaryEdits: DictEntry[];
  // 已在「待整理」列表确认编辑过的词，不再出现在列表里
  cleanupDone: string[];
  libraries: Library[];
  reviews: ReviewState[];
  days: DayState[];
  cursors: Cursor[];
  settings: Settings;
  activeChildId: string;
  parentPin: string;
  // 最近一次导出备份的时间，0 表示从未备份
  lastBackupAt: number;
  // 导入或恢复后有新数据，提示用户导出一次备份
  dirtySinceBackup: boolean;
  // 最近一次成功写盘的时间戳，用于启动时比较 JSON 存档与数据库哪份更新
  lastSavedAt: number;
  // 随包词典指纹：与当前资源一致时启动可跳过解析和合并
  dictionaryFingerprint: string;
  // 已经提示过的里程碑，格式 childId|type|value
  milestones: string[];
  // 24 小时内的应用内消息，过期自动清理
  messages: AppMessage[];
  // 未完成学习/练习的内容快照（JSON），30 分钟内重新进入沿用同一批内容、进度从头
  sessionSnapshot: string;
  quizSnapshot: string;
  // 学完但尚未开始练习的待练内容，避免进程退出后练习换成另一批词
  practiceSnapshot: string;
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
  kind: ItemKind;
  type: string;
  key: string;
  prompt: string;
  hint: string;
  options: string[];
  correctIndex: number;
  // 字母填空：'_' 表示待填位置，其余字符（含空格、连字符、撇号）原样显示
  maskedWord?: string;
}

// 一道练习题；答错后按原题型重新入队，最多出现三次
export interface QuizItem {
  question: QuizQuestion;
  attempts: number;
  // 1 表示首次答对，0 表示首次答错，-1 表示还没作答
  firstTry: number;
  resolved: boolean;
}

export interface QuizSession {
  childId: string;
  items: QuizItem[];
  index: number;
  answered: boolean;
  picked: number;
  typed: string;
  // 答错后正在展示学习卡复习，复习完再继续
  reviewing: QuizItem | null;
  // 本轮是否已经计入今日轮次，避免重复计数
  roundDone: boolean;
  // 快捷复习：临时队列，不计入每日轮次
  noRound: boolean;
  startedAt: number;
  // 主练习才写内容快照；弱项/快捷复习每次重新出题
  resumable?: boolean;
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
    studyMode: 'mixed',
    ipaAccent: 'uk',
    showMeaningCn: false,
    reminderEnabled: false,
    reminderHour: 19,
    reminderMinute: 0,
    reminderId: 0,
    pinSettings: true,
    pinDelete: true,
    pinReset: true,
    lookupUrl: 'https://dict.youdao.com/jsonapi?q={word}',
    lookupHosts: ''
  };
}

export function createEmptyState(): AppState {
  return {
    version: 1,
    children: [],
    dictionary: [],
    dictionaryEdits: [],
    cleanupDone: [],
    libraries: [],
    reviews: [],
    days: [],
    cursors: [],
    settings: defaultSettings(),
    activeChildId: '',
    parentPin: '1234',
    lastBackupAt: 0,
    dirtySinceBackup: false,
    lastSavedAt: 0,
    dictionaryFingerprint: '',
    milestones: [],
    messages: [],
    sessionSnapshot: '',
    quizSnapshot: '',
    practiceSnapshot: ''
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
