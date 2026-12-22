// 列定义固定的表 DDL。新增列时同步 data/RowShape.ets 的列清单，
// 两边由 RowConsistency 单测守卫，避免"表里没列 / 代码要读"的漂移。
export const USER_DDL: string = `CREATE TABLE IF NOT EXISTS user (
  id TEXT, name TEXT NOT NULL, color TEXT, created_at INTEGER,
  words_per_session INTEGER, max_sessions_per_day INTEGER, pause_new_ratio REAL,
  recall_seconds INTEGER, tts_rate REAL, tts_person INTEGER,
  new_words_per_day INTEGER NOT NULL DEFAULT -1,
  phoneme_enabled INTEGER NOT NULL DEFAULT -1,
  phonemes_per_day INTEGER NOT NULL DEFAULT -1,
  study_meaning_expanded INTEGER NOT NULL DEFAULT -1,
  study_ipa_expanded INTEGER NOT NULL DEFAULT -1,
  auto_speak_on_card INTEGER NOT NULL DEFAULT -1,
  show_meaning_cn INTEGER NOT NULL DEFAULT -1,
  consolidation_mode TEXT NOT NULL DEFAULT '',
  consolidation_size INTEGER NOT NULL DEFAULT -1,
  pool_multiplier INTEGER NOT NULL DEFAULT -1,
  nearing_progress INTEGER NOT NULL DEFAULT -1,
  refill_spot_percent INTEGER NOT NULL DEFAULT -1,
  disabled_quiz_types TEXT NOT NULL DEFAULT '', PRIMARY KEY (id))`;

export const PINNED_DDL: string = `CREATE TABLE IF NOT EXISTS pinned (
  user_id TEXT, word TEXT, ord INTEGER, PRIMARY KEY (user_id, ord))`;

export const LIBRARY_DDL: string = `CREATE TABLE IF NOT EXISTS library (
  id TEXT, user_id TEXT, name TEXT, ord INTEGER, PRIMARY KEY (id))`;

export const UNIT_DDL: string = `CREATE TABLE IF NOT EXISTS unit (
  id TEXT, library_id TEXT, title TEXT, ord INTEGER, PRIMARY KEY (id))`;

export const UNIT_WORD_DDL: string = `CREATE TABLE IF NOT EXISTS unit_word (
  unit_id TEXT, word TEXT, ord INTEGER, PRIMARY KEY (unit_id, ord))`;

export const DAY_DDL: string = `CREATE TABLE IF NOT EXISTS day (
  user_id TEXT, date TEXT, sessions INTEGER, rounds INTEGER, study_rounds INTEGER,
  new_introduced INTEGER, phonemes TEXT NOT NULL DEFAULT '', phonemes_shown TEXT NOT NULL DEFAULT '',
  phonemes_settled INTEGER NOT NULL DEFAULT 0,
  pool_words TEXT NOT NULL DEFAULT '[]', pool_phonemes TEXT NOT NULL DEFAULT '[]',
  pool_ready INTEGER NOT NULL DEFAULT 0, type_volumes TEXT NOT NULL DEFAULT '', PRIMARY KEY (user_id, date))`;

export const ITEM_STATE_DDL: string = `CREATE TABLE IF NOT EXISTS item_state (
  user_id TEXT NOT NULL, word_key TEXT NOT NULL, pass_days INTEGER NOT NULL DEFAULT 0,
  last_pass_day TEXT NOT NULL DEFAULT '',
  show_count INTEGER NOT NULL DEFAULT 0, last_at INTEGER NOT NULL DEFAULT 0,
  created_day TEXT NOT NULL DEFAULT '',
  error_count INTEGER NOT NULL DEFAULT 0, correct_streak INTEGER NOT NULL DEFAULT 0,
  correct_count INTEGER NOT NULL DEFAULT 0, wrong_streak INTEGER NOT NULL DEFAULT 0,
  no_pass_streak INTEGER NOT NULL DEFAULT 0,
  round_success INTEGER NOT NULL DEFAULT 0, round_fail INTEGER NOT NULL DEFAULT 0,
  last_decay_day TEXT NOT NULL DEFAULT '',
  day_practice_day TEXT NOT NULL DEFAULT '', day_practice_count INTEGER NOT NULL DEFAULT 0,
  day_practice_mark INTEGER NOT NULL DEFAULT -1, learn_start_day TEXT NOT NULL DEFAULT '',
  day_round_day TEXT NOT NULL DEFAULT '',
  day_round_count INTEGER NOT NULL DEFAULT 0, day_rounds_won INTEGER NOT NULL DEFAULT 0,
  day_rounds_lost INTEGER NOT NULL DEFAULT 0, day_last_round_failed INTEGER NOT NULL DEFAULT 0,
  graduation_score INTEGER NOT NULL DEFAULT 0, is_new INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, word_key))`;

export const TYPE_SCORE_DDL: string = `CREATE TABLE IF NOT EXISTS type_score (
  user_id TEXT NOT NULL, word_key TEXT NOT NULL, type TEXT NOT NULL,
  score REAL NOT NULL DEFAULT 0, pass_day TEXT NOT NULL DEFAULT '',
  pass_count INTEGER NOT NULL DEFAULT 0, fallback_count INTEGER NOT NULL DEFAULT 0,
  last_pass_day TEXT NOT NULL DEFAULT '',
  practice_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, word_key, type))`;

export const GRADUATED_WORD_DDL: string = `CREATE TABLE IF NOT EXISTS graduated_word (
  user_id TEXT NOT NULL, word_key TEXT NOT NULL, graduated INTEGER NOT NULL DEFAULT 0,
  five_types_done_at INTEGER NOT NULL DEFAULT 0, graduated_at INTEGER NOT NULL DEFAULT 0,
  check_count INTEGER NOT NULL DEFAULT 0, last_check_at INTEGER NOT NULL DEFAULT 0,
  last_check_type TEXT NOT NULL DEFAULT '', pending_recheck INTEGER NOT NULL DEFAULT 0,
  fail_count INTEGER NOT NULL DEFAULT 0, error_count INTEGER NOT NULL DEFAULT 0,
  correct_streak INTEGER NOT NULL DEFAULT 0, correct_count INTEGER NOT NULL DEFAULT 0,
  wrong_streak INTEGER NOT NULL DEFAULT 0,
  day_practice_day TEXT NOT NULL DEFAULT '', day_practice_count INTEGER NOT NULL DEFAULT 0,
  day_practice_mark INTEGER NOT NULL DEFAULT -1,
  graduate_count INTEGER NOT NULL DEFAULT 0,
  graduation_score INTEGER NOT NULL DEFAULT 100,
  last_at INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, word_key))`;

export const PHONEME_STATE_DDL: string = `CREATE TABLE IF NOT EXISTS phoneme_state (
  user_id TEXT NOT NULL, symbol TEXT NOT NULL, score REAL NOT NULL DEFAULT 0,
  show_count INTEGER NOT NULL DEFAULT 0, last_at INTEGER NOT NULL DEFAULT 0,
  last_result INTEGER NOT NULL DEFAULT 0, error_count INTEGER NOT NULL DEFAULT 0,
  correct_streak INTEGER NOT NULL DEFAULT 0, correct_count INTEGER NOT NULL DEFAULT 0,
  wrong_streak INTEGER NOT NULL DEFAULT 0, study_days INTEGER NOT NULL DEFAULT 0,
  day_round_day TEXT NOT NULL DEFAULT '', day_round_count INTEGER NOT NULL DEFAULT 0,
  day_practice_day TEXT NOT NULL DEFAULT '', day_practice_count INTEGER NOT NULL DEFAULT 0,
  day_practice_mark INTEGER NOT NULL DEFAULT -1,
  PRIMARY KEY (user_id, symbol))`;

export const DAY_SCORE_DDL: string = `CREATE TABLE IF NOT EXISTS day_score (
  user_id TEXT NOT NULL, day TEXT NOT NULL, kind TEXT NOT NULL, item_key TEXT NOT NULL,
  type TEXT NOT NULL, correct INTEGER NOT NULL DEFAULT 0, wrong INTEGER NOT NULL DEFAULT 0,
  settled INTEGER NOT NULL DEFAULT 0, round_index INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, day, kind, item_key, type, round_index))`;

export const ROUND_LOG_DDL: string = `CREATE TABLE IF NOT EXISTS round_log (
  id TEXT, user_id TEXT, started_at INTEGER, items TEXT, PRIMARY KEY (id))`;

export const CURSOR_DDL: string = `CREATE TABLE IF NOT EXISTS cursor (
  user_id TEXT, library_id TEXT, unit_id TEXT, updated_at INTEGER, PRIMARY KEY (user_id))`;

export const CLEANUP_DONE_DDL: string = `CREATE TABLE IF NOT EXISTS cleanup_done (
  word_key TEXT, PRIMARY KEY (word_key))`;

export const MILESTONE_DDL: string = `CREATE TABLE IF NOT EXISTS milestone (
  key TEXT, PRIMARY KEY (key))`;

export const MESSAGE_DDL: string = `CREATE TABLE IF NOT EXISTS message (
  id TEXT, user_id TEXT, kind TEXT, title TEXT, body TEXT, created_at INTEGER, read_flag INTEGER, PRIMARY KEY (id))`;

// 旧库补列：消息归属的学习者（提醒去重与清理按人分）
export const MESSAGE_EXTRA_COLUMNS: string[] = ['user_id TEXT'];

export const USER_WORD_DDL: string = `CREATE TABLE IF NOT EXISTS user_word (
  word_key TEXT, word TEXT NOT NULL, ipa TEXT, ipa_us TEXT, pos TEXT,
  meaning TEXT, meaning_cn TEXT, example TEXT, builtin INTEGER, origin TEXT,
  PRIMARY KEY (word_key))`;

export const DICT_EDIT_DDL: string = `CREATE TABLE IF NOT EXISTS dict_edit (
  word_key TEXT, word TEXT NOT NULL, ipa TEXT, ipa_us TEXT, pos TEXT,
  meaning TEXT, meaning_cn TEXT, example TEXT, builtin INTEGER, origin TEXT,
  PRIMARY KEY (word_key))`;
