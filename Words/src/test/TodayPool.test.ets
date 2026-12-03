import { describe, expect, it } from '@ohos/hypium';
import { AppState, CardTarget, GraduatedWord, ItemKind, ItemState, PhonemeState, TypeScore, createEmptyState } from '../main/ets/model/Models';
import { dayKeyOf, getDayState, reviewPendingCount } from '../main/ets/logic/Scheduler';
import { recordDayRound, countDailyPractice, tallyAttempt } from '../main/ets/logic/Score';
import {
  POOL_ALL,
  POOL_ERROR,
  POOL_GRADUATED,
  POOL_OTHER,
  POOL_SOURCE_GRAD_TODAY,
  POOL_SOURCE_PHONEME,
  POOL_SOURCE_RECHECK,
  POOL_SOURCE_SPOT,
  POOL_SOURCE_UNFINISHED,
  PoolEntry,
  filterByQuery,
  filterEntries,
  filterTargetsByQuery,
  matchesQuery,
  pendingProgressSpread,
  poolEntries,
  progressBucketIndex,
  realProgressOf,
  sortEntries
} from '../main/ets/logic/TodayPool';

const USER = 'u1';
const DAY_MS = 24 * 60 * 60 * 1000;
const DAY_START = 1_000_000;
const DAY_END = DAY_START + DAY_MS;

function item(word: string, lastAt: number, errorCount: number, roundFail: number = 0): ItemState {
  return {
    userId: USER,
    wordKey: word,
    passDays: 0,
    lastPassDay: '',
    showCount: 1,
    lastAt: lastAt,
    createdDay: '2026-01-02',
    errorCount: errorCount,
    correctStreak: 0, correctCount: 0, wrongStreak: 0,
    roundFail: roundFail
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

function phonemeState(symbol: string, score: number): PhonemeState {
  return {
    userId: USER,
    symbol: symbol,
    score: score,
    showCount: 1,
    lastAt: DAY_START + 100,
    lastResult: 1,
    errorCount: 0,
    correctStreak: 1,
    correctCount: 1,
    wrongStreak: 0,
    studyDays: 1
  };
}

function baseState(): AppState {
  const state = createEmptyState();
  state.itemStates = [
    item('apple', DAY_START + 500, 0, 1),
    item('zebra', 0, 2, 2)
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

function keys(entries: PoolEntry[]): string[] {
  return entries.map((entry: PoolEntry) => entry.key);
}

function ids(entries: PoolEntry[]): string[] {
  return entries.map((entry: PoolEntry) => `${entry.kind}|${entry.key}`).sort();
}

// 前 count 个启用题型记为已通过，其余未通过
function addPassedTypes(state: AppState, wordKey: string, count: number): void {
  const types: string[] = ['audio', 'meaning', 'spelling', 'sound', 'listen-spell', 'listen-word'];
  for (let i = 0; i < types.length; i++) {
    state.typeScores.push({
      userId: USER,
      wordKey: wordKey,
      type: types[i],
      score: i < count ? 5 : 0,
      passDay: i < count ? '2026-01-02' : '',
      passCount: i < count ? 1 : 0,
      fallbackCount: 0,
      lastPassDay: i < count ? '2026-01-02' : ''
    });
  }
}

export default function todayPoolTest() {
  describe('TodayPool', () => {
    it('collects_five_sources', 0, () => {
      const state = baseState();
      const entries = poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END);
      expect(entries.length).assertEqual(6);
      const list = sources(entries);
      expect(list.includes(POOL_SOURCE_SPOT)).assertTrue();
      expect(list.includes(POOL_SOURCE_RECHECK)).assertTrue();
      expect(list.includes(POOL_SOURCE_PHONEME)).assertTrue();
      expect(list.includes(POOL_SOURCE_UNFINISHED)).assertTrue();
      expect(list.includes(POOL_SOURCE_GRAD_TODAY)).assertTrue();
    });

    it('marks_todays_graduates', 0, () => {
      const state = baseState();
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const bird = entries.find((entry: PoolEntry) => entry.key === 'bird');
      if (bird) {
        expect(bird.source).assertEqual(POOL_SOURCE_GRAD_TODAY);
        expect(bird.graduatedAt).assertEqual(DAY_START + 50);
      }
    });

    it('drops_items_outside_the_window', 0, () => {
      const state = baseState();
      const list = keys(poolEntries(state, USER, [], DAY_START, DAY_END));
      // fox 未毕业、wolf 的毕业时刻正好落在窗口右端 → 都不进池；bird 当天毕业 → 进池
      expect(list.includes('fox')).assertFalse();
      expect(list.includes('wolf')).assertFalse();
      expect(list.includes('bird')).assertTrue();
    });

    it('keeps_one_entry_per_kind_and_key', 0, () => {
      const state = baseState();
      // 人为制造脏数据：抽查过的词又出现在 item_state 里
      state.itemStates.push(item('cat', DAY_START + 900, 0));
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(entries.length).assertEqual(5);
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

    it('progress_is_zero_for_new_words_and_full_for_graduates', 0, () => {
      const state = baseState();
      state.phonemeStates.push(phonemeState('aɪ', 2));
      const entries = poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END);
      const zebra = entries.find((entry: PoolEntry) => entry.key === 'zebra');
      if (zebra) {
        expect(zebra.progress).assertEqual(0);
      }
      // 音标进度 = 得分 / 5
      const sound = entries.find((entry: PoolEntry) => entry.key === 'aɪ');
      if (sound) {
        expect(Math.abs(sound.progress - 0.4) < 1e-6).assertTrue();
      }
      const bird = entries.find((entry: PoolEntry) => entry.key === 'bird');
      if (bird) {
        expect(bird.progress).assertEqual(1);
      }
    });

    // 进度取两个条件的短板：2/6 题型与 1/3 天 → 33%
    it('word_progress_counts_passed_types_and_days', 0, () => {
      const state = createEmptyState();
      const row = item('apple', DAY_START, 0);
      row.passDays = 1;
      state.itemStates.push(row);
      state.typeScores.push({
        userId: USER, wordKey: 'apple', type: 'audio', score: 5,
        passDay: '2026-01-02', passCount: 1, fallbackCount: 0, lastPassDay: '2026-01-02'
      });
      state.typeScores.push({
        userId: USER, wordKey: 'apple', type: 'meaning', score: 5,
        passDay: '2026-01-02', passCount: 1, fallbackCount: 0, lastPassDay: '2026-01-02'
      });
      const expected = 0.33;
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const apple = entries.find((entry: PoolEntry) => entry.key === 'apple');
      if (apple) {
        expect(Math.abs(apple.progress - expected) < 1e-6).assertTrue();
        expect(apple.days).assertEqual(1);
        expect(apple.requiredDays).assertEqual(3);
        expect(apple.typesPassed).assertEqual(2);
        expect(apple.typesRequired).assertEqual(6);
      }
    });

    // 当天已净胜但还没结算：预支 0.9 天，条子提前向前，但取不到整格
    it('day_won_adds_partial_credit', 0, () => {
      const state = createEmptyState();
      const row = item('apple', DAY_START, 0);
      row.passDays = 1;
      state.itemStates.push(row);
      addPassedTypes(state, 'apple', 6);
      const day = dayKeyOf(DAY_START);
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const before = entries.find((entry: PoolEntry) => entry.key === 'apple');
      // 仅仅 1 天：33%
      if (before) {
        expect(before.progress).assertEqual(0.33);
      }
      recordDayRound(row, day, true);
      const after = poolEntries(state, USER, [], DAY_START, DAY_END)
        .find((entry: PoolEntry) => entry.key === 'apple');
      // (1 + 0.9) / 3 = 0.633 → 63%，仍不到下一格 66%
      if (after) {
        expect(after.progress).assertEqual(0.63);
      }
    });

    // 天数占比是硬上限：3 天要求下 1 天最多 33%、2 天最多 66%，第 3 天才能满
    it('progress_never_exceeds_day_share', 0, () => {
      const state = createEmptyState();
      const one = item('one', DAY_START, 0);
      one.passDays = 1;
      const two = item('two', DAY_START, 0);
      two.passDays = 2;
      const three = item('three', DAY_START, 0);
      three.passDays = 3;
      state.itemStates.push(one);
      state.itemStates.push(two);
      state.itemStates.push(three);
      addPassedTypes(state, 'one', 6);
      addPassedTypes(state, 'two', 6);
      addPassedTypes(state, 'three', 6);
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const progressOf = (key: string): number => {
        const entry = entries.find((row: PoolEntry) => row.key === key);
        return entry === undefined ? -1 : entry.progress;
      };
      expect(progressOf('one')).assertEqual(0.33);
      expect(progressOf('two')).assertEqual(0.66);
      expect(progressOf('three')).assertEqual(1);
    });

    // 真实进度：分母是当天要学完的项目池（未毕业词 + 待补考 + 今日音标），分母去重，
    // 分子是池子里今天练过的项目，巩固/记录页/弱项练过也算
    it('real_progress_counts_items_practised_today', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const now = DAY_START + 500;
      const first = item('a', DAY_START + 10, 0);
      const second = item('b', DAY_START + 20, 0);
      const third = item('c', DAY_START + 30, 0);
      const old = item('old', DAY_START - DAY_MS, 0);
      state.itemStates.push(first);
      state.itemStates.push(second);
      state.itemStates.push(third);
      state.itemStates.push(old);
      expect(realProgressOf(state, USER, day, now).total).assertEqual(4);
      expect(realProgressOf(state, USER, day, now).percent).assertEqual(0);
      // 昨天练过不算今天
      countDailyPractice(old, dayKeyOf(DAY_START - DAY_MS), 1);
      expect(realProgressOf(state, USER, day, now).covered).assertEqual(0);
      // 今天练一个 → 25%
      countDailyPractice(first, day, 1);
      expect(realProgressOf(state, USER, day, now).percent).assertEqual(25);
      // 同一个词再练一轮也不多算
      countDailyPractice(first, day, 2);
      expect(realProgressOf(state, USER, day, now).covered).assertEqual(1);
      // 记录页/巩固这类不计轮次的练习也只写每日练次，照样计入
      countDailyPractice(second, day, -7);
      expect(realProgressOf(state, USER, day, now).percent).assertEqual(50);
      // 今日音标进分母
      const dayState = getDayState(state, USER, day);
      dayState.phonemes.push('aɪ');
      expect(realProgressOf(state, USER, day, now).total).assertEqual(5);
      expect(realProgressOf(state, USER, day, now).percent).assertEqual(40);
      // 音标练过（last_at 落在今天）就算分子
      state.phonemeStates.push(phonemeState('aɪ', 2));
      expect(realProgressOf(state, USER, day, now).percent).assertEqual(60);
      // 待补考的毕业词进池
      state.graduatedWords.push(graduated('r', 0, 0, 1, 0));
      expect(realProgressOf(state, USER, day, now).total).assertEqual(6);
      // 剩下的都练完 → 100%
      countDailyPractice(third, day, 1);
      countDailyPractice(old, day, 1);
      state.graduatedWords[state.graduatedWords.length - 1].lastCheckAt = DAY_START + 60;
      expect(realProgressOf(state, USER, day, now).percent).assertEqual(100);
      // 空池子不能除零
      const empty = realProgressOf(createEmptyState(), USER, day, now);
      expect(empty.total).assertEqual(0);
      expect(empty.percent).assertEqual(0);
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

    it('all_mode_sinks_graduates', 0, () => {
      const state = baseState();
      const sorted = sortEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END),
        POOL_ALL, []);
      expect(sorted[sorted.length - 1].key).assertEqual('bird');
      expect(sorted[0].key).assertEqual('apple');
    });

    it('sorts_errors_by_count_desc', 0, () => {
      const state = baseState();
      const errors = sortEntries(
        filterEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END), POOL_ERROR),
        POOL_ERROR, []);
      expect(errors.length).assertEqual(2);
      expect(errors[0].key).assertEqual('zebra');
      expect(errors[0].roundFail).assertEqual(2);
      expect(errors[1].key).assertEqual('apple');
    });

    it('other_filter_excludes_errors', 0, () => {
      const state = baseState();
      const other = filterEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END), POOL_OTHER);
      // 非当天毕业、非薄弱：两个抽查词 + 音标
      expect(other.length).assertEqual(3);
      for (const entry of other) {
        expect(entry.roundFail).assertEqual(0);
      }
      const list = keys(other);
      // 薄弱项与当天毕业的词都不在「其它」里
      expect(list.includes('apple')).assertFalse();
      expect(list.includes('zebra')).assertFalse();
      expect(list.includes('bird')).assertFalse();
      expect(list.includes('cat')).assertTrue();
    });

    it('other_filter_survives_negative_error_count', 0, () => {
      const state = baseState();
      state.itemStates.push(item('yak', DAY_START + 10, -1));
      const all = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(keys(filterEntries(all, POOL_OTHER)).includes('yak')).assertTrue();
      expect(keys(filterEntries(all, POOL_ERROR)).includes('yak')).assertFalse();
    });

    // 薄弱项：整轮做砸过（失败轮次 > 0）且毕业进度不到 50%
    it('weak_needs_round_failure_and_low_progress', 0, () => {
      const state = createEmptyState();
      const light = item('light', DAY_START, 0, 1);
      const advanced = item('advanced', DAY_START, 0, 1);
      advanced.passDays = 4;
      const clean = item('clean', DAY_START, 0, 0);
      state.itemStates.push(light);
      state.itemStates.push(advanced);
      state.itemStates.push(clean);
      addPassedTypes(state, 'advanced', 6);
      const all = poolEntries(state, USER, [], DAY_START, DAY_END);
      const weak = keys(filterEntries(all, POOL_ERROR));
      // 失败过一轮且进度为 0：算薄弱
      expect(weak.includes('light')).assertTrue();
      // 题型全过、学习天数满：进度接近 100%，不算薄弱
      expect(weak.includes('advanced')).assertFalse();
      // 从未失败：不算薄弱
      expect(weak.includes('clean')).assertFalse();
      // 互斥完备：非薄弱项必须落到「其它」里
      const other = keys(filterEntries(all, POOL_OTHER));
      expect(other.includes('light')).assertFalse();
      expect(other.includes('advanced')).assertTrue();
      expect(other.includes('clean')).assertTrue();
    });

    it('weak_includes_single_error_below_threshold', 0, () => {
      const state = createEmptyState();
      // 只错过一次、没有整轮失败，但进度远低于阈值 → 也算薄弱
      const miss = item('miss', DAY_START, 1, 0);
      state.itemStates.push(miss);
      const list = keys(filterEntries(poolEntries(state, USER, [], DAY_START, DAY_END), POOL_ERROR));
      expect(list.includes('miss')).assertTrue();
      // 进度达到阈值后不再算薄弱
      addPassedTypes(state, 'miss', 6);
      miss.passDays = 4;
      const after = keys(filterEntries(poolEntries(state, USER, [], DAY_START, DAY_END), POOL_ERROR));
      expect(after.includes('miss')).assertFalse();
    });

    it('review_pending_drops_after_answering', 0, () => {
      const state = createEmptyState();
      const old = item('old', DAY_START, 0);
      old.createdDay = '2026-01-01';
      state.itemStates.push(old);
      const now = new Date(2026, 0, 2, 12, 0, 0).getTime();
      expect(reviewPendingCount(state, USER, now)).assertEqual(1);
      // 作答一次后当天就不再算「没碰过」
      tallyAttempt(state, USER, '2026-01-02', 'word', 'old', 'meaning', true, 1);
      expect(reviewPendingCount(state, USER, now)).assertEqual(0);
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

    it('graduated_filter_sorts_by_graduation_desc', 0, () => {
      const state = baseState();
      state.graduatedWords.push(graduated('moon', DAY_START + 400, 0, 0, 0));
      const list = sortEntries(
        filterEntries(poolEntries(state, USER, [], DAY_START, DAY_END), POOL_GRADUATED),
        POOL_GRADUATED, []);
      expect(list.length).assertEqual(2);
      expect(list[0].key).assertEqual('moon');
      expect(list[1].key).assertEqual('bird');
    });

    it('excludes_graduates_at_the_boundary', 0, () => {
      const state = baseState();
      const list = keys(filterEntries(poolEntries(state, USER, [], DAY_START, DAY_END),
        POOL_GRADUATED));
      expect(list.includes('wolf')).assertFalse();
      expect(list.includes('bird')).assertTrue();
    });

    it('filters_are_exclusive_and_complete', 0, () => {
      const state = baseState();
      const all = poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END);
      const grad = ids(filterEntries(all, POOL_GRADUATED));
      const error = ids(filterEntries(all, POOL_ERROR));
      const other = ids(filterEntries(all, POOL_OTHER));
      for (const id of grad) {
        expect(error.includes(id)).assertFalse();
        expect(other.includes(id)).assertFalse();
      }
      for (const id of error) {
        expect(other.includes(id)).assertFalse();
      }
      const union = grad.concat(error).concat(other).sort();
      expect(union.join(',')).assertEqual(ids(all).join(','));
    });

    // 搜索框只做本地子串过滤：大小写不敏感，空查询恒真
    it('query_matches_ignoring_case_and_blank_query', 0, () => {
      expect(matchesQuery('Bedroom', 'droo')).assertTrue();
      expect(matchesQuery('Bedroom', 'BED')).assertTrue();
      expect(matchesQuery('bedroom', 'xyz')).assertFalse();
      expect(matchesQuery('bedroom', '')).assertTrue();
      expect(matchesQuery('bedroom', '   ')).assertTrue();
    });

    it('filter_by_query_keeps_only_matching_entries', 0, () => {
      const entries = poolEntries(baseState(), USER, [], DAY_START, DAY_END, []);
      const filtered = filterByQuery(entries, 'cat');
      for (const entry of filtered) {
        expect(matchesQuery(entry.key, 'cat')).assertTrue();
      }
      expect(filtered.length <= entries.length).assertTrue();
    });

    // 空查询必须原样返回，否则每次 refresh 都会复制一份万级列表
    it('empty_query_returns_same_array_reference', 0, () => {
      const entries = poolEntries(baseState(), USER, [], DAY_START, DAY_END, []);
      expect(filterByQuery(entries, '  ') === entries).assertTrue();
    });

    it('filter_targets_by_query_matches_keys', 0, () => {
      const items: CardTarget[] = [
        { kind: ItemKind.WORD, key: 'apple' },
        { kind: ItemKind.WORD, key: 'banana' }
      ];
      expect(filterTargetsByQuery(items, 'app').length).assertEqual(1);
      expect(filterTargetsByQuery(items, 'app')[0].key).assertEqual('apple');
      expect(filterTargetsByQuery(items, '').length).assertEqual(2);
    });

    // 四档左闭右开；1.0 归入最后一档，脏数据不得落成越界下标
    it('progress_bucket_boundaries_are_left_closed', 0, () => {
      expect(progressBucketIndex(0)).assertEqual(0);
      expect(progressBucketIndex(0.2499)).assertEqual(0);
      expect(progressBucketIndex(0.25)).assertEqual(1);
      expect(progressBucketIndex(0.4999)).assertEqual(1);
      expect(progressBucketIndex(0.5)).assertEqual(2);
      expect(progressBucketIndex(0.75)).assertEqual(3);
      expect(progressBucketIndex(1)).assertEqual(3);
      expect(progressBucketIndex(-0.5)).assertEqual(0);
    });

    // 进度 = 题型通过率 × 天数占比：0 天恒为 0，1 天 33%，2 天 66%
    it('spread_counts_pending_words_by_progress', 0, () => {
      const state = createEmptyState();
      state.itemStates.push(item('w0', DAY_START, 0));
      state.itemStates.push(item('w3', DAY_START, 0));
      state.itemStates.push(item('w6', DAY_START, 0));
      const w7 = item('w7', DAY_START, 0);
      w7.passDays = 1;
      const w8 = item('w8', DAY_START, 0);
      w8.passDays = 2;
      state.itemStates.push(w7);
      state.itemStates.push(w8);
      addPassedTypes(state, 'w3', 3);
      addPassedTypes(state, 'w6', 6);
      addPassedTypes(state, 'w7', 6);
      addPassedTypes(state, 'w8', 6);
      const spread = pendingProgressSpread(state, USER, []);
      expect(spread.total).assertEqual(5);
      expect(spread.buckets[0]).assertEqual(3);
      expect(spread.buckets[1]).assertEqual(1);
      expect(spread.buckets[2]).assertEqual(1);
      expect(spread.buckets[3]).assertEqual(0);
      // 四档之和必须等于未毕业数
      let sum = 0;
      for (const count of spread.buckets) {
        sum += count;
      }
      expect(sum).assertEqual(spread.total);
    });

    // 「将毕业」= 进度 > 阈值：3 天要求下只有天数与题型都齐的边界词才算
    it('nearing_respects_default_threshold', 0, () => {
      const state = createEmptyState();
      const w7 = item('w7', DAY_START, 0);
      w7.passDays = 1;
      const w8 = item('w8', DAY_START, 0);
      w8.passDays = 2;
      const full = item('full', DAY_START, 0);
      full.passDays = 4;
      const partial = item('partial', DAY_START, 0);
      partial.passDays = 4;
      state.itemStates.push(w7);
      state.itemStates.push(w8);
      state.itemStates.push(full);
      state.itemStates.push(partial);
      addPassedTypes(state, 'w7', 6);
      addPassedTypes(state, 'w8', 6);
      addPassedTypes(state, 'full', 6);
      // partial 只过了 5 个题型：天数再多也卡在 83%
      addPassedTypes(state, 'partial', 5);
      // 33% / 66% / 83% 都不到 85%，只有满天数满题型的 full 命中
      expect(pendingProgressSpread(state, USER, []).nearing).assertEqual(1);
      // 天数满且题型全过 → 100%
      w8.passDays = 3;
      expect(pendingProgressSpread(state, USER, []).nearing).assertEqual(2);
      // 阈值降到 70%：partial（83%）一起进
      state.settings.nearingPercent = 70;
      expect(pendingProgressSpread(state, USER, []).nearing).assertEqual(3);
    });

    it('review_pending_counts_untouched_old_words', 0, () => {
      const state = createEmptyState();
      const day = '2026-01-02';
      // 旧词：今天没碰过 → 计入
      const old = item('old', DAY_START, 0);
      old.createdDay = '2026-01-01';
      state.itemStates.push(old);
      // 今天新建的词不算复习
      const fresh = item('fresh', DAY_START, 0);
      fresh.createdDay = day;
      state.itemStates.push(fresh);
      // 今天已经答过的旧词不计入
      const touched = item('touched', DAY_START, 0);
      touched.createdDay = '2026-01-01';
      state.itemStates.push(touched);
      state.dayScores.push({
        userId: USER, day: day, kind: 'word', itemKey: 'touched', type: 'meaning',
        correct: 1, wrong: 0, settled: 1, roundIndex: 1
      });
      const now = new Date(2026, 0, 2, 12, 0, 0).getTime();
      expect(reviewPendingCount(state, USER, now)).assertEqual(1);
    });

    it('spread_ignores_other_users', 0, () => {
      const state = createEmptyState();
      state.itemStates.push(item('mine', DAY_START, 0));
      const other = item('theirs', DAY_START, 0);
      other.userId = 'u2';
      state.itemStates.push(other);
      const spread = pendingProgressSpread(state, USER, []);
      expect(spread.total).assertEqual(1);
      expect(spread.nearing).assertEqual(0);
    });
  });
}
