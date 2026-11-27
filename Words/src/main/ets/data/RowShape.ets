import { DayState, GraduatedWord, ItemState, PhonemeState } from '../model/Models';

// 行形状与列清单同源：增量同步的签名与写库 bucket 都从这里派生。
// 只加列不改这里 = 每次落盘把新列重置为默认值，且编译器不会报错；
// RowConsistency 单测会同时比对"行 key === 列清单"和"列清单 === DDL 列数"。
// 注意：ArkTS 的对象字面量必须用带引号的键才能对应 Record 的下标签名。
function symbolListText(list: string[]): string {
  return JSON.stringify(Array.isArray(list) ? list : []);
}

export const ITEM_STATE_COLUMNS: string[] = [
  'user_id', 'word_key', 'pass_days', 'last_pass_day', 'show_count', 'last_at', 'created_day',
  'error_count', 'correct_streak', 'correct_count', 'wrong_streak'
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
    'wrong_streak': s.wrongStreak === undefined ? 0 : s.wrongStreak
  };
}

export const PHONEME_STATE_COLUMNS: string[] = [
  'user_id', 'symbol', 'score', 'show_count', 'last_at', 'last_result', 'error_count',
  'correct_streak', 'correct_count', 'wrong_streak', 'study_days'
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
    'study_days': s.studyDays === undefined ? 0 : s.studyDays
  };
}

export const GRADUATED_WORD_COLUMNS: string[] = [
  'user_id', 'word_key', 'graduated', 'five_types_done_at', 'graduated_at', 'check_count',
  'last_check_at', 'last_check_type', 'pending_recheck', 'fail_count', 'error_count',
  'correct_streak', 'correct_count', 'wrong_streak'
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
    'wrong_streak': g.wrongStreak === undefined ? 0 : g.wrongStreak
  };
}

export const DAY_COLUMNS: string[] = [
  'user_id', 'date', 'sessions', 'rounds', 'study_rounds', 'new_introduced', 'phonemes',
  'phonemes_shown', 'phonemes_settled'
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
    'phonemes_settled': d.phonemesSettled === undefined ? 0 : d.phonemesSettled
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
