import { describe, expect, it } from '@ohos/hypium';
import { AppMessage, Cursor, DayScore, DayState, DEFAULT_RECALL_SECONDS, DictEntry, GraduatedWord, ItemKind, ItemState, Library, PhonemeState, RoundLog, TypeScore, Unit, UserProfile } from '../main/ets/model/Models';
import {
  DAY_COLUMNS,
  DAY_SCORE_COLUMNS,
  GRADUATED_WORD_COLUMNS,
  ITEM_STATE_COLUMNS,
  LIBRARY_COLUMNS,
  PHONEME_STATE_COLUMNS,
  PINNED_COLUMNS,
  TYPE_SCORE_COLUMNS,
  UNIT_COLUMNS,
  UNIT_WORD_COLUMNS,
  USER_COLUMNS,
  CLEANUP_DONE_COLUMNS,
  CURSOR_COLUMNS,
  MESSAGE_COLUMNS,
  MILESTONE_COLUMNS,
  ROUND_LOG_COLUMNS,
  dayRow,
  dayScoreRow,
  graduatedWordRow,
  itemStateRow,
  libraryRow,
  phonemeStateRow,
  pinnedRow,
  rowCells,
  typeScoreRow,
  unitRow,
  unitWordRow,
  userRow,
  cleanupDoneRow,
  cursorRow,
  messageRow,
  milestoneRow,
  roundLogRow
} from '../main/ets/data/RowShape';
import {
  DAY_DDL,
  DAY_SCORE_DDL,
  GRADUATED_WORD_DDL,
  ITEM_STATE_DDL,
  LIBRARY_DDL,
  PHONEME_STATE_DDL,
  PINNED_DDL,
  TYPE_SCORE_DDL,
  UNIT_DDL,
  UNIT_WORD_DDL,
  USER_DDL,
  CLEANUP_DONE_DDL,
  CURSOR_DDL,
  DICT_EDIT_DDL,
  MESSAGE_DDL,
  MILESTONE_DDL,
  ROUND_LOG_DDL,
  USER_WORD_DDL
} from '../main/ets/data/TableDdl';
import { DICT_COLUMNS, dictRowOf } from '../main/ets/data/DictRow';

// 从 CREATE TABLE 里取列名：先切掉 PRIMARY KEY 子句，再取括号内按逗号分段的第一个词
function ddlColumns(ddl: string): string[] {
  const primary = ddl.indexOf('PRIMARY');
  const body = primary > 0 ? ddl.substring(0, primary) : ddl;
  const open = body.indexOf('(');
  let inner = body.substring(open + 1).trim();
  if (inner.endsWith(',')) {
    inner = inner.substring(0, inner.length - 1);
  }
  const names: string[] = [];
  for (const part of inner.split(',')) {
    const name = part.trim().split(' ')[0];
    if (name.length > 0) {
      names.push(name);
    }
  }
  return names;
}

function sorted(list: string[]): string[] {
  return list.slice().sort();
}

function item(): ItemState {
  return {
    userId: 'u1',
    wordKey: 'apple',
    passDays: 1,
    lastPassDay: '2026-01-01',
    showCount: 2,
    lastAt: 10,
    createdDay: '2026-01-01',
    errorCount: 3,
    correctStreak: 1, correctCount: 0, wrongStreak: 0
  };
}

function user(): UserProfile {
  return {
    id: 'u1',
    name: 'Han',
    color: '#4a90d9',
    createdAt: 1700000000000,
    wordsPerSession: 20,
    maxSessionsPerDay: 3,
    newWordsPerDay: 5,
    phonemeEnabled: true,
    phonemesPerDay: 2,
    recallSeconds: 30,
    ttsRate: 1,
    ttsPerson: 1
  };
}

function graduated(): GraduatedWord {
  return {
    userId: 'u1',
    wordKey: 'apple',
    graduated: 1,
    fiveTypesDoneAt: 5,
    graduatedAt: 6,
    checkCount: 1,
    lastCheckAt: 7,
    lastCheckType: 'meaning',
    pendingRecheck: 0,
    failCount: 1,
    errorCount: 2,
    correctStreak: 0, correctCount: 0, wrongStreak: 0
  };
}

function library(): Library {
  return {
    id: 'l1',
    userId: 'u1',
    name: 'Level 1',
    units: [{ id: 'n1', title: 'Unit 1', words: ['apple'] }]
  };
}

function unit(): Unit {
  return { id: 'n1', title: 'Unit 1', words: ['apple'] };
}

function roundLog(): RoundLog {
  return {
    id: 'r1',
    userId: 'u1',
    startedAt: 9,
    items: [{ kind: ItemKind.WORD, key: 'apple' }]
  };
}

function cursor(): Cursor {
  return { userId: 'u1', libraryId: 'l1', unitId: 'n1', updatedAt: 13 };
}

function appMessage(): AppMessage {
  return { id: 'm1', kind: 'review', userId: 'u1', title: 'Review', body: 'Tap to review', createdAt: 12,
    read: false };
}

function dictEntry(): DictEntry {
  return {
    word: 'apple',
    ipa: '/ˈæp.əl/',
    ipaUs: '/ˈæp.əl/',
    pos: 'n.',
    meaning: 'a fruit',
    meaningCn: '苹果',
    example: 'I ate an apple.',
    builtin: false
  };
}

function typeScore(): TypeScore {
  return {
    userId: 'u1',
    wordKey: 'apple',
    type: 'meaning',
    score: 2.5,
    passDay: '2026-01-02',
    passCount: 1,
    fallbackCount: 0,
    lastPassDay: '2026-01-02'
  };
}

function dayScore(): DayScore {
  return {
    userId: 'u1',
    day: '2026-01-02',
    kind: 'word',
    itemKey: 'apple',
    type: 'meaning',
    correct: 3,
    wrong: 1,
    settled: 0
  };
}

function phoneme(): PhonemeState {
  return {
    userId: 'u1',
    symbol: 'aɪ',
    score: 3,
    showCount: 4,
    lastAt: 11,
    lastResult: 1,
    errorCount: 1,
    correctStreak: 2, correctCount: 0, wrongStreak: 0,
    studyDays: 9
  };
}

function day(): DayState {
  return {
    key: 'u1|2026-01-01',
    userId: 'u1',
    date: '2026-01-01',
    sessions: 1,
    rounds: 2,
    studyRounds: 1,
    newIntroduced: 0,
    phonemes: ['aɪ', 'iː'],
    phonemesShown: ['aɪ'],
    phonemesSettled: 0
  };
}

export default function rowConsistencyTest() {
  describe('RowShape', () => {
    it('user_row_covers_every_column', 0, () => {
      const row = userRow(user());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(USER_COLUMNS).join(','));
      expect(USER_COLUMNS.length).assertEqual(ddlColumns(USER_DDL).length);
      expect(sorted(USER_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(USER_DDL)).join(','));
      for (const column of USER_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('user_row_fills_undefined_fields_with_persisted_defaults', 0, () => {
      const minimal = JSON.parse('{"id":"u1","name":"Han","color":"#fff","createdAt":7}') as UserProfile;
      const row = userRow(minimal);
      expect(row['words_per_session']).assertEqual(0);
      expect(row['recall_seconds']).assertEqual(DEFAULT_RECALL_SECONDS);
      expect(row['new_words_per_day']).assertEqual(-1);
      expect(row['phoneme_enabled']).assertEqual(-1);
      expect(row['phonemes_per_day']).assertEqual(-1);
      // 遗留死列：模型无对应字段，恒为 0，保证与 DDL 列数对齐
      expect(row['pause_new_ratio']).assertEqual(0);
    });

    it('type_score_row_covers_every_column', 0, () => {
      const row = typeScoreRow(typeScore());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(TYPE_SCORE_COLUMNS).join(','));
      expect(TYPE_SCORE_COLUMNS.length).assertEqual(ddlColumns(TYPE_SCORE_DDL).length);
      expect(sorted(TYPE_SCORE_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(TYPE_SCORE_DDL)).join(','));
      for (const column of TYPE_SCORE_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('day_score_row_covers_every_column', 0, () => {
      const row = dayScoreRow(dayScore());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(DAY_SCORE_COLUMNS).join(','));
      expect(DAY_SCORE_COLUMNS.length).assertEqual(ddlColumns(DAY_SCORE_DDL).length);
      expect(sorted(DAY_SCORE_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(DAY_SCORE_DDL)).join(','));
      for (const column of DAY_SCORE_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    // 轮次必须落库：同一词同一题型在不同轮次是两行，丢了这一列重启后会合并
    it('day_score_row_carries_round_index', 0, () => {
      const score = dayScore();
      score.roundIndex = 3;
      expect(dayScoreRow(score)['round_index']).assertEqual(3);
      const noRound = dayScore();
      expect(dayScoreRow(noRound)['round_index']).assertEqual(0);
    });

    it('pinned_row_covers_every_column', 0, () => {
      const row = pinnedRow('u1', 'apple', 0);
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(PINNED_COLUMNS).join(','));
      expect(PINNED_COLUMNS.length).assertEqual(ddlColumns(PINNED_DDL).length);
      expect(sorted(PINNED_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(PINNED_DDL)).join(','));
      for (const column of PINNED_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('library_row_covers_every_column', 0, () => {
      const row = libraryRow(library());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(LIBRARY_COLUMNS).join(','));
      expect(LIBRARY_COLUMNS.length).assertEqual(ddlColumns(LIBRARY_DDL).length);
      expect(sorted(LIBRARY_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(LIBRARY_DDL)).join(','));
      for (const column of LIBRARY_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('unit_row_covers_every_column', 0, () => {
      const row = unitRow('l1', unit(), 0);
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(UNIT_COLUMNS).join(','));
      expect(UNIT_COLUMNS.length).assertEqual(ddlColumns(UNIT_DDL).length);
      expect(sorted(UNIT_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(UNIT_DDL)).join(','));
      for (const column of UNIT_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('unit_word_row_covers_every_column', 0, () => {
      const row = unitWordRow('n1', 'apple', 0);
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(UNIT_WORD_COLUMNS).join(','));
      expect(UNIT_WORD_COLUMNS.length).assertEqual(ddlColumns(UNIT_WORD_DDL).length);
      expect(sorted(UNIT_WORD_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(UNIT_WORD_DDL)).join(','));
      for (const column of UNIT_WORD_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('round_log_row_covers_every_column', 0, () => {
      const row = roundLogRow(roundLog());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(ROUND_LOG_COLUMNS).join(','));
      expect(ROUND_LOG_COLUMNS.length).assertEqual(ddlColumns(ROUND_LOG_DDL).length);
      expect(sorted(ROUND_LOG_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(ROUND_LOG_DDL)).join(','));
      expect(row['items']).assertEqual('[{"kind":"word","key":"apple"}]');
    });

    it('cursor_row_covers_every_column', 0, () => {
      const row = cursorRow(cursor());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(CURSOR_COLUMNS).join(','));
      expect(CURSOR_COLUMNS.length).assertEqual(ddlColumns(CURSOR_DDL).length);
      expect(sorted(CURSOR_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(CURSOR_DDL)).join(','));
    });

    it('cleanup_done_row_covers_every_column', 0, () => {
      const row = cleanupDoneRow('apple');
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(CLEANUP_DONE_COLUMNS).join(','));
      expect(CLEANUP_DONE_COLUMNS.length).assertEqual(ddlColumns(CLEANUP_DONE_DDL).length);
      expect(sorted(CLEANUP_DONE_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(CLEANUP_DONE_DDL)).join(','));
    });

    it('milestone_row_covers_every_column', 0, () => {
      const row = milestoneRow('streak7');
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(MILESTONE_COLUMNS).join(','));
      expect(MILESTONE_COLUMNS.length).assertEqual(ddlColumns(MILESTONE_DDL).length);
      expect(sorted(MILESTONE_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(MILESTONE_DDL)).join(','));
    });

    it('message_row_covers_every_column', 0, () => {
      const row = messageRow(appMessage());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(MESSAGE_COLUMNS).join(','));
      expect(MESSAGE_COLUMNS.length).assertEqual(ddlColumns(MESSAGE_DDL).length);
      expect(sorted(MESSAGE_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(MESSAGE_DDL)).join(','));
      expect(row['read_flag']).assertEqual(0);
    });

    it('dict_row_covers_every_column', 0, () => {
      const row = dictRowOf(dictEntry());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(DICT_COLUMNS).join(','));
      // user_word 与 dict_edit 列结构相同，一条用例同时守卫两边
      expect(DICT_COLUMNS.length).assertEqual(ddlColumns(USER_WORD_DDL).length);
      expect(sorted(DICT_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(USER_WORD_DDL)).join(','));
      expect(sorted(DICT_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(DICT_EDIT_DDL)).join(','));
    });

    it('item_state_row_covers_every_column', 0, () => {
      const row = itemStateRow(item());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(ITEM_STATE_COLUMNS).join(','));
      expect(ITEM_STATE_COLUMNS.length).assertEqual(ddlColumns(ITEM_STATE_DDL).length);
      expect(sorted(ITEM_STATE_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(ITEM_STATE_DDL)).join(','));
      for (const column of ITEM_STATE_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('phoneme_state_row_covers_every_column', 0, () => {
      const row = phonemeStateRow(phoneme());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(PHONEME_STATE_COLUMNS).join(','));
      expect(PHONEME_STATE_COLUMNS.length).assertEqual(ddlColumns(PHONEME_STATE_DDL).length);
      expect(sorted(PHONEME_STATE_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(PHONEME_STATE_DDL)).join(','));
      for (const column of PHONEME_STATE_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('graduated_word_row_covers_every_column', 0, () => {
      const row = graduatedWordRow(graduated());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(GRADUATED_WORD_COLUMNS).join(','));
      expect(GRADUATED_WORD_COLUMNS.length).assertEqual(ddlColumns(GRADUATED_WORD_DDL).length);
      expect(sorted(GRADUATED_WORD_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(GRADUATED_WORD_DDL)).join(','));
      for (const column of GRADUATED_WORD_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('day_row_covers_every_column', 0, () => {
      const row = dayRow(day());
      expect(sorted(Object.keys(row)).join(',')).assertEqual(sorted(DAY_COLUMNS).join(','));
      expect(DAY_COLUMNS.length).assertEqual(ddlColumns(DAY_DDL).length);
      expect(sorted(DAY_COLUMNS).join(',')).assertEqual(sorted(ddlColumns(DAY_DDL)).join(','));
      for (const column of DAY_COLUMNS) {
        expect(row[column] === undefined).assertFalse();
      }
    });

    it('keeps_field_order_for_signatures', 0, () => {
      const cells = rowCells(ITEM_STATE_COLUMNS, itemStateRow(item()));
      expect(cells.length).assertEqual(ITEM_STATE_COLUMNS.length);
      // 列清单顺序即签名顺序，改动顺序会让所有行判定为"变了"，必须是有意的
      expect(cells[0]).assertEqual('u1');
      expect(cells[1]).assertEqual('apple');
      expect(cells[7]).assertEqual('3');
      expect(cells[8]).assertEqual('1');
    });

    it('serializes_day_phonemes_as_json', 0, () => {
      const row = dayRow(day());
      expect(row['phonemes']).assertEqual('["aɪ","iː"]');
      expect(row['phonemes_shown']).assertEqual('["aɪ"]');
    });

    it('falls_back_to_zero_for_missing_fields', 0, () => {
      // 模拟旧存档：没有新增字段，靠 JSON 解析绕过必需字段的编译检查
      const legacy = JSON.parse('{"userId":"u1","wordKey":"apple","passDays":0,' +
        '"lastPassDay":"","showCount":0,"lastAt":0,"createdDay":""}') as ItemState;
      const row = itemStateRow(legacy);
      expect(row['error_count']).assertEqual(0);
      expect(row['correct_streak']).assertEqual(0);
    });
  });
}
