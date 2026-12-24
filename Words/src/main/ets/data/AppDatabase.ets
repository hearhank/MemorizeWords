import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import {
  AppMessage, AppState, UserProfile, CardTarget, ConsolidationChain, Cursor, DayScore, DayState, DictEntry,
  GraduatedWord, ItemKind, ItemState, Library, PhonemeState, PhonicsScore, RoundLog, Settings, TypeScore, Unit
} from '../model/Models';
import { DEFAULT_PARENT_PIN, defaultSettings, normWord } from '../model/Models';
import { DirtyFlags } from './DirtyFlags';
import { DictRow, dictEntryOf, dictRowOf, dictSignature } from './DictRow';
import { diffRows, RowDiff } from './RowDiff';
import { DAY_COLUMNS, DAY_SCORE_COLUMNS, GRADUATED_WORD_COLUMNS, ITEM_STATE_COLUMNS, PHONEME_STATE_COLUMNS,
  TYPE_SCORE_COLUMNS, USER_COLUMNS, dayRow, dayScoreRow, graduatedWordRow, itemStateRow, libraryRow,
  phonemeStateRow, pinnedRow, rowCells, typeScoreRow, unitRow, unitWordRow, userRow, CLEANUP_DONE_COLUMNS,
  CURSOR_COLUMNS, MESSAGE_COLUMNS, MILESTONE_COLUMNS, ROUND_LOG_COLUMNS, cleanupDoneRow, cursorRow,
  messageRow, milestoneRow, roundLogRow } from './RowShape';
import { DAY_DDL, DAY_SCORE_DDL, GRADUATED_WORD_DDL, ITEM_STATE_DDL, LIBRARY_DDL, MESSAGE_EXTRA_COLUMNS,
  PHONEME_STATE_DDL, PINNED_DDL, TYPE_SCORE_DDL, UNIT_DDL, UNIT_WORD_DDL, USER_DDL, CLEANUP_DONE_DDL, CURSOR_DDL,
  MESSAGE_DDL, MILESTONE_DDL, ROUND_LOG_DDL, DICT_EDIT_DDL, USER_WORD_DDL } from './TableDdl';
import { persistedEntries } from '../logic/DictionaryMerge';
import { parseSpecQueue } from '../logic/SpecQueue';
import { QUIZ_POINTS_MAX, QUIZ_POINTS_MIN, ALL_QUIZ_TYPES } from '../logic/Score';
import { reportError } from '../common/ErrorReporter';

const DB_NAME: string = 'memorize.db';
// 用户自建词表：内置词条由随包 JSON 派生，不再写入库
const USER_WORD_TABLE: string = 'user_word';
// 改名前的旧表：升级时整体迁移为 USER_WORD_TABLE
const LEGACY_USER_WORD_TABLE: string = 'dict_entry';
// 结构版本：只作标记。补列与重建 day 都是幂等操作，每次打开都会跑，
// 不再靠这个数字决定是否迁移（历史上「加了列没提版本号」让老库永久缺列）
const DB_VERSION: number = 11;

// 用户设置新增列；-1 表示未设置，0 是合法值
const USER_EXTRA_COLUMNS: string[] = [
  'new_words_per_day INTEGER NOT NULL DEFAULT -1',
  'phoneme_enabled INTEGER NOT NULL DEFAULT -1',
  'phonemes_per_day INTEGER NOT NULL DEFAULT -1',
  // 学习卡默认状态：从全局设置搬到按用户存，-1 表示未设置（读取时回退设备级默认）
  'study_meaning_expanded INTEGER NOT NULL DEFAULT -1',
  'study_ipa_expanded INTEGER NOT NULL DEFAULT -1',
  'auto_speak_on_card INTEGER NOT NULL DEFAULT -1',
  'show_meaning_cn INTEGER NOT NULL DEFAULT -1',
  // 学习策略五项：从全局设置搬到按用户存，'' / -1 表示未设置（读取时回退设备级默认）
  `consolidation_mode TEXT NOT NULL DEFAULT ''`,
  'consolidation_size INTEGER NOT NULL DEFAULT -1',
  'pool_multiplier INTEGER NOT NULL DEFAULT -1',
  'nearing_progress INTEGER NOT NULL DEFAULT -1',
  'refill_spot_percent INTEGER NOT NULL DEFAULT -1',
  // 隐藏题型：从全局 app_meta 搬一份到按用户存，'' 表示未设置（读取时回退设备级默认）
  `disabled_quiz_types TEXT NOT NULL DEFAULT ''`
];

// 记录页重构新增列：与 RowShape 的列清单、TableDdl 的建表语句三方同源
const ITEM_STATE_EXTRA_COLUMNS: string[] = [
  'error_count INTEGER NOT NULL DEFAULT 0',
  'correct_streak INTEGER NOT NULL DEFAULT 0',
  'correct_count INTEGER NOT NULL DEFAULT 0',
  'wrong_streak INTEGER NOT NULL DEFAULT 0',
  'no_pass_streak INTEGER NOT NULL DEFAULT 0',
  'round_success INTEGER NOT NULL DEFAULT 0',
  'round_fail INTEGER NOT NULL DEFAULT 0',
  'last_decay_day TEXT NOT NULL DEFAULT \'\'',
  'day_practice_day TEXT NOT NULL DEFAULT \'\'',
  'day_practice_count INTEGER NOT NULL DEFAULT 0',
  'day_practice_mark INTEGER NOT NULL DEFAULT -1',
  'learn_start_day TEXT NOT NULL DEFAULT \'\'',
  'day_round_day TEXT NOT NULL DEFAULT \'\'',
  'day_round_count INTEGER NOT NULL DEFAULT 0',
  'day_rounds_won INTEGER NOT NULL DEFAULT 0',
  'day_rounds_lost INTEGER NOT NULL DEFAULT 0',
  'day_last_round_failed INTEGER NOT NULL DEFAULT 0',
  'graduation_score INTEGER NOT NULL DEFAULT 0',
  'is_new INTEGER NOT NULL DEFAULT 0'
];

// 题型最近一次答对日：组卡靠它判断「今天所有题型是否都答对」
const TYPE_SCORE_EXTRA_COLUMNS: string[] = [
  'last_pass_day TEXT NOT NULL DEFAULT \'\'',
  'practice_count INTEGER NOT NULL DEFAULT 0'
];

const PHONEME_STATE_EXTRA_COLUMNS: string[] = [
  'error_count INTEGER NOT NULL DEFAULT 0',
  'correct_streak INTEGER NOT NULL DEFAULT 0',
  'correct_count INTEGER NOT NULL DEFAULT 0',
  'wrong_streak INTEGER NOT NULL DEFAULT 0',
  'study_days INTEGER NOT NULL DEFAULT 0',
  'day_round_day TEXT NOT NULL DEFAULT \'\'',
  'day_round_count INTEGER NOT NULL DEFAULT 0',
  'day_practice_day TEXT NOT NULL DEFAULT \'\'',
  'day_practice_count INTEGER NOT NULL DEFAULT 0',
  'day_practice_mark INTEGER NOT NULL DEFAULT -1'
];

const GRADUATED_WORD_EXTRA_COLUMNS: string[] = [
  'error_count INTEGER NOT NULL DEFAULT 0',
  'correct_streak INTEGER NOT NULL DEFAULT 0',
  'correct_count INTEGER NOT NULL DEFAULT 0',
  'wrong_streak INTEGER NOT NULL DEFAULT 0',
  'day_practice_day TEXT NOT NULL DEFAULT \'\'',
  'day_practice_count INTEGER NOT NULL DEFAULT 0',
  'day_practice_mark INTEGER NOT NULL DEFAULT -1',
  'graduate_count INTEGER NOT NULL DEFAULT 0',
  'graduation_score INTEGER NOT NULL DEFAULT 100',
  'last_at INTEGER NOT NULL DEFAULT 0'
];

const DAY_EXTRA_COLUMNS: string[] = [
  'phonemes TEXT NOT NULL DEFAULT \'\'',
  'phonemes_shown TEXT NOT NULL DEFAULT \'\'',
  'phonemes_settled INTEGER NOT NULL DEFAULT 0',
  'pool_words TEXT NOT NULL DEFAULT \'[]\'',
  'pool_phonemes TEXT NOT NULL DEFAULT \'[]\'',
  'pool_ready INTEGER NOT NULL DEFAULT 0',
  'type_volumes TEXT NOT NULL DEFAULT \'\''
];

const TABLES: string[] = [
  'app_meta', 'user', 'pinned', 'user_word', 'dict_edit', 'library', 'unit', 'unit_word',
  'item_state', 'type_score', 'graduated_word', 'phoneme_state', 'day_score',
  'day', 'round_log', 'cursor', 'cleanup_done', 'milestone', 'message'
];

const SCHEMA: string[] = [
  `CREATE TABLE IF NOT EXISTS app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)`,
  USER_DDL,
  PINNED_DDL,
  USER_WORD_DDL,
  DICT_EDIT_DDL,
  LIBRARY_DDL,
  UNIT_DDL,
  UNIT_WORD_DDL,
  DAY_DDL,
  ITEM_STATE_DDL,
  TYPE_SCORE_DDL,
  GRADUATED_WORD_DDL,
  PHONEME_STATE_DDL,
  DAY_SCORE_DDL,
  ROUND_LOG_DDL,
  CURSOR_DDL,
  CLEANUP_DONE_DDL,
  MILESTONE_DDL,
  MESSAGE_DDL
];

// 查询与级联删除依赖的索引；IF NOT EXISTS 让旧库升级时直接补建，无需重建表
const INDEXES: string[] = [
  'CREATE INDEX IF NOT EXISTS idx_unit_library ON unit(library_id)',
  'CREATE INDEX IF NOT EXISTS idx_round_user ON round_log(user_id)',
  'CREATE INDEX IF NOT EXISTS idx_item_day ON item_state(user_id, created_day)',
  'CREATE INDEX IF NOT EXISTS idx_grad_due ON graduated_word(user_id, graduated, last_check_at)',
  'CREATE INDEX IF NOT EXISTS idx_grad_grad ON graduated_word(user_id, graduated, graduated_at)',
  'CREATE INDEX IF NOT EXISTS idx_score_settled ON day_score(user_id, settled, day)'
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

// meta 里存的小字符串数组；损坏时当空数组处理，不影响启动
function parseStringList(value: string | undefined): string[] {
  const list: string[] = [];
  if (value === undefined || value.length === 0) {
    return list;
  }
  try {
    const parsed = JSON.parse(value) as string[];
    if (Array.isArray(parsed)) {
      for (const item of parsed) {
        if (typeof item === 'string') {
          list.push(item);
        }
      }
    }
  } catch (error) {
  }
  return list;
}

function text(v: string | undefined): string {
  return v === undefined ? '' : v;
}

// 逗号分隔的题型列表
function csvList(value: string | undefined): string[] {
  const raw = text(value).trim();
  if (raw.length === 0) {
    return [];
  }
  const result: string[] = [];
  for (const part of raw.split(',')) {
    const item = part.trim();
    if (item.length > 0 && !result.includes(item)) {
      result.push(item);
    }
  }
  return result;
}

// 字符串数组的 JSON 表示；损坏时退回空数组
function jsonStringList(value: string | undefined): string[] {
  const raw = text(value);
  if (raw.length === 0) {
    return [];
  }
  try {
    const parsed = JSON.parse(raw) as string[];
    if (!Array.isArray(parsed)) {
      return [];
    }
    const result: string[] = [];
    for (const item of parsed) {
      if (typeof item === 'string' && item.length > 0) {
        result.push(item);
      }
    }
    return result;
  } catch (error) {
    return [];
  }
}

// 与 todayKey 相同的本地日期格式，供留存清理计算截止日
function dayTextOf(ms: number): string {
  const d = new Date(ms);
  const m = d.getMonth() + 1;
  const day = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const dd = day < 10 ? `0${day}` : `${day}`;
  return `${d.getFullYear()}-${mm}-${dd}`;
}

const SEP: string = '\u0001';

function userSignature(c: UserProfile): string {
  return rowCells(USER_COLUMNS, userRow(c)).join(SEP);
}

// 签名由 RowShape 派生：字段清单与写库 bucket 同源，漏列会立刻在单测里暴露
function daySignature(d: DayState): string {
  return rowCells(DAY_COLUMNS, dayRow(d)).join(SEP);
}

function itemStateSignature(s: ItemState): string {
  return rowCells(ITEM_STATE_COLUMNS, itemStateRow(s)).join(SEP);
}

function typeScoreSignature(s: TypeScore): string {
  return rowCells(TYPE_SCORE_COLUMNS, typeScoreRow(s)).join(SEP);
}

function graduatedSignature(g: GraduatedWord): string {
  return rowCells(GRADUATED_WORD_COLUMNS, graduatedWordRow(g)).join(SEP);
}

function phonemeSignature(p: PhonemeState): string {
  return rowCells(PHONEME_STATE_COLUMNS, phonemeStateRow(p)).join(SEP);
}

function dayScoreSignature(s: DayScore): string {
  return rowCells(DAY_SCORE_COLUMNS, dayScoreRow(s)).join(SEP);
}

function cursorSignature(c: Cursor): string {
  return rowCells(CURSOR_COLUMNS, cursorRow(c)).join(SEP);
}

function messageSignature(m: AppMessage): string {
  return rowCells(MESSAGE_COLUMNS, messageRow(m)).join(SEP);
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
  private snapItem: Map<string, string> = new Map();
  private snapTypeScore: Map<string, string> = new Map();
  private snapGraduated: Map<string, string> = new Map();
  private snapPhoneme: Map<string, string> = new Map();
  private snapDayScore: Map<string, string> = new Map();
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
      // 旧表名迁移必须先于 SCHEMA：否则缺省建表会让改名报冲突
      await this.migrateUserWordTable(store);
      for (const sql of SCHEMA) {
        await store.executeSql(sql);
      }
      this.store = store;
      // 旧版记忆曲线表已废弃，启动时直接删除（幂等）
      await store.executeSql('DROP TABLE IF EXISTS review');
      // 新表已由 SCHEMA 建好，再把旧版 child/child_id 结构迁移过来
      await this.migrateLegacySchema(store);
      // 结构版本迁移：补用户列、重建 day 表
      await this.migrateSchema(store);
      // 索引只是性能优化：创建失败不应让整库降级到 JSON 兜底
      for (const sql of INDEXES) {
        try {
          await store.executeSql(sql);
        } catch (error) {
        }
      }
      // 已结算作答只保留 180 天，超期数据在启动时清理
      try {
        await this.cleanupDayScores();
      } catch (error) {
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

  // dict_entry 现在只存用户自建词，改名为 user_word；两表并存只在开发机出现，按列拷贝后删旧表
  private async migrateUserWordTable(store: relationalStore.RdbStore): Promise<void> {
    const legacy = await this.columnsOf(store, LEGACY_USER_WORD_TABLE);
    if (legacy.size === 0) {
      return;
    }
    const current = await this.columnsOf(store, USER_WORD_TABLE);
    if (current.size === 0) {
      await store.executeSql(`ALTER TABLE ${LEGACY_USER_WORD_TABLE} RENAME TO ${USER_WORD_TABLE}`);
      return;
    }
    await store.executeSql(
      `INSERT OR REPLACE INTO ${USER_WORD_TABLE} (word_key, word, ipa, ipa_us, pos, meaning, meaning_cn,
        example, builtin, origin) SELECT word_key, word, ipa, ipa_us, pos, meaning, meaning_cn,
        example, builtin, origin FROM ${LEGACY_USER_WORD_TABLE}`);
    await store.executeSql(`DROP TABLE ${LEGACY_USER_WORD_TABLE}`);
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

  // 结构升级：补列与重建 day 都不动业务数据，且各自幂等，所以每次打开都跑。
  // 只按 user_version 跑一次的老做法有个致命缺口：DDL 加了列却没提版本号时，
  // 老库永远补不到那一列，写库 insert 会撞 no such column 让整个事务回滚。
  private async migrateSchema(store: relationalStore.RdbStore): Promise<void> {
    store.beginTransaction();
    try {
      await this.migrateUserColumns(store);
      await this.rebuildDayTable(store);
      await this.rebuildDayScoreTable(store);
      await this.migrateRecordColumns(store);
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('schema migration failed');
    }
    store.version = DB_VERSION;
  }

  private async migrateUserColumns(store: relationalStore.RdbStore): Promise<void> {
    await this.addMissingColumns(store, 'user', USER_EXTRA_COLUMNS);
  }

  // 记录页重构新增列：错计数、学习天数、当日音标集合；缺列才补，每次打开都跑
  private async migrateRecordColumns(store: relationalStore.RdbStore): Promise<void> {
    await this.addMissingColumns(store, 'item_state', ITEM_STATE_EXTRA_COLUMNS);
    await this.addMissingColumns(store, 'phoneme_state', PHONEME_STATE_EXTRA_COLUMNS);
    await this.addMissingColumns(store, 'graduated_word', GRADUATED_WORD_EXTRA_COLUMNS);
    await this.addMissingColumns(store, 'type_score', TYPE_SCORE_EXTRA_COLUMNS);
    await this.addMissingColumns(store, 'day', DAY_EXTRA_COLUMNS);
    // v4 及之前的消息没有归属人，无法判定该给谁看：继续留着就会对每个学习者
    // 显示同一份混合清单。消息本身只保留 24 小时，清空比猜归属更安全。
    // 只在「确实刚补上 user_id 列」时清，避免以后每次启动都误删新消息。
    const messageColumns = await this.columnsOf(store, 'message');
    const messageWasLegacy = messageColumns.size > 0 && !messageColumns.has('user_id');
    await this.addMissingColumns(store, 'message', MESSAGE_EXTRA_COLUMNS);
    if (messageWasLegacy) {
      await store.executeSql('DELETE FROM message');
    }
  }

  // 缺列才补，幂等；新装库的表已由 DDL 建好，这里是空操作
  private async addMissingColumns(store: relationalStore.RdbStore, table: string,
    ddlList: string[]): Promise<void> {
    const columns = await this.columnsOf(store, table);
    if (columns.size === 0) {
      return;
    }
    for (const ddl of ddlList) {
      const name = ddl.substring(0, ddl.indexOf(' '));
      if (!columns.has(name)) {
        await store.executeSql(`ALTER TABLE ${table} ADD COLUMN ${ddl}`);
      }
    }
  }

  // day 表无法用 ALTER 删除旧列，改为重建并保留历史计数
  private async rebuildDayTable(store: relationalStore.RdbStore): Promise<void> {
    const columns = await this.columnsOf(store, 'day');
    if (columns.size === 0 || columns.has('study_rounds')) {
      return;
    }
    await store.executeSql('ALTER TABLE day RENAME TO day_old');
    await store.executeSql(DAY_DDL);
    await store.executeSql(`INSERT INTO day (user_id, date, sessions, rounds, study_rounds, new_introduced) ` +
      `SELECT user_id, date, IFNULL(sessions, 0), IFNULL(rounds, 0), 0, IFNULL(new_introduced, 0) FROM day_old`);
    await store.executeSql('DROP TABLE day_old');
  }

  // day_score 旧表的主键不含 round_index，同一词同一题型在不同轮次的行会互相覆盖。
  // 主键无法用 ALTER 改，只能重建；老数据无法区分轮次，统一归入第 0 轮。
  private async rebuildDayScoreTable(store: relationalStore.RdbStore): Promise<void> {
    const columns = await this.columnsOf(store, 'day_score');
    if (columns.size === 0 || columns.has('round_index')) {
      return;
    }
    await store.executeSql('ALTER TABLE day_score RENAME TO day_score_old');
    await store.executeSql(DAY_SCORE_DDL);
    await store.executeSql('INSERT OR IGNORE INTO day_score ' +
      '(user_id, day, kind, item_key, type, correct, wrong, settled, round_index) ' +
      'SELECT user_id, day, kind, item_key, type, IFNULL(correct, 0), IFNULL(wrong, 0), ' +
      'IFNULL(settled, 0), 0 FROM day_score_old');
    await store.executeSql('DROP TABLE day_score_old');
  }

  private async cleanupDayScores(): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const cutoff = dayTextOf(Date.now() - 180 * 24 * 60 * 60 * 1000);
    await store.executeSql('DELETE FROM day_score WHERE settled = 1 AND day < ?', [cutoff]);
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
      dictionary: await this.loadDictionary(USER_WORD_TABLE),
      dictionaryEdits: await this.loadDictionary('dict_edit'),
      cleanupDone: await this.loadCleanup(),
      ipaReviewed: parseStringList(meta.get('ipa_reviewed')),
      calibrateSkipped: parseStringList(meta.get('calibrate_skipped')),
      frozenWords: parseStringList(meta.get('frozen_words')),
      specQueue: parseSpecQueue(meta.get('spec_queue')),
      specSeed: text(meta.get('spec_seed')),
      libraries: await this.loadLibraries(),
      itemStates: await this.loadItemStates(),
      typeScores: await this.loadTypeScores(),
      graduatedWords: await this.loadGraduatedWords(),
      phonemeStates: await this.loadPhonemeStates(),
      dayScores: await this.loadDayScores(),
      days: await this.loadDays(),
      consolidation: this.loadConsolidation(meta),
      roundLogs: await this.loadRounds(),
      cursors: await this.loadCursors(),
      settings: this.parseSettings(meta.get('settings')),
      activeUserId: text(meta.get('active_user_id')),
      parentPin: text(meta.get('parent_pin')).length > 0 ? text(meta.get('parent_pin')) : DEFAULT_PARENT_PIN,
      lastBackupAt: parseIntSafe(meta.get('last_backup_at'), 0),
      dirtySinceBackup: meta.get('dirty_since_backup') === '1',
      lastSavedAt: parseIntSafe(meta.get('last_saved_at'), 0),
      milestones: await this.loadMilestones(),
      messages: await this.loadMessages(),
      sessionSnapshot: text(meta.get('session_snapshot')),
      quizSnapshot: text(meta.get('quiz_snapshot')),
      practiceSnapshot: text(meta.get('practice_snapshot')),
      disabledQuizTypes: csvList(meta.get('disabledQuizTypes')),
      quizPoints: this.parseQuizPoints(meta.get('quiz_points')),
      countedRounds: jsonStringList(meta.get('countedRounds')),
      phonicsScores: this.parsePhonicsScores(meta.get('phonics_scores'))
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
      await this.insertDictionary(USER_WORD_TABLE, state.dictionary);
      await this.insertDictionary('dict_edit', state.dictionaryEdits);
      await this.insertLibraries(state.libraries);
      await this.insertItemStates(state.itemStates);
      await this.insertTypeScores(state.typeScores);
      await this.insertGraduatedWords(state.graduatedWords);
      await this.insertPhonemeStates(state.phonemeStates);
      await this.insertDayScores(state.dayScores);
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
        await this.syncDictionary(USER_WORD_TABLE, state.dictionary, true);
      }
      if (dirty.dictionaryEdits) {
        await this.syncDictionary('dict_edit', state.dictionaryEdits, false);
      }
      if (dirty.libraries) {
        await this.syncLibraries(state);
      }
      if (dirty.itemStates) {
        await this.syncItemStates(state);
      }
      if (dirty.typeScores) {
        await this.syncTypeScores(state);
      }
      if (dirty.graduatedWords) {
        await this.syncGraduatedWords(state);
      }
      if (dirty.phonemeStates) {
        await this.syncPhonemeStates(state);
      }
      if (dirty.dayScores) {
        await this.syncDayScores(state);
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
    this.snapItem.clear();
    this.snapTypeScore.clear();
    this.snapGraduated.clear();
    this.snapPhoneme.clear();
    this.snapDayScore.clear();
    this.snapDay.clear();
    this.snapRound.clear();
    this.snapCursor.clear();
    this.snapMessage.clear();
    this.snapMeta.clear();
    this.snapCleanup.clear();
    this.snapMilestone.clear();
  }

  private rebuildSnapshots(state: AppState): void {
    this.snapDict = this.snapshotDictionary(persistedEntries(state.dictionary));
    this.snapDictEdit = this.snapshotDictionary(state.dictionaryEdits);
    this.snapLibrary = this.snapshotLibraries(state.libraries);
    this.snapUser = this.snapshotUsers(state.users);
    this.snapPinned = this.snapshotPinned(state.users);
    this.snapItem = this.snapshotItemStates(state.itemStates);
    this.snapTypeScore = this.snapshotTypeScores(state.typeScores);
    this.snapGraduated = this.snapshotGraduatedWords(state.graduatedWords);
    this.snapPhoneme = this.snapshotPhonemeStates(state.phonemeStates);
    this.snapDayScore = this.snapshotDayScores(state.dayScores);
    this.snapDay = this.snapshotDays(state.days);
    this.snapRound = this.snapshotRounds(state.roundLogs);
    this.snapCursor = this.snapshotCursors(state.cursors);
    this.snapMessage = this.snapshotMessages(state.messages);
    this.snapMeta = this.metaOf(state);
    this.snapMeta.set('initialized', '1');
    this.snapCleanup = new Set<string>(state.cleanupDone);
    this.snapMilestone = new Set<string>(state.milestones);
  }

  // 升级清理：旧版本把内置词条也写进了用户词表，这些行现在可由随包 JSON 重建
  async purgeBundledDictionaryRows(): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    try {
      await store.executeSql(
        `DELETE FROM ${USER_WORD_TABLE} WHERE builtin = 1 OR (origin IS NOT NULL AND origin <> '')`);
    } catch (error) {
      reportError('db', 'purge', `${error}`);
    }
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

  private snapshotItemStates(list: ItemState[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const item of list) {
      map.set(this.itemKey(item), itemStateSignature(item));
    }
    return map;
  }

  private snapshotTypeScores(list: TypeScore[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const score of list) {
      map.set(this.typeScoreKey(score), typeScoreSignature(score));
    }
    return map;
  }

  private snapshotGraduatedWords(list: GraduatedWord[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const word of list) {
      map.set(this.graduatedKey(word), graduatedSignature(word));
    }
    return map;
  }

  private snapshotPhonemeStates(list: PhonemeState[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const state of list) {
      map.set(this.phonemeKey(state), phonemeSignature(state));
    }
    return map;
  }

  private snapshotDayScores(list: DayScore[]): Map<string, string> {
    const map: Map<string, string> = new Map();
    for (const score of list) {
      map.set(this.dayScoreKey(score), dayScoreSignature(score));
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

  private itemKey(item: ItemState): string {
    return `${item.userId}|${item.wordKey}`;
  }

  private typeScoreKey(score: TypeScore): string {
    return `${score.userId}|${score.wordKey}|${score.type}`;
  }

  private graduatedKey(word: GraduatedWord): string {
    return `${word.userId}|${word.wordKey}`;
  }

  private phonemeKey(state: PhonemeState): string {
    return `${state.userId}|${state.symbol}`;
  }

  private dayScoreKey(score: DayScore): string {
    // 必须带轮次：同一词同一题型在不同轮次是两行，键不带轮次会让快照互相覆盖
    return `${score.userId}|${score.day}|${score.kind}|${score.itemKey}|${score.type}|` +
      `${score.roundIndex === undefined ? 0 : score.roundIndex}`;
  }

  private metaOf(state: AppState): Map<string, string> {
    const meta: Map<string, string> = new Map();
    meta.set('version', `${state.version}`);
    meta.set('active_user_id', state.activeUserId);
    meta.set('parent_pin', state.parentPin);
    meta.set('last_backup_at', `${state.lastBackupAt}`);
    meta.set('dirty_since_backup', state.dirtySinceBackup ? '1' : '0');
    meta.set('last_saved_at', `${state.lastSavedAt}`);
    meta.set('settings', JSON.stringify(state.settings));
    // 词条规范的人工结论：体量小，跟 settings 一样直接放 meta
    meta.set('ipa_reviewed', JSON.stringify(state.ipaReviewed));
    meta.set('calibrate_skipped', JSON.stringify(state.calibrateSkipped));
    meta.set('frozen_words', JSON.stringify(state.frozenWords));
    meta.set('spec_queue', JSON.stringify(state.specQueue));
    meta.set('spec_seed', state.specSeed);
    // 未完成会话快照较小，直接放 meta；每次 flush 都会随 meta 比对写入
    meta.set('session_snapshot', state.sessionSnapshot);
    meta.set('quiz_snapshot', state.quizSnapshot);
    meta.set('practice_snapshot', state.practiceSnapshot);
    // 隐藏题型与当天轮次计数都是小数组，直接放 meta
    meta.set('disabledQuizTypes', state.disabledQuizTypes.join(','));
    meta.set('quiz_points', JSON.stringify(state.quizPoints));
    meta.set('countedRounds', JSON.stringify(state.countedRounds));
    meta.set('phonics_scores', JSON.stringify(state.phonicsScores));
    // 巩固链按用户各存一个 meta 键，跨用户互不覆盖
    for (const chain of state.consolidation) {
      meta.set(`consolidation:${chain.userId}`, JSON.stringify(chain));
    }
    return meta;
  }

  private loadConsolidation(meta: Map<string, string>): ConsolidationChain[] {
    const list: ConsolidationChain[] = [];
    const prefix = 'consolidation:';
    meta.forEach((value: string, key: string) => {
      if (!key.startsWith(prefix)) {
        return;
      }
      try {
        list.push(JSON.parse(value) as ConsolidationChain);
      } catch (error) {
        // 单条损坏只丢弃该用户，不影响其余数据
      }
    });
    return list;
  }

  // ---------- 增量同步 ----------

  private async syncDictionary(table: string, list: DictEntry[], isMain: boolean): Promise<void> {
    const previous: Map<string, string> = isMain ? this.snapDict : this.snapDictEdit;
    // 主词典只持久化用户自建词：内置词条每次启动从随包 JSON 重建
    const rows: DictEntry[] = isMain ? persistedEntries(list) : list;
    const next: Map<string, string> = new Map();
    const entries: Map<string, DictEntry> = new Map();
    for (const entry of rows) {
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
          buckets.push(this.pinnedBucket(user.id, words[i], i));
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

  private async syncItemStates(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = this.snapshotItemStates(state.itemStates);
    for (const item of state.itemStates) {
      const key = this.itemKey(item);
      if (this.snapItem.get(key) !== next.get(key)) {
        await store.insert('item_state', itemStateRow(item),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const key of this.staleKeys(this.snapItem, next)) {
      const split = this.splitWordKey(key);
      const pred = new relationalStore.RdbPredicates('item_state');
      pred.equalTo('user_id', split[0]);
      pred.and();
      pred.equalTo('word_key', split[1]);
      await store.delete(pred);
    }
    this.snapItem = next;
  }

  private async syncTypeScores(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = this.snapshotTypeScores(state.typeScores);
    for (const score of state.typeScores) {
      const key = this.typeScoreKey(score);
      if (this.snapTypeScore.get(key) !== next.get(key)) {
        await store.insert('type_score', this.typeScoreBucket(score),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const key of this.staleKeys(this.snapTypeScore, next)) {
      const first = key.indexOf('|');
      const last = key.lastIndexOf('|');
      const pred = new relationalStore.RdbPredicates('type_score');
      pred.equalTo('user_id', key.substring(0, first));
      pred.and();
      pred.equalTo('word_key', key.substring(first + 1, last));
      pred.and();
      pred.equalTo('type', key.substring(last + 1));
      await store.delete(pred);
    }
    this.snapTypeScore = next;
  }

  private async syncGraduatedWords(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = this.snapshotGraduatedWords(state.graduatedWords);
    for (const word of state.graduatedWords) {
      const key = this.graduatedKey(word);
      if (this.snapGraduated.get(key) !== next.get(key)) {
        await store.insert('graduated_word', graduatedWordRow(word),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const key of this.staleKeys(this.snapGraduated, next)) {
      const split = this.splitWordKey(key);
      const pred = new relationalStore.RdbPredicates('graduated_word');
      pred.equalTo('user_id', split[0]);
      pred.and();
      pred.equalTo('word_key', split[1]);
      await store.delete(pred);
    }
    this.snapGraduated = next;
  }

  private async syncPhonemeStates(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = this.snapshotPhonemeStates(state.phonemeStates);
    for (const item of state.phonemeStates) {
      const key = this.phonemeKey(item);
      if (this.snapPhoneme.get(key) !== next.get(key)) {
        await store.insert('phoneme_state', phonemeStateRow(item),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const key of this.staleKeys(this.snapPhoneme, next)) {
      const first = key.indexOf('|');
      const pred = new relationalStore.RdbPredicates('phoneme_state');
      pred.equalTo('user_id', key.substring(0, first));
      pred.and();
      pred.equalTo('symbol', key.substring(first + 1));
      await store.delete(pred);
    }
    this.snapPhoneme = next;
  }

  private async syncDayScores(state: AppState): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    const next: Map<string, string> = this.snapshotDayScores(state.dayScores);
    for (const score of state.dayScores) {
      const key = this.dayScoreKey(score);
      if (this.snapDayScore.get(key) !== next.get(key)) {
        await store.insert('day_score', this.dayScoreBucket(score),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
    }
    for (const key of this.staleKeys(this.snapDayScore, next)) {
      const parts = key.split('|');
      if (parts.length < 6) {
        continue;
      }
      const pred = new relationalStore.RdbPredicates('day_score');
      pred.equalTo('user_id', parts[0]);
      pred.and();
      pred.equalTo('day', parts[1]);
      pred.and();
      pred.equalTo('kind', parts[2]);
      pred.and();
      pred.equalTo('item_key', parts[3]);
      pred.and();
      pred.equalTo('type', parts[4]);
      pred.and();
      pred.equalTo('round_index', parseInt(parts[5], 10) || 0);
      await store.delete(pred);
    }
    this.snapDayScore = next;
  }

  // 快照里存在、但新数据里已消失的键
  private staleKeys(previous: Map<string, string>, next: Map<string, string>): string[] {
    const keys: string[] = [];
    previous.forEach((value: string, key: string) => {
      if (!next.has(key)) {
        keys.push(key);
      }
    });
    return keys;
  }

  // 形如 user|word 的键；word 里不含 |，直接按第一个分隔符切开
  private splitWordKey(key: string): string[] {
    const first = key.indexOf('|');
    return [key.substring(0, first), key.substring(first + 1)];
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
        await store.insert('cursor', this.cursorBucket(cursor),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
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
        await store.insert('message', this.messageBucket(message),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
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
        await store.insert('cleanup_done', this.cleanupDoneBucket(value),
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
        await store.insert('milestone', this.milestoneBucket(value),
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
    // 巩固链被清除时要删掉对应 meta 键，避免旧链复活
    const prefix = 'consolidation:';
    const stale: string[] = [];
    this.snapMeta.forEach((value: string, key: string) => {
      if (key.startsWith(prefix) && !meta.has(key)) {
        stale.push(key);
      }
    });
    for (const key of stale) {
      await this.deleteWhere('app_meta', 'key', key);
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
    await store.insert('user', this.userBucket(user),
      relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  private async rewriteLibrary(lib: Library): Promise<void> {
    const store = this.store;
    if (store === null) {
      return;
    }
    await store.executeSql(
      'DELETE FROM unit_word WHERE unit_id IN (SELECT id FROM unit WHERE library_id = ?)', [lib.id]);
    await store.executeSql('DELETE FROM unit WHERE library_id = ?', [lib.id]);
    await store.insert('library', this.libraryBucket(lib),
      relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    const unitBuckets: relationalStore.ValuesBucket[] = [];
    const wordBuckets: relationalStore.ValuesBucket[] = [];
    for (let i = 0; i < lib.units.length; i++) {
      const unit = lib.units[i];
      unitBuckets.push(this.unitBucket(lib.id, unit, i));
      for (let j = 0; j < unit.words.length; j++) {
        wordBuckets.push(this.unitWordBucket(unit.id, unit.words[j], j));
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
    await this.deleteWhere('item_state', 'user_id', userId);
    await this.deleteWhere('type_score', 'user_id', userId);
    await this.deleteWhere('graduated_word', 'user_id', userId);
    await this.deleteWhere('phoneme_state', 'user_id', userId);
    await this.deleteWhere('day_score', 'user_id', userId);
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
      const iRecall = rs.getColumnIndex('recall_seconds');
      const iRate = rs.getColumnIndex('tts_rate');
      const iPerson = rs.getColumnIndex('tts_person');
      const iNewWords = rs.getColumnIndex('new_words_per_day');
      const iPhonemeOn = rs.getColumnIndex('phoneme_enabled');
      const iPhonemes = rs.getColumnIndex('phonemes_per_day');
      const iStudyMeaning = rs.getColumnIndex('study_meaning_expanded');
      const iStudyIpa = rs.getColumnIndex('study_ipa_expanded');
      const iAutoSpeak = rs.getColumnIndex('auto_speak_on_card');
      const iShowCn = rs.getColumnIndex('show_meaning_cn');
      const iConsolidationMode = rs.getColumnIndex('consolidation_mode');
      const iConsolidationSize = rs.getColumnIndex('consolidation_size');
      const iPoolMultiplier = rs.getColumnIndex('pool_multiplier');
      const iNearingProgress = rs.getColumnIndex('nearing_progress');
      const iRefillSpot = rs.getColumnIndex('refill_spot_percent');
      const iDisabledTypes = rs.getColumnIndex('disabled_quiz_types');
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
        // 三个新设置列用 -1 表示未设置；0 是合法值，不能当作未设置
        const newWords = rs.getLong(iNewWords);
        if (newWords >= 0) {
          user.newWordsPerDay = newWords;
        }
        const phonemeOn = rs.getLong(iPhonemeOn);
        if (phonemeOn >= 0) {
          user.phonemeEnabled = phonemeOn === 1;
        }
        const phonemes = rs.getLong(iPhonemes);
        if (phonemes >= 0) {
          user.phonemesPerDay = phonemes;
        }
        // 学习卡默认状态：-1 表示未设置，保持 undefined 以便回退设备级默认
        const studyMeaning = rs.getLong(iStudyMeaning);
        if (studyMeaning >= 0) {
          user.studyMeaningExpanded = studyMeaning === 1;
        }
        const studyIpa = rs.getLong(iStudyIpa);
        if (studyIpa >= 0) {
          user.studyIpaExpanded = studyIpa === 1;
        }
        const autoSpeak = rs.getLong(iAutoSpeak);
        if (autoSpeak >= 0) {
          user.autoSpeakOnCard = autoSpeak === 1;
        }
        const showCn = rs.getLong(iShowCn);
        if (showCn >= 0) {
          user.showMeaningCn = showCn === 1;
        }
        // 学习策略五项：'' / -1 表示未设置，保持 undefined 以便回退设备级默认
        const consolidationMode = rs.isColumnNull(iConsolidationMode) ? '' : rs.getString(iConsolidationMode);
        if (consolidationMode.length > 0) {
          user.consolidationMode = consolidationMode;
        }
        const consolidationSize = rs.getLong(iConsolidationSize);
        if (consolidationSize >= 0) {
          user.consolidationSize = consolidationSize;
        }
        const poolMultiplier = rs.getLong(iPoolMultiplier);
        if (poolMultiplier >= 0) {
          user.poolMultiplier = poolMultiplier;
        }
        const nearingProgress = rs.getLong(iNearingProgress);
        if (nearingProgress >= 0) {
          user.nearingProgress = nearingProgress;
        }
        const refillSpot = rs.getLong(iRefillSpot);
        if (refillSpot >= 0) {
          user.refillSpotPercent = refillSpot;
        }
        // 隐藏题型：'' 表示未设置（保持 undefined 以便回退设备级默认），
        // '-' 表示用户显式「全部启用」，其余按逗号切分
        const disabledTypes = rs.isColumnNull(iDisabledTypes) ? '' : rs.getString(iDisabledTypes);
        if (disabledTypes === '-') {
          user.disabledQuizTypes = [];
        } else if (disabledTypes.trim().length > 0) {
          user.disabledQuizTypes = csvList(disabledTypes);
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

  private async loadItemStates(): Promise<ItemState[]> {
    const store = this.store;
    const list: ItemState[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM item_state');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iWord = rs.getColumnIndex('word_key');
      const iPassDays = rs.getColumnIndex('pass_days');
      const iLastPass = rs.getColumnIndex('last_pass_day');
      const iShow = rs.getColumnIndex('show_count');
      const iLastAt = rs.getColumnIndex('last_at');
      const iCreated = rs.getColumnIndex('created_day');
      const iError = rs.getColumnIndex('error_count');
      const iStreak = rs.getColumnIndex('correct_streak');
      const iCorrect = rs.getColumnIndex('correct_count');
      const iWrongStreak = rs.getColumnIndex('wrong_streak');
      const iNoPass = rs.getColumnIndex('no_pass_streak');
      const iRoundSuccess = rs.getColumnIndex('round_success');
      const iRoundFail = rs.getColumnIndex('round_fail');
      const iLastDecay = rs.getColumnIndex('last_decay_day');
      const iPracticeDay = rs.getColumnIndex('day_practice_day');
      const iPracticeCount = rs.getColumnIndex('day_practice_count');
      const iPracticeMark = rs.getColumnIndex('day_practice_mark');
      const iLearnStart = rs.getColumnIndex('learn_start_day');
      const iRoundDay = rs.getColumnIndex('day_round_day');
      const iRoundCount = rs.getColumnIndex('day_round_count');
      const iRoundsWon = rs.getColumnIndex('day_rounds_won');
      const iRoundsLost = rs.getColumnIndex('day_rounds_lost');
      const iLastRoundFailed = rs.getColumnIndex('day_last_round_failed');
      const iGradScore = rs.getColumnIndex('graduation_score');
      const iIsNew = rs.getColumnIndex('is_new');
      while (rs.goToNextRow()) {
        list.push({
          userId: rs.getString(iUser),
          wordKey: rs.getString(iWord),
          passDays: rs.getLong(iPassDays),
          lastPassDay: rs.getString(iLastPass),
          showCount: rs.getLong(iShow),
          lastAt: rs.getLong(iLastAt),
          createdDay: rs.getString(iCreated),
          errorCount: rs.getLong(iError),
          correctStreak: rs.getLong(iStreak),
          correctCount: rs.getLong(iCorrect),
          wrongStreak: rs.getLong(iWrongStreak),
          noPassStreak: rs.getLong(iNoPass),
          roundSuccess: rs.getLong(iRoundSuccess),
          roundFail: rs.getLong(iRoundFail),
          lastDecayDay: rs.getString(iLastDecay),
          dayPracticeDay: iPracticeDay >= 0 ? rs.getString(iPracticeDay) : '',
          dayPracticeCount: iPracticeCount >= 0 ? rs.getLong(iPracticeCount) : 0,
          dayPracticeMark: iPracticeMark >= 0 ? rs.getLong(iPracticeMark) : -1,
          learnStartDay: iLearnStart >= 0 ? rs.getString(iLearnStart) : '',
          dayRoundDay: iRoundDay >= 0 ? rs.getString(iRoundDay) : '',
          dayRoundCount: iRoundCount >= 0 ? rs.getLong(iRoundCount) : 0,
          dayRoundsWon: iRoundsWon >= 0 ? rs.getLong(iRoundsWon) : 0,
          dayRoundsLost: iRoundsLost >= 0 ? rs.getLong(iRoundsLost) : 0,
          dayLastRoundFailed: iLastRoundFailed >= 0 ? rs.getLong(iLastRoundFailed) : 0,
          graduationScore: iGradScore >= 0 ? rs.getLong(iGradScore) : 0,
          isNew: iIsNew >= 0 ? rs.getLong(iIsNew) : 0
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadTypeScores(): Promise<TypeScore[]> {
    const store = this.store;
    const list: TypeScore[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM type_score');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iWord = rs.getColumnIndex('word_key');
      const iType = rs.getColumnIndex('type');
      const iScore = rs.getColumnIndex('score');
      const iPassDay = rs.getColumnIndex('pass_day');
      const iPassCount = rs.getColumnIndex('pass_count');
      const iFallback = rs.getColumnIndex('fallback_count');
      const iLastPass = rs.getColumnIndex('last_pass_day');
      const iPractice = rs.getColumnIndex('practice_count');
      while (rs.goToNextRow()) {
        list.push({
          userId: rs.getString(iUser),
          wordKey: rs.getString(iWord),
          type: rs.getString(iType),
          score: rs.getDouble(iScore),
          passDay: rs.getString(iPassDay),
          passCount: rs.getLong(iPassCount),
          fallbackCount: rs.getLong(iFallback),
          lastPassDay: rs.getString(iLastPass),
          practiceCount: iPractice >= 0 ? rs.getLong(iPractice) : 0
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadGraduatedWords(): Promise<GraduatedWord[]> {
    const store = this.store;
    const list: GraduatedWord[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM graduated_word');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iWord = rs.getColumnIndex('word_key');
      const iGraduated = rs.getColumnIndex('graduated');
      const iFive = rs.getColumnIndex('five_types_done_at');
      const iGradAt = rs.getColumnIndex('graduated_at');
      const iCheck = rs.getColumnIndex('check_count');
      const iLastCheck = rs.getColumnIndex('last_check_at');
      const iLastType = rs.getColumnIndex('last_check_type');
      const iPending = rs.getColumnIndex('pending_recheck');
      const iFail = rs.getColumnIndex('fail_count');
      const iError = rs.getColumnIndex('error_count');
      const iStreak = rs.getColumnIndex('correct_streak');
      const iCorrect = rs.getColumnIndex('correct_count');
      const iWrongStreak = rs.getColumnIndex('wrong_streak');
      const iDayPracticeDay = rs.getColumnIndex('day_practice_day');
      const iDayPracticeCount = rs.getColumnIndex('day_practice_count');
      const iDayPracticeMark = rs.getColumnIndex('day_practice_mark');
      const iGraduateCount = rs.getColumnIndex('graduate_count');
      const iGradScore = rs.getColumnIndex('graduation_score');
      const iLastAt = rs.getColumnIndex('last_at');
      while (rs.goToNextRow()) {
        list.push({
          userId: rs.getString(iUser),
          wordKey: rs.getString(iWord),
          graduated: rs.getLong(iGraduated),
          fiveTypesDoneAt: rs.getLong(iFive),
          graduatedAt: rs.getLong(iGradAt),
          checkCount: rs.getLong(iCheck),
          lastCheckAt: rs.getLong(iLastCheck),
          lastCheckType: rs.getString(iLastType),
          pendingRecheck: rs.getLong(iPending),
          failCount: rs.getLong(iFail),
          errorCount: rs.getLong(iError),
          correctStreak: rs.getLong(iStreak),
          correctCount: rs.getLong(iCorrect),
          wrongStreak: rs.getLong(iWrongStreak),
          dayPracticeDay: iDayPracticeDay >= 0 ? rs.getString(iDayPracticeDay) : '',
          dayPracticeCount: iDayPracticeCount >= 0 ? rs.getLong(iDayPracticeCount) : 0,
          dayPracticeMark: iDayPracticeMark >= 0 ? rs.getLong(iDayPracticeMark) : -1,
          graduateCount: iGraduateCount >= 0 ? rs.getLong(iGraduateCount) : 0,
          graduationScore: iGradScore >= 0 ? rs.getLong(iGradScore) : 0,
          lastAt: iLastAt >= 0 ? rs.getLong(iLastAt) : 0
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadPhonemeStates(): Promise<PhonemeState[]> {
    const store = this.store;
    const list: PhonemeState[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM phoneme_state');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iSymbol = rs.getColumnIndex('symbol');
      const iScore = rs.getColumnIndex('score');
      const iShow = rs.getColumnIndex('show_count');
      const iLastAt = rs.getColumnIndex('last_at');
      const iResult = rs.getColumnIndex('last_result');
      const iError = rs.getColumnIndex('error_count');
      const iStreak = rs.getColumnIndex('correct_streak');
      const iCorrect = rs.getColumnIndex('correct_count');
      const iWrongStreak = rs.getColumnIndex('wrong_streak');
      const iDays = rs.getColumnIndex('study_days');
      const iRoundDay = rs.getColumnIndex('day_round_day');
      const iRoundCount = rs.getColumnIndex('day_round_count');
      const iPracticeDay = rs.getColumnIndex('day_practice_day');
      const iPracticeCount = rs.getColumnIndex('day_practice_count');
      const iPracticeMark = rs.getColumnIndex('day_practice_mark');
      while (rs.goToNextRow()) {
        list.push({
          userId: rs.getString(iUser),
          symbol: rs.getString(iSymbol),
          score: rs.getDouble(iScore),
          showCount: rs.getLong(iShow),
          lastAt: rs.getLong(iLastAt),
          lastResult: rs.getLong(iResult),
          errorCount: rs.getLong(iError),
          correctStreak: rs.getLong(iStreak),
          correctCount: rs.getLong(iCorrect),
          wrongStreak: rs.getLong(iWrongStreak),
          studyDays: rs.getLong(iDays),
          dayRoundDay: iRoundDay >= 0 ? rs.getString(iRoundDay) : '',
          dayRoundCount: iRoundCount >= 0 ? rs.getLong(iRoundCount) : 0,
          dayPracticeDay: iPracticeDay >= 0 ? rs.getString(iPracticeDay) : '',
          dayPracticeCount: iPracticeCount >= 0 ? rs.getLong(iPracticeCount) : 0,
          dayPracticeMark: iPracticeMark >= 0 ? rs.getLong(iPracticeMark) : -1
        });
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async loadDayScores(): Promise<DayScore[]> {
    const store = this.store;
    const list: DayScore[] = [];
    if (store === null) {
      return list;
    }
    const rs = await store.querySql('SELECT * FROM day_score');
    try {
      const iUser = rs.getColumnIndex('user_id');
      const iDay = rs.getColumnIndex('day');
      const iKind = rs.getColumnIndex('kind');
      const iItem = rs.getColumnIndex('item_key');
      const iType = rs.getColumnIndex('type');
      const iCorrect = rs.getColumnIndex('correct');
      const iWrong = rs.getColumnIndex('wrong');
      const iSettled = rs.getColumnIndex('settled');
      const iRound = rs.getColumnIndex('round_index');
      while (rs.goToNextRow()) {
        list.push({
          userId: rs.getString(iUser),
          day: rs.getString(iDay),
          kind: rs.getString(iKind),
          itemKey: rs.getString(iItem),
          type: rs.getString(iType),
          correct: rs.getLong(iCorrect),
          wrong: rs.getLong(iWrong),
          settled: rs.getLong(iSettled),
          roundIndex: iRound < 0 ? 0 : rs.getLong(iRound)
        });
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
      const iStudy = rs.getColumnIndex('study_rounds');
      const iNew = rs.getColumnIndex('new_introduced');
      const iPhonemes = rs.getColumnIndex('phonemes');
      const iShown = rs.getColumnIndex('phonemes_shown');
      const iSettled = rs.getColumnIndex('phonemes_settled');
      const iPoolWords = rs.getColumnIndex('pool_words');
      const iPoolPhonemes = rs.getColumnIndex('pool_phonemes');
      const iPoolReady = rs.getColumnIndex('pool_ready');
      const iVolumes = rs.getColumnIndex('type_volumes');
      while (rs.goToNextRow()) {
        const userId = rs.getString(iUser);
        const date = rs.getString(iDate);
        list.push({
          key: `${userId}|${date}`,
          userId: userId,
          date: date,
          sessions: rs.getLong(iSessions),
          rounds: rs.getLong(iRounds),
          studyRounds: rs.getLong(iStudy),
          newIntroduced: rs.getLong(iNew),
          phonemes: jsonStringList(rs.getString(iPhonemes)),
          phonemesShown: jsonStringList(rs.getString(iShown)),
          phonemesSettled: rs.getLong(iSettled),
          poolWords: iPoolWords >= 0 ? jsonStringList(rs.getString(iPoolWords)) : [],
          poolPhonemes: iPoolPhonemes >= 0 ? jsonStringList(rs.getString(iPoolPhonemes)) : [],
          poolReady: iPoolReady >= 0 ? rs.getLong(iPoolReady) : 0,
          typeVolumes: iVolumes >= 0 ? rs.getString(iVolumes) : ''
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
      const iUser = rs.getColumnIndex('user_id');
      const iKind = rs.getColumnIndex('kind');
      const iTitle = rs.getColumnIndex('title');
      const iBody = rs.getColumnIndex('body');
      const iCreated = rs.getColumnIndex('created_at');
      const iRead = rs.getColumnIndex('read_flag');
      while (rs.goToNextRow()) {
        list.push({
          id: rs.getString(iId),
          // 迁移前的旧行没有 user_id，按「与账号无关」补空串
          userId: iUser < 0 ? '' : rs.getString(iUser),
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

  // 题型分值表：只保留合法题型与 1–99 的整数，其余交回调用方用默认值
  private parseQuizPoints(raw: string | undefined): Record<string, number> {
    const table: Record<string, number> = {};
    if (raw === undefined || raw.length === 0) {
      return table;
    }
    try {
      const parsed = JSON.parse(raw) as Record<string, number>;
      for (const type of ALL_QUIZ_TYPES) {
        const value = parsed[type];
        if (typeof value === 'number' && value >= QUIZ_POINTS_MIN && value <= QUIZ_POINTS_MAX) {
          table[type] = Math.floor(value);
        }
      }
    } catch (error) {
      // 损坏就全部回退默认值
    }
    return table;
  }

  // 自然拼读分数：数组较小，整段 JSON 存在 meta；解析时夹回 -100 ~ 100，坏数据直接丢弃
  private parsePhonicsScores(raw: string | undefined): PhonicsScore[] {
    const rows: PhonicsScore[] = [];
    if (raw === undefined || raw.length === 0) {
      return rows;
    }
    try {
      const parsed = JSON.parse(raw) as PhonicsScore[];
      for (const row of parsed) {
        if (typeof row.userId !== 'string' || typeof row.wordKey !== 'string' || typeof row.score !== 'number') {
          continue;
        }
        rows.push({
          userId: row.userId,
          wordKey: row.wordKey,
          score: Math.max(-100, Math.min(100, Math.floor(row.score))),
          updatedAt: typeof row.updatedAt === 'number' ? row.updatedAt : 0
        });
      }
    } catch (error) {
      // 损坏就当作没有拼读记录
    }
    return rows;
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
    return rowCells(ROUND_LOG_COLUMNS, roundLogRow(round)).join(SEP);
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
        await store.insert('round_log', this.roundLogBucket(round),
          relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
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
      buckets.push(this.roundLogBucket(round));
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
      userBuckets.push(this.userBucket(user));
      const words: string[] = user.pinnedWords ? user.pinnedWords : [];
      for (let i = 0; i < words.length; i++) {
        pinnedBuckets.push(this.pinnedBucket(user.id, words[i], i));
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
    const rows: DictEntry[] = table === USER_WORD_TABLE ? persistedEntries(list) : list;
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const entry of rows) {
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
      libBuckets.push(this.libraryBucket(lib));
      for (let i = 0; i < lib.units.length; i++) {
        const unit = lib.units[i];
        unitBuckets.push(this.unitBucket(lib.id, unit, i));
        for (let j = 0; j < unit.words.length; j++) {
          wordBuckets.push(this.unitWordBucket(unit.id, unit.words[j], j));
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

  private async insertItemStates(list: ItemState[]): Promise<void> {
    const store = this.store;
    if (store === null || list.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const item of list) {
      buckets.push(itemStateRow(item));
    }
    await store.batchInsert('item_state', buckets);
  }

  private async insertTypeScores(list: TypeScore[]): Promise<void> {
    const store = this.store;
    if (store === null || list.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const score of list) {
      buckets.push(this.typeScoreBucket(score));
    }
    await store.batchInsert('type_score', buckets);
  }

  private async insertGraduatedWords(list: GraduatedWord[]): Promise<void> {
    const store = this.store;
    if (store === null || list.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const word of list) {
      buckets.push(graduatedWordRow(word));
    }
    await store.batchInsert('graduated_word', buckets);
  }

  private async insertPhonemeStates(list: PhonemeState[]): Promise<void> {
    const store = this.store;
    if (store === null || list.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const item of list) {
      buckets.push(phonemeStateRow(item));
    }
    await store.batchInsert('phoneme_state', buckets);
  }

  private async insertDayScores(list: DayScore[]): Promise<void> {
    const store = this.store;
    if (store === null || list.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = [];
    for (const score of list) {
      buckets.push(this.dayScoreBucket(score));
    }
    await store.batchInsert('day_score', buckets);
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
      buckets.push(this.cursorBucket(cursor));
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
      buckets.push(this.cleanupDoneBucket(value));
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
      buckets.push(this.milestoneBucket(value));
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
      buckets.push(this.messageBucket(message));
    }
    if (buckets.length > 0) {
      await store.batchInsert('message', buckets);
    }
  }

  private dayBucket(day: DayState): relationalStore.ValuesBucket {
    return dayRow(day);
  }

  private userBucket(user: UserProfile): relationalStore.ValuesBucket {
    return userRow(user);
  }

  private typeScoreBucket(score: TypeScore): relationalStore.ValuesBucket {
    return typeScoreRow(score);
  }

  private dayScoreBucket(score: DayScore): relationalStore.ValuesBucket {
    return dayScoreRow(score);
  }

  private pinnedBucket(userId: string, word: string, ord: number): relationalStore.ValuesBucket {
    return pinnedRow(userId, word, ord);
  }

  private libraryBucket(lib: Library): relationalStore.ValuesBucket {
    return libraryRow(lib);
  }

  private unitBucket(libraryId: string, unit: Unit, ord: number): relationalStore.ValuesBucket {
    return unitRow(libraryId, unit, ord);
  }

  private unitWordBucket(unitId: string, word: string, ord: number): relationalStore.ValuesBucket {
    return unitWordRow(unitId, word, ord);
  }

  private roundLogBucket(round: RoundLog): relationalStore.ValuesBucket {
    return roundLogRow(round);
  }

  private cursorBucket(cursor: Cursor): relationalStore.ValuesBucket {
    return cursorRow(cursor);
  }

  private cleanupDoneBucket(wordKey: string): relationalStore.ValuesBucket {
    return cleanupDoneRow(wordKey);
  }

  private milestoneBucket(key: string): relationalStore.ValuesBucket {
    return milestoneRow(key);
  }

  private messageBucket(message: AppMessage): relationalStore.ValuesBucket {
    return messageRow(message);
  }
}
