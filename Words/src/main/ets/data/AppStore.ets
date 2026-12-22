import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { DictionaryImportResult } from '../logic/DictionaryCsv';
import {
  AppMessage,
  AppState,
  UserProfile,
  CardTarget,
  DictEntry,
  DayState,
  ItemKind,
  Library,
  PlanResult,
  QuizSession,
  Session,
  SessionCard,
  Settings,
  Unit,
  autoSpeakOnCardOf,
  createEmptyState,
  copySettings,
  showMeaningCnOf,
  studyIpaExpandedOf,
  studyMeaningExpandedOf,
  todayKey
} from '../model/Models';
import { seedDictionary } from '../data/SeedData';
import { migrateLegacyAudioNames } from '../service/WordAudioCache';
import { pinId, pinTargets } from '../logic/Pins';
import { LibraryPackMeta } from '../logic/LibraryPacks';
import {
  PhonemeIndex,
  installPhonemeIndex,
  parsePhonemeIndexAsset
} from '../logic/PhonemeIndex';
import { ConsolidationRef, ConsolidationStats, consolidationDoneCount } from '../logic/Consolidation';
import { PRIVACY_VERSION } from '../logic/PrivacyPolicy';
import { AppDatabase } from './AppDatabase';
import { setErrorSink } from '../common/ErrorReporter';
import { notificationManager } from '@kit.NotificationKit';
import { ReminderContext } from '../service/ReminderContext';
import { monthRounds, weekRounds } from '../logic/Records';
import { ReminderService } from '../service/ReminderService';
import { normalizeState } from '../logic/StateNormalize';
import {
  archiveLegacyState,
  clearPendingMerge,
  discardStateFile,
  readLegacyState,
  readStateFile
} from './StateFiles';
import { CardStore } from './store/CardStore';
import { UserStore } from './store/UserStore';
import { DictionaryStore } from './store/DictionaryStore';
import { GraduationHit, LearningStore } from './store/LearningStore';
import { LibraryImportReport, LibraryStore } from './store/LibraryStore';
import { MessageStore } from './store/MessageStore';
import { PersistenceStore } from './store/PersistenceStore';
import { StoreHost } from './store/StoreHost';
import { BackupStore, ImportedBundle } from './store/BackupStore';
import {
  allUnitsGraduated,
  currentLibrary,
  currentUnit,
  effectiveSettings,
  ensureCursor,
  freshMilestones,
  getDayState,
  milestoneKey,
  Milestone,
  markBackupDone,
  needsBackupReminder,
  setCursor,
  spotDueCount,
  streakDays,
  ungraduatedCount
} from '../logic/Scheduler';
import { PoolComposition, ProgressSpread, RealProgress, WordStatusCounts, pendingProgressSpread,
  poolCompositionOf, realProgressOf, statusCountsOf, weakCount } from '../logic/TodayPool';
import { allPhonemesMastered, phonemePracticeCountToday, phonemeStateOf } from '../logic/PhonemePlan';
import { DayTypeVolume, graduatedOf, graduatedPracticeCountToday, itemStateOf, practiceCountToday,
  effectiveDisabledTypes, PHONEME_SOUND_TYPE, quizPointsOf } from '../logic/Score';

export type ImportReport = LibraryImportReport;

// 音标例词索引：构建期生成的随包资产
const PHONEME_INDEX_FILE: string = 'phoneme_index.json';

export class AppStore implements StoreHost, ReminderContext {
  private static instance: AppStore | null = null;

  static get(): AppStore {
    if (AppStore.instance === null) {
      AppStore.instance = new AppStore();
    }
    return AppStore.instance;
  }

  state: AppState = createEmptyState();
  session: Session | null = null;
  phonicsSession: Session | null = null;
  quiz: QuizSession | null = null;
  // 卡片示例：进入时暂存真实的会话与练习，退出时原样还原
  demo: boolean = false;
  private savedSession: Session | null = null;
  private savedQuiz: QuizSession | null = null;
  private savedStudyWords: string[] = [];
  private savedStudySounds: string[] = [];
  private demoPins: string[] = [];
  // 只接受 UIAbilityContext：通知授权、通知设置页都要求这个类型，
  // 声明成宽泛的 Context 会在调用点被迫强转，传错类型时才会在运行时报 1600001
  context: common.UIAbilityContext | null = null;
  lastStudyWords: string[] = [];
  lastStudySounds: string[] = [];
  private initialized: boolean = false;
  // 音标索引只构建一次；词典变更后由下一次启动重建
  private phonemeIndexStarted: boolean = false;
  // 启动时的通知授权只问一次，避免每次回前台都去碰系统接口
  private launchPermissionAsked: boolean = false;
  // SQLite 持久化：内存 state 作为读缓存，flush 时只提交变化的行
  private db: AppDatabase = new AppDatabase();
  private dictionaryStore: DictionaryStore = new DictionaryStore(this);
  private libraryStore: LibraryStore = new LibraryStore(this);
  private learningStore: LearningStore = new LearningStore(this);
  private userStore: UserStore = new UserStore(this);
  private cardStore: CardStore = new CardStore(this);
  private messageStore: MessageStore = new MessageStore(this);
  private backupStore: BackupStore = new BackupStore(this);
  private persistenceStore: PersistenceStore = new PersistenceStore(this, this.db);

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.context = context;
    this.persistenceStore.configure(context.filesDir);
    const statePath = this.persistenceStore.path();
    const opened = await this.db.open(context);
    if (opened) {
      const loaded = await this.db.loadState();
      const merged = await this.persistenceStore.applyPendingMerge(loaded);
      if (merged !== null) {
        // 数据库里的 state 可能由旧版本写入，缺新字段（如 settings.lookupHosts），统一补默认值
        this.state = normalizeState(merged);
        // 数据库已是最新时清掉残留 JSON；合并失败时 JSON 仍是最新数据，必须保留
        if (!this.persistenceStore.isDegraded()) {
          discardStateFile(statePath);
        }
        this.persistenceStore.markMergeable();
      } else if (this.db.hadLoadError()) {
        // 读取失败时不要用空状态覆盖数据库，退回旧存档并停用本次会话写库
        this.db.close();
        const fallback = readLegacyState(statePath);
        if (fallback !== null) {
          this.state = fallback;
          // 保留已有标记：该文件可能正是上次降级会话写下的最新副本；
          // 本次状态不可信，不推进 lastSavedAt，下次启动仍按原时间戳比较
        } else {
          // 没有可用存档：清掉指向丢失文件的标记，避免空状态覆盖数据库
          clearPendingMerge(statePath);
        }
      } else {
        const legacy = readLegacyState(statePath);
        if (legacy !== null) {
          this.state = legacy;
          this.persistenceStore.markMergeable();
        }
        // 迁移旧存档或首次建库，都在合并内置词典后一次性写入
        this.persistenceStore.markPendingImport();
      }
    } else {
      // 数据库不可用时退回旧的单文件存档；状态不可信，本次不再新增标记
      const primary = readStateFile(statePath);
      if (primary) {
        this.state = primary;
      } else {
        const backup = readStateFile(`${statePath}.bak`);
        if (backup) {
          this.state = backup;
          await this.persist();
        } else {
          // 既无数据库也无存档：清掉指向丢失文件的标记
          clearPendingMerge(statePath);
        }
      }
    }
    // 内置词条以随包 JSON 为唯一来源：每次启动都重建，数据库只保存用户增量
    const bundledMerged = this.dictionaryStore.mergeBundledFromDisk(context);
    if (!bundledMerged && this.state.dictionary.length === 0) {
      this.state.dictionary = seedDictionary();
    }
    // 旧版录音用哈希命名，改回「单词.mp3」后才能与词条对应、才能导出
    migrateLegacyAudioNames(context, this.state.dictionary.map((entry: DictEntry) => entry.word));
    // 构建期「机翻待润色」清单并入词条规范（只并一次）
    await this.dictionaryStore.seedMeaningReview(context);
    if (bundledMerged && this.db.ready()) {
      // 旧版把内置词条也落了库，首次升级后清掉，避免库里去重存放两份
      await this.db.purgeBundledDictionaryRows();
    }
    if (this.db.ready()) {
      if (this.persistenceStore.hasPendingImport()) {
        try {
          await this.db.importAll(this.state);
          this.persistenceStore.clearPendingImport();
          this.persistenceStore.markMergeable();
          clearPendingMerge(statePath);
          const filesDir = context.filesDir;
          archiveLegacyState(statePath, filesDir);
        } catch (error) {
          // 建库失败时保留待导入标记，下次 flush 仍走旧存档兜底
        }
      } else {
        // 内置词典可能随版本更新，启动后同步一次差异
        this.markDictionaryDirty();
        this.markDictionaryEditsDirty();
        this.persistenceStore.flushState();
        await this.persistenceStore.waitChain();
      }
    }
    this.initialized = true;
    // 启动即结算昨天/今天未结算的作答，并恢复巩固链状态
    this.onForeground();
    // 状态就绪后再接异常上报，避免初始化期间的失败触发空状态写盘
    setErrorSink((scope: string, code: string, detail: string) =>
      this.messageStore.reportError(scope, code, detail));
    this.warmPhonemeIndex();
  }

  // 音标例词索引是构建期产物（scripts/build-phoneme-index.py 扫随包词典生成），
  // 运行时只需读 40 KB JSON；每个音标第一次用到时再做一次精确校验并缓存
  private warmPhonemeIndex(): void {
    const entries = this.state.dictionary;
    if (entries.length === 0 || this.phonemeIndexStarted) {
      return;
    }
    this.phonemeIndexStarted = true;
    try {
      const raw = this.readRawFile(PHONEME_INDEX_FILE);
      const index = parsePhonemeIndexAsset(raw);
      if (index === null) {
        this.reportError('phoneme-index', 'asset-missing', String(raw.length));
        return;
      }
      installPhonemeIndex(entries, index);
    } catch (error) {
      this.reportError('phoneme-index', 'load-failed', String(error));
    }
  }

  private readRawFile(file: string): string {
    const context = this.context;
    if (context === null) {
      return '';
    }
    try {
      const bytes = context.resourceManager.getRawFileContentSync(file);
      return util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
    } catch (error) {
      return '';
    }
  }

  // 把当前进度同步给桌面卡片；每张卡按绑定用户取快照，未绑定时跟随当前用户
  publishCard(): void {
    this.cardStore.publishCard();
  }

  // 卡片设置页：读取与保存某张卡绑定的用户，空字符串表示跟随当前用户
  cardUserFor(formId: string): string {
    return this.cardStore.cardUserFor(formId);
  }

  // 只有影响卡片内容的设置变化才需要推送
  cardConfigChanged(): boolean {
    return this.cardStore.cardConfigChanged();
  }

  async bindCardUser(formId: string, userId: string): Promise<void> {
    return this.cardStore.bindCardUser(formId, userId);
  }

  // 合并写入：400ms 内的多次状态变化只落盘一次，界面立即使用内存状态
  async save(): Promise<void> {
    if (this.demo) {
      return;
    }
    return this.persistenceStore.save();
  }

  // 立即落盘：回合结束、切换用户、设置变更等关键节点
  saveNow(): void {
    if (this.demo) {
      return;
    }
    this.persistenceStore.saveNow();
  }

  // 退到后台或退出时：有未落盘修改才写入并同步卡片，避免 onBackground 与 onDestroy 重复写
  async flushNow(): Promise<void> {
    if (!this.initialized || this.demo) {
      return;
    }
    if (this.persistenceStore.hasPendingWork()) {
      this.persistenceStore.saveNow();
    }
    // 即使本轮没有新修改，也要等待已排队的写库任务完成
    await this.persistenceStore.waitIdle();
    // 只有影响卡片的数据变化过才重建快照，避免每次退后台都推送一遍；跨零点需重算到期数
    if (this.cardStore.needsPush()) {
      this.publishCard();
    }
  }

  // 进入前台/切页/跨日：结算当天作答、刷新巩固链并同步界面
  onForeground(): void {
    if (!this.initialized || this.demo) {
      return;
    }
    const userId = this.state.activeUserId;
    if (userId.length === 0) {
      return;
    }
    const now = Date.now();
    this.learningStore.settleToday(userId, now);
    this.syncNotices();
    this.publishCard();
  }

  settleToday(userId: string): void {
    this.learningStore.settleToday(userId);
  }

  // 点击巩固提示后开始巩固练习；day 为空表示取最近一条可练的链
  startConsolidationQuiz(userId: string, day: string = '', round: number = -1): string {
    return this.learningStore.startConsolidationQuiz(userId, day, round);
  }

  // 关键节点真实落盘：取消节流、立即写入并等待写链结束，返回是否成功
  async persist(): Promise<boolean> {
    if (this.demo) {
      return true;
    }
    return this.persistenceStore.persist();
  }

  // 进入卡片示例：把演示数据挂在 session/quiz 上，视图不用改任何读取路径
  startDemo(session: Session | null, quiz: QuizSession | null): void {
    if (!this.demo) {
      this.savedSession = this.session;
      this.savedQuiz = this.quiz;
      this.savedStudyWords = this.lastStudyWords;
      this.savedStudySounds = this.lastStudySounds;
      this.demoPins = [];
    }
    this.demo = true;
    this.session = session;
    this.quiz = quiz;
    this.lastStudyWords = [];
    this.lastStudySounds = [];
  }

  // 退出示例：还原真实会话，演示期间产生的内存改动全部丢弃
  endDemo(): void {
    if (!this.demo) {
      return;
    }
    this.demo = false;
    this.session = this.savedSession;
    this.quiz = this.savedQuiz;
    this.lastStudyWords = this.savedStudyWords;
    this.lastStudySounds = this.savedStudySounds;
    this.savedSession = null;
    this.savedQuiz = null;
    this.savedStudyWords = [];
    this.savedStudySounds = [];
    this.demoPins = [];
  }

  markCardDirty(): void {
    this.cardStore.markCardDirty();
  }

  markDictionaryDirty(): void {
    this.persistenceStore.markDictionaryDirty();
  }

  markDictionaryEditsDirty(): void {
    this.persistenceStore.markDictionaryEditsDirty();
  }

  markRoundsDirty(): void {
    this.persistenceStore.markRoundsDirty();
  }

  markDayScoresDirty(): void {
    this.persistenceStore.markDayScoresDirty();
  }

  markPhonemeStatesDirty(): void {
    this.persistenceStore.markPhonemeStatesDirty();
  }

  markTypeScoresDirty(): void {
    this.persistenceStore.markTypeScoresDirty();
  }

  markGraduatedWordsDirty(): void {
    this.persistenceStore.markGraduatedWordsDirty();
  }

  markItemStatesDirty(): void {
    this.persistenceStore.markItemStatesDirty();
  }

  markLibrariesDirty(): void {
    this.persistenceStore.markLibrariesDirty();
  }

  // 词库内容版本号：每次词库变更递增，供视图缓存判定失效
  librariesVersion(): number {
    return this.persistenceStore.librariesVersionOf();
  }

  reportError(scope: string, code: string, detail: string): void {
    this.messageStore.reportError(scope, code, detail);
  }

  // 打开首页/记录页时幂等做一次日初始化：结算音标学习天数 + 定下当天集合
  beginDay(userId: string): void {
    this.learningStore.beginDay(userId);
  }

  dropSnapshotsOf(userId: string): void {
    this.learningStore.dropSnapshotsOf(userId);
  }

  activeUser(): UserProfile | undefined {
    return this.state.users.find((c: UserProfile) => c.id === this.state.activeUserId);
  }

  async switchUser(userId: string): Promise<void> {
    const current = this.state.activeUserId;
    // 切走前先结算原用户当天未结算的作答
    if (current.length > 0 && current !== userId) {
      this.learningStore.settleToday(current);
    }
    await this.userStore.switchUser(userId);
    // 提醒文案与“今天是否跳过”都取决于当前用户
    this.refreshReminder();
  }

  async createUser(name: string): Promise<string> {
    const userId = await this.userStore.createUser(name);
    this.refreshReminder();
    return userId;
  }

  // 提醒重排的唯一入口：失败只上报，不影响调用方流程
  refreshReminder(): void {
    if (this.demo) {
      return;
    }
    ReminderService.reschedule(this).catch(() => {});
  }

  // 一次性系统提醒（短时巩固）；卡片示例模式不碰系统状态
  scheduleReminder(title: string, content: string, at: number): Promise<number> {
    // 短时巩固提醒跟随「学习提醒」总开关：关掉时连通知授权都不申请，直接不发
    if (this.demo || !this.settings().reminderEnabled) {
      return Promise.resolve(0);
    }
    return ReminderService.scheduleOnce(this, title, content, at);
  }

  cancelReminder(id: number): Promise<void> {
    if (this.demo || id <= 0) {
      return Promise.resolve();
    }
    return ReminderService.cancel(id);
  }

  // 仍被引用的系统提醒：每日提醒 + 当前学习者的短时巩固链
  liveReminderIds(): number[] {
    const ids: number[] = [];
    const daily = this.settings().reminderId;
    if (daily > 0) {
      ids.push(daily);
    }
    const userId = this.state.activeUserId;
    if (userId.length > 0) {
      for (const id of this.learningStore.liveReminderIds(userId)) {
        ids.push(id);
      }
    }
    return ids;
  }

  // 设置页的「消息测试」：5 秒后发一条一次性系统通知，用来验证权限与锁屏显示。
  // 返回空串 = 已排上；否则是诊断信息（两种提醒类型的错误码 + 当前有效提醒数）。
  // 用户主动点击，所以总是重新请求一次权限。
  async scheduleTestNotification(): Promise<string> {
    if (this.demo) {
      return 'demo mode';
    }
    const zh = this.state.settings.uiLanguage === 'zh';
    return ReminderService.probe(this,
      zh ? '测试通知' : 'Test notification',
      zh ? '能看到这条，说明系统通知已接通。' : 'If you can see this, system notifications work.',
      5);
  }

  // 系统通知开关：提醒发布前先查，未开时不尝试发布
  async notificationEnabled(): Promise<boolean> {
    try {
      return await notificationManager.isNotificationEnabled();
    } catch (error) {
      return false;
    }
  }

  // 用户主动开启提醒时请求一次系统授权；是否弹框由系统决定
  async requestNotificationPermission(): Promise<boolean> {
    const context = this.context;
    if (context === null) {
      return false;
    }
    try {
      if (await notificationManager.isNotificationEnabled()) {
        return true;
      }
      await notificationManager.requestEnableNotification(context);
      return await notificationManager.isNotificationEnabled();
    } catch (error) {
      return false;
    }
  }

  // 用户拒绝过授权时，requestEnableNotification 不会再弹框；
  // 这里打开本应用的通知设置页让用户手动放行，返回后回报实际开关状态
  async openNotificationSettings(): Promise<boolean> {
    const context = this.context;
    if (context === null) {
      return false;
    }
    try {
      await notificationManager.openNotificationSettings(context);
    } catch (error) {
      // 少数设备不支持这个半模态页（801）：不阻断流程，直接按当前实际状态返回
    }
    return await this.notificationEnabled();
  }

  // 启动后主动申请一次系统通知授权：只在界面渲染完成后由页面调用。
  // 进程内只问一次；已开启则直接返回，不会重复弹窗。
  async requestNotificationOnLaunch(): Promise<boolean> {
    if (!this.initialized || this.demo || this.launchPermissionAsked) {
      return false;
    }
    this.launchPermissionAsked = true;
    if (await this.notificationEnabled()) {
      return true;
    }
    const granted = await this.requestNotificationPermission();
    // 授权到手后提醒才发得出去：按当前设置重排一次，否则开关亮着但没有通知
    if (granted && this.state.settings.reminderEnabled) {
      this.refreshReminder();
    }
    return granted;
  }

  async renameUser(userId: string, name: string): Promise<void> {
    return this.userStore.renameUser(userId, name);
  }

  async deleteUser(userId: string): Promise<void> {
    await this.userStore.deleteUser(userId);
    this.refreshReminder();
  }

  createStarterLibrary(userId: string): string {
    return this.libraryStore.createStarterLibrary(userId);
  }

  async addStarterLibrary(userId: string): Promise<void> {
    return this.libraryStore.addStarterLibrary(userId);
  }

  // 内置分级词库：列表只读索引，选中后才读词表文件
  builtinPacks(): LibraryPackMeta[] {
    return this.libraryStore.builtinPacks();
  }

  createBuiltinLibrary(userId: string, packId: string): boolean {
    const created = this.libraryStore.createBuiltinLibrary(userId, packId);
    if (created) {
      this.save();
    }
    return created;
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

  focusUnit(userId: string, libraryId: string, unitId: string): void {
    setCursor(this.state, userId, libraryId, unitId, Date.now());
    this.markCardDirty();
    this.save();
  }

  // 从单元进入学习前：当天的池若与这个单元无关，就地重建（用户明确指定内容时，池子按所选单元重来）
  prepareUnitStudy(userId: string, libraryId: string, unitId: string): void {
    this.learningStore.prepareUnitStudy(userId, libraryId, unitId);
  }

  todaySessions(userId: string): number {
    const day = getDayState(this.state, userId, todayKey());
    return day.sessions;
  }

  todayRounds(userId: string): number {
    const day = getDayState(this.state, userId, todayKey());
    return day.rounds;
  }

  // 受每日上限约束的普通轮数；巩固轮不计入
  todayStudyRounds(userId: string): number {
    const day = getDayState(this.state, userId, todayKey());
    return day.studyRounds;
  }

  // 今天已完成的短时巩固次数（首页状态区）
  consolidationDoneToday(userId: string): number {
    return consolidationDoneCount(this.state, userId, todayKey());
  }

  // 今日指标：未毕业 / 将毕业 / 待抽查
  ungraduatedTotal(userId: string): number {
    return ungraduatedCount(this.state, userId);
  }

  // 状态栏的进度分布与「将毕业」数共一次扫描，口径与记录页进度条一致
  progressSpread(userId: string): ProgressSpread {
    return pendingProgressSpread(this.state, userId, effectiveDisabledTypes(this.state, userId), todayKey());
  }

  spotDueTotal(userId: string): number {
    return spotDueCount(this.state, userId, Date.now());
  }

  // 首页「真实进度」：今天练过的项目 / 当天固定池的总项数
  realProgress(userId: string): RealProgress {
    return realProgressOf(this.state, userId, todayKey());
  }

  // 当前卡今天练了几次：词看 item_state，音标看 phoneme_state
  practiceCountOf(kind: ItemKind, key: string): number {
    const user = this.activeUser();
    if (!user) {
      return 0;
    }
    const day = todayKey();
    if (kind === ItemKind.PHONEME) {
      return phonemePracticeCountToday(phonemeStateOf(this.state, user.id, key), day);
    }
    const graduated = graduatedOf(this.state, user.id, key);
    if (graduated !== undefined && graduated.graduated === 1) {
      return graduatedPracticeCountToday(graduated, day);
    }
    const item = itemStateOf(this.state, user.id, key);
    return item === undefined ? 0 : practiceCountToday(item, day);
  }

  // 薄弱项：整轮做砸过且毕业进度不到 50% 的词
  weakTotal(userId: string): number {
    return weakCount(this.state, userId, effectiveDisabledTypes(this.state, userId));
  }

  // 首页三档：未毕业词的待学习 / 待复习 / 薄弱项
  wordStatusCounts(userId: string): WordStatusCounts {
    return statusCountsOf(this.state, userId, todayKey());
  }

  // 学习池组成：新词 / 旧词 / 抽查词的数量
  poolComposition(userId: string): PoolComposition {
    return poolCompositionOf(this.state, userId, todayKey());
  }

  // 今天还没碰过的未毕业词（提醒文案用）
  todoTotal(userId: string): number {
    return this.wordStatusCounts(userId).todo;
  }

  // 音标进度：score 0–5，show_count 表示是否练习过
  phonemeScore(userId: string, symbol: string): number {
    const current = phonemeStateOf(this.state, userId, symbol);
    return current ? current.score : 0;
  }

  phonemeSeen(userId: string, symbol: string): boolean {
    const current = phonemeStateOf(this.state, userId, symbol);
    return current !== undefined && current.showCount > 0;
  }

  settings(): Settings {
    return copySettings(this.state.settings);
  }

  // 隐私政策同意状态：已同意版本达到当前版本才算同意
  privacyAccepted(): boolean {
    const version = this.state.settings.privacyConsentVersion;
    return version !== undefined && version >= PRIVACY_VERSION;
  }

  // 是否需要在启动时弹同意门：从未选择过，或同意的版本落后于当前版本。
  // 明确选过「仅用本地功能」（0）就不再反复弹，用户可在设置里重新同意
  privacyNeedsPrompt(): boolean {
    const version = this.state.settings.privacyConsentVersion;
    if (version === undefined) {
      return true;
    }
    return version > 0 && version < PRIVACY_VERSION;
  }

  // 同意：写入当前政策版本并立即落盘
  acceptPrivacy(): void {
    const next = this.settings();
    next.privacyConsentVersion = PRIVACY_VERSION;
    this.state.settings = next;
    this.saveNow();
  }

  // 不同意 / 撤回：记 0，只保留本地基本功能，之后启动不再弹门
  declinePrivacy(): void {
    const next = this.settings();
    next.privacyConsentVersion = 0;
    this.state.settings = next;
    this.saveNow();
  }

  async updateSettings(next: Settings): Promise<void> {
    const before = this.state.settings;
    const reminderChanged = before.reminderEnabled !== next.reminderEnabled ||
      before.reminderHour !== next.reminderHour || before.reminderMinute !== next.reminderMinute;
    // 从关到开：先申请系统通知权限，再发布提醒
    const enablingReminder = next.reminderEnabled && !before.reminderEnabled;
    await this.userStore.updateSettings(next);
    if (enablingReminder) {
      await this.requestNotificationPermission();
    }
    if (reminderChanged) {
      this.refreshReminder();
    }
  }

  // 系统提醒发布后回写 id；没有变化时不重复写盘
  async setReminderId(id: number): Promise<void> {
    return this.userStore.setReminderId(id);
  }

  settingsFor(userId: string): Settings {
    return effectiveSettings(this.state, userId);
  }

  async updateUserSettings(userId: string, wordsPerSession: number, maxSessionsPerDay: number,
    newWordsPerDay?: number, phonemeEnabled?: number,
    phonemesPerDay?: number): Promise<void> {
    return this.userStore.updateUserSettings(userId, wordsPerSession, maxSessionsPerDay,
      newWordsPerDay, phonemeEnabled, phonemesPerDay);
  }

  // 隐藏题型按用户存（管理模式隐藏/恢复题型），未设置时回退设备级默认
  setDisabledQuizTypes(userId: string, types: string[]): void {
    this.userStore.setDisabledQuizTypes(userId, types);
  }

  // 题型单次分值（1–99）；未设置时用默认值
  async updateQuizPoints(type: string, value: number): Promise<void> {
    return this.userStore.updateQuizPoints(type, value);
  }

  quizPointsFor(type: string): number {
    return quizPointsOf(this.state, type);
  }

  recallSecondsFor(userId: string): number {
    return this.userStore.recallSecondsFor(userId);
  }

  async updateRecallSeconds(userId: string, seconds: number): Promise<void> {
    return this.userStore.updateRecallSeconds(userId, seconds);
  }

  ttsRateFor(userId: string): number {
    return this.userStore.ttsRateFor(userId);
  }

  ttsPersonFor(userId: string): number {
    return this.userStore.ttsPersonFor(userId);
  }

  async updateTtsSettings(userId: string, rate: number, person: number): Promise<void> {
    return this.userStore.updateTtsSettings(userId, rate, person);
  }

  // 学习卡默认状态：按当前用户解析，未设置时回退设备级默认（state.settings）
  studyMeaningExpanded(): boolean {
    return studyMeaningExpandedOf(this.state, this.state.activeUserId);
  }

  studyIpaExpanded(): boolean {
    return studyIpaExpandedOf(this.state, this.state.activeUserId);
  }

  autoSpeakOnCard(): boolean {
    return autoSpeakOnCardOf(this.state, this.state.activeUserId);
  }

  showMeaningCn(): boolean {
    return showMeaningCnOf(this.state, this.state.activeUserId);
  }

  // 写入当前用户（或指定用户）的四项学习卡默认状态
  setStudyDefaults(userId: string, meaningExpanded: boolean, ipaExpanded: boolean,
    autoSpeak: boolean, showMeaningCn: boolean): void {
    this.userStore.setStudyDefaults(userId, meaningExpanded, ipaExpanded, autoSpeak, showMeaningCn);
  }

  // 写入指定用户的学习策略五项（巩固范围 / 巩固数量 / 池容量倍率 / 即将毕业阈值 / 补位抽查占比）
  setLearningStrategy(userId: string, consolidationMode: string, consolidationSize: number,
    poolMultiplier: number, nearingProgress: number, refillSpotPercent: number): void {
    this.userStore.setLearningStrategy(userId, consolidationMode, consolidationSize,
      poolMultiplier, nearingProgress, refillSpotPercent);
  }

  async resetUserProgress(userId: string): Promise<void> {
    await this.userStore.resetUserProgress(userId);
    // 未毕业数量归零后提醒文案会变
    this.refreshReminder();
  }

  async resetTodayPlan(userId: string): Promise<void> {
    await this.userStore.resetTodayPlan(userId);
    this.refreshReminder();
  }

  // 重新生成当天学习池：丢弃池里的新词与抽查词，保留已作答成绩
  async rebuildTodayPool(userId: string): Promise<void> {
    await this.userStore.rebuildTodayPool(userId);
    this.refreshReminder();
  }

  async resetAllData(): Promise<void> {
    await this.userStore.resetAllData();
    this.refreshReminder();
  }

  verifyPin(pin: string): boolean {
    return this.userStore.verifyPin(pin);
  }

  async updatePin(pin: string): Promise<void> {
    return this.userStore.updatePin(pin);
  }

  // ---- 应用内消息：只在当天保留，跨 0 点全部清空 ----
  // 还没完成的短时巩固提醒：首页消息框即使停滚也要继续把它推出来
  pendingConsolidationTexts(): string[] {
    return this.messageStore.pendingConsolidationTexts();
  }

  // 消息页顶部统计：到点还没完成的短时巩固（最近轮次在前）
  pendingConsolidationRefs(): ConsolidationRef[] {
    return this.messageStore.pendingConsolidationRefs();
  }

  // 消息页顶部三数：完成 / 过期 / 待完成（互斥）
  consolidationStats(): ConsolidationStats {
    return this.messageStore.consolidationStats();
  }

  todayMessages(): AppMessage[] {
    return this.messageStore.todayMessages();
  }

  unreadMessageCount(): number {
    return this.messageStore.unreadMessageCount();
  }

  markMessagesRead(): void {
    this.messageStore.markMessagesRead();
  }

  // 当前应用包名：提醒等系统服务从这里取，避免业务代码硬编码
  bundleName(): string {
    const context = this.context;
    return context === null ? '' : context.applicationInfo.name;
  }

  logMessage(kind: string, title: string, body: string, shared: boolean = false): void {
    this.messageStore.logMessage(kind, title, body, shared);
  }

  syncNotices(): void {
    this.messageStore.syncNotices();
  }

  soundsComplete(userId: string): boolean {
    return allPhonemesMastered(this.state, userId);
  }

  pinnedWords(userId: string): string[] {
    const user = this.state.users.find((c: UserProfile) => c.id === userId);
    return user && user.pinnedWords ? user.pinnedWords.slice() : [];
  }

  // 收藏项（含音标）：记录页与卡片页共用
  pinnedItems(userId: string): CardTarget[] {
    // 示例模式的收藏只在内存里，读路径必须跟着切——否则 demoPins 与 pinnedWords 两套来源
    // 会让“星标亮不亮”与“列表里有没有”各说一套（当前没有可见入口，属预防性一致）。
    if (this.demo) {
      return pinTargets(this.demoPins);
    }
    return pinTargets(this.pinnedWords(userId));
  }

  isPinnedItem(userId: string, kind: ItemKind, key: string): boolean {
    if (this.demo) {
      return this.demoPins.indexOf(pinId(kind, key)) >= 0;
    }
    const user = this.state.users.find((c: UserProfile) => c.id === userId);
    if (!user || !user.pinnedWords) {
      return false;
    }
    return user.pinnedWords.indexOf(pinId(kind, key)) >= 0;
  }

  // 返回切换后的收藏状态；单词与音标可以分别收藏。示例模式下只改内存
  togglePinnedItem(userId: string, kind: ItemKind, key: string): boolean {
    if (this.demo) {
      const demoId = pinId(kind, key);
      const demoAt = this.demoPins.indexOf(demoId);
      if (demoAt >= 0) {
        this.demoPins.splice(demoAt, 1);
        return false;
      }
      this.demoPins.push(demoId);
      return true;
    }
    const user = this.state.users.find((c: UserProfile) => c.id === userId);
    if (!user) {
      return false;
    }
    const id = pinId(kind, key);
    const list: string[] = user.pinnedWords ? user.pinnedWords.slice() : [];
    const at = list.indexOf(id);
    if (at >= 0) {
      list.splice(at, 1);
      user.pinnedWords = list;
      this.save();
      return false;
    }
    list.push(id);
    user.pinnedWords = list;
    this.save();
    return true;
  }

  // 弱项学习：按弱项分排序取前 10 个，不限制学习次数，也不消耗每日轮次
  startWeakStudy(userId: string): number {
    return this.learningStore.startWeakStudy(userId);
  }

  // 收藏夹学习：从选中单词开始的一段词，学完再由页面接练习
  startPinnedStudy(userId: string, keys: string[]): number {
    return this.learningStore.startPinnedStudy(userId, keys);
  }

  startPhonicsStudy(userId: string, cards: SessionCard[]): number {
    if (cards.length === 0) {
      return 0;
    }
    this.phonicsSession = {
      userId: userId,
      mode: 'phonics',
      cards: cards,
      index: 0,
      revealed: false,
      results: [],
      startedAt: Date.now()
    };
    return cards.length;
  }

  revealPhonicsCard(): void {
    if (this.phonicsSession) {
      this.phonicsSession.revealed = true;
    }
  }

  unrevealPhonicsCard(): void {
    if (this.phonicsSession) {
      this.phonicsSession.revealed = false;
    }
  }

  advancePhonicsCard(): boolean {
    const session = this.phonicsSession;
    if (!session || session.index >= session.cards.length) {
      return true;
    }
    session.results.push(1);
    session.index += 1;
    session.revealed = false;
    return session.index >= session.cards.length;
  }

  clearPhonicsSession(): void {
    this.phonicsSession = null;
  }

  streak(userId: string): number {
    return streakDays(this.state, userId);
  }

  // 完成过至少一轮的天数
  completedDays(userId: string): number {
    let count = 0;
    for (const day of this.state.days) {
      if (day.userId === userId && day.rounds > 0) {
        count += 1;
      }
    }
    return count;
  }

  // 取一次新达到的里程碑并记为已提示，同一档不会重复弹
  takeMilestones(userId: string): Milestone[] {
    if (this.demo) {
      return [];
    }
    const fresh = freshMilestones(this.state, userId);
    for (const milestone of fresh) {
      this.state.milestones.push(milestoneKey(userId, milestone));
      this.logMilestone(milestone);
    }
    if (fresh.length > 0) {
      this.save();
    }
    return fresh;
  }

  // 里程碑原本只弹 2 秒 toast，滑走了就没了；同时留一条消息能回看
  private logMilestone(milestone: Milestone): void {
    const zh = this.state.settings.uiLanguage === 'zh';
    if (milestone.type === 'streak') {
      this.logMessage('progress',
        zh ? `连续学习 ${milestone.value} 天` : `${milestone.value}-day streak`,
        zh ? '保持住，连续天数越长越轻松。' : 'Keep it going — the streak makes it easier.');
      return;
    }
    this.logMessage('progress',
      zh ? `已毕业 ${milestone.value} 个单词` : `${milestone.value} words graduated`,
      zh ? '这些词已通过全部题型与天数要求。' : 'These words passed every type and the day count.');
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

  currentLibraryFor(userId: string): Library | undefined {
    // 光标缺失或指向已删的库/单元时先自愈：恢复备份、删库、导库后光标可能失效，
    // 不自愈的话首页卡片会只剩一个空白框
    ensureCursor(this.state, userId, Date.now());
    const current = currentLibrary(this.state, userId);
    if (current) {
      return current;
    }
    return this.state.libraries.find((l: Library) => l.userId === userId);
  }

  currentUnitFor(userId: string): Unit | undefined {
    ensureCursor(this.state, userId, Date.now());
    const unit = currentUnit(this.state, userId);
    if (unit) {
      return unit;
    }
    const library = this.currentLibraryFor(userId);
    return library !== undefined && library.units.length > 0 ? library.units[0] : undefined;
  }

  allDoneFor(userId: string): boolean {
    return allUnitsGraduated(this.state, userId);
  }

  ensureCursorFor(userId: string): void {
    ensureCursor(this.state, userId, Date.now());
  }

  // allowResume=false 用于用户显式从某个单元进入：此时不应恢复上一轮的学习快照
  startStudy(userId: string, allowResume: boolean = true): PlanResult {
    return this.learningStore.startStudy(userId, allowResume);
  }

  // 只复习到期内容：数量取用户设置的每轮学习个数，不引入新词
  startReview(userId: string): PlanResult {
    return this.learningStore.startReview(userId);
  }

  revealCard(): void {
    this.learningStore.revealCard();
  }

  unrevealCard(): void {
    this.learningStore.unrevealCard();
  }

  async advanceCard(): Promise<boolean> {
    return this.learningStore.advanceCard();
  }

  clearSession(): void {
    this.learningStore.clearSession();
  }

  // 刚学完那一轮的练习：单词与音标混成一个队列；再并进最多 5 个弱项词
  startPractice(userId: string): string {
    return this.learningStore.startPractice(userId);
  }

  // 只读：该日期 + 轮次的短时巩固链还在就还能练（消息中心用它决定提醒是否可点）
  canResumeConsolidation(day: string = '', round: number = -1): boolean {
    const user = this.activeUser();
    return user ? this.learningStore.canResumeConsolidation(user.id, day, round) : false;
  }

  startQuiz(userId: string): string {
    return this.learningStore.startQuiz(userId);
  }

  startWeakQuiz(userId: string): string {
    return this.learningStore.startWeakQuiz(userId);
  }

  // 图表页的快捷复习：只练习选中日期到期的词，临时队列，不计入今日轮次
  startQuickReview(userId: string, keys: string[]): string {
    return this.learningStore.startQuickReview(userId, keys);
  }

  // 记录页一键生成练习：从指定卡片往后的一段条目，单词与音标混在同一队列，不计轮次
  startMixedPractice(userId: string, items: CardTarget[]): string {
    return this.learningStore.startMixedPractice(userId, items);
  }

  weekSessions(userId: string): number[] {
    return weekRounds(this.state, userId, Date.now());
  }

  monthSessions(userId: string): number[] {
    return monthRounds(this.state, userId, Date.now());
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

  // 小结准确率分母：出不了题的说明卡不计入
  quizScoredTotal(): number {
    return this.learningStore.quizScoredTotal();
  }

  // 小结点「本轮题型统计」：只数这一轮的题目
  quizTypeVolumes(): DayTypeVolume[] {
    return this.learningStore.quizTypeVolumes();
  }

  // 首次答错的卡片，用于小结里的需复习列表
  quizNeedsReviewCards(): SessionCard[] {
    return this.learningStore.quizNeedsReviewCards();
  }

  // 复习卡内容：单词取释义，音标取说明
  cardFor(kind: ItemKind, key: string): SessionCard | undefined {
    return this.learningStore.cardFor(kind, key);
  }

  // 取走「刚达到毕业分」的提示事件：练习页答完一题后调用
  takeGraduationHits(): GraduationHit[] {
    return this.learningStore.takeGraduationHits();
  }

  clearQuiz(): void {
    this.learningStore.clearQuiz();
  }

  gradePhoneme(userId: string, symbol: string, correct: boolean,
    type: string = PHONEME_SOUND_TYPE): void {
    this.learningStore.gradePhoneme(userId, symbol, correct, type);
  }

  async answerShadow(grade: string): Promise<void> {
    return this.learningStore.answerShadow(grade);
  }

  async skipShadow(): Promise<void> {
    return this.learningStore.skipShadow();
  }

  phonemeExamples(userId: string, symbol: string): SessionCard[] {
    return this.learningStore.phonemeExamples(userId, symbol);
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

  async markIpaReviewed(word: string): Promise<void> {
    return this.dictionaryStore.markIpaReviewed(word);
  }

  // 点「编辑此词条」的排队模式：返回 false 表示该词已在队列里
  async queueSpecEntry(word: string): Promise<boolean> {
    return this.dictionaryStore.queueSpecEntry(word);
  }

  async unqueueSpecEntry(word: string): Promise<void> {
    return this.dictionaryStore.unqueueSpecEntry(word);
  }

  async setWordFrozen(word: string, frozen: boolean): Promise<void> {
    return this.dictionaryStore.setWordFrozen(word, frozen);
  }

  async deleteWord(word: string): Promise<boolean> {
    return this.dictionaryStore.deleteWord(word);
  }

  parseImport(text: string, fileName: string, userId: string, appendLibraryId: string): ImportReport {
    return this.libraryStore.parseImport(text, fileName, userId, appendLibraryId);
  }

  async applyImport(report: ImportReport): Promise<void> {
    return this.libraryStore.applyImport(report);
  }

  // 分区备份导入：按域覆盖本地数据
  async applyBundle(bundle: ImportedBundle, domains: string[]): Promise<boolean> {
    return this.backupStore.applyBundle(bundle, domains);
  }

  // 首次建档前导入通用配置：只写 settings，不碰用户与进度
  async applySettingsOnly(settingsText: string): Promise<boolean> {
    return this.backupStore.applySettingsOnly(settingsText);
  }

  // 整库重建：恢复备份或整体替换状态后，重置快照并一次写回
  async rebuildDatabase(): Promise<void> {
    return this.persistenceStore.rebuildDatabase();
  }
}
