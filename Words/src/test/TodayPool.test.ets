import { describe, expect, it } from '@ohos/hypium';
import { AppState, CardTarget, GraduatedWord, ItemKind, ItemState, PhonemeState, TypeScore, createEmptyState } from '../main/ets/model/Models';
import { dayKeyOf, getDayState } from '../main/ets/logic/Scheduler';
import { recordDayRound, countDailyPractice, tallyAttempt } from '../main/ets/logic/Score';
import {
  POOL_ALL,
  POOL_ERROR,
  POOL_GRADUATED,
  POOL_OTHER,
  POOL_SOURCE_GRAD_TODAY,
  POOL_SOURCE_NEW,
  POOL_SOURCE_PHONEME,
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
  sortByScoreDesc,
  sortEntries,
  statusCountsOf,
  weakWordKeys,
  wordCoveredToday
} from '../main/ets/logic/TodayPool';

const USER = 'u1';
const DAY_MS = 24 * 60 * 60 * 1000;
const DAY_START = 1_000_000;
const DAY_END = DAY_START + DAY_MS;

function item(word: string, lastAt: number, errorCount: number, roundFail: number = 0,
  graduationScore: number = 0): ItemState {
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
    roundFail: roundFail,
    graduationScore: graduationScore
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
    item('apple', DAY_START + 500, 0, 1, -40),
    item('zebra', 0, 2, 2, -80)
  ];
  state.graduatedWords = [
    graduated('cat', DAY_START - 1000, DAY_START + 200, 0, 1),
    graduated('dog', DAY_START - 9000, DAY_START - 5000, 0, 0),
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

// 前 count 个启用题型记为已通过，并把进度分数按 20 分/题型对齐（5 题型满 100）
function addPassedTypes(state: AppState, wordKey: string, count: number): void {
  const types: string[] = ['audio', 'meaning', 'spelling', 'listen-spell', 'listen-word'];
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
  const item = state.itemStates.find(
    (row: ItemState) => row.userId === USER && row.wordKey === wordKey
  );
  if (item !== undefined) {
    item.graduationScore = count * 20;
  }
}

export default function todayPoolTest() {
  describe('TodayPool', () => {
    it('collects_all_sources', 0, () => {
      const state = baseState();
      const entries = poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END);
      expect(entries.length).assertEqual(5);
      const list = sources(entries);
      expect(list.includes(POOL_SOURCE_SPOT)).assertTrue();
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

    // 今天池里的毕业词即使还没重新毕业，也必须按「抽查」展示并带出当前分数
    it('spot_word_in_today_pool_keeps_spot_source_and_score', 0, () => {
      const state = baseState();
      const day = getDayState(state, USER, dayKeyOf(DAY_START));
      day.poolReady = 1;
      day.poolWords = ['be'];
      day.poolPhonemes = [];
      const row = graduated('be', DAY_START - 10 * DAY_MS, 0, 0, 0);
      row.graduationScore = 40;
      row.graduateCount = 2;
      row.dayPracticeDay = dayKeyOf(DAY_START);
      row.dayPracticeCount = 1;
      state.graduatedWords.push(row);

      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const be = entries.find((entry: PoolEntry) => entry.key === 'be');
      expect(be === undefined).assertFalse();
      if (be) {
        expect(be.source).assertEqual(POOL_SOURCE_SPOT);
        expect(be.score).assertEqual(40);
        expect(Math.abs(be.progress - 0.4) < 1e-6).assertTrue();
      }
      // 今天练过就算覆盖，不再依赖是否当天重新毕业
      expect(wordCoveredToday(state, USER, 'be', dayKeyOf(DAY_START))).assertTrue();
    });

    it('progress_is_zero_for_new_words_and_full_for_graduates', 0, () => {
      const state = baseState();
      state.phonemeStates.push(phonemeState('aɪ', 40));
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

    it('negative_phoneme_counts_as_weak', 0, () => {
      const state = baseState();
      const negative = phonemeState('aɪ', -40);
      negative.dayPracticeDay = dayKeyOf(DAY_START);
      negative.dayPracticeCount = 1;
      state.phonemeStates.push(negative);
      const day = getDayState(state, USER, dayKeyOf(DAY_START));
      day.poolReady = 1;
      day.poolWords = [];
      day.poolPhonemes = ['aɪ'];
      const counts = statusCountsOf(state, USER, dayKeyOf(DAY_START));
      // 即使今天练过，负分音标也只落薄弱项，不再同时计入待复习
      expect(counts.weak).assertEqual(1);
      expect(counts.review).assertEqual(0);
      expect(counts.todo).assertEqual(0);
      expect(counts.todo + counts.review + counts.weak).assertEqual(1);
      const entry = poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END)
        .find((row: PoolEntry) => row.key === 'aɪ');
      if (entry) {
        expect(entry.weak).assertTrue();
        expect(entry.score).assertEqual(-40);
      }
    });

    // 进度 = 分数 / 100
    it('word_progress_follows_score', 0, () => {
      const state = createEmptyState();
      const row = item('apple', DAY_START, 0);
      row.graduationScore = 40;
      state.itemStates.push(row);
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const apple = entries.find((entry: PoolEntry) => entry.key === 'apple');
      if (apple) {
        expect(Math.abs(apple.progress - 0.4) < 1e-6).assertTrue();
      }
      // 负分不计入进度
      row.graduationScore = -60;
      const negative = poolEntries(state, USER, [], DAY_START, DAY_END)
        .find((entry: PoolEntry) => entry.key === 'apple');
      if (negative) {
        expect(negative.progress).assertEqual(0);
      }
    });

    // 当天净胜不再预支进度：只看题型通过率
    it('day_win_no_longer_credits_progress', 0, () => {
      const state = createEmptyState();
      const row = item('apple', DAY_START, 0);
      state.itemStates.push(row);
      addPassedTypes(state, 'apple', 3);
      const day = dayKeyOf(DAY_START);
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END);
      const before = entries.find((entry: PoolEntry) => entry.key === 'apple');
      recordDayRound(row, day, true);
      const after = poolEntries(state, USER, [], DAY_START, DAY_END)
        .find((entry: PoolEntry) => entry.key === 'apple');
      if (before && after) {
        expect(after.progress).assertEqual(before.progress);
      }
    });

    // 真实进度：分母 = 当天固定池（词 + 音标），分子 = 池内今天练过的项，
    // 巩固/记录页/弱项练过也算（共用每日练次）
    it('real_progress_counts_items_practised_today', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      // 池子还没生成 → 0
      expect(realProgressOf(state, USER, day).total).assertEqual(0);
      const first = item('a', DAY_START + 10, 0);
      const second = item('b', DAY_START + 20, 0);
      const third = item('c', DAY_START + 30, 0);
      state.itemStates.push(first);
      state.itemStates.push(second);
      state.itemStates.push(third);
      // 池内还有一项属于词库之外？不会：池只存词键，这里铺 3 词 + 1 音标
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['a', 'b', 'c'];
      dayState.poolPhonemes = ['aɪ'];
      dayState.poolReady = 1;
      expect(realProgressOf(state, USER, day).total).assertEqual(4);
      // 昨天练过不算今天
      countDailyPractice(third, dayKeyOf(DAY_START - DAY_MS), 1);
      expect(realProgressOf(state, USER, day).covered).assertEqual(0);
      // 中心百分比按练次加权：至少 1 次 120%、至少 2 次 60%、至少 3 次 40%
      // 练 1 次的一项占 4 项的 25%，折算后 30%
      countDailyPractice(first, day, 1);
      expect(realProgressOf(state, USER, day).percent).assertEqual(30);
      // 同一个词再练一轮仍在外圈，同时计入第二圈
      countDailyPractice(first, day, 2);
      expect(realProgressOf(state, USER, day).covered).assertEqual(1);
      expect(realProgressOf(state, USER, day).percent).assertEqual(45);
      // 记录页/巩固这类不计轮次的练习也只写每日练次，照样计入
      countDailyPractice(second, day, -7);
      expect(realProgressOf(state, USER, day).percent).assertEqual(75);
      // 音标练过（当天练次 ≥1）算一项
      const sound = phonemeState('aɪ', 2);
      sound.dayPracticeDay = day;
      sound.dayPracticeCount = 1;
      state.phonemeStates.push(sound);
      expect(realProgressOf(state, USER, day).percent).assertEqual(105);
      // 第三个词练 1 次后：四项至少练 1 次、一项至少练 2 次
      countDailyPractice(third, day, 1);
      expect(realProgressOf(state, USER, day).percent).assertEqual(135);
      // 三圈按累计口径：至少 1 次 4 项、至少 2 次 1 项、至少 3 次 0 项
      const rings = realProgressOf(state, USER, day).rings;
      expect(rings[0]).assertEqual(4);
      expect(rings[1]).assertEqual(1);
      expect(rings[2]).assertEqual(0);
      // 四项都练到至少 3 次：加权合计 220%，中心百分比封顶 200%
      countDailyPractice(first, day, 3);
      countDailyPractice(second, day, 2);
      countDailyPractice(second, day, 3);
      countDailyPractice(third, day, 2);
      countDailyPractice(third, day, 3);
      sound.dayPracticeCount = 3;
      expect(realProgressOf(state, USER, day).percent).assertEqual(200);
      // 空池子不能除零
      const empty = realProgressOf(createEmptyState(), USER, day);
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
      const rankOfCat = sorted.findIndex((entry: PoolEntry) => entry.key === 'cat');
      expect(rankOfAɪ > rankOfCat).assertTrue();
    });

    it('all_mode_sinks_graduates', 0, () => {
      const state = baseState();
      const sorted = sortEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END),
        POOL_ALL, []);
      expect(sorted[sorted.length - 1].key).assertEqual('bird');
      expect(sorted[0].key).assertEqual('apple');
    });

    // 记录页统一按练习时间倒序：练过的在前，没练过的排尾（不再按错误次数排）
    it('sorts_errors_by_practice_time_desc', 0, () => {
      const state = baseState();
      const errors = sortEntries(
        filterEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END), POOL_ERROR),
        POOL_ERROR, []);
      expect(errors.length).assertEqual(2);
      expect(errors[0].key).assertEqual('apple');
      expect(errors[1].key).assertEqual('zebra');
      expect(errors[1].roundFail).assertEqual(2);
    });

    // 三档只看分数：薄弱 < 0 ≤ 未毕业 < 100 ≤ 已毕业
    it('score_bands_split_by_score', 0, () => {
      const state = createEmptyState();
      state.itemStates.push(item('weak', DAY_START, 0, 0, -40));
      state.itemStates.push(item('half', DAY_START, 0, 0, 60));
      const spotFull = graduated('spotfull', DAY_START - 1000, DAY_START + 200, 0, 0);
      spotFull.graduationScore = 100;
      const spotHalf = graduated('spothalf', DAY_START - 1000, DAY_START + 300, 0, 0);
      spotHalf.graduationScore = 60;
      const spotNeg = graduated('spotneg', DAY_START - 1000, DAY_START + 400, 0, 0);
      spotNeg.graduationScore = -40;
      state.graduatedWords.push(spotFull);
      state.graduatedWords.push(spotHalf);
      state.graduatedWords.push(spotNeg);
      const all = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(keys(filterEntries(all, POOL_GRADUATED)).sort().join(',')).assertEqual('spotfull');
      // 未毕业包含负分项（薄弱是它的子集），按分数划分，不看毕业标记
      expect(keys(filterEntries(all, POOL_OTHER)).sort().join(',')).assertEqual('half,spotneg,spothalf,weak');
      expect(keys(filterEntries(all, POOL_ERROR)).sort().join(',')).assertEqual('spotneg,weak');
    });

    // 音标不毕业：满分掌握也留在未毕业，负分才进薄弱项
    it('phonemes_never_graduate', 0, () => {
      const state = createEmptyState();
      state.phonemeStates.push(phonemeState('aɪ', 100));
      state.phonemeStates.push(phonemeState('ɔɪ', -20));
      const all = poolEntries(state, USER, ['aɪ', 'ɔɪ'], DAY_START, DAY_END);
      expect(keys(filterEntries(all, POOL_GRADUATED)).includes('aɪ')).assertFalse();
      expect(keys(filterEntries(all, POOL_OTHER)).includes('aɪ')).assertTrue();
      expect(keys(filterEntries(all, POOL_ERROR)).includes('ɔɪ')).assertTrue();
      // 负分音标同时属于未毕业与薄弱
      expect(keys(filterEntries(all, POOL_OTHER)).includes('ɔɪ')).assertTrue();
    });

    // 毕业项按分数判定：当天毕业已把分数清零，未重新满 100 之前算未毕业
    it('today_graduate_with_zero_score_counts_as_ungraduated', 0, () => {
      const state = createEmptyState();
      state.graduatedWords.push(graduated('bird', DAY_START + 50, 0, 0, 0));
      const all = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(keys(filterEntries(all, POOL_GRADUATED)).includes('bird')).assertFalse();
      expect(keys(filterEntries(all, POOL_OTHER)).includes('bird')).assertTrue();
      expect(keys(filterEntries(all, POOL_ERROR)).includes('bird')).assertFalse();
    });

    // 抽查词按最近作答时间排序：作答时间优先于抽查/毕业时间
    it('spot_rows_use_answer_time', 0, () => {
      const state = createEmptyState();
      const spot = graduated('spot', DAY_START - 9000, DAY_START - 5000, 0, 0);
      spot.lastAt = DAY_START + 700;
      state.graduatedWords.push(spot);
      const day = getDayState(state, USER, dayKeyOf(DAY_START));
      day.poolReady = 1;
      day.poolWords = ['spot'];
      const entry = poolEntries(state, USER, [], DAY_START, DAY_END)
        .find((row: PoolEntry) => row.key === 'spot');
      expect(entry === undefined).assertFalse();
      if (entry) {
        expect(entry.lastAt).assertEqual(DAY_START + 700);
      }
    });

    it('sort_by_score_desc_then_last_at', 0, () => {
      const state = createEmptyState();
      state.itemStates.push(item('low', DAY_START, 0, 0, 20));
      state.itemStates.push(item('high', DAY_START, 0, 0, 80));
      state.itemStates.push(item('zero', DAY_START, 0, 0, 0));
      const sorted = sortByScoreDesc(poolEntries(state, USER, [], DAY_START, DAY_END), []);
      expect(sorted[0].key).assertEqual('high');
      expect(sorted[1].key).assertEqual('low');
      expect(sorted[2].key).assertEqual('zero');
    });

    it('other_filter_excludes_only_full_score', 0, () => {
      const state = baseState();
      const mastered = graduated('mastered', DAY_START + 600, 0, 0, 0);
      mastered.graduationScore = 100;
      state.graduatedWords.push(mastered);
      const other = filterEntries(poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END), POOL_OTHER);
      for (const entry of other) {
        expect(entry.roundFail).assertEqual(0);
      }
      const list = keys(other);
      // 未毕业含负分项与当天毕业（分数已清零）的词
      expect(list.includes('apple')).assertTrue();
      expect(list.includes('zebra')).assertTrue();
      expect(list.includes('bird')).assertTrue();
      expect(list.includes('cat')).assertTrue();
      expect(list.includes('aɪ')).assertTrue();
      // 只有满 100 分才算毕业项
      expect(list.includes('mastered')).assertFalse();
    });

    it('other_filter_survives_negative_error_count', 0, () => {
      const state = baseState();
      state.itemStates.push(item('yak', DAY_START + 10, -1));
      const all = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(keys(filterEntries(all, POOL_OTHER)).includes('yak')).assertTrue();
      expect(keys(filterEntries(all, POOL_ERROR)).includes('yak')).assertFalse();
    });

    // 薄弱项：分数为负。错题计数与轮次不再参与
    it('weak_only_when_score_is_negative', 0, () => {
      const state = createEmptyState();
      const light = item('light', DAY_START, 0, 1);
      light.graduationScore = -40;
      const advanced = item('advanced', DAY_START, 0, 1);
      advanced.graduationScore = 60;
      const clean = item('clean', DAY_START, 0, 4);
      clean.graduationScore = 0;
      state.itemStates.push(light);
      state.itemStates.push(advanced);
      state.itemStates.push(clean);
      const all = poolEntries(state, USER, [], DAY_START, DAY_END);
      const weak = keys(filterEntries(all, POOL_ERROR));
      expect(weak.includes('light')).assertTrue();
      expect(weak.includes('advanced')).assertFalse();
      // 错得再多，分数不是负的也不算薄弱
      expect(weak.includes('clean')).assertFalse();
      // 薄弱项同时也是未毕业项（子集关系）
      const other = keys(filterEntries(all, POOL_OTHER));
      expect(other.includes('light')).assertTrue();
      expect(other.includes('advanced')).assertTrue();
      expect(other.includes('clean')).assertTrue();
    });

    it('weak_clears_when_score_climbs_back', 0, () => {
      const state = createEmptyState();
      const miss = item('miss', DAY_START, 3, 2);
      miss.graduationScore = -60;
      state.itemStates.push(miss);
      const before = keys(filterEntries(poolEntries(state, USER, [], DAY_START, DAY_END), POOL_ERROR));
      expect(before.includes('miss')).assertTrue();
      miss.graduationScore = 40;
      const after = keys(filterEntries(poolEntries(state, USER, [], DAY_START, DAY_END), POOL_ERROR));
      expect(after.includes('miss')).assertFalse();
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
      const moon = graduated('moon', DAY_START + 400, 0, 0, 0);
      moon.graduationScore = 100;
      state.graduatedWords.push(moon);
      const bird = state.graduatedWords.find((row: GraduatedWord) => row.wordKey === 'bird');
      if (bird) {
        bird.graduationScore = 100;
      }
      const list = sortEntries(
        filterEntries(poolEntries(state, USER, [], DAY_START, DAY_END), POOL_GRADUATED),
        POOL_GRADUATED, []);
      expect(list.length).assertEqual(2);
      expect(list[0].key).assertEqual('moon');
      expect(list[1].key).assertEqual('bird');
    });

    // 毕业项只认分数：当天毕业但分数已清零的词留在未毕业
    it('graduate_needs_full_score', 0, () => {
      const state = baseState();
      const all = poolEntries(state, USER, [], DAY_START, DAY_END);
      expect(keys(filterEntries(all, POOL_GRADUATED)).includes('bird')).assertFalse();
      expect(keys(filterEntries(all, POOL_OTHER)).includes('bird')).assertTrue();
    });

    it('filters_are_nested_by_score', 0, () => {
      const state = baseState();
      const all = poolEntries(state, USER, ['aɪ'], DAY_START, DAY_END);
      const grad = ids(filterEntries(all, POOL_GRADUATED));
      const error = ids(filterEntries(all, POOL_ERROR));
      const other = ids(filterEntries(all, POOL_OTHER));
      // 已毕业与未毕业互斥；薄弱项必然落在未毕业里
      for (const id of grad) {
        expect(other.includes(id)).assertFalse();
      }
      for (const id of error) {
        expect(other.includes(id)).assertTrue();
      }
      const union = grad.concat(other).sort();
      expect(union.join(',')).assertEqual(ids(all).sort().join(','));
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

    // 进度 = 题型通过率：0/5 → 0，3/5 → 60%，5/5 → 100%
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
      expect(spread.buckets[0]).assertEqual(1);
      expect(spread.buckets[1]).assertEqual(0);
      expect(spread.buckets[2]).assertEqual(1);
      expect(spread.buckets[3]).assertEqual(3);
      // 四档之和必须等于未毕业数
      let sum = 0;
      for (const count of spread.buckets) {
        sum += count;
      }
      expect(sum).assertEqual(spread.total);
    });

    // 每项只落一档：分数为负算薄弱项，不再同时计入待学习
    it('status_counts_split_ungraduated_words', 0, () => {
      const state = createEmptyState();
      const weak = item('weak', DAY_START, 0);
      weak.graduationScore = -40;
      state.itemStates.push(weak);
      const done = item('done', DAY_START, 0);
      done.graduationScore = 40;
      done.dayPracticeDay = dayKeyOf(DAY_START);
      done.dayPracticeCount = 1;
      state.itemStates.push(done);
      state.itemStates.push(item('todo', DAY_START, 0));
      // 已毕业词不进这三档
      state.graduatedWords.push(graduated('grad', DAY_START, 0, 0, 0));
      const counts = statusCountsOf(state, USER, dayKeyOf(DAY_START));
      expect(counts.weak).assertEqual(1);
      expect(counts.review).assertEqual(1);
      // 薄弱项不挤占待学习：未毕业三项各落一档，之和 = 3
      expect(counts.todo).assertEqual(1);
      expect(counts.todo + counts.review + counts.weak).assertEqual(3);
    });

    it('spread_ignores_other_users', 0, () => {
      const state = createEmptyState();
      state.itemStates.push(item('mine', DAY_START, 0));
      const other = item('theirs', DAY_START, 0);
      other.userId = 'u2';
      state.itemStates.push(other);
      const spread = pendingProgressSpread(state, USER, []);
      expect(spread.total).assertEqual(1);
    });

    // 首页三档是当天池子的划分：池内未引入的也算待学习
    it('status_counts_cover_the_whole_day_pool', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['a', 'b', 'c', 'd'];
      dayState.poolReady = 1;
      // a：引入过且今天答过 → 待复习
      const answered = item('a', DAY_START + 10, 0);
      countDailyPractice(answered, day, 1);
      state.itemStates.push(answered);
      // b：引入过但今天没答 → 待学习
      state.itemStates.push(item('b', DAY_START + 10, 0));
      // c 分数为负：只算薄弱项，不再计入待学习
      state.itemStates.push(item('c', DAY_START + 10, 0, 0, -40));
      // d：池内还没引入 → 待学习
      const counts = statusCountsOf(state, USER, day);
      // 三档互斥：b、d 待学习，a 待复习，c 薄弱项
      expect(counts.todo).assertEqual(2);
      expect(counts.review).assertEqual(1);
      expect(counts.weak).assertEqual(1);
      expect(counts.todo + counts.review + counts.weak).assertEqual(4);
    });

    it('pool_entries_list_unintroduced_pool_words', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['a', 'b'];
      dayState.poolReady = 1;
      state.itemStates.push(item('a', DAY_START + 10, 0));
      const entries = poolEntries(state, USER, [], DAY_START, DAY_END, []);
      expect(entries.length).assertEqual(2);
      let introduced = 0;
      let fresh = 0;
      for (const entry of entries) {
        if (entry.key === 'a' && entry.source === POOL_SOURCE_UNFINISHED) {
          introduced += 1;
        }
        if (entry.key === 'b' && entry.source === POOL_SOURCE_NEW) {
          fresh += 1;
        }
      }
      expect(introduced).assertEqual(1);
      expect(fresh).assertEqual(1);
    });

    // 池内未引入的词进度就是 0%，必须落在 0–25 档
    it('spread_counts_untouched_pool_words_as_zero', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['a', 'b', 'c', 'd'];
      dayState.poolReady = 1;
      // a：已引入但进度 0；b：已引入且进度很高；c、d：未引入
      state.itemStates.push(item('a', DAY_START + 10, 0));
      state.itemStates.push(item('b', DAY_START + 10, 0, 0, 90));
      const spread = pendingProgressSpread(state, USER, [], day);
      expect(spread.total).assertEqual(4);
      expect(spread.buckets[0]).assertEqual(3);
      expect(spread.buckets[3]).assertEqual(1);
    });

    // 池子容量是「词 + 音标」合起来算的，三档与四档都得把音标算上，
    // 否则首页数字之和会比记录页少掉当天那几个音标
    it('status_counts_include_pool_phonemes', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['a'];
      dayState.poolPhonemes = ['aɪ'];
      dayState.poolReady = 1;
      const answered = item('a', DAY_START + 10, 0);
      countDailyPractice(answered, day, 1);
      state.itemStates.push(answered);
      const counts = statusCountsOf(state, USER, day);
      expect(counts.review).assertEqual(1);
      expect(counts.todo).assertEqual(1);
      expect(counts.weak).assertEqual(0);
      expect(counts.todo + counts.review + counts.weak).assertEqual(2);
    });

    it('status_counts_exclude_full_score_phonemes', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolReady = 1;
      dayState.poolWords = [];
      dayState.poolPhonemes = ['aɪ', 'ɔɪ'];
      const mastered = phonemeState('aɪ', 100);
      mastered.dayPracticeDay = day;
      mastered.dayPracticeCount = 1;
      state.phonemeStates.push(mastered);
      const review = phonemeState('ɔɪ', 40);
      review.dayPracticeDay = day;
      review.dayPracticeCount = 1;
      state.phonemeStates.push(review);
      const counts = statusCountsOf(state, USER, day);
      // 满分音标即使今天练过也不进三档，纯音标池仍正常统计另一项
      expect(counts.todo).assertEqual(0);
      expect(counts.review).assertEqual(1);
      expect(counts.weak).assertEqual(0);
      expect(counts.todo + counts.review + counts.weak).assertEqual(1);
    });

    it('spread_includes_pool_phonemes', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['a'];
      dayState.poolPhonemes = ['aɪ'];
      dayState.poolReady = 1;
      state.itemStates.push(item('a', DAY_START + 10, 0, 0, 90));
      const spread = pendingProgressSpread(state, USER, [], day);
      expect(spread.total).assertEqual(2);
      expect(spread.buckets[0]).assertEqual(1);
      expect(spread.buckets[3]).assertEqual(1);
    });

    it('spread_excludes_full_score_phonemes', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolReady = 1;
      dayState.poolWords = [];
      dayState.poolPhonemes = ['aɪ', 'ɔɪ'];
      state.phonemeStates.push(phonemeState('aɪ', 100));
      state.phonemeStates.push(phonemeState('ɔɪ', 40));
      const spread = pendingProgressSpread(state, USER, [], day);
      expect(spread.total).assertEqual(1);
      expect(spread.buckets[1]).assertEqual(1);
    });

    // 已毕业词在抽查循环里仍有 0–100 的分数，必须按分数落到对应区间：
    // 只有满 100 分才算已掌握、不进分母；25/50/75 是左闭右开的边界。
    it('spread_buckets_pool_words_by_score', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['s24', 's25', 's50', 's75', 's100'];
      dayState.poolReady = 1;
      const scores: number[] = [24, 25, 50, 75, 100];
      for (let i = 0; i < scores.length; i++) {
        const row = graduated(`s${scores[i]}`, DAY_START - 5000, DAY_START + 10, 0, 0);
        row.graduationScore = scores[i];
        state.graduatedWords.push(row);
      }
      const spread = pendingProgressSpread(state, USER, [], day);
      // 100 分不占分母：24→0-25，25→25-50，50→50-75，75→75-100
      expect(spread.total).assertEqual(4);
      expect(spread.buckets[0]).assertEqual(1);
      expect(spread.buckets[1]).assertEqual(1);
      expect(spread.buckets[2]).assertEqual(1);
      expect(spread.buckets[3]).assertEqual(1);
    });

    // 池内三档按分数划分：满 100 才算毕业项，抽查清零的词重新算未毕业
    it('status_counts_classify_pool_words_by_score', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(DAY_START);
      const dayState = getDayState(state, USER, day);
      dayState.poolWords = ['a', 'done', 'weak', 'checked', 'mastered'];
      dayState.poolReady = 1;
      const answered = item('a', DAY_START + 10, 0);
      countDailyPractice(answered, day, 1);
      state.itemStates.push(answered);
      // 已毕业但今天还没抽到
      state.graduatedWords.push(graduated('done', DAY_START, 0, 0, 0));
      // 已毕业且抽查分为负
      const weak = graduated('weak', DAY_START, 0, 0, 0);
      weak.graduationScore = -40;
      state.graduatedWords.push(weak);
      // 已毕业且今天抽过
      const checked = graduated('checked', DAY_START, 0, 0, 0);
      checked.dayPracticeDay = day;
      checked.dayPracticeCount = 1;
      state.graduatedWords.push(checked);
      // 满 100 分：已掌握
      const mastered = graduated('mastered', DAY_START, 0, 0, 0);
      mastered.graduationScore = 100;
      state.graduatedWords.push(mastered);
      const counts = statusCountsOf(state, USER, day);
      // a、checked 今天练过 → 待复习；done 今天没练 → 待学习；
      // weak 分数为负只算薄弱，不再计入待学习；mastered 满 100 属毕业项，不计入
      expect(counts.todo).assertEqual(1);
      expect(counts.review).assertEqual(2);
      expect(counts.weak).assertEqual(1);
      // 三档互斥：待学习 + 待复习 + 薄弱项 = 未毕业项数（4 项，mastered 除外）
      expect(counts.todo + counts.review + counts.weak).assertEqual(4);
    });

    // 薄弱项计数与弱项练习取词必须同源：已毕业的负分词两边都要有
    it('weak_word_keys_include_graduated_negative_words', 0, () => {
      const state = createEmptyState();
      state.itemStates.push(item('weak', DAY_START, 0, 0, -40));
      const spot = graduated('spot', DAY_START, 0, 0, 0);
      spot.graduationScore = -10;
      state.graduatedWords.push(spot);
      state.graduatedWords.push(graduated('fine', DAY_START, 0, 0, 0));
      const keys = weakWordKeys(state, USER, [], 10, dayKeyOf(DAY_START));
      expect(keys.length).assertEqual(2);
      // 负得最多的排前面
      expect(keys[0]).assertEqual('weak');
      expect(keys[1]).assertEqual('spot');
    });
  });
}
