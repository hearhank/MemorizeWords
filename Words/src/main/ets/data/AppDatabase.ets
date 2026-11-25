import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import {
  AppMessage, AppState, UserProfile, CardTarget, Cursor, DayState, DictEntry, ItemKind, Library, ReviewState,
  RoundLog, Settings, Unit
} from '../model/Models';
import { defaultSettings, DEFAULT_RECALL_SECONDS, normWord } from '../model/Models';
import { DirtyFlags } from './DirtyFlags';
import { DictRow, dictEntryOf, dictRowOf, dictSignature } from './DictRow';
import { diffRows, RowDiff } from './RowDiff';
import { reportError } from '../common/ErrorReporter';

const DB_NAME: string = 'memorize.db';

const TABLES: string[] = [
  'app_meta', 'user', 'pinned', 'dict_entry', 'dict_edit', 'library', 'unit', 'unit_word',
  'review', 'day', 'round_log', 'cursor', 'cleanup_done', 'milestone', 'message'
];

const SCHEMA: string[] = [
  `CREATE TABLE IF NOT EXISTS app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS user (
    id TEXT PRIMARY KEY, name TEXT NOT NULL, color TEXT, created_at INTEGER,
    words_per_session INTEGER, max_sessions_per_day INTEGER, pause_new_ratio REAL,
    recall_seconds INTEGER, tts_rate REAL, tts_person INTEGER)`,
  `CREATE TABLE IF NOT EXISTS pinned (user_id TEXT, word TEXT, ord INTEGER, PRIMARY KEY (user_id, ord))`,
  `CREATE TABLE IF NOT EXISTS dict_entry (
    word_key TEXT PRIMARY KEY, word TEXT NOT NULL, ipa TEXT, ipa_us TEXT, pos TEXT,
    meaning TEXT, meaning_cn TEXT, example TEXT, builtin INTEGER, origin TEXT)`,
  `CREATE TABLE IF NOT EXISTS dict_edit (
    word_key TEXT PRIMARY KEY, word TEXT NOT NULL, ipa TEXT, ipa_us TEXT, pos TEXT,
    meaning TEXT, meaning_cn TEXT, example TEXT, builtin INTEGER, origin TEXT)`,
  `CREATE TABLE IF NOT EXISTS library (id TEXT PRIMARY KEY, user_id TEXT, name TEXT, ord INTEGER)`,
  `CREATE TABLE IF NOT EXISTS unit (id TEXT PRIMARY KEY, library_id TEXT, title TEXT, ord INTEGER)`,
  `CREATE TABLE IF NOT EXISTS unit_word (unit_id TEXT, word TEXT, ord INTEGER, PRIMARY KEY (unit_id, ord))`,
  `CREATE TABLE IF NOT EXISTS review (
    user_id TEXT, kind TEXT, item_key TEXT, ease REAL, interval_days INTEGER, reps INTEGER,
    due_at INTEGER, last_grade INTEGER, good_streak INTEGER, mastered INTEGER, last_at INTEGER,
    lapses INTEGER, weak_score REAL, PRIMARY KEY (user_id, kind, item_key))`,
  `CREATE TABLE IF NOT EXISTS day (
    user_id TEXT, date TEXT, sessions INTEGER, rounds INTEGER, new_introduced INTEGER,
    last_unmastered_ratio REAL, PRIMARY KEY (user_id, date))`,
  `CREATE TABLE IF NOT EXISTS round_log (
    id TEXT PRIMARY KEY, user_id TEXT, started_at INTEGER, items TEXT)`,
  `CREATE TABLE IF NOT EXISTS cursor (
    user_id TEXT PRIMARY KEY, library_id TEXT, unit_id TEXT, updated_at INTEGER)`,
  `CREATE TABLE IF NOT EXISTS cleanup_done (word_key TEXT PRIMARY KEY)`,
  `CREATE TABLE IF NOT EXISTS milestone (key TEXT PRIMARY KEY)`,
  `CREATE TABLE IF NOT EXISTS message (
    id TEXT PRIMARY KEY, kind TEXT, title TEXT, body TEXT, created_at INTEGER, read_flag INTEGER)`
];

// 查询与级联删除依赖的索引；IF NOT EXISTS 让旧库升级时直接补建，无需重建表
// review 的主键是 (user_id, kind, item_key)，按 user_id 查询已能走主键前缀，无需再建索引
const INDEXES: string[] = [
  'CREATE INDEX IF NOT EXISTS idx_unit_library ON unit(library_id)',
  'CREATE INDEX IF NOT EXISTS idx_round_user ON round_log(user_id)'
];

// 旧版本使用 child 表与 child_id 列；CREATE TABLE IF NOT EXISTS 不会改写旧表，
// 升级后按 user_id 读取会直接报错，所以启动时先把旧结构迁移成新命名
interface LegacyColumnTable {
  name: string;
  ddl: string;
  columns: string[];
}

const LEGACY_COLUMN_TABLES: LegacyColumnTable[] = [
  {
    name: 'pinned',
    ddl: 'CREATE TABLE pinned_migrate (user_id TEXT, word TEXT, ord INTEGER, PRIMARY KEY (user_id, ord))',
    columns: ['word', 'ord']
  },
  {
    name: 'library',
    ddl: 'CREATE TABLE library_migrate (id TEXT PRIMARY KEY, user_id TEXT, name TEXT, ord INTEGER)',
    columns: ['id', 'name', 'ord']
  },
  {
    name: 'review',
    ddl: 'CREATE TABLE review_migrate (user_id TEXT, kind TEXT, item_key TEXT, ease REAL, interval_days INTEGER, ' +
      'reps INTEGER, due_at INTEGER, last_grade INTEGER, good_streak INTEGER, mastered INTEGER, last_at INTEGER, ' +
      'lapses INTEGER, weak_score REAL, PRIMARY KEY (user_id, kind, item_key))',
    columns: ['kind', 'item_key', 'ease', 'interval_days', 'reps', 'due_at', 'last_grade', 'good_streak',
      'mastered', 'last_at', 'lapses', 'weak_score']
  },
  {
    name: 'day',
    ddl: 'CREATE TABLE day_migrate (user_id TEXT, date TEXT, sessions INTEGER, rounds INTEGER, ' +
      'new_introduced INTEGER, last_unmastered_ratio REAL, PRIMARY KEY (user_id, date))',
    columns: ['date', 'sessions', 'rounds', 'new_introduced', 'last_unmastered_ratio']
  },
  {
    name: 'cursor',
    ddl: 'CREATE TABLE cursor_migrate (user_id TEXT PRIMARY KEY, library_id TEXT, unit_id TEXT, updated_at INTEGER)',
    columns: ['library_id', 'unit_id', 'updated_at']
  }
];

const LEGACY_USER_COLUMNS: string[] = ['id', 'name', 'color', 'created_at', 'words_per_session',
  'max_sessions_per_day', 'pause_new_ratio', 'recall_seconds', 'tts_rate', 'tts_person'];

function parseIntSafe(value: string | undefined, fallback: number): number {
  if (value === undefined) {
    return fallback;
  }
  const n = Number(value);
  return Number.isFinite(n) ? n : fallback;
}

function text(v: string | undefined): string {
  return v === undefined ? '' : v;
}

const SEP: string = '\u0001';

function num(v: number | undefined): string {
  return v === undefined ? '' : `${v}`;
}

function userSignature(c: UserProfile): string {
  return [c.id, c.name, c.color, `${c.createdAt}`, num(c.wordsPerSession), num(c.maxSessionsPerDay),
    num(c.pauseNewRatio), num(c.recallSeconds), num(c.ttsRate), num(c.ttsPerson)].join(SEP);
}

function reviewSignature(r: ReviewState): string {
  return [r.userId, r.kind, r.key, `${r.ease}`, `${r.intervalDays}`, `${r.reps}`, `${r.dueAt}`,
    `${r.lastGrade}`, `${r.goodStreak}`, r.mastered ? '1' : '0', `${r.lastAt}`, `${r.lapses}`,
    num(r.weakScore)].join(SEP);
}

function daySignature(d: DayState): string {
  return [d.key, d.userId, d.date, `${d.sessions}`, `${d.rounds}`, `${d.newIntroduced}`,
    `${d.lastUnmasteredRatio}`].join(SEP);
}

function cursorSignature(c: Cursor): string {
  return [c.userId, c.libraryId, c.unitId, `${c.updatedAt}`].join(SEP);
}

function messageSignature(m: AppMessage): string {
  return [m.id, m.kind, m.title, m.body, `${m.createdAt}`, m.read ? '1' : '0'].join(SEP);
}

// SQLite 存储层：分表保存基础数据与评分数据，flush 时只提交发生变化的行
export class AppDatabase {
  private store: relationalStore.RdbStore | null = null;
  private loadError: boolean = false;
  private snapDict: Map<string, string> = new Map();
  private snapDictEdit: Map<string, string> = new Map();
  private snapLibrary: Map<string, string> = new Map();
  private snapUser: Map<string, string> = new Map();
  private snapPinned: Map<string, string> = new Map();
  private snapReview: Map<string, string> = new Map();
  private snapDay: Map<string, string> = new Map();
  private snapRound: Map<string, string> = new Map();
  private snapCursor: Map<string, string> = new Map();
  private snapMessage: Map<string, string> = new Map();
  private snapMeta: Map<string, string> = new Map();
  private snapCleanup: Set<string> = new Set();
  private snapMilestone: Set<string> = new Set();

  ready(): boolean {
    return this.store !== null;
  }

  async open(context: common.Context): Promise<boolean> {
    try {
      const config: relationalStore.StoreConfig = {
        name: DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      const store = await relationalStore.getRdbStore(context, config);
      for (const sql of SCHEMA) {
        await store.executeSql(sql);
      }
      this.store = store;
      // 新表已由 SCHEMA 建好，再把旧版 child/child_id 结构迁移过来
      await this.migrateLegacySchema(store);
      // 索引只是性能优化：创建失败不应让整库降级到 JSON 兜底
      for (const sql of INDEXES) {
        try {
          await store.executeSql(sql);
        } catch (error) {
        }
      }
      return true;
    } catch (error) {
      this.store = null;
      reportError('db', 'open', `${error}`);
      return false;
    }
  }

  close(): void {
    this.store = null;
  }

  // 旧库升级：把 child 表与 child_id 列迁移为 user/user_id，避免读取报错导致整库降级
  private async migrateLegacySchema(store: relationalStore.RdbStore): Promise<void> {
    await this.migrateLegacyUserTable(store);
    for (const spec of LEGACY_COLUMN_TABLES) {
      await this.migrateLegacyColumn(store, spec);
    }
    await this.migrateLegacyMetaKey(store);
  }

  private async migrateLegacyUserTable(store: relationalStore.RdbStore): Promise<void> {
    const legacy = await this.columnsOf(store, 'child');
    if (legacy.size === 0) {
      return;
    }
    // user 表可能已被新版本建好（空表），按两边共有的列拷贝，不覆盖已有行
    const names: string[] = LEGACY_USER_COLUMNS.filter((name: string) => legacy.has(name));
    store.beginTransaction();
    try {
      if (names.length > 0) {
        const list = names.join(', ');
        await store.executeSql(`INSERT OR IGNORE INTO user (${list}) SELECT ${list} FROM child`);
      }
      await store.executeSql('DROP TABLE child');
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('legacy user table migration failed');
    }
  }

  private async migrateLegacyColumn(store: relationalStore.RdbStore, spec: LegacyColumnTable): Promise<void> {
    const columns = await this.columnsOf(store, spec.name);
    if (!columns.has('child_id') || columns.has('user_id')) {
      return;
    }
    const target = ['user_id'].concat(spec.columns).join(', ');
    const source = ['child_id'].concat(spec.columns).join(', ');
    const temp = `${spec.name}_migrate`;
    store.beginTransaction();
    try {
      await store.executeSql(spec.ddl);
      await store.executeSql(`INSERT INTO ${temp} (${target}) SELECT ${source} FROM ${spec.name}`);
      await store.executeSql(`DROP TABLE ${spec.name}`);
      await store.executeSql(`ALTER TABLE ${temp} RENAME TO ${spec.name}`);
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('legacy column migration failed');
    }
  }

  // 当前用户 id 的 meta 键也从 active_child_id 改名为 active_user_id
  private async migrateLegacyMetaKey(store: relationalStore.RdbStore): Promise<void> {
    if ((await this.columnsOf(store, 'app_meta')).size === 0) {
      return;
    }
    await store.executeSql(
      `INSERT OR IGNORE INTO app_meta (key, value) SELECT 'active_user_id', value FROM app_meta ` +
        `WHERE key = 'active_child_id'`);
    await store.executeSql(`DELETE FROM app_meta WHERE key = 'active_child_id'`);
  }

  // 读取表结构；表尚未创建时查询会抛错，按空结构处理
  private async columnsOf(store: relationalStore.RdbStore, table: string): Promise<Set<string>> {
    const columns: Set<string> = new Set<string>();
    try {
      const rs = await store.querySql(`SELECT * FROM ${table} LIMIT 1`);
      try {
        for (const name of rs.columnNames) {
          columns.add(name);
        }
      } finally {
        rs.close();
      }
    } catch (error) {
      // 表不存在：无需迁移
    }
    return columns;
  }

  // 区分「空库」与「读取失败」：读取失败时调用方不能拿空状态覆盖数据库
  hadLoadError(): boolean {
    return this.loadError;
  }

  // 空库（从未初始化）返回 null，由调用方决定迁移旧 JSON 还是新建
  async loadState(): Promise<AppState | null> {
    this.loadError = false;
    try {
      return await this.loadStateInner();
    } catch (error) {
      this.loadError = true;
      reportError('db', 'load', `${error}`);
      return null;
    }
  }

  private async loadStateInner(): Promise<AppState | null> {
    const store = this.store;
    if (store === null) {
      return null;
    }
    const meta = await this.readMeta();
    if (meta.get('initialized') !== '1') {
      return null;
    }
    const state: AppState = {
      version: parseIntSafe(meta.get('version'), 2),
      users: await this.loadUsers(),
      dictionary: await this.loadDictionary('dict_entry'),
      dictionaryEdits: await this.loadDictionary('dict_edit'),
      cleanupDone: await this.loadCleanup(),
      libraries: await this.loadLibraries(),
      reviews: await this.loadReviews(),
      days: await this.loadDays(),
      roundLogs: await this.loadRounds(),
      cursors: await this.loadCursors(),
      settings: this.parseSettings(meta.get('settings')),
      activeUserId: text(meta.get('active_user_id')),
      parentPin: text(meta.get('parent_pin')).length > 0 ? text(meta.get('parent_pin')) : '1234',
      lastBackupAt: parseIntSafe(meta.get('last_backup_at'), 0),
      dirtySinceBackup: meta.get('dirty_since_backup') === '1',
      lastSavedAt: parseIntSafe(meta.get('last_saved_at'), 0),
      dictionaryFingerprint: text(meta.get('dict_fingerprint')),
      milestones: await this.loadMilestones(),
      messages: await this.loadMessages(),
      sessionSnapshot: text(meta.get('session_snapshot')),
      quizSnapshot: text(meta.get('quiz_snapshot')),
      practiceSnapshot: text(meta.get('practice_snapshot'))
    };
    this.rebuildSnapshots(state);
    return state;
  }

  // 全量重建：迁移旧存档、恢复备份、清空数据时使用
  async importAll(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    store.beginTransaction();
    try {
      for (const table of TABLES) {
        await store.executeSql(`DELETE FROM ${table}`);
      }
      await this.insertUsers(state.users);
      await this.insertDictionary('dict_entry', state.dictionary);
      await this.insertDictionary('dict_edit', state.dictionaryEdits);
      await this.insertLibraries(state.libraries);
      await this.insertReviews(state.reviews);
      await this.insertDays(state.days);
      await this.insertRounds(state.roundLogs);
      await this.insertCursors(state.cursors);
      await this.insertCleanup(state.cleanupDone);
      await this.insertMilestones(state.milestones);
      await this.insertMessages(state.messages);
      const meta: Map<string, string> = this.metaOf(state);
      meta.set('initialized', '1');
      for (const entry of meta) {
        await this.putMeta(entry[0], entry[1]);
      }
      store.commit();
    } catch (error) {
      store.rollBack();
      // 事务已回滚，清空快照让下次同步按全量重写，避免漏写
      this.invalidateSnapshots();
      reportError('db', 'import', `${error}`);
      throw new Error('database transaction failed');
    }
    this.rebuildSnapshots(state);
  }

  // 按脏域比对内存快照，只写变化的行；一次 flush 放在同一事务里
  async sync(state: AppState, dirty: DirtyFlags): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    store.beginTransaction();
    try {
      if (dirty.users) {
        await this.syncUsers(state);
      }
      if (dirty.dictionary) {
        await this.syncDictionary('dict_entry', state.dictionary, true);
      }
      if (dirty.dictionaryEdits) {
        await this.syncDictionary('dict_edit', state.dictionaryEdits, false);
      }
      if (dirty.libraries) {
        await this.syncLibraries(state);
      }
      if (dirty.reviews) {
        await this.syncReviews(state);
      }
      if (dirty.days) {
        await this.syncDays(state);
      }
      if (dirty.rounds) {
        await this.syncRounds(state);
      }
      if (dirty.cursors) {
        await this.syncCursors(state);
      }
      if (dirty.cleanup) {
        await this.syncCleanup(state);
      }
      if (dirty.milestones) {
        await this.syncMilestones(state);
      }
      if (dirty.messages) {
        await this.syncMessages(state);
      }
      if (dirty.meta) {
        await this.syncMeta(state);
      }
      store.commit();
    } catch (error) {
      store.rollBack();
      // 事务已回滚，清空快照让下次同步按全量重写，避免漏写
      this.invalidateSnapshots();
      reportError('db', 'sync', `${error}`);
      throw new Error('database transaction failed');
    }
  }

  private invalidateSnapshots(): void {
    this.snapDict.clear();
    this.snapDictEdit.clear();
    this.snapLibrary.clear();
    this.snapUser.clear();
    this.snapPinned.clear();
    this.snapReview.clear();
    this.snapDay.clear();
    this.snapRound.clear();
    this.snapCursor.clear();
    this.snapMessage.clear();
    this.snapMeta.clear();
    this.snapCleanup.clear();
    this.snapMilestone.clear();
  }

  private rebuildSnapshots(state: AppState): void {
    this.snapDict = this.snapshotDictionary(state.dictionary);
    this.snapDictEdit = this.snapshotDictionary(state.dictionaryEdits);
    this.snapLibrary = this.snapshotLibraries(state.libraries);
    this.snapUser = this.snapshotUsers(state.users);
    this.snapPinned = this.snapshotPinned(state.users);
    this.snapReview = this.snapshotReviews(state.reviews);
    this.snapDay = this.snapshotDays(state.days);
    this.snapRound = this.snapshotRounds(state.roundLogs);
    this.snapCursor = this.snapshotCursors(state.cursors);
    this.snapMessage = this.snapshotMessages(state.messages);
    this.snapMeta = this.metaOf(state);
    this.snapMeta.set('initialized', '1');
    this.snapCleanup = new Set<string>(state.cleanupDone);
    this.snapMilestone = new Set<string>(state.milestones);
  }

  // ---------- 快照构建 ----------

  private snapshotDictionary(list: DictEntry[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const entry of list) {
      map.set(normWord(entry.word), dictSignature(entry));
    }
    return map;
  }

  private snapshotLibraries(list: Library[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const lib of list) {
      map.set(lib.id, JSON.stringify(lib));
    }
    return map;
  }

  private snapshotUsers(list: UserProfile[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const user of list) {
      map.set(user.id, userSignature(user));
    }
    return map;
  }

  private snapshotPinned(list: UserProfile[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const user of list) {
      map.set(user.id, JSON.stringify(user.pinnedWords ? user.pinnedWords : []));
    }
    return map;
  }

  private snapshotReviews(list: ReviewState[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const review of list) {
      map.set(this.reviewKey(review), reviewSignature(review));
    }
    return map;
  }

  private snapshotDays(list: DayState[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const day of list) {
      map.set(day.key, daySignature(day));
    }
    return map;
  }

  private snapshotCursors(list: Cursor[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const cursor of list) {
      map.set(cursor.userId, cursorSignature(cursor));
    }
    return map;
  }

  private snapshotMessages(list: AppMessage[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const message of list) {
      map.set(message.id, messageSignature(message));
    }
    return map;
  }

  private reviewKey(review: ReviewState): string {
    return `${review.userId}|${review.kind}|${review.key}`;
  }

  private metaOf(state: AppState): Map<string, string> {
    const meta: Map<string, string> = new Map();
    meta.set('version', `${state.version}`);
    meta.set('active_user_id', state.activeUserId);
    meta.set('parent_pin', state.parentPin);
    meta.set('last_backup_at', `${state.lastBackupAt}`);
    meta.set('dirty_since_backup', state.dirtySinceBackup ? '1' : '0');
    meta.set('last_saved_at', `${state.lastSavedAt}`);
    meta.set('dict_fingerprint', state.dictionaryFingerprint);
    meta.set('settings', JSON.stringify(state.settings));
    // 未完成会话快照较小，直接放 meta；每次 flush 都会随 meta 比对写入
    meta.set('session_snapshot', state.sessionSnapshot);
    meta.set('quiz_snapshot', state.quizSnapshot);
    meta.set('practice_snapshot', state.practiceSnapshot);
    return meta;
  }

  // ---------- 增量同步 ----------

  private async syncDictionary(table: string, list: DictEntry[], isMain: boolean): Promise<void> {
    const previous: Map<string, string> = isMain ? this.snapDict : this.snapDictEdit;
    const next: Map<string, string> = new Map();
    const entries: Map<string, DictEntry> = new Map();
    for (const entry of list) {
      const key = normWord(entry.word);
      next.set(key, dictSignature(entry));
      entries.set(key, entry);
    }
    const diff: RowDiff = diffRows(previous, next);
    // 先收集差异再分批写入，避免逐行 await；batchInsert 默认 ON_CONFLICT_REPLACE
    const upserts: relationalStore.ValuesBucket[] = [];
    for (const key of diff.upsertKeys) {
      const entry = entries.get(key);
      if (entry !== undefined) {
        upserts.push(this.dictBucket(key, entry));
      }
    }
    const store = this.store;
    if (store !== null) {
      for (let i = 0; i < upserts.length; i += 500) {
        await store.batchInsert(table, upserts.slice(i, i + 500));
      }
    }
    for (const key of diff.deleteKeys) {
      await this.deleteWhere(table, 'word_key', key);
    }
    if (isMain) {
      this.snapDict = next;
    } else {
      this.snapDictEdit = next;
    }
  }

  private async syncLibraries(state: AppState): Promise<void> {
    const next: Map<string, string> = new Map();
    for (const lib of state.libraries) {
      const json = JSON.stringify(lib);
      next.set(lib.id, json);
      if (this.snapLibrary.get(lib.id) !== json) {
        await this.rewriteLibrary(lib);
      }
    }
    for (const id of this.snapLibrary.keys()) {
      if (!next.has(id)) {
        await this.removeLibrary(id);
      }
    }
    this.snapLibrary = next;
  }

  private async syncUsers(state: AppState): Promise<void> {
    const next: Map<string, string> = new Map();
    for (const user of state.users) {
      const json = userSignature(user);
      next.set(user.id, json);
      if (this.snapUser.get(user.id) !== json) {
        await this.putUser(user);
      }
    }
    for (const id of this.snapUser.keys()) {
      if (!next.has(id)) {
        await this.deleteUserRows(id);
      }
    }
    this.snapUser = next;

    const nextPinned: Map<string, string> = new Map();
    const store = this.store;
    if (store === null) {
      return;
    }
    for (const user of state.users) {
      const words: string[] = user.pinnedWords ? user.pinnedWords : [];
      const json = JSON.stringify(words);
      nextPinned.set(user.id, json);
      if (this.snapPinned.get(user.id) !== json) {
        await store.executeSql('DELETE FROM pinned WHERE user_id = ?', [user.id]);
        const buckets: relationalStore.ValuesBucket[] = [];
        for (let i = 0; i < words.length; i++) {
          buckets.push({ user_id: user.id, word: words[i], ord: i });
        }
        if (buckets.length > 0) {
          await store.batchInsert('pinned', buckets);
        }
      }
    }
    for (const id of this.snapPinned.keys()) {
      if (!nextPinned.has(id)) {
        await store.executeSql('DELETE FROM pinned WHERE user_id = ?', [id]);
      }
    }
    this.snapPinned = nextPinned;
  }

  private async syncReviews(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = new Map();
    for (const review of state.reviews) {
      const key = this.reviewKey(review);
      const json = reviewSignature(review);
      next.set(key, json);
      if (this.snapReview.get(key) !== json) {
        await store.insert('review', this.reviewBucket(review),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const key of this.snapReview.keys()) {
      if (!next.has(key)) {
        const parts = key.split('|');
        const pred = new relationalStore.RdbPredicates('review');
        pred.equalTo('user_id', parts[0]);
        pred.and();
        pred.equalTo('kind', parts[1]);
        pred.and();
        pred.equalTo('item_key', parts.slice(2).join('|'));
        await store.delete(pred);
      }
    }
    this.snapReview = next;
  }

  private async syncDays(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = new Map();
    for (const day of state.days) {
      const json = daySignature(day);
      next.set(day.key, json);
      if (this.snapDay.get(day.key) !== json) {
        await store.insert('day', this.dayBucket(day),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const key of this.snapDay.keys()) {
      if (!next.has(key)) {
        const pred = new relationalStore.RdbPredicates('day');
        pred.equalTo('user_id', key.substring(0, key.indexOf('|')));
        pred.and();
        pred.equalTo('date', key.substring(key.indexOf('|') + 1));
        await store.delete(pred);
      }
    }
    this.snapDay = next;
  }

  private async syncCursors(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = new Map();
    for (const cursor of state.cursors) {
      const json = cursorSignature(cursor);
      next.set(cursor.userId, json);
      if (this.snapCursor.get(cursor.userId) !== json) {
        await store.insert('cursor', {
          user_id: cursor.userId,
          library_id: cursor.libraryId,
          unit_id: cursor.unitId,
          updated_at: cursor.updatedAt
        }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const id of this.snapCursor.keys()) {
      if (!next.has(id)) {
        await this.deleteWhere('cursor', 'user_id', id);
      }
    }
    this.snapCursor = next;
  }

  private async syncMessages(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = new Map();
    for (const message of state.messages) {
      const json = messageSignature(message);
      next.set(message.id, json);
      if (this.snapMessage.get(message.id) !== json) {
        await store.insert('message', {
          id: message.id,
          kind: message.kind,
          title: message.title,
          body: message.body,
          created_at: message.createdAt,
          read_flag: message.read ? 1 : 0
        }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const id of this.snapMessage.keys()) {
      if (!next.has(id)) {
        await this.deleteWhere('message', 'id', id);
      }
    }
    this.snapMessage = next;
  }

  private async syncCleanup(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Set<string> = new Set<string>(state.cleanupDone);
    for (const value of next) {
      if (!this.snapCleanup.has(value)) {
        await store.insert('cleanup_done', { word_key: value },
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const value of this.snapCleanup) {
      if (!next.has(value)) {
        await this.deleteWhere('cleanup_done', 'word_key', value);
      }
    }
    this.snapCleanup = next;
  }

  private async syncMilestones(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Set<string> = new Set<string>(state.milestones);
    for (const value of next) {
      if (!this.snapMilestone.has(value)) {
        await store.insert('milestone', { key: value },
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const value of this.snapMilestone) {
      if (!next.has(value)) {
        await this.deleteWhere('milestone', 'key', value);
      }
    }
    this.snapMilestone = next;
  }

  private async syncMeta(state: AppState): Promise<void> {
    const meta: Map<string, string> = this.metaOf(state);
    meta.set('initialized', '1');
    for (const entry of meta) {
      if (this.snapMeta.get(entry[0]) !== entry[1]) {
        await this.putMeta(entry[0], entry[1]);
      }
    }
    this.snapMeta = meta;
  }

  // ---------- 单表写入 ----------

  private dictBucket(key: string, entry: DictEntry): relationalStore.ValuesBucket {
    const row: DictRow = dictRowOf(entry);
    return {
      word_key: key,
      word: row.word,
      ipa: row.ipa,
      ipa_us: row.ipa_us,
      pos: row.pos,
      meaning: row.meaning,
      meaning_cn: row.meaning_cn,
      example: row.example,
      builtin: row.builtin,
      origin: row.origin
    };
  }

  private async putUser(user: UserProfile): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    await store.insert('user', {
      id: user.id,
      name: user.name,
      color: user.color,
      created_at: user.createdAt,
      words_per_session: user.wordsPerSession === undefined ? 0 : user.wordsPerSession,
      max_sessions_per_day: user.maxSessionsPerDay === undefined ? 0 : user.maxSessionsPerDay,
      pause_new_ratio: user.pauseNewRatio === undefined ? -1 : user.pauseNewRatio,
      recall_seconds: user.recallSeconds === undefined ? DEFAULT_RECALL_SECONDS : user.recallSeconds,
      tts_rate: user.ttsRate === undefined ? 0 : user.ttsRate,
      tts_person: user.ttsPerson === undefined ? 0 : user.ttsPerson
    }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  private async rewriteLibrary(lib: Library): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    await store.executeSql(
      'DELETE FROM unit_word WHERE unit_id IN (SELECT id FROM unit WHERE library_id = ?)', [lib.id]);
    await store.executeSql('DELETE FROM unit WHERE library_id = ?', [lib.id]);
    await store.insert('library', { id: lib.id, user_id: lib.userId, name: lib.name, ord: 0 },
      relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    const unitBuckets: relationalStore.ValuesBucket[] = [];
    const wordBuckets: relationalStore.ValuesBucket[] = [];
    for (let i = 0; i < lib.units.length; i++) {
      const unit = lib.units[i];
      unitBuckets.push({ id: unit.id, library_id: lib.id, title: unit.title, ord: i });
      for (let j = 0; j < unit.words.length; j++) {
        wordBuckets.push({ unit_id: unit.id, word: unit.words[j], ord: j });
      }
    }
    if (unitBuckets.length > 0) {
      await store.batchInsert('unit', unitBuckets);
    }
    if (wordBuckets.length > 0) {
      await store.batchInsert('unit_word', wordBuckets);
    }
  }

  private async removeLibrary(id: string): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    await store.executeSql(
      'DELETE FROM unit_word WHERE unit_id IN (SELECT id FROM unit WHERE library_id = ?)', [id]);
    await store.executeSql('DELETE FROM unit WHERE library_id = ?', [id]);
    await this.deleteWhere('library', 'id', id);
  }

  private async deleteUserRows(userId: string): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    // 显式级联清理该用户的词库与单元，不依赖 syncLibraries 的后续比对；
    // 调用方需同步从 state.libraries 移除该用户的词库，否则快照与库行会不一致
    await store.executeSql(
      'DELETE FROM unit_word WHERE unit_id IN (SELECT id FROM unit WHERE library_id IN ' +
        '(SELECT id FROM library WHERE user_id = ?))', [userId]);
    await store.executeSql(
      'DELETE FROM unit WHERE library_id IN (SELECT id FROM library WHERE user_id = ?)', [userId]);
    await this.deleteWhere('library', 'user_id', userId);
    await this.deleteWhere('user', 'id', userId);
    await this.deleteWhere('pinned', 'user_id', userId);
    await this.deleteWhere('review', 'user_id', userId);
    await this.deleteWhere('day', 'user_id', userId);
    await this.deleteWhere('round_log', 'user_id', userId);
    await this.deleteWhere('cursor', 'user_id', userId);
  }

  private async putMeta(key: string, value: string): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    await store.insert('app_meta', { key: key, value: value },
      relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  private async deleteWhere(table: string, column: string, value: string): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const pred = new relationalStore.RdbPredicates(table);
    pred.equalTo(column, value);
    await store.delete(pred);
  }

  // ---------- 加载 ----------

  private async readMeta(): Promise<Map<string, string>> {
    const store = this.store;
    const map: Map<string, string> = new Map();
    if (store === null) {
      return map;
    }
    const rs = await store.querySql('SELECT key, value FROM app_meta');
    try {
      while (rs.goToNextRow()) {
        map.set(rs.getString(rs.getColumnIndex('key')), rs.getString(rs.getColumnIndex('value')));
      }
    } finally {
      rs.close();
    }
    return map;
  }

  private async loadDictionary(table: string): Promise<DictEntry[]> {
    const store = this.store;
    const list: DictEntry[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql(`SELECT * FROM ${table}`);
    try {
      const iWord = rs.getColumnIndex('word');
      const iIpa = rs.getColumnIndex('ipa');
      const iIpaUs = rs.getColumnIndex('ipa_us');
      const iPos = rs.getColumnIndex('pos');
      const iMeaning = rs.getColumnIndex('meaning');
      const iMeaningCn = rs.getColumnIndex('meaning_cn');
      const iExample = rs.getColumnIndex('example');
      const iBuiltin = rs.getColumnIndex('builtin');
      const iOrigin = rs.getColumnIndex('origin');
      while (rs.goToNextRow()) {
        const row: DictRow = {
          word_key: '',
          word: rs.getString(iWord),
          ipa: rs.getString(iIpa),
          ipa_us: rs.getString(iIpaUs),
          pos: rs.getString(iPos),
          meaning: rs.getString(iMeaning),
          meaning_cn: rs.getString(iMeaningCn),
          example: rs.getString(iExample),
          builtin: rs.getLong(iBuiltin),
          origin: rs.isColumnNull(iOrigin) ? '' : rs.getString(iOrigin)
        };
        list.push(dictEntryOf(row));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadUsers(): Promise<UserProfile[]> {
    const store = this.store;
    const list: UserProfile[] = [];
    if (store === null) {
      return list;
    }
    const pinned = await this.loadPinned();
    const rs = await store.querySql('SELECT * FROM user ORDER BY created_at');
    try {
      const iId = rs.getColumnIndex('id');
      const iName = rs.getColumnIndex('name');
      const iColor = rs.getColumnIndex('color');
      const iCreated = rs.getColumnIndex('created_at');
      const iWords = rs.getColumnIndex('words_per_session');
      const iMax = rs.getColumnIndex('max_sessions_per_day');
      const iPause = rs.getColumnIndex('pause_new_ratio');
      const iRecall = rs.getColumnIndex('recall_seconds');
      const iRate = rs.getColumnIndex('tts_rate');
      const iPerson = rs.getColumnIndex('tts_person');
      while (rs.goToNextRow()) {
        const user: UserProfile = {
          id: rs.getString(iId),
          name: rs.getString(iName),
          color: rs.getString(iColor),
          createdAt: rs.getLong(iCreated)
        };
        const words = rs.getLong(iWords);
        if (words > 0) {
          user.wordsPerSession = words;
        }
        const max = rs.getLong(iMax);
        if (max > 0) {
          user.maxSessionsPerDay = max;
        }
        if (!rs.isColumnNull(iPause)) {
          const pause = rs.getDouble(iPause);
          if (pause >= 0) {
            user.pauseNewRatio = pause;
          }
        }
        const recall = rs.getLong(iRecall);
        if (recall >= 0) {
          user.recallSeconds = recall;
        }
        if (!rs.isColumnNull(iRate)) {
          const rate = rs.getDouble(iRate);
          if (rate > 0) {
            user.ttsRate = rate;
          }
        }
        const person = rs.getLong(iPerson);
        if (person > 0) {
          user.ttsPerson = person;
        }
        const words2 = pinned.get(user.id);
        if (words2 !== undefined && words2.length > 0) {
          user.pinnedWords = words2;
        }
        list.push(user);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadPinned(): Promise<Map<string, string[]>> {
    const store = this.store;
    const map: Map<string, string[]> = new Map();
    if (store === null) {
      return map;
    }
    const rs = await store.querySql('SELECT user_id, word FROM pinned ORDER BY user_id, ord');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iWord = rs.getColumnIndex('word');
      while (rs.goToNextRow()) {
        const userId = rs.getString(iUser);
        const words = map.get(userId);
        if (words === undefined) {
          map.set(userId, [rs.getString(iWord)]);
        } else {
          words.push(rs.getString(iWord));
        }
      }
    } finally {
      rs.close();
    }
    return map;
  }

  private async loadLibraries(): Promise<Library[]> {
    const store = this.store;
    const list: Library[] = [];
    if (store === null) {
      return list;
    }
    const units = await this.loadUnits();
    const rs = await store.querySql('SELECT * FROM library ORDER BY ord, name');
    try {
      const iId = rs.getColumnIndex('id');
      const iUser = rs.getColumnIndex('user_id');
      const iName = rs.getColumnIndex('name');
      while (rs.goToNextRow()) {
        const id = rs.getString(iId);
        const libUnits = units.get(id);
        list.push({
          id: id,
          userId: rs.getString(iUser),
          name: rs.getString(iName),
          units: libUnits === undefined ? [] : libUnits
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadUnits(): Promise<Map<string, Unit[]>> {
    const store = this.store;
    const map: Map<string, Unit[]> = new Map();
    if (store === null) {
      return map;
    }
    const words = await this.loadUnitWords();
    const rs = await store.querySql('SELECT * FROM unit ORDER BY library_id, ord');
    try {
      const iId = rs.getColumnIndex('id');
      const iLib = rs.getColumnIndex('library_id');
      const iTitle = rs.getColumnIndex('title');
      while (rs.goToNextRow()) {
        const id = rs.getString(iId);
        const unitWords = words.get(id);
        const unit: Unit = {
          id: id,
          title: rs.getString(iTitle),
          words: unitWords === undefined ? [] : unitWords
        };
        const libraryId = rs.getString(iLib);
        const list = map.get(libraryId);
        if (list === undefined) {
          map.set(libraryId, [unit]);
        } else {
          list.push(unit);
        }
      }
    } finally {
      rs.close();
    }
    return map;
  }

  private async loadUnitWords(): Promise<Map<string, string[]>> {
    const store = this.store;
    const map: Map<string, string[]> = new Map();
    if (store === null) {
      return map;
    }
    const rs = await store.querySql('SELECT unit_id, word FROM unit_word ORDER BY unit_id, ord');
    try {
      const iUnit = rs.getColumnIndex('unit_id');
      const iWord = rs.getColumnIndex('word');
      while (rs.goToNextRow()) {
        const unitId = rs.getString(iUnit);
        const words = map.get(unitId);
        if (words === undefined) {
          map.set(unitId, [rs.getString(iWord)]);
        } else {
          words.push(rs.getString(iWord));
        }
      }
    } finally {
      rs.close();
    }
    return map;
  }

  private async loadReviews(): Promise<ReviewState[]> {
    const store = this.store;
    const list: ReviewState[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM review');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iKind = rs.getColumnIndex('kind');
      const iKey = rs.getColumnIndex('item_key');
      const iEase = rs.getColumnIndex('ease');
      const iInterval = rs.getColumnIndex('interval_days');
      const iReps = rs.getColumnIndex('reps');
      const iDue = rs.getColumnIndex('due_at');
      const iGrade = rs.getColumnIndex('last_grade');
      const iStreak = rs.getColumnIndex('good_streak');
      const iMastered = rs.getColumnIndex('mastered');
      const iLastAt = rs.getColumnIndex('last_at');
      const iLapses = rs.getColumnIndex('lapses');
      const iWeak = rs.getColumnIndex('weak_score');
      while (rs.goToNextRow()) {
        const review: ReviewState = {
          userId: rs.getString(iUser),
          kind: rs.getString(iKind) === 'phoneme' ? ItemKind.PHONEME : ItemKind.WORD,
          key: rs.getString(iKey),
          ease: rs.getDouble(iEase),
          intervalDays: rs.getLong(iInterval),
          reps: rs.getLong(iReps),
          dueAt: rs.getLong(iDue),
          lastGrade: rs.getLong(iGrade),
          goodStreak: rs.getLong(iStreak),
          mastered: rs.getLong(iMastered) === 1,
          lastAt: rs.getLong(iLastAt),
          lapses: rs.getLong(iLapses)
        };
        if (!rs.isColumnNull(iWeak)) {
          review.weakScore = rs.getDouble(iWeak);
        }
        list.push(review);
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadDays(): Promise<DayState[]> {
    const store = this.store;
    const list: DayState[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM day');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iDate = rs.getColumnIndex('date');
      const iSessions = rs.getColumnIndex('sessions');
      const iRounds = rs.getColumnIndex('rounds');
      const iNew = rs.getColumnIndex('new_introduced');
      const iRatio = rs.getColumnIndex('last_unmastered_ratio');
      while (rs.goToNextRow()) {
        const userId = rs.getString(iUser);
        const date = rs.getString(iDate);
        list.push({
          key: `${userId}|${date}`,
          userId: userId,
          date: date,
          sessions: rs.getLong(iSessions),
          rounds: rs.getLong(iRounds),
          newIntroduced: rs.getLong(iNew),
          lastUnmasteredRatio: rs.getDouble(iRatio)
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadCursors(): Promise<Cursor[]> {
    const store = this.store;
    const list: Cursor[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM cursor');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iLib = rs.getColumnIndex('library_id');
      const iUnit = rs.getColumnIndex('unit_id');
      const iUpdated = rs.getColumnIndex('updated_at');
      while (rs.goToNextRow()) {
        list.push({
          userId: rs.getString(iUser),
          libraryId: rs.getString(iLib),
          unitId: rs.getString(iUnit),
          updatedAt: rs.getLong(iUpdated)
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadCleanup(): Promise<string[]> {
    const store = this.store;
    const list: string[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT word_key FROM cleanup_done');
    try {
      const index = rs.getColumnIndex('word_key');
      while (rs.goToNextRow()) {
        list.push(rs.getString(index));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadMilestones(): Promise<string[]> {
    const store = this.store;
    const list: string[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT key FROM milestone');
    try {
      const index = rs.getColumnIndex('key');
      while (rs.goToNextRow()) {
        list.push(rs.getString(index));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadMessages(): Promise<AppMessage[]> {
    const store = this.store;
    const list: AppMessage[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM message ORDER BY created_at');
    try {
      const iId = rs.getColumnIndex('id');
      const iKind = rs.getColumnIndex('kind');
      const iTitle = rs.getColumnIndex('title');
      const iBody = rs.getColumnIndex('body');
      const iCreated = rs.getColumnIndex('created_at');
      const iRead = rs.getColumnIndex('read_flag');
      while (rs.goToNextRow()) {
        list.push({
          id: rs.getString(iId),
          kind: rs.getString(iKind),
          title: rs.getString(iTitle),
          body: rs.getString(iBody),
          createdAt: rs.getLong(iCreated),
          read: rs.getLong(iRead) === 1
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private parseSettings(raw: string | undefined): Settings {
    const fallback: Settings = defaultSettings();
    if (raw === undefined || raw.length === 0) {
      return fallback;
    }
    try {
      return JSON.parse(raw) as Settings;
    } catch (error) {
      return fallback;
    }
  }

  // ---------- 轮次记录 ----------

  private roundSignature(round: RoundLog): string {
    return [round.userId, `${round.startedAt}`, JSON.stringify(round.items)].join('|');
  }

  private snapshotRounds(rounds: RoundLog[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const round of rounds) {
      map.set(round.id, this.roundSignature(round));
    }
    return map;
  }

  private async syncRounds(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = this.snapshotRounds(state.roundLogs);
    for (const round of state.roundLogs) {
      if (this.snapRound.get(round.id) !== next.get(round.id)) {
        await store.insert('round_log', {
          id: round.id,
          user_id: round.userId,
          started_at: round.startedAt,
          items: JSON.stringify(round.items)
        }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    const stale: string[] = [];
    this.snapRound.forEach((signature: string, id: string) => {
      if (!next.has(id)) {
        stale.push(id);
      }
    });
    for (const id of stale) {
      await this.deleteWhere('round_log', 'id', id);
    }
    this.snapRound = next;
  }

  private async loadRounds(): Promise<RoundLog[]> {
    const store = this.store;
    const list: RoundLog[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT id, user_id, started_at, items FROM round_log ORDER BY started_at DESC');
    try {
      const iId = rs.getColumnIndex('id');
      const iUser = rs.getColumnIndex('user_id');
      const iStart = rs.getColumnIndex('started_at');
      const iItems = rs.getColumnIndex('items');
      while (rs.goToNextRow()) {
        list.push({
          id: rs.getString(iId),
          userId: rs.getString(iUser),
          startedAt: rs.getLong(iStart),
          items: this.parseItems(rs.getString(iItems))
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private parseItems(raw: string): CardTarget[] {
    try {
      return JSON.parse(raw) as CardTarget[];
    } catch (error) {
      return [];
    }
  }

  private async insertRounds(rounds: RoundLog[]): Promise<void> {
    const store = this.store;
    if (store === null || rounds.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const round of rounds) {
      buckets.push({
        id: round.id,
        user_id: round.userId,
        started_at: round.startedAt,
        items: JSON.stringify(round.items)
      });
    }
    await store.batchInsert('round_log', buckets);
  }

  // ---------- 全量插入 ----------

  private async insertUsers(users: UserProfile[]): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const userBuckets: relationalStore.ValuesBucket[] = [];
    const pinnedBuckets: relationalStore.ValuesBucket[] = [];
    for (const user of users) {
      userBuckets.push({
        id: user.id,
        name: user.name,
        color: user.color,
        created_at: user.createdAt,
        words_per_session: user.wordsPerSession === undefined ? 0 : user.wordsPerSession,
        max_sessions_per_day: user.maxSessionsPerDay === undefined ? 0 : user.maxSessionsPerDay,
        pause_new_ratio: user.pauseNewRatio === undefined ? -1 : user.pauseNewRatio,
        recall_seconds: user.recallSeconds === undefined ? DEFAULT_RECALL_SECONDS : user.recallSeconds,
        tts_rate: user.ttsRate === undefined ? 0 : user.ttsRate,
        tts_person: user.ttsPerson === undefined ? 0 : user.ttsPerson
      });
      const words: string[] = user.pinnedWords ? user.pinnedWords : [];
      for (let i = 0; i < words.length; i++) {
        pinnedBuckets.push({ user_id: user.id, word: words[i], ord: i });
      }
    }
    if (userBuckets.length > 0) {
      await store.batchInsert('user', userBuckets);
    }
    if (pinnedBuckets.length > 0) {
      await store.batchInsert('pinned', pinnedBuckets);
    }
  }

  private async insertDictionary(table: string, list: DictEntry[]): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const entry of list) {
      buckets.push({
        word_key: normWord(entry.word),
        word: entry.word,
        ipa: entry.ipa,
        ipa_us: entry.ipaUs,
        pos: entry.pos,
        meaning: entry.meaning,
        meaning_cn: entry.meaningCn,
        example: entry.example,
        builtin: entry.builtin ? 1 : 0,
        origin: entry.origin === undefined ? '' : entry.origin
      });
    }
    for (let i = 0; i < buckets.length; i += 500) {
      await store.batchInsert(table, buckets.slice(i, i + 500));
    }
  }

  private async insertLibraries(libraries: Library[]): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const libBuckets: relationalStore.ValuesBucket[] = [];
    const unitBuckets: relationalStore.ValuesBucket[] = [];
    const wordBuckets: relationalStore.ValuesBucket[] = [];
    for (const lib of libraries) {
      libBuckets.push({ id: lib.id, user_id: lib.userId, name: lib.name, ord: 0 });
      for (let i = 0; i < lib.units.length; i++) {
        const unit = lib.units[i];
        unitBuckets.push({ id: unit.id, library_id: lib.id, title: unit.title, ord: i });
        for (let j = 0; j < unit.words.length; j++) {
          wordBuckets.push({ unit_id: unit.id, word: unit.words[j], ord: j });
        }
      }
    }
    if (libBuckets.length > 0) {
      await store.batchInsert('library', libBuckets);
    }
    if (unitBuckets.length > 0) {
      await store.batchInsert('unit', unitBuckets);
    }
    for (let i = 0; i < wordBuckets.length; i += 500) {
      await store.batchInsert('unit_word', wordBuckets.slice(i, i + 500));
    }
  }

  private async insertReviews(reviews: ReviewState[]): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    for (let i = 0; i < reviews.length; i += 500) {
      const buckets: relationalStore.ValuesBucket[] = [];
      for (const review of reviews.slice(i, i + 500)) {
        buckets.push(this.reviewBucket(review));
      }
      await store.batchInsert('review', buckets);
    }
  }

  private async insertDays(days: DayState[]): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const day of days) {
      buckets.push(this.dayBucket(day));
    }
    if (buckets.length > 0) {
      await store.batchInsert('day', buckets);
    }
  }

  private async insertCursors(cursors: Cursor[]): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const cursor of cursors) {
      buckets.push({
        user_id: cursor.userId,
        library_id: cursor.libraryId,
        unit_id: cursor.unitId,
        updated_at: cursor.updatedAt
      });
    }
    if (buckets.length > 0) {
      await store.batchInsert('cursor', buckets);
    }
  }

  private async insertCleanup(values: string[]): Promise<void> {
    const store = this.store;
    if (store === null || values.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const value of values) {
      buckets.push({ word_key: value });
    }
    await store.batchInsert('cleanup_done', buckets);
  }

  private async insertMilestones(values: string[]): Promise<void> {
    const store = this.store;
    if (store === null || values.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const value of values) {
      buckets.push({ key: value });
    }
    await store.batchInsert('milestone', buckets);
  }

  private async insertMessages(messages: AppMessage[]): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const message of messages) {
      buckets.push({
        id: message.id,
        kind: message.kind,
        title: message.title,
        body: message.body,
        created_at: message.createdAt,
        read_flag: message.read ? 1 : 0
      });
    }
    if (buckets.length > 0) {
      await store.batchInsert('message', buckets);
    }
  }

  private reviewBucket(review: ReviewState): relationalStore.ValuesBucket {
    return {
      user_id: review.userId,
      kind: review.kind === ItemKind.PHONEME ? 'phoneme' : 'word',
      item_key: review.key,
      ease: review.ease,
      interval_days: review.intervalDays,
      reps: review.reps,
      due_at: review.dueAt,
      last_grade: review.lastGrade,
      good_streak: review.goodStreak,
      mastered: review.mastered ? 1 : 0,
      last_at: review.lastAt,
      lapses: review.lapses,
      weak_score: review.weakScore === undefined ? 0 : review.weakScore
    };
  }

  private dayBucket(day: DayState): relationalStore.ValuesBucket {
    return {
      user_id: day.userId,
      date: day.date,
      sessions: day.sessions,
      rounds: day.rounds,
      new_introduced: day.newIntroduced,
      last_unmastered_ratio: day.lastUnmasteredRatio
    };
  }
}
