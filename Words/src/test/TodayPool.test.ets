import { describe, expect, it } from '@ohos/hypium';
import { AppState, CardTarget, GraduatedWord, ItemState, createEmptyState } from '../main/ets/model/Models';
import {
  POOL_ALL,
  POOL_ERROR,
  POOL_OTHER,
  POOL_SOURCE_PHONEME,
  POOL_SOURCE_RECHECK,
  POOL_SOURCE_SPOT,
  POOL_SOURCE_UNFINISHED,
  PoolEntry,
  filterEntries,
  graduatedToday,
  poolEntries,
  sortEntries
} from '../main/ets/logic/TodayPool';

const USER = 'u1';
const DAY_MS = 24 * 60 * 60 * 1000;
const DAY_START = 1_000_000;
const DAY_END = DAY_START + DAY_MS;

function item(word: string, lastAt: number, errorCount: number): ItemState {
  return {
    userId: USER,
    wordKey: word,
    passDays: 0,
    lastPassDay: '',
    showCount: 1,
    lastAt: lastAt,
    createdDay: '2026-01-02',
    errorCount: errorCount,
    correctStreak: 0, correctCount: 0, wrongStreak: 0
  };
}

function graduated(word: string, graduatedAt: number, lastCheckAt: number, pending: number,
  errorCount: number, graduatedFlag: number = 1): GraduatedWord {
  return {
    userId: USER,
    wordKey: word,
    graduated: graduatedFlag,
    fiveTypesDoneAt: graduatedAt,
    graduatedAt: graduatedAt,
    checkCount: 1,
    lastCheckAt: lastCheckAt,
    lastCheckType: 'meaning',
    pendingRecheck: pending,
    failCount: pending,
    errorCount: errorCount,
    correctStreak: 0, correctCount: 0, wrongStreak: 0
  };
}

function baseState(): AppState {
  const state = createEmptyState();
  state.itemStates = [
    item('apple', DAY_START + 500, 0),
    item('zebra', 0, 2)
  ];
  state.graduatedWords = [
    graduated('cat', DAY_START - 1000, DAY_START + 200, 0, 1),
    graduated('dog', DAY_START - 9000, DAY_START - 5000, 1, 0),
    graduated('fox', 0, 0, 0, 0, 0),
    graduated('bird', DAY_START + 50, 0, 0, 0),
    graduated('wolf', DAY_END, DAY_END, 0, 0)
  ];
  return state;
}

function sources(entries: PoolEntry[]): string[] {
  return entries.map((entry: PoolEntry) => entry.source).sort();
}

export default function todayPoolTest() {
  describe('TodayPool', () => {
    it('collects_four_sources', 0, () => {
      const state = baseState();
      const entries = poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END);
      expect(entries.length).assertEqual(5);
      const list = sources(entries);
      expect(list.includes(POOL_SOURCE_SPOT)).assertTrue();
      expect(list.includes(POOL_SOURCE_RECHECK)).assertTrue();
      expect(list.includes(POOL_SOURCE_PHONEME)).assertTrue();
      expect(list.includes(POOL_SOURCE_UNFINISHED)).assertTrue();
    });

    it('drops_items_outside_the_window', 0, () => {
      const state = baseState();
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const keys = entries.map((entry: PoolEntry) => entry.key);
      // fox 未毕业、bird 与 wolf 今天没被抽查过 → 都不进池
      expect(keys.includes('fox')).assertFalse();
      expect(keys.includes('bird')).assertFalse();
      expect(keys.includes('wolf')).assertFalse();
    });

    it('keeps_one_entry_per_kind_and_key', 0, () => {
      const state = baseState();
      // 人为制造脏数据：抽查过的词又出现在 item_state 里
      state.itemStates.push(item('cat', DAY_START + 900, 0));
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(entries.length).assertEqual(4);
      const cat = entries.find((entry: PoolEntry) => entry.key === 'cat');
      if (cat) {
        expect(cat.source).assertEqual(POOL_SOURCE_SPOT);
      }
    });

    it('ignores_other_users', 0, () => {
      const state = baseState();
      state.itemStates.push({
        userId: 'u2', wordKey: 'yak', passDays: 0, lastPassDay: '', showCount: 1,
        lastAt: DAY_START + 1, createdDay: '', errorCount: 0, correctStreak: 0, correctCount: 0, wrongStreak: 0
      });
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(entries.some((entry: PoolEntry) => entry.key === 'yak')).assertFalse();
    });

    it('sorts_by_last_seen_with_new_items_last', 0, () => {
      const state = baseState();
      const sorted = sortEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END),
        POOL_ALL, []);
      expect(sorted[0].key).assertEqual('apple');
      expect(sorted[1].key).assertEqual('cat');
      // lastAt 为 0 的项排在所有已学项之后
      const rankOfAɪ = sorted.findIndex((entry: PoolEntry) => entry.key === 'aɪ');
      const rankOfDog = sorted.findIndex((entry: PoolEntry) => entry.key === 'dog');
      expect(rankOfAɪ > rankOfDog).assertTrue();
    });

    it('sorts_errors_by_count_desc', 0, () => {
      const state = baseState();
      const errors = sortEntries(
        filterEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END), POOL_ERROR),
        POOL_ERROR, []);
      expect(errors.length).assertEqual(2);
      expect(errors[0].key).assertEqual('zebra');
      expect(errors[0].errorCount).assertEqual(2);
      expect(errors[1].key).assertEqual('cat');
    });

    it('other_filter_excludes_errors', 0, () => {
      const state = baseState();
      const other = filterEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END), POOL_OTHER);
      expect(other.length).assertEqual(3);
      for (const entry of other) {
        expect(entry.errorCount).assertEqual(0);
      }
    });

    it('carries_error_and_correct_counts', 0, () => {
      const state = baseState();
      const apple = state.itemStates.find((row: ItemState) => row.wordKey === 'apple');
      if (apple) {
        apple.correctCount = 4;
      }
      const cat = state.graduatedWords.find((row: GraduatedWord) => row.wordKey === 'cat');
      if (cat) {
        cat.correctCount = 2;
      }
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const appleEntry = entries.find((entry: PoolEntry) => entry.key === 'apple');
      const catEntry = entries.find((entry: PoolEntry) => entry.key === 'cat');
      const zebraEntry = entries.find((entry: PoolEntry) => entry.key === 'zebra');
      if (appleEntry) {
        expect(appleEntry.correctCount).assertEqual(4);
        expect(appleEntry.errorCount).assertEqual(0);
      }
      if (catEntry) {
        expect(catEntry.correctCount).assertEqual(2);
        expect(catEntry.errorCount).assertEqual(1);
      }
      if (zebraEntry) {
        expect(zebraEntry.errorCount).assertEqual(2);
        expect(zebraEntry.correctCount).assertEqual(0);
      }
    });

    it('lists_todays_graduates_by_time', 0, () => {
      const state = baseState();
      state.graduatedWords.push(graduated('moon', DAY_START + 400, 0, 0, 0));
      const list = graduatedToday(state, USER, DAY_START, DAY_END);
      expect(list.length).assertEqual(2);
      expect(list[0].key).assertEqual('moon');
      expect(list[1].key).assertEqual('bird');
    });

    it('excludes_graduates_at_the_boundary', 0, () => {
      const state = baseState();
      const list = graduatedToday(state, USER, DAY_START, DAY_END);
      const keys = list.map((entry: CardTarget) => entry.key);
      expect(keys.includes('wolf')).assertFalse();
      expect(keys.includes('bird')).assertTrue();
    });
  });
}
