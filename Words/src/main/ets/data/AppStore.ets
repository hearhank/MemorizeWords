import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { DictionaryImportResult, cellValue, isHeaderRow, parseCsv, toCsv } from '../logic/DictionaryCsv';
import {
  AppMessage,
  AppState,
  ChildProfile,
  Cursor,
  DictEntry,
  DayState,
  Grade,
  ItemKind,
  Library,
  PlanResult,
  QuizItem,
  QuizQuestion,
  QuizSession,
  REASON_NONE,
  REASON_NO_LEARNED,
  ReviewState,
  Session,
  SessionCard,
  Settings,
  Unit,
  createEmptyState,
  defaultSettings,
  clampTtsRate,
  ipaFor,
  meaningFor,
  meaningText,
  newId,
  normWord,
  recallSecondsOf,
  todayKey,
  ttsPersonOf,
  ttsRateOf
} from '../model/Models';
import { SEED_UNITS, seedDictionary } from '../data/SeedData';
import { AppDatabase } from './AppDatabase';
import { DirtyFlags, allDirty, copyDirty, emptyDirty, mergeDirty } from './DirtyFlags';
import {
  appendMessage,
  pruneMessages as pruneMessageList,
  sortedMessages,
  unreadCount,
  upsertNotice as upsertNoticeEntry
} from './MessageCenter';
import { editOriginOf, mergeDictionaryEntries } from '../logic/DictionaryMerge';
import {
  PracticeSeed,
  QuizContent,
  QuizItemSeed,
  StudyContent,
  allQuizItemsResolved,
  canResumeSnapshot,
  parsePracticeSnapshot,
  parseQuizSnapshot,
  parseStudySnapshot,
  practiceSnapshotText,
  quizSnapshotText,
  sessionFromContent,
  studySnapshotText
} from '../logic/SessionResume';
import { SAVE_RETRY_LIMIT, retryDelayMs } from './SaveRetry';
import { setErrorSink } from '../common/ErrorReporter';
import { PHONEMES, PhonemeInfo, containsPhoneme } from '../data/PhonemeData';
import { buildCardSnapshot, buildCardSnapshotFor } from '../logic/CardData';
import { markDictionaryIndexDirty } from '../logic/DictionaryIndex';
import { CardService } from '../service/CardService';
import {
  advanceIfComplete,
  allDone,
  allPhonemesMastered,
  applyGrade,
  buildQuiz,
  buildQuizForKeys,
  buildReviewPlan,
  buildSoundQuestion,
  buildStudyPlan,
  buildWordQuestion,
  childLibraries,
  completeRound,
  currentLibrary,
  currentUnit,
  dueWordCount,
  duePhonemeSymbols,
  reviewWordTotal,
  effectiveSettings,
  ensureCursor,
  ensureReview,
  findEntry,
  findReview,
  freshMilestones,
  getCursor,
  getDayState,
  milestoneKey,
  Milestone,
  markBackupDone,
  needsBackupReminder,
  phonemeCard,
  rebuildQuestion,
  setCursor,
  streakDays,
  weakWordCards,
  withWeakWords,
  WORD_QUIZ_TYPES
} from '../logic/Scheduler';

const STATE_FILE = 'memorize-state.json';
const LEGACY_STATE_FILE = 'memorize-state.migrated.json';
const STATE_VERSION = 2;
// 状态变化先合并，避免答题时每个操作都同步全量写盘
const SAVE_DEBOUNCE_MS: number = 400;
const PENDING_MERGE_SUFFIX = '.pending-merge';
const BUNDLED_DICTIONARY_FILE = 'pep_dictionary.json';

export interface ImportReport {
  libraryId: string;
  libraryName: string;
  unitCount: number;
  wordCount: number;
  duplicates: number;
  missing: string[];
  skipped: number;
  empty: boolean;
}

export interface BackupPreview {
  children: number;
  libraries: number;
  dictionary: number;
  reviews: number;
  days: number;
}

const CHILD_COLORS: string[] = ['#4F7CFF', '#FF7A59', '#2FB380', '#8B5CF6', '#F2B705'];

function shuffleQuiz(items: QuizQuestion[]): QuizQuestion[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

function isSpellingLine(line: string): boolean {
  if (line.length === 0 || line.length > 60) {
    return false;
  }
  const first = line.charCodeAt(0);
  const firstIsLetter = (first >= 65 && first <= 90) || (first >= 97 && first <= 122);
  if (!firstIsLetter) {
    return false;
  }
  for (let i = 0; i < line.length; i++) {
    const char = line.charAt(i);
    const code = line.charCodeAt(i);
    const isLetter = (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
    if (!isLetter && char !== '\'' && char !== '-' && char !== ' ') {
      return false;
    }
  }
  return true;
}

function normalizeState(raw: AppState): AppState {
  const state = raw;
  if (!state.version) {
    state.version = 1;
  }
  state.version = STATE_VERSION;
  if (!state.children) {
    state.children = [];
  }
  if (!state.dictionary) {
    state.dictionary = [];
  }
  if (!state.dictionaryEdits) {
    state.dictionaryEdits = [];
  }
  if (!state.cleanupDone) {
    state.cleanupDone = [];
  }
  if (!state.libraries) {
    state.libraries = [];
  }
  if (!state.reviews) {
    state.reviews = [];
  }
  if (!state.days) {
    state.days = [];
  }
  if (!state.cursors) {
    state.cursors = [];
  }
  if (!state.settings) {
    state.settings = defaultSettings();
  } else {
    if (!state.settings.wordsPerSession) {
      state.settings.wordsPerSession = 12;
    }
    if (!state.settings.maxSessionsPerDay) {
      state.settings.maxSessionsPerDay = 10;
    }
    if (!state.settings.pauseNewRatio) {
      state.settings.pauseNewRatio = 0.5;
    }
    if (!state.settings.reviewBumpRatio) {
      state.settings.reviewBumpRatio = 0.3;
    }
    if (!state.settings.uiLanguage) {
      state.settings.uiLanguage = 'en';
    }
    if (!state.settings.studyMode) {
      state.settings.studyMode = 'mixed';
    }
    if (!state.settings.ipaAccent) {
      state.settings.ipaAccent = 'uk';
    }
    if (state.settings.reminderEnabled === undefined) {
      state.settings.reminderEnabled = false;
    }
    if (state.settings.showMeaningCn === undefined) {
      state.settings.showMeaningCn = false;
    }
    if (state.settings.reminderHour === undefined) {
      state.settings.reminderHour = 19;
    }
    if (state.settings.reminderMinute === undefined) {
      state.settings.reminderMinute = 0;
    }
    if (state.settings.reminderId === undefined) {
      state.settings.reminderId = 0;
    }
    if (state.settings.pinSettings === undefined) {
      state.settings.pinSettings = true;
    }
    if (state.settings.pinDelete === undefined) {
      state.settings.pinDelete = true;
    }
    if (state.settings.pinReset === undefined) {
      state.settings.pinReset = true;
    }
    if (!state.settings.lookupUrl) {
      state.settings.lookupUrl = 'https://dict.youdao.com/jsonapi?q={word}';
    }
    if (state.settings.lookupHosts === undefined) {
      state.settings.lookupHosts = '';
    }
  }
  if (!state.parentPin) {
    state.parentPin = '1234';
  }
  if (!state.lastBackupAt) {
    state.lastBackupAt = 0;
  }
  if (!state.dirtySinceBackup) {
    state.dirtySinceBackup = false;
  }
  if (!state.lastSavedAt) {
    state.lastSavedAt = 0;
  }
  if (!state.dictionaryFingerprint) {
    state.dictionaryFingerprint = '';
  }
  if (!state.milestones) {
    state.milestones = [];
  }
  if (!state.messages) {
    state.messages = [];
  }
  if (!state.sessionSnapshot) {
    state.sessionSnapshot = '';
  }
  if (!state.quizSnapshot) {
    state.quizSnapshot = '';
  }
  if (!state.practiceSnapshot) {
    state.practiceSnapshot = '';
  }
  if (!state.activeChildId && state.children.length > 0) {
    state.activeChildId = state.children[0].id;
  }
  for (const entry of state.dictionary) {
    if (!entry.example) {
      entry.example = '';
    }
    if (!entry.meaningCn) {
      entry.meaningCn = '';
    }
    if (!entry.ipaUs) {
      entry.ipaUs = '';
    }
  }
  for (const entry of state.dictionaryEdits) {
    if (!entry.example) {
      entry.example = '';
    }
    if (!entry.meaningCn) {
      entry.meaningCn = '';
    }
    if (!entry.ipaUs) {
      entry.ipaUs = '';
    }
    // 旧数据里的修改记录没有 origin，按原拼写补齐；副本本身不是内置词条
    if (!entry.origin) {
      entry.origin = normWord(entry.word);
    }
    entry.builtin = false;
  }
  for (const entry of state.dictionary) {
    if (entry.origin) {
      entry.builtin = false;
    }
  }
  for (const review of state.reviews) {
    if (!review.lapses) {
      review.lapses = 0;
    }
    if (review.weakScore === undefined) {
      review.weakScore = Math.min(6, review.lapses * 2);
    }
  }
  // 旧数据只在日状态里记 sessions（学完 + 练完各加一次），按两倍折算成完整轮次
  for (const day of state.days) {
    if (day.rounds === undefined) {
      day.rounds = Math.floor(day.sessions / 2);
    }
  }
  return state;
}

function sanitizeName(raw: string): string {
  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : 'User';
}

function fileBaseName(name: string): string {
  const dot = name.lastIndexOf('.');
  const base = dot > 0 ? name.substring(0, dot) : name;
  return base.length > 0 ? base : 'Imported';
}

export class AppStore {
  private static instance: AppStore | null = null;

  static get(): AppStore {
    if (AppStore.instance === null) {
      AppStore.instance = new AppStore();
    }
    return AppStore.instance;
  }

  state: AppState = createEmptyState();
  session: Session | null = null;
  quiz: QuizSession | null = null;
  private lastStudyWords: string[] = [];
  private lastStudySounds: string[] = [];
  private statePath: string = '';
  private initialized: boolean = false;
  private saveTimer: number = -1;
  private pendingFlush: boolean = false;
  private publishedMaxRounds: number = -1;
  private publishedAccent: string = '';
  // 卡片文案随语言变化，切换语言后需要重新推送
  private publishedLanguage: string = '';
  private context: common.Context | null = null;
  private bundledDictionary: DictEntry[] = [];
  private bundledLoaded: boolean = false;
  // 卡片快照只在这些数据变化后需要推送，避免每次写盘都重建
  private cardDirty: boolean = false;
  // 上次推送卡片时的日期：跨零点后到期数会变化，退后台时需重算一次
  private publishedCardDay: string = '';
  // SQLite 持久化：内存 state 作为读缓存，flush 时只提交变化的行
  private db: AppDatabase = new AppDatabase();
  private writeChain: Promise<void> = Promise.resolve();
  private dirty: DirtyFlags = emptyDirty();
  // 是否有写库事务在进行：避免两次 flush 的脏域快照互相覆盖
  private flushing: boolean = false;
  private pendingImportAll: boolean = false;
  // 连续写库失败次数；达到上限后本次会话改用单文件存档，不再反复全表重扫
  private flushFailures: number = 0;
  private degradedToFile: boolean = false;
  // 最近一次实际写盘是否失败，供 persist() 反馈给关键节点
  private lastFlushFailed: boolean = false;
  // 当前内存状态是否完整可合并：读库失败且无存档时为空状态，不能反过来覆盖数据库
  private stateMergeable: boolean = false;

  async init(context: common.Context): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.context = context;
    this.statePath = `${context.filesDir}/${STATE_FILE}`;
    const opened = await this.db.open(context);
    if (opened) {
      const loaded = await this.db.loadState();
      const merged = await this.applyPendingMerge(loaded);
      if (merged !== null) {
        // 数据库里的 state 可能由旧版本写入，缺新字段（如 settings.lookupHosts），统一补默认值
        this.state = normalizeState(merged);
        // 数据库已是最新时清掉残留 JSON；合并失败时 JSON 仍是最新数据，必须保留
        if (!this.degradedToFile) {
          this.discardStateFile();
        }
        this.stateMergeable = true;
      } else if (this.db.hadLoadError()) {
        // 读取失败时不要用空状态覆盖数据库，退回旧存档并停用本次会话写库
        this.db.close();
        const fallback = this.readLegacyState();
        if (fallback !== null) {
          this.state = fallback;
          // 保留已有标记：该文件可能正是上次降级会话写下的最新副本；
          // 本次状态不可信，不推进 lastSavedAt，下次启动仍按原时间戳比较
        } else {
          // 没有可用存档：清掉指向丢失文件的标记，避免空状态覆盖数据库
          this.clearPendingMerge();
        }
      } else {
        const legacy = this.readLegacyState();
        if (legacy !== null) {
          this.state = legacy;
          this.stateMergeable = true;
        }
        // 迁移旧存档或首次建库，都在合并内置词典后一次性写入
        this.pendingImportAll = true;
      }
    } else {
      // 数据库不可用时退回旧的单文件存档；状态不可信，本次不再新增标记
      const primary = this.readStateFile(this.statePath);
      if (primary) {
        this.state = primary;
      } else {
        const backup = this.readStateFile(`${this.statePath}.bak`);
        if (backup) {
          this.state = backup;
          await this.persist();
        } else {
          // 既无数据库也无存档：清掉指向丢失文件的标记
          this.clearPendingMerge();
        }
      }
    }
    // 二次启动：随包词典未变化时跳过 3 MB JSON 解析，直接用数据库中已合并的结果
    const fingerprint = this.bundledFingerprint(context);
    if (this.state.dictionary.length === 0 || this.state.dictionaryFingerprint !== fingerprint) {
      this.bundledDictionary = this.loadBundledDictionary(context);
      this.bundledLoaded = true;
      if (this.bundledDictionary.length > 0) {
        this.mergeBundledDictionary();
        this.state.dictionaryFingerprint = fingerprint;
      } else if (this.state.dictionary.length === 0) {
        this.state.dictionary = seedDictionary();
      }
      // 合并完成后释放随包词典对象；编辑内置词条时再按需加载
      this.bundledDictionary = [];
      this.bundledLoaded = false;
    }
    if (this.db.ready()) {
      if (this.pendingImportAll) {
        try {
          await this.db.importAll(this.state);
          this.pendingImportAll = false;
          this.stateMergeable = true;
          this.clearPendingMerge();
          this.archiveLegacyState();
        } catch (error) {
          // 建库失败时保留待导入标记，下次 flush 仍走旧存档兜底
        }
      } else {
        // 内置词典可能随版本更新，启动后同步一次差异
        this.markDictionaryDirty();
        this.markDictionaryEditsDirty();
        this.flushState();
        await this.writeChain;
      }
    }
    this.initialized = true;
    this.syncNotices();
    this.publishCard();
    // 状态就绪后再接异常上报，避免初始化期间的失败触发空状态写盘
    setErrorSink((scope: string, code: string, detail: string) => this.reportError(scope, code, detail));
  }

  // 统一异常入口：按模块给出可读文案，写入 24 小时去重的消息中心
  reportError(scope: string, code: string, detail: string): void {
    const zh = this.state.settings.uiLanguage === 'zh';
    if (scope === 'db') {
      if (code === 'open' || code === 'load') {
        this.logMessage('error', zh ? '数据读取失败' : 'Load failed',
          zh ? '本地数据库读取失败，已尝试从本地文件恢复。'
            : 'Could not read the local database; trying the local file backup.');
        return;
      }
      this.logMessage('error', zh ? '数据保存失败' : 'Save failed',
        zh ? '数据库操作失败，已自动重试；持续失败时会临时保存到本地文件。'
          : 'Database operation failed. Retried automatically; falls back to a local file if it keeps failing.');
      return;
    }
    if (scope === 'media') {
      this.logMessage('error', zh ? '音频播放失败' : 'Audio failed',
        zh ? '音频服务异常，播放可能没有声音，请稍后重试。'
          : 'Media service error; audio may be silent. Please try again.');
      return;
    }
    if (scope === 'reminder') {
      this.logMessage('error', zh ? '提醒发布失败' : 'Reminder failed',
        zh ? '无法创建系统提醒，请在系统设置中检查通知权限。'
          : 'Could not schedule the reminder. Check notification permission in system settings.');
      return;
    }
    this.logMessage('error', `${scope} · ${code}`,
      zh ? `发生未知错误（${code}）：${detail}` : `Unexpected error (${code}): ${detail}`);
  }

  private readLegacyState(): AppState | null {
    const primary = this.readStateFile(this.statePath);
    if (primary !== null) {
      return primary;
    }
    return this.readStateFile(`${this.statePath}.bak`);
  }

  private pendingMergePath(): string {
    return `${this.statePath}${PENDING_MERGE_SUFFIX}`;
  }

  private hasPendingMerge(): boolean {
    if (this.statePath.length === 0) {
      return false;
    }
    try {
      return fs.accessSync(this.pendingMergePath());
    } catch (error) {
      return false;
    }
  }

  // JSON 存档可能比数据库新：留标记，下次启动按时间戳决定用哪份
  private markPendingMerge(): void {
    try {
      const file = fs.openSync(this.pendingMergePath(), fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY |
        fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, `${Date.now()}`);
      } finally {
        fs.closeSync(file);
      }
    } catch (error) {
    }
  }

  private clearPendingMerge(): void {
    if (this.statePath.length === 0) {
      return;
    }
    try {
      if (fs.accessSync(this.pendingMergePath())) {
        fs.unlinkSync(this.pendingMergePath());
      }
    } catch (error) {
    }
  }

  // 数据库已是最新时删掉 JSON 存档，避免以后读库失败又从过期文件恢复
  private discardStateFile(): void {
    for (const path of [this.statePath, `${this.statePath}.bak`]) {
      try {
        if (path.length > 0 && fs.accessSync(path)) {
          fs.unlinkSync(path);
        }
      } catch (error) {
      }
    }
  }

  // 启动时合并降级会话：JSON 比数据库新则整库覆盖，否则丢弃过期 JSON
  private async applyPendingMerge(loaded: AppState | null): Promise<AppState | null> {
    if (!this.hasPendingMerge()) {
      return loaded;
    }
    if (loaded === null) {
      // 读库失败（保留标记等下次）或空库（随后走 pendingImportAll 建库并清标记）
      return null;
    }
    const fallback = this.readLegacyState();
    if (fallback !== null && fallback.lastSavedAt > loaded.lastSavedAt) {
      try {
        await this.db.importAll(fallback);
        this.clearPendingMerge();
        return fallback;
      } catch (error) {
        // 覆盖失败：保留标记与 JSON，本次改用文件存档，下次启动再合并
        this.degradedToFile = true;
        return fallback;
      }
    }
    this.clearPendingMerge();
    return loaded;
  }

  // 迁移完成后把旧 JSON 存档改名保留，避免下次启动重复迁移
  private archiveLegacyState(): void {
    const context = this.context;
    if (context === null) {
      return;
    }
    try {
      if (!fs.accessSync(this.statePath)) {
        return;
      }
      const target = `${context.filesDir}/${LEGACY_STATE_FILE}`;
      if (fs.accessSync(target)) {
        fs.unlinkSync(target);
      }
      fs.renameSync(this.statePath, target);
      const backupPath = `${this.statePath}.bak`;
      if (fs.accessSync(backupPath)) {
        fs.unlinkSync(backupPath);
      }
    } catch (error) {
    }
  }

  // 把当前进度同步给桌面卡片；每张卡按绑定孩子取快照，未绑定时跟随当前孩子
  private publishCard(): void {
    const context = this.context;
    if (context === null) {
      return;
    }
    try {
      const now = Date.now();
      const activeSnapshot = buildCardSnapshot(this.state, now);
      this.rememberPublishedConfig();
      CardService.writeActiveSnapshot(context, activeSnapshot);
      const ids = CardService.formIds(context);
      if (ids.length > 0) {
        const bindings = CardService.bindings(context);
        for (const formId of ids) {
          const bound = bindings[formId] ? bindings[formId] : '';
          const valid = bound.length > 0 &&
            this.state.children.some((c: ChildProfile) => c.id === bound);
          const childId = valid ? bound : this.state.activeChildId;
          const snapshot = childId === this.state.activeChildId
            ? activeSnapshot
            : buildCardSnapshotFor(this.state, childId, now);
          CardService.pushForm(context, formId, snapshot);
        }
      }
      this.cardDirty = false;
      this.publishedCardDay = todayKey();
    } catch (error) {
    }
  }

  // 卡片设置页：读取与保存某张卡绑定的孩子，空字符串表示跟随当前孩子
  cardChildFor(formId: string): string {
    const context = this.context;
    return context === null ? '' : CardService.childForForm(context, formId);
  }

  private rememberPublishedConfig(): void {
    const child = this.activeChild();
    if (!child) {
      this.publishedMaxRounds = -1;
      this.publishedAccent = '';
      this.publishedLanguage = this.state.settings.uiLanguage;
      return;
    }
    const config = effectiveSettings(this.state, child.id);
    this.publishedMaxRounds = config.maxSessionsPerDay;
    this.publishedAccent = config.ipaAccent;
    this.publishedLanguage = config.uiLanguage;
  }

  // 只有影响卡片内容的设置变化才需要推送
  private cardConfigChanged(): boolean {
    const child = this.activeChild();
    if (!child) {
      return this.state.settings.uiLanguage !== this.publishedLanguage;
    }
    const config = effectiveSettings(this.state, child.id);
    return config.maxSessionsPerDay !== this.publishedMaxRounds ||
      config.ipaAccent !== this.publishedAccent ||
      config.uiLanguage !== this.publishedLanguage;
  }

  async bindCardChild(formId: string, childId: string): Promise<void> {
    const context = this.context;
    if (context === null || formId.length === 0) {
      return;
    }
    CardService.bindFormChild(context, formId, childId);
    this.publishCard();
  }

  // 系统词库随包内置，启动时与用户自建词条合并；内置词条以随包数据为准
  private loadBundledDictionary(context: common.Context): DictEntry[] {
    try {
      const bytes = context.resourceManager.getRawFileContentSync(BUNDLED_DICTIONARY_FILE);
      const text = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
      const parsed = JSON.parse(text) as DictEntry[];
      const entries: DictEntry[] = [];
      for (const item of parsed) {
        if (!item.word || item.word.length === 0) {
          continue;
        }
        entries.push({
          word: item.word,
          ipa: item.ipa ? item.ipa : '',
          ipaUs: item.ipaUs ? item.ipaUs : '',
          pos: item.pos ? item.pos : '',
          meaning: item.meaning ? item.meaning : '',
          meaningCn: item.meaningCn ? item.meaningCn : '',
          example: item.example ? item.example : '',
          builtin: true
        });
      }
      return entries;
    } catch (error) {
      return [];
    }
  }

  // 随包词典指纹：只读字节不解析 JSON，内容未变时跳过启动合并
  private bundledFingerprint(context: common.Context): string {
    try {
      const bytes = context.resourceManager.getRawFileContentSync(BUNDLED_DICTIONARY_FILE);
      let hash = 0;
      for (let i = 0; i < bytes.length; i++) {
        hash = (hash * 31 + bytes[i]) | 0;
      }
      return `${bytes.length}:${hash}`;
    } catch (error) {
      return '';
    }
  }

  // 按需加载随包词典：启动合并后即释放，只有编辑内置词条时才需要原件
  private bundledEntries(): DictEntry[] {
    if (!this.bundledLoaded) {
      this.bundledDictionary = this.context === null ? [] : this.loadBundledDictionary(this.context);
      this.bundledLoaded = true;
    }
    return this.bundledDictionary;
  }

  private editOrigin(entry: DictEntry): string {
    return editOriginOf(entry);
  }

  private mergeBundledDictionary(): void {
    this.state.dictionary = mergeDictionaryEntries(this.bundledEntries(),
      this.state.dictionaryEdits, this.state.dictionary);
    // 合并后词典整体变化，查询索引必须重建
    markDictionaryIndexDirty();
    this.markCardDirty();
    this.dirty.dictionary = true;
    this.dirty.dictionaryEdits = true;
  }

  private readStateFile(path: string): AppState | null {
    try {
      if (!fs.accessSync(path)) {
        return null;
      }
      const raw = fs.readTextSync(path);
      if (raw.length === 0) {
        return null;
      }
      return normalizeState(JSON.parse(raw) as AppState);
    } catch (error) {
      return null;
    }
  }

  // 合并写入：400ms 内的多次状态变化只落盘一次，界面立即使用内存状态
  async save(): Promise<void> {
    this.scheduleFlush(SAVE_DEBOUNCE_MS);
  }

  // 已有定时器时不重置，避免写库失败后的退避等待被用户操作打断
  private scheduleFlush(delayMs: number): void {
    if (this.statePath.length === 0) {
      return;
    }
    this.pendingFlush = true;
    if (this.saveTimer >= 0) {
      return;
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.flushState();
    }, delayMs);
  }

  // 立即落盘：回合结束、切换孩子、设置变更等关键节点
  saveNow(): void {
    if (this.statePath.length === 0) {
      return;
    }
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    this.flushState();
  }

  // 退到后台或退出时：有未落盘修改才写入并同步卡片，避免 onBackground 与 onDestroy 重复写
  async flushNow(): Promise<void> {
    if (!this.initialized) {
      return;
    }
    if (this.saveTimer >= 0 || this.pendingFlush) {
      this.saveNow();
    }
    // 即使本轮没有新修改，也要等待已排队的写库任务完成
    await this.writeChain;
    // 写库期间产生的修改会在事务成功后自动补排，退到后台前也要等它写完
    while (this.flushing) {
      await this.writeChain;
    }
    // 只有影响卡片的数据变化过才重建快照，避免每次退后台都推送一遍；跨零点需重算到期数
    if (this.cardDirty || this.publishedCardDay !== todayKey()) {
      this.publishCard();
    }
  }

  // 关键节点真实落盘：取消节流、立即写入并等待写链结束，返回是否成功
  async persist(): Promise<boolean> {
    if (this.statePath.length === 0) {
      return false;
    }
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    this.flushState();
    await this.writeChain;
    // 写库期间产生的修改会自动补写，等它们一起落地
    while (this.flushing) {
      await this.writeChain;
    }
    return !this.lastFlushFailed;
  }

  private markCardDirty(): void {
    this.cardDirty = true;
  }

  private markDictionaryDirty(): void {
    this.dirty.dictionary = true;
    this.markCardDirty();
  }

  private markDictionaryEditsDirty(): void {
    this.dirty.dictionaryEdits = true;
    this.markCardDirty();
  }

  private markReviewsDirty(): void {
    this.dirty.reviews = true;
    this.markCardDirty();
  }

  // 快照只记录“这一轮有哪些内容”，不记录进度；每次操作刷新 30 分钟窗口起点
  private saveStudySnapshot(): void {
    const session = this.session;
    if (!session) {
      this.state.sessionSnapshot = '';
      return;
    }
    const content: StudyContent = {
      childId: session.childId,
      mode: session.mode,
      cards: session.cards,
      words: this.lastStudyWords.slice(),
      sounds: this.lastStudySounds.slice()
    };
    this.state.sessionSnapshot = studySnapshotText(content, Date.now());
  }

  // 只有整轮学完才产生待练内容；学习途中退出不应出现“去练习”入口
  private savePracticeSeed(session: Session): void {
    // 只有学习/复习轮次会进入练习；弱项学习不覆盖已有的待练内容
    if (session.mode !== 'study' && session.mode !== 'review') {
      return;
    }
    const seed: PracticeSeed = {
      childId: session.childId,
      words: this.lastStudyWords.slice(),
      sounds: this.lastStudySounds.slice()
    };
    this.state.practiceSnapshot = practiceSnapshotText(seed, Date.now());
  }

  private saveQuizSnapshot(): void {
    const quiz = this.quiz;
    if (!quiz || quiz.resumable !== true) {
      return;
    }
    const items: QuizItemSeed[] = [];
    for (const item of quiz.items) {
      items.push({ kind: item.question.kind, key: item.question.key });
    }
    const content: QuizContent = { childId: quiz.childId, noRound: quiz.noRound, items: items };
    this.state.quizSnapshot = quizSnapshotText(content, Date.now());
    // 练习也算“刚学完”的延续：同步续期待练内容，避免中途退出后 Today 入口提前消失
    this.touchPracticeSeed(quiz.childId);
  }

  private touchPracticeSeed(childId: string): void {
    const snapshot = parsePracticeSnapshot(this.state.practiceSnapshot);
    if (snapshot === null || !canResumeSnapshot(snapshot.savedAt, Date.now())) {
      return;
    }
    if (snapshot.seed.childId !== childId) {
      return;
    }
    this.state.practiceSnapshot = practiceSnapshotText(snapshot.seed, Date.now());
  }

  private dropSnapshotsOf(childId: string): void {
    const study = parseStudySnapshot(this.state.sessionSnapshot);
    if (study !== null && study.content.childId === childId) {
      this.state.sessionSnapshot = '';
    }
    const quiz = parseQuizSnapshot(this.state.quizSnapshot);
    if (quiz !== null && quiz.content.childId === childId) {
      this.state.quizSnapshot = '';
    }
    const practice = parsePracticeSnapshot(this.state.practiceSnapshot);
    if (practice !== null && practice.seed.childId === childId) {
      this.state.practiceSnapshot = '';
    }
  }

  // 恢复内容时进度一律从头：卡片顺序沿用快照，index/results/revealed 重新初始化
  private resumeStudy(childId: string, mode: string): boolean {
    const snapshot = parseStudySnapshot(this.state.sessionSnapshot);
    if (snapshot === null) {
      this.state.sessionSnapshot = '';
      return false;
    }
    if (!canResumeSnapshot(snapshot.savedAt, Date.now())) {
      this.state.sessionSnapshot = '';
      return false;
    }
    const content = snapshot.content;
    if (content.childId !== childId || content.mode !== mode) {
      return false;
    }
    this.session = sessionFromContent(content, Date.now());
    this.lastStudyWords = content.words.slice();
    this.lastStudySounds = content.sounds.slice();
    return true;
  }

  // 只恢复题目内容（单词/音标），题型与选项按当前词典重新生成，作答进度清零
  private resumeQuiz(childId: string): boolean {
    const snapshot = parseQuizSnapshot(this.state.quizSnapshot);
    if (snapshot === null) {
      this.state.quizSnapshot = '';
      return false;
    }
    if (!canResumeSnapshot(snapshot.savedAt, Date.now())) {
      this.state.quizSnapshot = '';
      return false;
    }
    const content = snapshot.content;
    if (content.childId !== childId) {
      return false;
    }
    const questions: QuizQuestion[] = [];
    for (const seed of content.items) {
      const question = seed.kind === ItemKind.PHONEME
        ? buildSoundQuestion(this.state, childId, seed.key)
        : buildWordQuestion(this.state, seed.key, Math.floor(Math.random() * WORD_QUIZ_TYPES.length));
      if (question) {
        questions.push(question);
      }
    }
    // 词条缺失导致内容无法完整重建时，放弃恢复，交给入口重新出题
    if (questions.length !== content.items.length) {
      this.state.quizSnapshot = '';
      return false;
    }
    this.quiz = this.newQuizSession(childId, questions, content.noRound);
    this.quiz.resumable = true;
    return true;
  }

  // 只读判断：是否有 30 分钟内可用的待练内容（供入口决定是否显示“继续练习”）
  hasPracticeSeed(childId: string): boolean {
    const snapshot = parsePracticeSnapshot(this.state.practiceSnapshot);
    if (snapshot === null || !canResumeSnapshot(snapshot.savedAt, Date.now())) {
      return false;
    }
    const seed = snapshot.seed;
    return seed.childId === childId && (seed.words.length > 0 || seed.sounds.length > 0);
  }

  // 学完那一轮后 30 分钟内再练习：沿用同一批单词与音标，不额外混入弱项词
  private validPracticeSeed(childId: string): PracticeSeed | null {
    const snapshot = parsePracticeSnapshot(this.state.practiceSnapshot);
    if (snapshot === null) {
      this.state.practiceSnapshot = '';
      return null;
    }
    if (!canResumeSnapshot(snapshot.savedAt, Date.now())) {
      this.state.practiceSnapshot = '';
      return null;
    }
    const seed = snapshot.seed;
    if (seed.childId !== childId) {
      return null;
    }
    if (seed.words.length === 0 && seed.sounds.length === 0) {
      return null;
    }
    return seed;
  }

  private startPracticeFromSeed(childId: string, seed: PracticeSeed): string {
    this.lastStudyWords = seed.words.slice();
    this.lastStudySounds = seed.sounds.slice();
    const questions: QuizQuestion[] = [];
    for (let i = 0; i < seed.words.length; i++) {
      const question = buildWordQuestion(this.state, seed.words[i], i % WORD_QUIZ_TYPES.length);
      if (question) {
        questions.push(question);
      }
    }
    for (const symbol of seed.sounds) {
      const question = buildSoundQuestion(this.state, childId, symbol);
      if (question) {
        questions.push(question);
      }
    }
    if (questions.length === 0) {
      return REASON_NO_LEARNED;
    }
    this.quiz = this.newQuizSession(childId, shuffleQuiz(questions));
    this.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.save();
    return REASON_NONE;
  }

  private flushState(): void {
    if (!this.db.ready() || this.pendingImportAll || this.degradedToFile) {
      this.lastFlushFailed = !this.flushStateFile();
      return;
    }
    if (this.flushing) {
      // 已有事务在写：只登记待写，事务成功后立即补一次，避免两次 flush 互相覆盖
      this.pendingFlush = true;
      return;
    }
    // 取脏域副本并清空实时标记：写库期间的新修改留在 this.dirty，不会被本次清除
    const dirty: DirtyFlags = copyDirty(this.dirty);
    this.dirty = emptyDirty();
    // 中小表每次都比对，行级 diff 后只写变化行；大表由修改点显式标脏
    dirty.children = true;
    dirty.libraries = true;
    dirty.days = true;
    dirty.cursors = true;
    dirty.messages = true;
    dirty.cleanup = true;
    dirty.milestones = true;
    dirty.meta = true;
    // 写盘时间戳：失败时只影响下次重试，成功后才随 meta 落库
    this.state.lastSavedAt = Date.now();
    const snapshot: AppState = this.state;
    this.pendingFlush = false;
    this.flushing = true;
    this.writeChain = this.writeChain
      .then((): Promise<void> => this.db.sync(snapshot, dirty))
      .then((): void => {
        this.flushing = false;
        this.flushFailures = 0;
        this.lastFlushFailed = false;
        // 数据库已是最新，之前可能残留的 JSON 降级标记可以作废
        this.stateMergeable = true;
        this.clearPendingMerge();
        if (this.pendingFlush) {
          // 事务期间又有修改：立即补写，不等下一次节流
          if (this.saveTimer >= 0) {
            clearTimeout(this.saveTimer);
            this.saveTimer = -1;
          }
          this.flushState();
        }
      })
      .catch((): void => {
        this.flushing = false;
        this.lastFlushFailed = true;
        // 写库失败：把本次脏域回填，按指数退避重试；超过上限切文件存档并提示
        mergeDirty(this.dirty, dirty);
        this.flushFailures++;
        if (this.flushFailures >= SAVE_RETRY_LIMIT) {
          this.degradeToFileArchive();
          return;
        }
        this.scheduleFlush(retryDelayMs(this.flushFailures));
      });
  }

  // 连续写库失败达到上限：本次会话改用单文件存档，避免每 400ms 全表重扫与静默丢数据
  private degradeToFileArchive(): void {
    this.degradedToFile = true;
    // 全量状态写入 JSON 成功后才清脏域；失败则保留脏标记，退后台时仍会重试
    if (this.flushStateFile()) {
      this.dirty = emptyDirty();
    } else {
      this.pendingFlush = true;
    }
    this.reportError('db', 'sync', 'save retry limit reached');
  }

  // 数据库不可用时的兜底：沿用原来的单文件全量存档；返回是否写入成功
  private flushStateFile(): boolean {
    try {
      if (fs.accessSync(this.statePath)) {
        try {
          fs.copyFileSync(this.statePath, `${this.statePath}.bak`);
        } catch (error) {
        }
      }
    } catch (error) {
    }
    try {
      // 不可信会话沿用文件原有时间戳，避免旧存档被标成最新
      if (this.stateMergeable) {
        this.state.lastSavedAt = Date.now();
      }
      const file = fs.openSync(this.statePath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, JSON.stringify(this.state));
      } finally {
        fs.closeSync(file);
      }
      this.pendingFlush = false;
      // 只有完整可信的状态才留下合并标记，避免空状态在下次启动覆盖完好数据库
      if (this.stateMergeable) {
        this.markPendingMerge();
      }
      return true;
    } catch (error) {
      // Keep the app usable even if a write fails; the next save retries.
      return false;
    }
  }

  activeChild(): ChildProfile | undefined {
    return this.state.children.find((c: ChildProfile) => c.id === this.state.activeChildId);
  }

  async switchChild(childId: string): Promise<void> {
    this.state.activeChildId = childId;
    this.markCardDirty();
    await this.persist();
    this.publishCard();
  }

  async createChild(name: string): Promise<string> {
    const clean = sanitizeName(name);
    const existing = this.state.children.find((c: ChildProfile) => c.name.toLowerCase() === clean.toLowerCase());
    if (existing) {
      this.state.activeChildId = existing.id;
      this.markCardDirty();
      await this.persist();
      this.publishCard();
      return existing.id;
    }
    const childId = newId('child');
    const color = CHILD_COLORS[this.state.children.length % CHILD_COLORS.length];
    const child: ChildProfile = {
      id: childId,
      name: clean,
      color: color,
      createdAt: Date.now()
    };
    this.state.children.push(child);
    this.state.activeChildId = childId;
    this.markCardDirty();
    this.createStarterLibrary(childId);
    await this.persist();
    this.publishCard();
    return childId;
  }

  async renameChild(childId: string, name: string): Promise<void> {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    if (child) {
      child.name = sanitizeName(name);
      this.markCardDirty();
      await this.persist();
      this.publishCard();
    }
  }

  async deleteChild(childId: string): Promise<void> {
    this.state.children = this.state.children.filter((c: ChildProfile) => c.id !== childId);
    this.state.libraries = this.state.libraries.filter((l: Library) => l.childId !== childId);
    this.state.reviews = this.state.reviews.filter((r: ReviewState) => r.childId !== childId);
    this.state.days = this.state.days.filter((d: DayState) => d.childId !== childId);
    this.state.cursors = this.state.cursors.filter((c: Cursor) => c.childId !== childId);
    if (this.state.activeChildId === childId) {
      this.state.activeChildId = this.state.children.length > 0 ? this.state.children[0].id : '';
    }
    this.dropSnapshotsOf(childId);
    this.markCardDirty();
    await this.persist();
    this.publishCard();
  }

  createStarterLibrary(childId: string): string {
    const libraryId = newId('lib');
    const units: Unit[] = [];
    for (const seedUnit of SEED_UNITS) {
      const words: string[] = [];
      for (const item of seedUnit.words) {
        words.push(item.word);
      }
      units.push({ id: newId('unit'), title: seedUnit.title, words: words });
    }
    let existing = 0;
    for (const library of this.state.libraries) {
      if (library.childId === childId && library.name.startsWith('Starter Library')) {
        existing += 1;
      }
    }
    this.state.libraries.push({
      id: libraryId,
      childId: childId,
      name: existing === 0 ? 'Starter Library' : `Starter Library ${existing + 1}`,
      units: units
    });
    this.markCardDirty();
    return libraryId;
  }

  async addStarterLibrary(childId: string): Promise<void> {
    this.createStarterLibrary(childId);
    await this.persist();
  }

  async deleteLibrary(libraryId: string): Promise<void> {
    this.state.libraries = this.state.libraries.filter((l: Library) => l.id !== libraryId);
    this.state.cursors = this.state.cursors.filter((c: Cursor) => c.libraryId !== libraryId);
    this.markCardDirty();
    await this.persist();
  }

  async renameLibrary(libraryId: string, name: string): Promise<void> {
    const library = this.state.libraries.find((l: Library) => l.id === libraryId);
    if (library) {
      library.name = name.trim().length > 0 ? name.trim() : 'Library';
      this.markCardDirty();
      await this.persist();
    }
  }

  private findLibrary(libraryId: string): Library | undefined {
    return this.state.libraries.find((l: Library) => l.id === libraryId);
  }

  async addUnit(libraryId: string, title: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const clean = title.trim();
    library.units.push({
      id: newId('unit'),
      title: clean.length > 0 ? clean : 'Unit',
      words: []
    });
    this.markCardDirty();
    await this.persist();
  }

  async renameUnit(libraryId: string, unitId: string, title: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const unit = library.units.find((u: Unit) => u.id === unitId);
    if (unit) {
      const clean = title.trim();
      unit.title = clean.length > 0 ? clean : 'Unit';
      this.markCardDirty();
      await this.persist();
    }
  }

  async deleteUnit(libraryId: string, unitId: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    library.units = library.units.filter((u: Unit) => u.id !== unitId);
    this.state.cursors = this.state.cursors.filter((c: Cursor) => c.unitId !== unitId);
    this.markCardDirty();
    await this.persist();
  }

  async addWordsToUnit(libraryId: string, unitId: string, words: string[]): Promise<number> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return 0;
    }
    const unit = library.units.find((u: Unit) => u.id === unitId);
    if (!unit) {
      return 0;
    }
    let added = 0;
    for (const raw of words) {
      const clean = raw.trim();
      if (clean.length === 0) {
        continue;
      }
      const key = normWord(clean);
      if (unit.words.some((w: string) => normWord(w) === key)) {
        continue;
      }
      unit.words.push(clean);
      added += 1;
    }
    if (added > 0) {
      this.markCardDirty();
      await this.persist();
    }
    return added;
  }

  async removeWordFromUnit(libraryId: string, unitId: string, spelling: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const unit = library.units.find((u: Unit) => u.id === unitId);
    if (!unit) {
      return;
    }
    const key = normWord(spelling);
    unit.words = unit.words.filter((w: string) => normWord(w) !== key);
    this.markCardDirty();
    await this.persist();
  }

  async copyLibrary(libraryId: string): Promise<void> {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return;
    }
    const units: Unit[] = [];
    for (const unit of library.units) {
      units.push({ id: newId('unit'), title: unit.title, words: unit.words.slice() });
    }
    this.state.libraries.push({
      id: newId('lib'),
      childId: library.childId,
      name: `${library.name} Copy`,
      units: units
    });
    this.markCardDirty();
    await this.persist();
  }

  async mergeLibrary(sourceId: string, targetId: string): Promise<void> {
    if (sourceId === targetId) {
      return;
    }
    const source = this.findLibrary(sourceId);
    const target = this.findLibrary(targetId);
    if (!source || !target || source.childId !== target.childId) {
      return;
    }
    for (const unit of source.units) {
      const existing = target.units.find((u: Unit) => u.title === unit.title);
      if (existing) {
        for (const word of unit.words) {
          const key = normWord(word);
          if (!existing.words.some((w: string) => normWord(w) === key)) {
            existing.words.push(word);
          }
        }
      } else {
        target.units.push({ id: newId('unit'), title: unit.title, words: unit.words.slice() });
      }
    }
    this.state.libraries = this.state.libraries.filter((l: Library) => l.id !== sourceId);
    this.state.cursors = this.state.cursors.filter((c: Cursor) => c.libraryId !== sourceId);
    this.markCardDirty();
    await this.persist();
  }

  missingWordsFor(libraryId: string): string[] {
    const library = this.findLibrary(libraryId);
    if (!library) {
      return [];
    }
    const missing: string[] = [];
    const seen = new Set<string>();
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        const key = normWord(spelling);
        if (seen.has(key)) {
          continue;
        }
        seen.add(key);
        if (!findEntry(this.state, spelling)) {
          missing.push(spelling);
        }
      }
    }
    return missing;
  }

  // 所有用户词库中出现、但词典还没收录的词和短语，跨词库与跨用户去重
  missingWordsForAllLibraries(): string[] {
    const missing: string[] = [];
    const seen = new Set<string>();
    for (const library of this.state.libraries) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          const key = normWord(spelling);
          if (seen.has(key)) {
            continue;
          }
          seen.add(key);
          if (!findEntry(this.state, spelling)) {
            missing.push(spelling);
          }
        }
      }
    }
    missing.sort((a: string, b: string) => a.localeCompare(b));
    return missing;
  }

  focusUnit(childId: string, libraryId: string, unitId: string): void {
    setCursor(this.state, childId, libraryId, unitId, Date.now());
    this.markCardDirty();
    this.save();
  }

  todaySessions(childId: string): number {
    const day = getDayState(this.state, childId, todayKey());
    return day.sessions;
  }

  todayRounds(childId: string): number {
    const day = getDayState(this.state, childId, todayKey());
    return day.rounds;
  }

  settings(): Settings {
    return this.state.settings;
  }

  async updateSettings(next: Settings): Promise<void> {
    this.state.settings = next;
    this.markCardDirty();
    this.save();
    if (this.cardConfigChanged()) {
      this.publishCard();
    }
  }

  // 系统提醒发布后回写 id；没有变化时不重复写盘
  async setReminderId(id: number): Promise<void> {
    if (this.state.settings.reminderId === id) {
      return;
    }
    this.state.settings.reminderId = id;
    await this.persist();
  }

  settingsFor(childId: string): Settings {
    return effectiveSettings(this.state, childId);
  }

  async updateChildSettings(childId: string, wordsPerSession: number, maxSessionsPerDay: number,
    pauseNewRatio: number): Promise<void> {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    child.wordsPerSession = wordsPerSession;
    child.maxSessionsPerDay = maxSessionsPerDay;
    child.pauseNewRatio = pauseNewRatio;
    this.markCardDirty();
    this.save();
    // 每轮最大轮次直接影响卡片进度，设置保存后同步一次
    this.publishCard();
  }

  recallSecondsFor(childId: string): number {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    return recallSecondsOf(child);
  }

  async updateRecallSeconds(childId: string, seconds: number): Promise<void> {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    child.recallSeconds = seconds;
    await this.persist();
  }

  ttsRateFor(childId: string): number {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    return ttsRateOf(child);
  }

  ttsPersonFor(childId: string): number {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    return ttsPersonOf(child);
  }

  async updateTtsSettings(childId: string, rate: number, person: number): Promise<void> {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    child.ttsRate = clampTtsRate(rate);
    child.ttsPerson = person > 0 ? person : 0;
    await this.persist();
  }

  async resetChildProgress(childId: string): Promise<void> {
    this.state.reviews = this.state.reviews.filter((r: ReviewState) => r.childId !== childId);
    this.state.days = this.state.days.filter((d: DayState) => d.childId !== childId);
    this.state.cursors = this.state.cursors.filter((c: Cursor) => c.childId !== childId);
    this.markReviewsDirty();
    if (this.session && this.session.childId === childId) {
      this.session = null;
    }
    if (this.quiz && this.quiz.childId === childId) {
      this.quiz = null;
    }
    this.dropSnapshotsOf(childId);
    await this.persist();
  }

  async resetAllData(): Promise<void> {
    this.state.children = [];
    this.state.libraries = [];
    this.state.reviews = [];
    this.state.days = [];
    this.state.cursors = [];
    this.state.activeChildId = '';
    this.markReviewsDirty();
    this.session = null;
    this.quiz = null;
    this.state.sessionSnapshot = '';
    this.state.quizSnapshot = '';
    this.state.practiceSnapshot = '';
    await this.persist();
  }

  verifyPin(pin: string): boolean {
    const expected = this.state.parentPin.length > 0 ? this.state.parentPin : '1234';
    return pin === expected;
  }

  async updatePin(pin: string): Promise<void> {
    this.state.parentPin = pin;
    await this.persist();
  }

  dueCount(childId: string): number {
    return dueWordCount(this.state, childId, Date.now());
  }

  duePhonemeCount(childId: string): number {
    return duePhonemeSymbols(this.state, childId, Date.now()).length;
  }

  // 复习统计：到期单词 + 待巩固的弱项词
  reviewWordCount(childId: string): number {
    return reviewWordTotal(this.state, childId, Date.now());
  }

  // 复习紧迫度 0..1：到期数量越多、逾期越久越接近 1，用于 Today 页数字渐变着色
  reviewUrgency(childId: string): number {
    const now = Date.now();
    let overdueMs = 0;
    for (const review of this.state.reviews) {
      if (review.childId !== childId || review.dueAt <= 0 || review.dueAt > now) {
        continue;
      }
      const late = now - review.dueAt;
      if (late > overdueMs) {
        overdueMs = late;
      }
    }
    // 弱项词也计入复习总量
    const count = reviewWordTotal(this.state, childId, now) +
      duePhonemeSymbols(this.state, childId, now).length;
    if (count === 0) {
      return 0;
    }
    const perRound = Math.max(1, this.settingsFor(childId).wordsPerSession);
    const countScore = Math.min(1, count / (perRound * 3));
    const day = 24 * 60 * 60 * 1000;
    const overdueScore = Math.min(1, overdueMs / (day * 3));
    return Math.min(1, countScore * 0.6 + overdueScore * 0.4);
  }

  // ---- 应用内消息：只在 24 小时内保留 ----
  private pruneMessages(now: number): boolean {
    return pruneMessageList(this.state, now);
  }

  messagesIn24h(): AppMessage[] {
    return sortedMessages(this.state, Date.now());
  }

  unreadMessageCount(): number {
    return unreadCount(this.state, Date.now());
  }

  markMessagesRead(): void {
    let changed = this.pruneMessages(Date.now());
    for (const message of this.state.messages) {
      if (!message.read) {
        message.read = true;
        changed = true;
      }
    }
    if (changed) {
      this.save();
    }
  }

  // 当前应用包名：提醒等系统服务从这里取，避免业务代码硬编码
  bundleName(): string {
    const context = this.context;
    return context === null ? '' : context.applicationInfo.name;
  }

  // 记录一条消息；同样内容在 24 小时内不重复添加
  logMessage(kind: string, title: string, body: string): void {
    if (appendMessage(this.state, kind, title, body, Date.now())) {
      this.save();
    }
  }

  private upsertNotice(kind: string, active: boolean, title: string, body: string,
    doneTitle: string, doneBody: string): boolean {
    return upsertNoticeEntry(this.state, kind, active, title, body, doneTitle, doneBody, Date.now());
  }

  // 到期复习和备份提醒是持续状态：有就保留一条，没有就移除
  syncNotices(): void {
    const now = Date.now();
    const zh = this.state.settings.uiLanguage === 'zh';
    let changed = this.pruneMessages(now);
    const child = this.activeChild();
    if (!child) {
      return;
    }
    const words = reviewWordTotal(this.state, child.id, now);
    const sounds = duePhonemeSymbols(this.state, child.id, now).length;
    if (this.upsertNotice('review', words + sounds > 0,
      zh ? '该复习了' : 'Time to review',
      zh ? `${words} 个单词、${sounds} 个音标已到期，点击开始复习。`
        : `${words} words and ${sounds} sounds are due. Tap to review.`,
      zh ? '复习已完成' : 'Review done',
      zh ? '当前没有到期的单词或音标。' : 'Nothing is due right now.')) {
      changed = true;
    }
    if (this.upsertNotice('backup', needsBackupReminder(this.state, now),
      zh ? '该备份了' : 'Backup reminder',
      zh ? '很久没有导出备份了，建议现在备份一次。'
        : 'No recent backup. Export one to keep your data safe.',
      zh ? '备份已完成' : 'Backup done',
      zh ? '最近已经导出过备份。' : 'A recent backup exists.')) {
      changed = true;
    }
    if (changed) {
      this.save();
    }
  }

  // 完成一轮练习后记录学习进度
  private logProgress(childId: string): void {
    const day = getDayState(this.state, childId, todayKey());
    const zh = this.state.settings.uiLanguage === 'zh';
    const target = this.settingsFor(childId).maxSessionsPerDay;
    this.logMessage('progress',
      zh ? `完成第 ${day.rounds} 轮` : `Round ${day.rounds} complete`,
      day.rounds >= target
        ? (zh ? '今天的学习目标已完成，继续保持。' : 'Today\'s goal is done. Keep it up.')
        : (zh ? `今天已完成 ${day.rounds} / ${target} 轮。` : `${day.rounds} / ${target} rounds done today.`));
  }

  soundsComplete(childId: string): boolean {
    return allPhonemesMastered(this.state, childId);
  }

  weakCards(childId: string, limit: number): SessionCard[] {
    return weakWordCards(this.state, childId, limit);
  }

  pinnedWords(childId: string): string[] {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    return child && child.pinnedWords ? child.pinnedWords.slice() : [];
  }

  isPinned(childId: string, key: string): boolean {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    return child !== undefined && child.pinnedWords !== undefined && child.pinnedWords.includes(key);
  }

  togglePinned(childId: string, key: string): void {
    const child = this.state.children.find((c: ChildProfile) => c.id === childId);
    if (!child) {
      return;
    }
    const list = child.pinnedWords ? child.pinnedWords.slice() : [];
    const index = list.indexOf(key);
    if (index >= 0) {
      list.splice(index, 1);
    } else {
      list.push(key);
    }
    child.pinnedWords = list;
    this.save();
  }

  // 弱项学习：按弱项分排序取前 10 个，不限制学习次数，也不消耗每日轮次
  startWeakStudy(childId: string): number {
    if (this.resumeStudy(childId, 'weak') && this.session !== null) {
      return this.session.cards.length;
    }
    const cards = weakWordCards(this.state, childId, 10);
    if (cards.length === 0) {
      return 0;
    }
    this.session = {
      childId: childId,
      mode: 'weak',
      cards: cards,
      index: 0,
      revealed: false,
      results: [],
      startedAt: Date.now()
    };
    // 新开一轮学习内容，之前未完成的练习/待练内容都不再适用
    this.state.quizSnapshot = '';
    this.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.save();
    return cards.length;
  }

  streak(childId: string): number {
    return streakDays(this.state, childId);
  }

  // 完成过至少一轮的天数
  completedDays(childId: string): number {
    let count = 0;
    for (const day of this.state.days) {
      if (day.childId === childId && day.rounds > 0) {
        count += 1;
      }
    }
    return count;
  }

  // 取一次新达到的里程碑并记为已提示，同一档不会重复弹
  takeMilestones(childId: string): Milestone[] {
    const fresh = freshMilestones(this.state, childId);
    for (const milestone of fresh) {
      this.state.milestones.push(milestoneKey(childId, milestone));
    }
    if (fresh.length > 0) {
      this.save();
    }
    return fresh;
  }

  needsBackupReminder(now: number): boolean {
    return needsBackupReminder(this.state, now);
  }

  async markBackupExported(): Promise<void> {
    // 备份完成是低频关键操作，立即落盘，避免合并保存尚未写入就重启导致提醒复现
    markBackupDone(this.state, Date.now());
    this.syncNotices();
    await this.persist();
    this.publishCard();
  }

  currentUnitFor(childId: string): Unit | undefined {
    return currentUnit(this.state, childId);
  }

  currentLibraryFor(childId: string): Library | undefined {
    return currentLibrary(this.state, childId);
  }

  allDoneFor(childId: string): boolean {
    return allDone(this.state, childId);
  }

  ensureCursorFor(childId: string): void {
    ensureCursor(this.state, childId, Date.now());
  }

  // allowResume=false 用于用户显式从某个单元进入：此时不应恢复上一轮的学习快照
  startStudy(childId: string, allowResume: boolean = true): PlanResult {
    if (!allowResume) {
      // 即使新计划为空，也作废旧快照，避免之后从 Today 恢复上一单元内容
      this.state.sessionSnapshot = '';
      this.save();
    }
    if (allowResume && this.resumeStudy(childId, 'study') && this.session !== null) {
      return { cards: this.session.cards, reason: REASON_NONE };
    }
    const now = Date.now();
    const plan = buildStudyPlan(this.state, childId, now);
    if (plan.cards.length === 0) {
      return plan;
    }
    const session: Session = {
      childId: childId,
      mode: 'study',
      cards: plan.cards,
      index: 0,
      revealed: false,
      results: [],
      startedAt: now
    };
    this.session = session;
    this.lastStudyWords = [];
    this.lastStudySounds = [];
    for (const card of plan.cards) {
      if (card.kind === ItemKind.WORD) {
        this.lastStudyWords.push(card.key);
      } else if (card.kind === ItemKind.PHONEME) {
        this.lastStudySounds.push(card.key);
      }
    }
    // 新开一轮学习内容，之前未完成的练习/待练内容都不再适用
    this.state.quizSnapshot = '';
    this.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.save();
    return plan;
  }

  // 只复习到期内容：数量取用户设置的每轮学习个数，不引入新词
  startReview(childId: string): PlanResult {
    if (this.resumeStudy(childId, 'review') && this.session !== null) {
      return { cards: this.session.cards, reason: REASON_NONE };
    }
    const now = Date.now();
    const plan = buildReviewPlan(this.state, childId, now);
    if (plan.cards.length === 0) {
      return plan;
    }
    this.session = {
      childId: childId,
      mode: 'review',
      cards: plan.cards,
      index: 0,
      revealed: false,
      results: [],
      startedAt: now
    };
    this.lastStudyWords = [];
    this.lastStudySounds = [];
    for (const card of plan.cards) {
      if (card.kind === ItemKind.WORD) {
        this.lastStudyWords.push(card.key);
      } else if (card.kind === ItemKind.PHONEME) {
        this.lastStudySounds.push(card.key);
      }
    }
    // 新开一轮学习内容，之前未完成的练习/待练内容都不再适用
    this.state.quizSnapshot = '';
    this.state.practiceSnapshot = '';
    this.saveStudySnapshot();
    this.save();
    return plan;
  }

  revealCard(): void {
    if (this.session) {
      this.session.revealed = true;
    }
  }

  async gradeStudy(grade: Grade): Promise<boolean> {
    const session = this.session;
    if (!session || session.index >= session.cards.length) {
      return true;
    }
    const card = session.cards[session.index];
    const review = ensureReview(this.state, session.childId, card.kind, card.key, Date.now());
    applyGrade(review, grade, Date.now());
    this.markReviewsDirty();
    session.results.push(grade);
    session.index += 1;
    session.revealed = false;
    const done = session.index >= session.cards.length;
    if (done) {
      // 整轮已学完，学习内容快照不再需要；但保留待练内容供练习使用
      this.state.sessionSnapshot = '';
      this.savePracticeSeed(session);
      this.state.quizSnapshot = '';
      // 弱项学习和到期复习只更新记忆曲线，不写入当日学习统计，也不影响每日轮次
      if (session.mode === 'weak' || session.mode === 'review') {
        await this.persist();
      } else {
        await this.finalizeStudy();
      }
    } else {
      this.saveStudySnapshot();
      await this.persist();
    }
    return done;
  }

  private async finalizeStudy(): Promise<void> {
    const session = this.session;
    if (!session) {
      return;
    }
    this.state.sessionSnapshot = '';
    const day = getDayState(this.state, session.childId, todayKey());
    let bad = 0;
    for (const result of session.results) {
      if (result !== Grade.GOOD) {
        bad += 1;
      }
    }
    day.lastUnmasteredRatio = session.results.length > 0 ? bad / session.results.length : 0;
    advanceIfComplete(this.state, session.childId, Date.now());
    this.markReviewsDirty();
    this.syncNotices();
    await this.persist();
    this.publishCard();
  }

  clearSession(): void {
    this.session = null;
  }

  // 刚学完那一轮的练习：单词与音标混成一个队列；再并进最多 5 个弱项词
  startPractice(childId: string): string {
    if (this.resumeQuiz(childId)) {
      return REASON_NONE;
    }
    const seed = this.validPracticeSeed(childId);
    if (seed !== null) {
      const reason = this.startPracticeFromSeed(childId, seed);
      if (reason === REASON_NONE) {
        return reason;
      }
      // 待练词条已不可用：丢弃快照，退回正常出题
      this.state.practiceSnapshot = '';
    }
    const weak = weakWordCards(this.state, childId, 5);
    const words = withWeakWords(this.lastStudyWords.slice(), weak);
    const sounds = this.lastStudySounds.slice();
    if (words.length === 0 && sounds.length === 0) {
      return this.startQuiz(childId);
    }
    const questions: QuizQuestion[] = [];
    for (let i = 0; i < words.length; i++) {
      const question = buildWordQuestion(this.state, words[i], i % WORD_QUIZ_TYPES.length);
      if (question) {
        questions.push(question);
      }
    }
    for (const symbol of sounds) {
      const question = buildSoundQuestion(this.state, childId, symbol);
      if (question) {
        questions.push(question);
      }
    }
    if (questions.length === 0) {
      return REASON_NO_LEARNED;
    }
    this.quiz = this.newQuizSession(childId, shuffleQuiz(questions));
    this.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.save();
    return REASON_NONE;
  }

  startQuiz(childId: string): string {
    if (this.resumeQuiz(childId)) {
      return REASON_NONE;
    }
    const now = Date.now();
    // 优先考察刚才学过的那一轮单词
    const recent = this.lastStudyWords.slice(0, 10);
    const built = recent.length > 0
      ? buildQuizForKeys(this.state, childId, recent)
      : buildQuiz(this.state, childId, now);
    if (built.questions.length === 0) {
      return built.reason;
    }
    this.quiz = this.newQuizSession(childId, built.questions);
    this.quiz.resumable = true;
    this.saveQuizSnapshot();
    this.save();
    return REASON_NONE;
  }

  startWeakQuiz(childId: string): string {
    const cards = weakWordCards(this.state, childId, 8);
    const keys: string[] = [];
    for (const card of cards) {
      keys.push(card.key);
    }
    const built = buildQuizForKeys(this.state, childId, keys);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 弱项练习每次重新出题，不写内容快照
    this.quiz = this.newQuizSession(childId, built.questions);
    return REASON_NONE;
  }

  // 图表页的快捷复习：只练习选中日期到期的词，临时队列，不计入今日轮次
  startQuickReview(childId: string, keys: string[]): string {
    const built = buildQuizForKeys(this.state, childId, keys);
    if (built.questions.length === 0) {
      return built.reason;
    }
    // 快捷复习每次重新出题，不写内容快照
    this.quiz = this.newQuizSession(childId, shuffleQuiz(built.questions), true);
    return REASON_NONE;
  }

  private newQuizSession(childId: string, questions: QuizQuestion[], noRound: boolean = false): QuizSession {
    const items: QuizItem[] = [];
    for (const question of questions) {
      items.push({ question: question, attempts: 0, firstTry: -1, resolved: false });
    }
    return {
      childId: childId,
      items: items,
      index: 0,
      answered: false,
      picked: -1,
      typed: '',
      reviewing: null,
      roundDone: false,
      noRound: noRound,
      startedAt: Date.now()
    };
  }

  weekSessions(childId: string): number[] {
    const result: number[] = [];
    const now = Date.now();
    for (let offset = 6; offset >= 0; offset--) {
      const date = new Date(now - offset * 24 * 60 * 60 * 1000);
      const month = date.getMonth() + 1;
      const dayOfMonth = date.getDate();
      const monthText = month < 10 ? `0${month}` : `${month}`;
      const dayText = dayOfMonth < 10 ? `0${dayOfMonth}` : `${dayOfMonth}`;
      const key = `${date.getFullYear()}-${monthText}-${dayText}`;
      const day = this.state.days.find((d: DayState) => d.childId === childId && d.date === key);
      result.push(day ? day.sessions : 0);
    }
    return result;
  }

  monthSessions(childId: string): number[] {
    const now = new Date();
    const year = now.getFullYear();
    const month = now.getMonth();
    const daysInMonth = new Date(year, month + 1, 0).getDate();
    const monthText = month + 1 < 10 ? `0${month + 1}` : `${month + 1}`;
    const result: number[] = [];
    for (let day = 1; day <= daysInMonth; day++) {
      const dayText = day < 10 ? `0${day}` : `${day}`;
      const key = `${year}-${monthText}-${dayText}`;
      const item = this.state.days.find((d: DayState) => d.childId === childId && d.date === key);
      result.push(item ? item.sessions : 0);
    }
    return result;
  }

  async answerChoice(index: number): Promise<void> {
    const quiz = this.quiz;
    if (!quiz || quiz.answered || quiz.reviewing !== null || quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    quiz.picked = index;
    await this.recordQuizAttempt(quiz, item, index === item.question.correctIndex);
  }

  async answerSpelling(text: string): Promise<void> {
    const quiz = this.quiz;
    if (!quiz || quiz.answered || quiz.reviewing !== null || quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    quiz.typed = text;
    await this.recordQuizAttempt(quiz, item, normWord(text) === item.question.key);
  }

  // 只有首次作答计入记忆曲线；答错后进入学习卡复习，错题随机插回剩余题目中
  private async recordQuizAttempt(quiz: QuizSession, item: QuizItem, correct: boolean): Promise<void> {
    item.attempts += 1;
    if (item.attempts === 1) {
      item.firstTry = correct ? 1 : 0;
      const review = ensureReview(this.state, quiz.childId, item.question.kind, item.question.key, Date.now());
      applyGrade(review, correct ? Grade.GOOD : Grade.AGAIN, Date.now());
      this.markReviewsDirty();
    }
    if (correct) {
      item.resolved = true;
      quiz.answered = true;
      this.saveQuizSnapshot();
      await this.persist();
      // 最后一题处理完立即结算并落盘：之后即使直接退出，本轮也算完成
      await this.ensureRoundCompleted();
      return;
    }
    quiz.reviewing = item;
    quiz.answered = false;
    if (item.attempts >= 3) {
      // 第三次答错：不再入队，但保留在列表里用于最后的小结统计
      item.resolved = true;
      quiz.index += 1;
    } else {
      quiz.items.splice(quiz.index, 1);
      const span = quiz.items.length - quiz.index;
      const offset = Math.floor(Math.random() * (span + 1));
      quiz.items.splice(quiz.index + offset, 0, item);
    }
    this.saveQuizSnapshot();
    await this.persist();
    // 第三次答错也算这题处理完；若是最后一题，同样立即结算
    await this.ensureRoundCompleted();
  }

  // 学习卡复习结束，继续后面的练习；返回是否已经完成
  async continueQuizReview(): Promise<boolean> {
    const quiz = this.quiz;
    if (!quiz || quiz.reviewing === null) {
      return true;
    }
    quiz.reviewing = null;
    quiz.answered = false;
    quiz.picked = -1;
    quiz.typed = '';
    if (quiz.index >= quiz.items.length) {
      await this.finalizeQuiz(quiz);
      return true;
    }
    this.prepareQuizItem(quiz);
    this.saveQuizSnapshot();
    return false;
  }

  async nextQuestion(): Promise<boolean> {
    const quiz = this.quiz;
    if (!quiz) {
      return true;
    }
    quiz.index += 1;
    quiz.answered = false;
    quiz.picked = -1;
    quiz.typed = '';
    if (quiz.index >= quiz.items.length) {
      await this.finalizeQuiz(quiz);
      return true;
    }
    this.prepareQuizItem(quiz);
    this.saveQuizSnapshot();
    return false;
  }

  // 重试的题沿用原题型，选项重新洗牌
  private prepareQuizItem(quiz: QuizSession): void {
    if (quiz.index >= quiz.items.length) {
      return;
    }
    const item = quiz.items[quiz.index];
    if (item.attempts > 0) {
      item.question = rebuildQuestion(this.state, quiz.childId, item.question);
    }
  }

  private async finalizeQuiz(quiz: QuizSession): Promise<void> {
    // 小结与“最后一题即时结算”都会调用，结算过就不再重复写盘/推卡片
    if (quiz.roundDone) {
      return;
    }
    this.state.quizSnapshot = '';
    // 只有主练习消费待练内容；弱项/快捷复习不应删掉刚学完那一批的种子
    if (quiz.resumable === true) {
      this.state.practiceSnapshot = '';
    }
    if (quiz.noRound) {
      // 快捷复习是临时队列，不写入今日轮次；结算一次后刷新卡片到期数
      if (!quiz.roundDone) {
        quiz.roundDone = true;
        this.syncNotices();
        await this.persist();
        this.publishCard();
      }
      return;
    }
    if (!quiz.roundDone) {
      completeRound(this.state, quiz.childId, todayKey());
      quiz.roundDone = true;
      this.logProgress(quiz.childId);
    }
    advanceIfComplete(this.state, quiz.childId, Date.now());
    this.syncNotices();
    await this.persist();
    this.publishCard();
  }

  // 练习已经走到小结（所有题都处理完）时，确保本轮计入今日轮次；重复调用不会多记
  async ensureRoundCompleted(): Promise<void> {
    const quiz = this.quiz;
    if (!quiz || quiz.roundDone) {
      return;
    }
    // 最后一题处理完但还没点“下一题”：所有题都已 resolved 即视为本轮完成
    if (quiz.index < quiz.items.length && !allQuizItemsResolved(quiz.items)) {
      return;
    }
    await this.finalizeQuiz(quiz);
  }

  quizFirstTryCorrect(): number {
    const quiz = this.quiz;
    if (!quiz) {
      return 0;
    }
    let count = 0;
    for (const item of quiz.items) {
      if (item.firstTry === 1) {
        count += 1;
      }
    }
    return count;
  }

  // 首次答错的卡片，用于小结里的需复习列表
  quizNeedsReviewCards(): SessionCard[] {
    const cards: SessionCard[] = [];
    const quiz = this.quiz;
    if (!quiz) {
      return cards;
    }
    for (const item of quiz.items) {
      if (item.firstTry !== 0) {
        continue;
      }
      const card = this.cardFor(item.question.kind, item.question.key);
      if (card) {
        cards.push(card);
      }
    }
    return cards;
  }

  // 复习卡内容：单词取释义，音标取说明
  cardFor(kind: ItemKind, key: string): SessionCard | undefined {
    if (kind === ItemKind.PHONEME) {
      return phonemeCard(key);
    }
    const entry = findEntry(this.state, key);
    if (!entry) {
      return undefined;
    }
    return this.toExample(entry);
  }

  clearQuiz(): void {
    this.quiz = null;
  }

  phonemeReview(childId: string, symbol: string): ReviewState | undefined {
    return findReview(this.state, childId, ItemKind.PHONEME, symbol);
  }

  gradePhoneme(childId: string, symbol: string, correct: boolean): void {
    const review = ensureReview(this.state, childId, ItemKind.PHONEME, symbol, Date.now());
    applyGrade(review, correct ? Grade.GOOD : Grade.AGAIN, Date.now());
    this.markReviewsDirty();
    this.save();
  }

  phonemeExamples(childId: string, symbol: string): SessionCard[] {
    const libraryKeys: string[] = [];
    for (const library of childLibraries(this.state, childId)) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          const key = normWord(spelling);
          if (!libraryKeys.includes(key)) {
            libraryKeys.push(key);
          }
        }
      }
    }
    const result: SessionCard[] = [];
    for (const key of libraryKeys) {
      const entry = findEntry(this.state, key);
      if (entry && containsPhoneme(entry.ipa, symbol)) {
        result.push(this.toExample(entry));
      }
    }
    for (const entry of this.state.dictionary) {
      if (result.length >= 5) {
        break;
      }
      if (containsPhoneme(entry.ipa, symbol)) {
        let exists = false;
        for (const item of result) {
          if (item.key === normWord(entry.word)) {
            exists = true;
          }
        }
        if (!exists) {
          result.push(this.toExample(entry));
        }
      }
    }
    if (result.length < 3) {
      const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
      if (info) {
        for (const word of info.fallback) {
          const entry = findEntry(this.state, word);
          if (entry) {
            result.push(this.toExample(entry));
          } else {
            result.push({
              kind: ItemKind.WORD,
              key: normWord(word),
              word: word,
              ipa: '',
              pos: '',
              meaning: ''
            });
          }
          if (result.length >= 5) {
            break;
          }
        }
      }
    }
    return result.slice(0, 5);
  }

  private toExample(entry: DictEntry): SessionCard {
    return {
      kind: ItemKind.WORD,
      key: normWord(entry.word),
      word: entry.word,
      ipa: ipaFor(entry, this.state.settings.ipaAccent),
      pos: entry.pos,
      meaning: meaningFor(entry, this.state.settings.showMeaningCn)
    };
  }

  async addWord(word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    const clean = word.trim();
    if (clean.length === 0 || findEntry(this.state, clean)) {
      return false;
    }
    this.state.dictionary.push({
      word: clean,
      ipa: ipa.trim(),
      ipaUs: ipaUs.trim(),
      pos: pos.trim(),
      meaning: meaning.trim(),
      meaningCn: meaningCn.trim(),
      example: example.trim(),
      builtin: false
    });
    this.markDictionaryDirty();
    await this.persist();
    return true;
  }

  // 搜索未命中的变形词一键入库，释义和词性复制自原形
  async addDerivedWord(word: string, ipa: string, ipaUs: string, base: DictEntry): Promise<boolean> {
    const clean = word.trim();
    if (clean.length === 0 || findEntry(this.state, clean)) {
      return false;
    }
    this.state.dictionary.push({
      word: clean,
      ipa: ipa.trim(),
      ipaUs: ipaUs.trim(),
      pos: base.pos,
      meaning: base.meaning,
      meaningCn: base.meaningCn,
      example: '',
      builtin: false
    });
    this.markDictionaryDirty();
    await this.persist();
    return true;
  }

  // 导出全部词条（含内置与自建），CSV 带表头与 BOM
  exportDictionaryCsv(): string {
    return toCsv(this.state.dictionary);
  }

  // 导入 CSV：内置词条不可改，已存在的拼写跳过，只新增自建词条
  async importDictionaryCsv(text: string): Promise<DictionaryImportResult> {
    const rows = parseCsv(text);
    let added = 0;
    let skipped = 0;
    let invalid = 0;
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      if (row.length === 0 || (row.length === 1 && row[0].trim().length === 0)) {
        continue;
      }
      if (i === 0 && isHeaderRow(row)) {
        continue;
      }
      const word = cellValue(row, 0);
      if (word.length === 0) {
        invalid += 1;
        continue;
      }
      if (findEntry(this.state, word)) {
        skipped += 1;
        continue;
      }
      this.state.dictionary.push({
        word: word,
        ipa: cellValue(row, 1),
        ipaUs: cellValue(row, 2),
        pos: cellValue(row, 3),
        meaning: cellValue(row, 4),
        meaningCn: cellValue(row, 5),
        example: cellValue(row, 6),
        builtin: false
      });
      added += 1;
    }
    if (added > 0) {
      this.markDictionaryDirty();
      await this.persist();
    }
    return { added: added, skipped: skipped, invalid: invalid };
  }

  canEditEntry(word: string): boolean {
    return findEntry(this.state, word) !== undefined;
  }

  async updateWord(original: string, word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    const entry = findEntry(this.state, original);
    if (!entry) {
      return false;
    }
    const clean = word.trim();
    if (clean.length === 0) {
      return false;
    }
    const oldKey = normWord(entry.word);
    const newKey = normWord(clean);
    const clash = findEntry(this.state, clean);
    if (clash && normWord(clash.word) !== oldKey) {
      return false;
    }
    if (entry.builtin || (entry.origin !== undefined && entry.origin.length > 0)) {
      // 内置词条及其副本：只改副本，系统原词条保留在 bundledDictionary 中
      const origin = entry.origin !== undefined && entry.origin.length > 0 ? normWord(entry.origin) : oldKey;
      if (oldKey !== newKey) {
        this.renameWordEverywhere(oldKey, clean);
      }
      const copy: DictEntry = {
        word: clean,
        ipa: ipa.trim(),
        ipaUs: ipaUs.trim().length > 0 ? ipaUs.trim() : entry.ipaUs,
        pos: pos.trim(),
        meaning: meaning.trim(),
        meaningCn: meaningCn.trim().length > 0 ? meaningCn.trim() : entry.meaningCn,
        example: example.trim(),
        builtin: false,
        origin: origin
      };
      this.upsertDictionaryEdit(copy);
      this.mergeBundledDictionary();
      await this.persist();
      return true;
    }
    if (oldKey !== newKey) {
      this.renameWordEverywhere(oldKey, clean);
    }
    entry.word = clean;
    entry.ipa = ipa.trim();
    if (ipaUs.trim().length > 0) {
      entry.ipaUs = ipaUs.trim();
    }
    entry.pos = pos.trim();
    entry.meaning = meaning.trim();
    if (meaningCn.trim().length > 0) {
      entry.meaningCn = meaningCn.trim();
    }
    entry.example = example.trim();
    // 词条对象原地改写（拼写可能变化），索引需重建
    markDictionaryIndexDirty();
    this.markDictionaryDirty();
    await this.persist();
    return true;
  }

  private upsertDictionaryEdit(copy: DictEntry): void {
    const origin = this.editOrigin(copy);
    for (let i = 0; i < this.state.dictionaryEdits.length; i++) {
      if (this.editOrigin(this.state.dictionaryEdits[i]) === origin) {
        this.state.dictionaryEdits[i] = copy;
        return;
      }
    }
    this.state.dictionaryEdits.push(copy);
  }

  // 拼写变化时同步词库单元和复习记录，避免指向不存在的词条
  private renameWordEverywhere(oldKey: string, displayWord: string): void {
    const newKey = normWord(displayWord);
    this.markReviewsDirty();
    for (const review of this.state.reviews) {
      if (review.kind === ItemKind.WORD && review.key === oldKey) {
        review.key = newKey;
      }
    }
    for (const library of this.state.libraries) {
      for (const unit of library.units) {
        for (let i = 0; i < unit.words.length; i++) {
          if (normWord(unit.words[i]) === oldKey) {
            unit.words[i] = displayWord;
          }
        }
      }
    }
  }

  async markCleanupDone(word: string): Promise<void> {
    const key = normWord(word);
    if (key.length === 0) {
      return;
    }
    for (const done of this.state.cleanupDone) {
      if (normWord(done) === key) {
        return;
      }
    }
    this.state.cleanupDone.push(key);
    await this.persist();
  }

  async deleteWord(word: string): Promise<boolean> {
    const entry = findEntry(this.state, word);
    if (!entry) {
      return false;
    }
    if (entry.origin !== undefined && entry.origin.length > 0) {
      // 删除副本：撤掉修改记录，恢复被覆盖的系统词条
      const origin = normWord(entry.origin);
      const currentKey = normWord(entry.word);
      if (currentKey !== origin) {
        const original = this.bundledEntries().find((e: DictEntry) => normWord(e.word) === origin);
        this.renameWordEverywhere(currentKey, original ? original.word : origin);
      }
      this.state.dictionaryEdits = this.state.dictionaryEdits.filter((e: DictEntry) =>
        this.editOrigin(e) !== origin);
      this.mergeBundledDictionary();
      await this.persist();
      return true;
    }
    if (entry.builtin) {
      return false;
    }
    this.state.dictionary = this.state.dictionary.filter((e: DictEntry) => normWord(e.word) !== normWord(entry.word));
    this.markDictionaryDirty();
    await this.persist();
    return true;
  }

  parseImport(text: string, fileName: string, childId: string, appendLibraryId: string): ImportReport {
    const lines = text.replace(/\r/g, '').split('\n');
    const unitTitles: string[] = [];
    const unitWords: string[][] = [];
    let currentTitle = 'Imported';
    let currentWords: string[] = [];
    let skipped = 0;
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (line.length === 0) {
        continue;
      }
      if (line.startsWith('###')) {
        if (currentWords.length > 0) {
          unitTitles.push(currentTitle);
          unitWords.push(currentWords);
        }
        currentTitle = line.substring(3).trim();
        if (currentTitle.length === 0) {
          currentTitle = 'Unit';
        }
        currentWords = [];
      } else if (isSpellingLine(line)) {
        currentWords.push(line);
      } else {
        skipped += 1;
      }
    }
    if (currentWords.length > 0) {
      unitTitles.push(currentTitle);
      unitWords.push(currentWords);
    }

    const existingKeys: string[] = [];
    for (const library of childLibraries(this.state, childId)) {
      for (const unit of library.units) {
        for (const spelling of unit.words) {
          const key = normWord(spelling);
          if (!existingKeys.includes(key)) {
            existingKeys.push(key);
          }
        }
      }
    }

    let duplicates = 0;
    const missing: string[] = [];
    const newUnits: Unit[] = [];
    let wordCount = 0;
    for (let i = 0; i < unitTitles.length; i++) {
      const words: string[] = [];
      for (const spelling of unitWords[i]) {
        const key = normWord(spelling);
        if (existingKeys.includes(key) || words.some((s: string) => normWord(s) === key)) {
          duplicates += 1;
          continue;
        }
        words.push(spelling);
        wordCount += 1;
        if (!findEntry(this.state, spelling) && !missing.includes(spelling)) {
          missing.push(spelling);
        }
      }
      if (words.length > 0) {
        newUnits.push({ id: newId('unit'), title: unitTitles[i], words: words });
      }
    }

    if (newUnits.length === 0) {
      return {
        libraryId: '',
        libraryName: '',
        unitCount: 0,
        wordCount: 0,
        duplicates: duplicates,
        missing: missing,
        skipped: skipped,
        empty: true
      };
    }

    let library = this.state.libraries.find((l: Library) => l.id === appendLibraryId && l.childId === childId);
    if (!library) {
      const libraryId = newId('lib');
      library = {
        id: libraryId,
        childId: childId,
        name: fileBaseName(fileName),
        units: []
      };
      this.state.libraries.push(library);
    }
    for (const unit of newUnits) {
      library.units.push(unit);
    }
    return {
      libraryId: library.id,
      libraryName: library.name,
      unitCount: newUnits.length,
      wordCount: wordCount,
      duplicates: duplicates,
      missing: missing,
      skipped: skipped,
      empty: false
    };
  }

  async applyImport(report: ImportReport): Promise<void> {
    if (!report.empty) {
      this.state.dirtySinceBackup = true;
      await this.persist();
      this.publishCard();
    }
  }

  previewBackup(json: string): BackupPreview | null {
    try {
      const parsed = normalizeState(JSON.parse(json) as AppState);
      return {
        children: parsed.children.length,
        libraries: parsed.libraries.length,
        dictionary: parsed.dictionary.length,
        reviews: parsed.reviews.length,
        days: parsed.days.length
      };
    } catch (error) {
      return null;
    }
  }

  async applyBackup(json: string, replace: boolean): Promise<boolean> {
    let parsed: AppState;
    try {
      parsed = normalizeState(JSON.parse(json) as AppState);
    } catch (error) {
      return false;
    }
    if (replace) {
      if (parsed.dictionary.length === 0) {
        parsed.dictionary = this.state.dictionary;
      }
      this.state = parsed;
      this.state.dirtySinceBackup = true;
      if (this.bundledEntries().length > 0) {
        this.mergeBundledDictionary();
        this.state.dictionaryFingerprint =
          this.context === null ? this.state.dictionaryFingerprint : this.bundledFingerprint(this.context);
      } else if (this.state.dictionary.length === 0) {
        this.state.dictionary = seedDictionary();
      }
      if (!this.state.activeChildId && this.state.children.length > 0) {
        this.state.activeChildId = this.state.children[0].id;
      }
      this.session = null;
      this.quiz = null;
      // 备份里可能带着导出时的未完成会话，导入后不再恢复
      this.state.sessionSnapshot = '';
      this.state.quizSnapshot = '';
      this.state.practiceSnapshot = '';
      await this.rebuildDatabase();
      this.publishCard();
      return true;
    }
    const childMap = new Map<string, string>();
    for (const child of parsed.children) {
      const existing = this.state.children.find((c: ChildProfile) =>
        c.id === child.id || c.name.toLowerCase() === child.name.toLowerCase());
      if (existing) {
        childMap.set(child.id, existing.id);
      } else {
        this.state.children.push(child);
        childMap.set(child.id, child.id);
      }
    }
    for (const entry of parsed.dictionary) {
      if (!findEntry(this.state, entry.word)) {
        this.state.dictionary.push(entry);
      }
    }
    for (const library of parsed.libraries) {
      const targetChildId = childMap.get(library.childId);
      if (!targetChildId) {
        continue;
      }
      const existing = this.state.libraries.find((l: Library) =>
        l.childId === targetChildId && l.name === library.name);
      if (!existing) {
        this.state.libraries.push({
          id: library.id,
          childId: targetChildId,
          name: library.name,
          units: library.units
        });
        continue;
      }
      for (const unit of library.units) {
        const sameUnit = existing.units.find((u: Unit) => u.title === unit.title);
        if (sameUnit) {
          for (const spelling of unit.words) {
            if (!sameUnit.words.some((w: string) => normWord(w) === normWord(spelling))) {
              sameUnit.words.push(spelling);
            }
          }
        } else {
          existing.units.push({ id: unit.id, title: unit.title, words: unit.words.slice() });
        }
      }
    }
    for (const review of parsed.reviews) {
      const targetChildId = childMap.get(review.childId);
      if (!targetChildId) {
        continue;
      }
      if (!findReview(this.state, targetChildId, review.kind, review.key)) {
        review.childId = targetChildId;
        this.state.reviews.push(review);
      }
    }
    for (const day of parsed.days) {
      const targetChildId = childMap.get(day.childId);
      if (!targetChildId) {
        continue;
      }
      const key = `${targetChildId}|${day.date}`;
      if (!this.state.days.some((d: DayState) => d.key === key)) {
        day.childId = targetChildId;
        day.key = key;
        this.state.days.push(day);
      }
    }
    if (!this.state.activeChildId && this.state.children.length > 0) {
      this.state.activeChildId = this.state.children[0].id;
    }
    this.state.dirtySinceBackup = true;
    this.state.sessionSnapshot = '';
    this.state.quizSnapshot = '';
    this.state.practiceSnapshot = '';
    await this.rebuildDatabase();
    this.publishCard();
    return true;
  }

  // 整库重建：恢复备份或整体替换状态后，重置快照并一次写回
  private async rebuildDatabase(): Promise<void> {
    if (!this.db.ready() || this.pendingImportAll) {
      return;
    }
    await this.writeChain;
    while (this.flushing) {
      await this.writeChain;
    }
    this.dirty = emptyDirty();
    this.state.lastSavedAt = Date.now();
    const snapshot: AppState = this.state;
    // 整库导入也进写链：避免导入期间定时器触发 db.sync 并发写同一批表
    this.flushing = true;
    const importTask = this.writeChain.then((): Promise<void> => this.db.importAll(snapshot));
    this.writeChain = importTask.then((): void => {
      this.flushing = false;
      // 整库导入成功说明数据库已恢复：清零失败计数并退出文件降级
      this.flushFailures = 0;
      this.degradedToFile = false;
      this.stateMergeable = true;
      this.clearPendingMerge();
      if (this.pendingFlush) {
        // 导入期间的新修改：立即补写，避免只留在内存
        if (this.saveTimer >= 0) {
          clearTimeout(this.saveTimer);
          this.saveTimer = -1;
        }
        this.flushState();
      }
    }, (): void => {
      this.flushing = false;
      // 导入失败时内存里已是新状态：整库标脏并排一次增量写，避免只留在内存
      this.dirty = allDirty();
      this.scheduleFlush(SAVE_DEBOUNCE_MS);
    });
    // 导入失败向上抛出，由调用方提示；写链本身保持可继续追加
    await importTask;
    while (this.flushing) {
      await this.writeChain;
    }
  }

  exportJson(): string {
    return JSON.stringify(this.state, null, 2);
  }
}
