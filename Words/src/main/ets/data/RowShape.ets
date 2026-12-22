import { AppMessage, Cursor, DayScore, DayState, DEFAULT_RECALL_SECONDS, GraduatedWord, ItemState, Library, PhonemeState, RoundLog, TypeScore, Unit, UserProfile } from '../model/Models';

// 行形状与列清单同源：增量同步的签名与写库 bucket 都从这里派生。
// 只加列不改这里 = 每次落盘把新列重置为默认值，且编译器不会报错；
// RowConsistency 单测会同时比对"行 key === 列清单"和"列清单 === DDL 列数"。
// 注意：ArkTS 的对象字面量必须用带引号的键才能对应 Record 的下标签名。
function symbolListText(list: string[]): string {
  return JSON.stringify(Array.isArray(list) ? list : []);
}

export const USER_COLUMNS: string[] = [
  'id', 'name', 'color', 'created_at', 'words_per_session', 'max_sessions_per_day',
  'pause_new_ratio', 'recall_seconds', 'tts_rate', 'tts_person', 'new_words_per_day',
  'phoneme_enabled', 'phonemes_per_day', 'study_meaning_expanded', 'study_ipa_expanded',
  'auto_speak_on_card', 'show_meaning_cn',
  'consolidation_mode', 'consolidation_size', 'pool_multiplier', 'nearing_progress',
  'refill_spot_percent', 'disabled_quiz_types'
];

export function userRow(u: UserProfile): Record<string, string | number> {
  return {
    'id': u.id,
    'name': u.name,
    'color': u.color,
    'created_at': u.createdAt,
    'words_per_session': u.wordsPerSession === undefined ? 0 : u.wordsPerSession,
    'max_sessions_per_day': u.maxSessionsPerDay === undefined ? 0 : u.maxSessionsPerDay,
    // pause_new_ratio 是移除暂停新词功能后遗留的死列：模型中已无对应字段，恒写 0，仅为列清单与 DDL 对齐
    'pause_new_ratio': 0,
    'recall_seconds': u.recallSeconds === undefined ? DEFAULT_RECALL_SECONDS : u.recallSeconds,
    'tts_rate': u.ttsRate === undefined ? 0 : u.ttsRate,
    'tts_person': u.ttsPerson === undefined ? 0 : u.ttsPerson,
    'new_words_per_day': u.newWordsPerDay === undefined ? -1 : u.newWordsPerDay,
    'phoneme_enabled': u.phonemeEnabled === undefined ? -1 : (u.phonemeEnabled ? 1 : 0),
    'phonemes_per_day': u.phonemesPerDay === undefined ? -1 : u.phonemesPerDay,
    // 学习卡默认状态：-1 表示未设置（读取时回退设备级默认），0/1 表示用户自己的取值
    'study_meaning_expanded': u.studyMeaningExpanded === undefined ? -1 : (u.studyMeaningExpanded ? 1 : 0),
    'study_ipa_expanded': u.studyIpaExpanded === undefined ? -1 : (u.studyIpaExpanded ? 1 : 0),
    'auto_speak_on_card': u.autoSpeakOnCard === undefined ? -1 : (u.autoSpeakOnCard ? 1 : 0),
    'show_meaning_cn': u.showMeaningCn === undefined ? -1 : (u.showMeaningCn ? 1 : 0),
    // 学习策略五项：'' / -1 表示未设置（读取时回退设备级默认）
    'consolidation_mode': u.consolidationMode === undefined ? '' : u.consolidationMode,
    'consolidation_size': u.consolidationSize === undefined ? -1 : u.consolidationSize,
    'pool_multiplier': u.poolMultiplier === undefined ? -1 : u.poolMultiplier,
    'nearing_progress': u.nearingProgress === undefined ? -1 : u.nearingProgress,
    'refill_spot_percent': u.refillSpotPercent === undefined ? -1 : u.refillSpotPercent,
    // 隐藏题型：'' 表示未设置（读取时回退设备级默认），非空为逗号分隔的题型列表
    // '' = 未设置（回退设备级默认）；'-' = 用户显式「全部启用」；其余为逗号分隔的隐藏题型
    'disabled_quiz_types': u.disabledQuizTypes === undefined ? ''
      : (u.disabledQuizTypes.length === 0 ? '-' : u.disabledQuizTypes.join(','))
  };
}

export const PINNED_COLUMNS: string[] = ['user_id', 'word', 'ord'];

export function pinnedRow(userId: string, word: string, ord: number): Record<string, string | number> {
  return {
    'user_id': userId,
    'word': word,
    'ord': ord
  };
}

export const LIBRARY_COLUMNS: string[] = ['id', 'user_id', 'name', 'ord'];

export function libraryRow(lib: Library): Record<string, string | number> {
  return {
    'id': lib.id,
    'user_id': lib.userId,
    'name': lib.name,
    // ord 列现存但从未被读写，词库顺序靠加载顺序表达；保留只为列清单与 DDL 对齐
    'ord': 0
  };
}

export const UNIT_COLUMNS: string[] = ['id', 'library_id', 'title', 'ord'];

export function unitRow(libraryId: string, unit: Unit, ord: number): Record<string, string | number> {
  return {
    'id': unit.id,
    'library_id': libraryId,
    'title': unit.title,
    'ord': ord
  };
}

export const UNIT_WORD_COLUMNS: string[] = ['unit_id', 'word', 'ord'];

export function unitWordRow(unitId: string, word: string, ord: number): Record<string, string | number> {
  return {
    'unit_id': unitId,
    'word': word,
    'ord': ord
  };
}

export const ITEM_STATE_COLUMNS: string[] = [
  'user_id', 'word_key', 'pass_days', 'last_pass_day', 'show_count', 'last_at',
  'created_day', 'error_count', 'correct_streak', 'correct_count', 'wrong_streak',
  'no_pass_streak', 'round_success', 'round_fail', 'last_decay_day',
  'day_practice_day', 'day_practice_count', 'day_practice_mark', 'learn_start_day',
  'day_round_day', 'day_round_count', 'day_rounds_won', 'day_rounds_lost', 'day_last_round_failed',
  'graduation_score', 'is_new'
];

export function itemStateRow(s: ItemState): Record<string, string | number> {
  return {
    'user_id': s.userId,
    'word_key': s.wordKey,
    'pass_days': s.passDays,
    'last_pass_day': s.lastPassDay,
    'show_count': s.showCount,
    'last_at': s.lastAt,
    'created_day': s.createdDay,
    'error_count': s.errorCount === undefined ? 0 : s.errorCount,
    'correct_streak': s.correctStreak === undefined ? 0 : s.correctStreak,
    'correct_count': s.correctCount === undefined ? 0 : s.correctCount,
    'wrong_streak': s.wrongStreak === undefined ? 0 : s.wrongStreak,
    'no_pass_streak': s.noPassStreak === undefined ? 0 : s.noPassStreak,
    'round_success': s.roundSuccess === undefined ? 0 : s.roundSuccess,
    'round_fail': s.roundFail === undefined ? 0 : s.roundFail,
    'last_decay_day': s.lastDecayDay === undefined ? '' : s.lastDecayDay,
    'day_practice_day': s.dayPracticeDay === undefined ? '' : s.dayPracticeDay,
    'day_practice_count': s.dayPracticeCount === undefined ? 0 : s.dayPracticeCount,
    'day_practice_mark': s.dayPracticeMark === undefined ? -1 : s.dayPracticeMark,
    'learn_start_day': s.learnStartDay === undefined ? '' : s.learnStartDay,
    'day_round_day': s.dayRoundDay === undefined ? '' : s.dayRoundDay,
    'day_round_count': s.dayRoundCount === undefined ? 0 : s.dayRoundCount,
    'day_rounds_won': s.dayRoundsWon === undefined ? 0 : s.dayRoundsWon,
    'day_rounds_lost': s.dayRoundsLost === undefined ? 0 : s.dayRoundsLost,
    'day_last_round_failed': s.dayLastRoundFailed === undefined ? 0 : s.dayLastRoundFailed,
    'graduation_score': s.graduationScore === undefined ? 0 : s.graduationScore,
    'is_new': s.isNew === undefined ? 0 : s.isNew
  };
}

export const TYPE_SCORE_COLUMNS: string[] = [
  'user_id', 'word_key', 'type', 'score', 'pass_day', 'pass_count', 'fallback_count', 'last_pass_day',
  'practice_count'
];

export function typeScoreRow(s: TypeScore): Record<string, string | number> {
  return {
    'user_id': s.userId,
    'word_key': s.wordKey,
    'type': s.type,
    'score': s.score,
    'pass_day': s.passDay,
    'pass_count': s.passCount,
    'fallback_count': s.fallbackCount,
    'last_pass_day': s.lastPassDay,
    'practice_count': s.practiceCount === undefined ? 0 : s.practiceCount
  };
}

export const PHONEME_STATE_COLUMNS: string[] = [
  'user_id', 'symbol', 'score', 'show_count', 'last_at', 'last_result', 'error_count',
  'correct_streak', 'correct_count', 'wrong_streak', 'study_days', 'day_round_day', 'day_round_count',
  'day_practice_day', 'day_practice_count', 'day_practice_mark'
];

export function phonemeStateRow(s: PhonemeState): Record<string, string | number> {
  return {
    'user_id': s.userId,
    'symbol': s.symbol,
    'score': s.score,
    'show_count': s.showCount,
    'last_at': s.lastAt,
    'last_result': s.lastResult,
    'error_count': s.errorCount === undefined ? 0 : s.errorCount,
    'correct_streak': s.correctStreak === undefined ? 0 : s.correctStreak,
    'correct_count': s.correctCount === undefined ? 0 : s.correctCount,
    'wrong_streak': s.wrongStreak === undefined ? 0 : s.wrongStreak,
    'study_days': s.studyDays === undefined ? 0 : s.studyDays,
    'day_round_day': s.dayRoundDay === undefined ? '' : s.dayRoundDay,
    'day_round_count': s.dayRoundCount === undefined ? 0 : s.dayRoundCount,
    'day_practice_day': s.dayPracticeDay === undefined ? '' : s.dayPracticeDay,
    'day_practice_count': s.dayPracticeCount === undefined ? 0 : s.dayPracticeCount,
    'day_practice_mark': s.dayPracticeMark === undefined ? -1 : s.dayPracticeMark
  };
}

export const GRADUATED_WORD_COLUMNS: string[] = [
  'user_id', 'word_key', 'graduated', 'five_types_done_at', 'graduated_at', 'check_count',
  'last_check_at', 'last_check_type', 'pending_recheck', 'fail_count', 'error_count',
  'correct_streak', 'correct_count', 'wrong_streak',
  'day_practice_day', 'day_practice_count', 'day_practice_mark', 'graduate_count', 'graduation_score',
  'last_at'
];

export function graduatedWordRow(g: GraduatedWord): Record<string, string | number> {
  return {
    'user_id': g.userId,
    'word_key': g.wordKey,
    'graduated': g.graduated,
    'five_types_done_at': g.fiveTypesDoneAt,
    'graduated_at': g.graduatedAt,
    'check_count': g.checkCount,
    'last_check_at': g.lastCheckAt,
    'last_check_type': g.lastCheckType,
    'pending_recheck': g.pendingRecheck,
    'fail_count': g.failCount,
    'error_count': g.errorCount === undefined ? 0 : g.errorCount,
    'correct_streak': g.correctStreak === undefined ? 0 : g.correctStreak,
    'correct_count': g.correctCount === undefined ? 0 : g.correctCount,
    'wrong_streak': g.wrongStreak === undefined ? 0 : g.wrongStreak,
    'day_practice_day': g.dayPracticeDay === undefined ? '' : g.dayPracticeDay,
    'day_practice_count': g.dayPracticeCount === undefined ? 0 : g.dayPracticeCount,
    'day_practice_mark': g.dayPracticeMark === undefined ? -1 : g.dayPracticeMark,
    'graduate_count': g.graduateCount === undefined ? 0 : g.graduateCount,
    'graduation_score': g.graduationScore === undefined ? 0 : g.graduationScore,
    'last_at': g.lastAt === undefined ? 0 : g.lastAt
  };
}

export const DAY_COLUMNS: string[] = [
  'user_id', 'date', 'sessions', 'rounds', 'study_rounds', 'new_introduced', 'phonemes',
  'phonemes_shown', 'phonemes_settled', 'pool_words', 'pool_phonemes', 'pool_ready', 'type_volumes'
];

export function dayRow(d: DayState): Record<string, string | number> {
  return {
    'user_id': d.userId,
    'date': d.date,
    'sessions': d.sessions,
    'rounds': d.rounds,
    'study_rounds': d.studyRounds,
    'new_introduced': d.newIntroduced,
    'phonemes': symbolListText(d.phonemes),
    'phonemes_shown': symbolListText(d.phonemesShown),
    'phonemes_settled': d.phonemesSettled === undefined ? 0 : d.phonemesSettled,
    'pool_words': symbolListText(d.poolWords === undefined ? [] : d.poolWords),
    'pool_phonemes': symbolListText(d.poolPhonemes === undefined ? [] : d.poolPhonemes),
    'pool_ready': d.poolReady === undefined ? 0 : d.poolReady,
    'type_volumes': d.typeVolumes === undefined ? '' : d.typeVolumes
  };
}

export const DAY_SCORE_COLUMNS: string[] = [
  'user_id', 'day', 'kind', 'item_key', 'type', 'correct', 'wrong', 'settled', 'round_index'
];

export function dayScoreRow(s: DayScore): Record<string, string | number> {
  return {
    'user_id': s.userId,
    'day': s.day,
    'kind': s.kind,
    'item_key': s.itemKey,
    'type': s.type,
    'correct': s.correct,
    'wrong': s.wrong,
    'settled': s.settled,
    'round_index': s.roundIndex === undefined ? 0 : s.roundIndex
  };
}

export const ROUND_LOG_COLUMNS: string[] = ['id', 'user_id', 'started_at', 'items'];

export function roundLogRow(r: RoundLog): Record<string, string | number> {
  return {
    'id': r.id,
    'user_id': r.userId,
    'started_at': r.startedAt,
    'items': JSON.stringify(r.items)
  };
}

export const CURSOR_COLUMNS: string[] = ['user_id', 'library_id', 'unit_id', 'updated_at'];

export function cursorRow(c: Cursor): Record<string, string | number> {
  return {
    'user_id': c.userId,
    'library_id': c.libraryId,
    'unit_id': c.unitId,
    'updated_at': c.updatedAt
  };
}

export const CLEANUP_DONE_COLUMNS: string[] = ['word_key'];

export function cleanupDoneRow(wordKey: string): Record<string, string | number> {
  return { 'word_key': wordKey };
}

export const MILESTONE_COLUMNS: string[] = ['key'];

export function milestoneRow(key: string): Record<string, string | number> {
  return { 'key': key };
}

export const MESSAGE_COLUMNS: string[] = ['id', 'user_id', 'kind', 'title', 'body', 'created_at', 'read_flag'];

export function messageRow(m: AppMessage): Record<string, string | number> {
  return {
    'id': m.id,
    'user_id': m.userId,
    'kind': m.kind,
    'title': m.title,
    'body': m.body,
    'created_at': m.createdAt,
    'read_flag': m.read ? 1 : 0
  };
}

export function rowCells(columns: string[], row: Record<string, string | number>): string[] {
  const cells: string[] = [];
  for (const column of columns) {
    const value = row[column];
    cells.push(value === undefined ? '' : `${value}`);
  }
  return cells;
}
