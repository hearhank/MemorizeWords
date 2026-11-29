import { fileIo as fs } from '@kit.CoreFileKit';
import { AppState } from '../../model/Models';
import { DirtyFlags, allDirty, copyDirty, emptyDirty, mergeDirty } from '../DirtyFlags';
import { AppDatabase } from '../AppDatabase';
import { SAVE_RETRY_LIMIT, retryDelayMs } from '../SaveRetry';
import { clearPendingMerge, hasPendingMerge, markPendingMerge, readLegacyState } from '../StateFiles';
import { StoreHost } from './StoreHost';
import { bumpStateRevision } from '../../common/StateRevision';

const STATE_FILE = 'memorize-state.json';
// 状态变化先合并，避免答题时每个操作都同步全量写盘
const SAVE_DEBOUNCE_MS: number = 400;

// 持久化：节流合批写库、脏域管理、失败退避与文件降级、整库重建
export class PersistenceStore {
  private host: StoreHost;
  private db: AppDatabase;
  private statePath: string = '';
  private saveTimer: number = -1;
  private pendingFlush: boolean = false;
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
  private librariesVersion: number = 0;

  constructor(host: StoreHost, db: AppDatabase) {
    this.host = host;
    this.db = db;
  }

  configure(filesDir: string): void {
    this.statePath = `${filesDir}/${STATE_FILE}`;
  }

  path(): string {
    return this.statePath;
  }

  markMergeable(): void {
    this.stateMergeable = true;
  }

  isDegraded(): boolean {
    return this.degradedToFile;
  }

  markPendingImport(): void {
    this.pendingImportAll = true;
  }

  hasPendingImport(): boolean {
    return this.pendingImportAll;
  }

  clearPendingImport(): void {
    this.pendingImportAll = false;
  }

  hasPendingWork(): boolean {
    return this.saveTimer >= 0 || this.pendingFlush;
  }

  async waitIdle(): Promise<void> {
    await this.writeChain;
    // 写库期间产生的修改会在事务成功后自动补排，需要一起等完
    while (this.flushing) {
      await this.writeChain;
    }
  }

  // 只等当前已排队的写链，不追加等待事务期间的补写（启动流程沿用旧行为）
  async waitChain(): Promise<void> {
    await this.writeChain;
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

  // 立即落盘：回合结束、切换用户、设置变更等关键节点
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
    await this.waitIdle();
    return !this.lastFlushFailed;
  }

  markDictionaryDirty(): void {
    this.dirty.dictionary = true;
    this.host.markCardDirty();
    this.touched();
  }

  markDictionaryEditsDirty(): void {
    this.dirty.dictionaryEdits = true;
    this.host.markCardDirty();
    this.touched();
  }

  // 记录页数据只写 round_log，不影响卡片快照
  markRoundsDirty(): void {
    this.dirty.rounds = true;
    this.touched();
  }

  markDayScoresDirty(): void {
    this.dirty.dayScores = true;
    this.touched();
  }

  markPhonemeStatesDirty(): void {
    this.dirty.phonemeStates = true;
    this.touched();
  }

  markTypeScoresDirty(): void {
    this.dirty.typeScores = true;
    this.touched();
  }

  markGraduatedWordsDirty(): void {
    this.dirty.graduatedWords = true;
    this.touched();
  }

  markItemStatesDirty(): void {
    this.dirty.itemStates = true;
    this.touched();
  }

  // 标脏 = 数据真变了 = 视图必须重算。放在这里而不是靠调用方记得 bump()：
  // 调用方漏一次就是界面停在旧数据，而那类漏调在工程里已经真实发生过。
  private touched(): void {
    bumpStateRevision();
  }

  markLibrariesDirty(): void {
    this.dirty.libraries = true;
    // 词库内容的版本号：视图拿它做缓存失效信号，与脏标记同源就不会漏刷
    this.librariesVersion += 1;
    this.touched();
  }

  librariesVersionOf(): number {
    return this.librariesVersion;
  }

  flushState(): void {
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
    // 小表每次都比对：行数受用户数、天数和 24 小时消息上限约束，成本可忽略。
    // 词库、词典、学习进度、成绩、轮次等大表由修改点显式标脏。
    dirty.users = true;
    dirty.days = true;
    dirty.cursors = true;
    dirty.messages = true;
    dirty.cleanup = true;
    dirty.milestones = true;
    dirty.meta = true;
    // 写盘时间戳：失败时只影响下次重试，成功后才随 meta 落库
    this.host.state.lastSavedAt = Date.now();
    const snapshot: AppState = this.host.state;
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
    this.host.reportError('db', 'sync', 'save retry limit reached');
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
        this.host.state.lastSavedAt = Date.now();
      }
      const file = fs.openSync(this.statePath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, JSON.stringify(this.host.state));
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

  // 启动时合并降级会话：JSON 比数据库新则整库覆盖，否则丢弃过期 JSON
  async applyPendingMerge(loaded: AppState | null): Promise<AppState | null> {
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

  // 整库重建：恢复备份或整体替换状态后，重置快照并一次写回
  async rebuildDatabase(): Promise<void> {
    if (!this.db.ready() || this.pendingImportAll) {
      return;
    }
    await this.writeChain;
    while (this.flushing) {
      await this.writeChain;
    }
    this.dirty = emptyDirty();
    this.host.state.lastSavedAt = Date.now();
    const snapshot: AppState = this.host.state;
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
}
