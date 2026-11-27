import { describe, expect, it } from '@ohos/hypium';
import { DayState, GraduatedWord, ItemState, PhonemeState } from '../main/ets/model/Models';
import {
  DAY_COLUMNS,
  GRADUATED_WORD_COLUMNS,
  ITEM_STATE_COLUMNS,
  PHONEME_STATE_COLUMNS,
  dayRow,
  graduatedWordRow,
  itemStateRow,
  phonemeStateRow,
  rowCells
} from '../main/ets/data/RowShape';
import {
  DAY_DDL,
  GRADUATED_WORD_DDL,
  ITEM_STATE_DDL,
  PHONEME_STATE_DDL
} from '../main/ets/data/TableDdl';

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
