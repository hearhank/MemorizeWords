import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DictionaryImportResult } from '../logic/DictionaryCsv';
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
  QuizSession,
  ReviewState,
  Session,
  SessionCard,
  Settings,
  Unit,
  createEmptyState,
  clampTtsRate,
  newId,
  normWord,
  recallSecondsOf,
  todayKey,
  ttsPersonOf,
  ttsRateOf
} from '../model/Models';
import { seedDictionary } from '../data/SeedData';
import { AppDatabase } from './AppDatabase';
import { DirtyFlags, allDirty, copyDirty, emptyDirty, mergeDirty } from './DirtyFlags';
import {
  appendMessage,
  pruneMessages as pruneMessageList,
  sortedMessages,
  unreadCount,
  upsertNotice as upsertNoticeEntry
} from './MessageCenter';
import { SAVE_RETRY_LIMIT, retryDelayMs } from './SaveRetry';
import { setErrorSink } from '../common/ErrorReporter';
import { buildCardSnapshot, buildCardSnapshotFor } from '../logic/CardData';
import { normalizeState } from '../logic/StateNormalize';
import {
  archiveLegacyState,
  clearPendingMerge,
  discardStateFile,
  hasPendingMerge,
  markPendingMerge,
  readLegacyState,
  readStateFile
} from './StateFiles';
import { CardService } from '../service/CardService';
import { DictionaryStore } from './store/DictionaryStore';
import { LearningStore } from './store/LearningStore';
import { LibraryImportReport, LibraryStore } from './store/LibraryStore';
import { StoreHost } from './store/StoreHost';
import {
  allDone,
  allPhonemesMastered,
  currentLibrary,
  currentUnit,
  dueWordCount,
  duePhonemeSymbols,
  reviewWordTotal,
  effectiveSettings,
  ensureCursor,
  findEntry,
  findReview,
  freshMilestones,
  getDayState,
  milestoneKey,
  Milestone,
  markBackupDone,
  needsBackupReminder,
  setCursor,
  streakDays,
  weakWordCards
} from '../logic/Scheduler';

const STATE_FILE = 'memorize-state.json';
// 状态变化先合并，避免答题时每个操作都同步全量写盘
const SAVE_DEBOUNCE_MS: number = 400;

export type ImportReport = LibraryImportReport;

export interface BackupPreview {
  children: number;
  libraries: number;
  dictionary: number;
  reviews: number;
  days: number;
}

const CHILD_COLORS: string[] = ['#4F7CFF', '#FF7A59', '#2FB380', '#8B5CF6', '#F2B705'];

function sanitizeName(raw: string): string {
  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : 'User';
}

export class AppStore implements StoreHost {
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
  context: common.Context | null = null;
  lastStudyWords: string[] = [];
  lastStudySounds: string[] = [];
  private statePath: string = '';
  private initialized: boolean = false;
  private saveTimer: number = -1;
  private pendingFlush: boolean = false;
  private publishedMaxRounds: number = -1;
  private publishedAccent: string = '';
  // 卡片文案随语言变化，切换语言后需要重新推送
  private publishedLanguage: string = '';
  private dictionaryStore: DictionaryStore = new DictionaryStore(this);
  private libraryStore: LibraryStore = new LibraryStore(this);
  private learningStore: LearningStore = new LearningStore(this);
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
          discardStateFile(this.statePath);
        }
        this.stateMergeable = true;
      } else if (this.db.hadLoadError()) {
        // 读取失败时不要用空状态覆盖数据库，退回旧存档并停用本次会话写库
        this.db.close();
        const fallback = readLegacyState(this.statePath);
        if (fallback !== null) {
          this.state = fallback;
          // 保留已有标记：该文件可能正是上次降级会话写下的最新副本；
          // 本次状态不可信，不推进 lastSavedAt，下次启动仍按原时间戳比较
        } else {
          // 没有可用存档：清掉指向丢失文件的标记，避免空状态覆盖数据库
          clearPendingMerge(this.statePath);
        }
      } else {
        const legacy = readLegacyState(this.statePath);
        if (legacy !== null) {
          this.state = legacy;
          this.stateMergeable = true;
        }
        // 迁移旧存档或首次建库，都在合并内置词典后一次性写入
        this.pendingImportAll = true;
      }
    } else {
      // 数据库不可用时退回旧的单文件存档；状态不可信，本次不再新增标记
      const primary = readStateFile(this.statePath);
      if (primary) {
        this.state = primary;
      } else {
        const backup = readStateFile(`${this.statePath}.bak`);
        if (backup) {
          this.state = backup;
          await this.persist();
        } else {
          // 既无数据库也无存档：清掉指向丢失文件的标记
          clearPendingMerge(this.statePath);
        }
      }
    }
    // 二次启动：随包词典未变化时跳过 3 MB JSON 解析，直接用数据库中已合并的结果
    const fingerprint = this.dictionaryStore.bundledFingerprint(context);
    if (this.state.dictionary.length === 0 || this.state.dictionaryFingerprint !== fingerprint) {
      const bundled = this.dictionaryStore.loadBundled(context);
      if (bundled.length > 0) {
        this.dictionaryStore.mergeBundledDictionary();
        this.state.dictionaryFingerprint = fingerprint;
      } else if (this.state.dictionary.length === 0) {
        this.state.dictionary = seedDictionary();
      }
      // 合并完成后释放随包词典对象；编辑内置词条时再按需加载
      this.dictionaryStore.releaseBundled();
    }
    if (this.db.ready()) {
      if (this.pendingImportAll) {
        try {
          await this.db.importAll(this.state);
          this.pendingImportAll = false;
          this.stateMergeable = true;
          clearPendingMerge(this.statePath);
          const filesDir = context.filesDir;
          archiveLegacyState(this.statePath, filesDir);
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

  // 启动时合并降级会话：JSON 比数据库新则整库覆盖，否则丢弃过期 JSON
  private async applyPendingMerge(loaded: AppState | null): Promise<AppState | null> {
    if (!hasPendingMerge(this.statePath)) {
      return loaded;
    }
    if (loaded === null) {
      // 读库失败（保留标记等下次）或空库（随后走 pendingImportAll 建库并清标记）
      return null;
    }
    const fallback = readLegacyState(this.statePath);
    if (fallback !== null && fallback.lastSavedAt > loaded.lastSavedAt) {
      try {
        await this.db.importAll(fallback);
        clearPendingMerge(this.statePath);
        return fallback;
      } catch (error) {
        // 覆盖失败：保留标记与 JSON，本次改用文件存档，下次启动再合并
        this.degradedToFile = true;
        return fallback;
      }
    }
    clearPendingMerge(this.statePath);
    return loaded;
  }

  // 迁移完成后把旧 JSON 存档改名保留，避免下次启动重复迁移
  // 把当前进度同步给桌面卡片；每张卡按绑定孩子取快照，未绑定时跟随当前孩子
  publishCard(): void {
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

  markCardDirty(): void {
    this.cardDirty = true;
  }

  markDictionaryDirty(): void {
    this.dirty.dictionary = true;
    this.markCardDirty();
  }

  markDictionaryEditsDirty(): void {
    this.dirty.dictionaryEdits = true;
    this.markCardDirty();
  }

  markReviewsDirty(): void {
    this.dirty.reviews = true;
    this.markCardDirty();
  }

  // 只读判断：是否有 30 分钟内可用的待练内容（供入口决定是否显示“继续练习”）
  hasPracticeSeed(childId: string): boolean {
    return this.learningStore.hasPracticeSeed(childId);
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
        clearPendingMerge(this.statePath);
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
        markPendingMerge(this.statePath);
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
    this.learningStore.dropSnapshotsOf(childId);
    this.markCardDirty();
    await this.persist();
    this.publishCard();
  }

  createStarterLibrary(childId: string): string {
    return this.libraryStore.createStarterLibrary(childId);
  }

  async addStarterLibrary(childId: string): Promise<void> {
    return this.libraryStore.addStarterLibrary(childId);
  }

  async deleteLibrary(libraryId: string): Promise<void> {
    return this.libraryStore.deleteLibrary(libraryId);
  }

  async renameLibrary(libraryId: string, name: string): Promise<void> {
    return this.libraryStore.renameLibrary(libraryId, name);
  }

  async addUnit(libraryId: string, title: string): Promise<void> {
    return this.libraryStore.addUnit(libraryId, title);
  }

  async renameUnit(libraryId: string, unitId: string, title: string): Promise<void> {
    return this.libraryStore.renameUnit(libraryId, unitId, title);
  }

  async deleteUnit(libraryId: string, unitId: string): Promise<void> {
    return this.libraryStore.deleteUnit(libraryId, unitId);
  }

  async addWordsToUnit(libraryId: string, unitId: string, words: string[]): Promise<number> {
    return this.libraryStore.addWordsToUnit(libraryId, unitId, words);
  }

  async removeWordFromUnit(libraryId: string, unitId: string, spelling: string): Promise<void> {
    return this.libraryStore.removeWordFromUnit(libraryId, unitId, spelling);
  }

  async copyLibrary(libraryId: string): Promise<void> {
    return this.libraryStore.copyLibrary(libraryId);
  }

  async mergeLibrary(sourceId: string, targetId: string): Promise<void> {
    return this.libraryStore.mergeLibrary(sourceId, targetId);
  }

  missingWordsFor(libraryId: string): string[] {
    return this.libraryStore.missingWordsFor(libraryId);
  }

  // 所有用户词库中出现、但词典还没收录的词和短语，跨词库与跨用户去重
  missingWordsForAllLibraries(): string[] {
    return this.libraryStore.missingWordsForAllLibraries();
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
    this.learningStore.dropSnapshotsOf(childId);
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
    return this.learningStore.startWeakStudy(childId);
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
    return this.learningStore.startStudy(childId, allowResume);
  }

  // 只复习到期内容：数量取用户设置的每轮学习个数，不引入新词
  startReview(childId: string): PlanResult {
    return this.learningStore.startReview(childId);
  }

  revealCard(): void {
    this.learningStore.revealCard();
  }

  async gradeStudy(grade: Grade): Promise<boolean> {
    return this.learningStore.gradeStudy(grade);
  }

  clearSession(): void {
    this.learningStore.clearSession();
  }

  // 刚学完那一轮的练习：单词与音标混成一个队列；再并进最多 5 个弱项词
  startPractice(childId: string): string {
    return this.learningStore.startPractice(childId);
  }

  startQuiz(childId: string): string {
    return this.learningStore.startQuiz(childId);
  }

  startWeakQuiz(childId: string): string {
    return this.learningStore.startWeakQuiz(childId);
  }

  // 图表页的快捷复习：只练习选中日期到期的词，临时队列，不计入今日轮次
  startQuickReview(childId: string, keys: string[]): string {
    return this.learningStore.startQuickReview(childId, keys);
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
    return this.learningStore.answerChoice(index);
  }

  async answerSpelling(text: string): Promise<void> {
    return this.learningStore.answerSpelling(text);
  }

  // 学习卡复习结束，继续后面的练习；返回是否已经完成
  async continueQuizReview(): Promise<boolean> {
    return this.learningStore.continueQuizReview();
  }

  async nextQuestion(): Promise<boolean> {
    return this.learningStore.nextQuestion();
  }

  // 练习已经走到小结（所有题都处理完）时，确保本轮计入今日轮次；重复调用不会多记
  async ensureRoundCompleted(): Promise<void> {
    return this.learningStore.ensureRoundCompleted();
  }

  quizFirstTryCorrect(): number {
    return this.learningStore.quizFirstTryCorrect();
  }

  // 首次答错的卡片，用于小结里的需复习列表
  quizNeedsReviewCards(): SessionCard[] {
    return this.learningStore.quizNeedsReviewCards();
  }

  // 复习卡内容：单词取释义，音标取说明
  cardFor(kind: ItemKind, key: string): SessionCard | undefined {
    return this.learningStore.cardFor(kind, key);
  }

  clearQuiz(): void {
    this.learningStore.clearQuiz();
  }

  phonemeReview(childId: string, symbol: string): ReviewState | undefined {
    return this.learningStore.phonemeReview(childId, symbol);
  }

  gradePhoneme(childId: string, symbol: string, correct: boolean): void {
    this.learningStore.gradePhoneme(childId, symbol, correct);
  }

  phonemeExamples(childId: string, symbol: string): SessionCard[] {
    return this.learningStore.phonemeExamples(childId, symbol);
  }

  async addWord(word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    return this.dictionaryStore.addWord(word, ipa, pos, meaning, example, meaningCn, ipaUs);
  }

  async addDerivedWord(word: string, ipa: string, ipaUs: string, base: DictEntry): Promise<boolean> {
    return this.dictionaryStore.addDerivedWord(word, ipa, ipaUs, base);
  }

  exportDictionaryCsv(): string {
    return this.dictionaryStore.exportDictionaryCsv();
  }

  async importDictionaryCsv(text: string): Promise<DictionaryImportResult> {
    return this.dictionaryStore.importDictionaryCsv(text);
  }

  canEditEntry(word: string): boolean {
    return this.dictionaryStore.canEditEntry(word);
  }

  async updateWord(original: string, word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    return this.dictionaryStore.updateWord(original, word, ipa, pos, meaning, example, meaningCn, ipaUs);
  }

  async markCleanupDone(word: string): Promise<void> {
    return this.dictionaryStore.markCleanupDone(word);
  }

  async deleteWord(word: string): Promise<boolean> {
    return this.dictionaryStore.deleteWord(word);
  }

  parseImport(text: string, fileName: string, childId: string, appendLibraryId: string): ImportReport {
    return this.libraryStore.parseImport(text, fileName, childId, appendLibraryId);
  }

  async applyImport(report: ImportReport): Promise<void> {
    return this.libraryStore.applyImport(report);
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
      if (this.dictionaryStore.hasBundledEntries()) {
        this.dictionaryStore.mergeBundledDictionary();
        this.state.dictionaryFingerprint =
          this.context === null ? this.state.dictionaryFingerprint : this.dictionaryStore.bundledFingerprint(this.context);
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
      clearPendingMerge(this.statePath);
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
