import { describe, expect, it } from '@ohos/hypium';
import { AppState, GraduatedWord, ItemState, TypeScore, createEmptyState } from '../main/ets/model/Models';
import { DAILY_PRACTICE_LIMIT, DAILY_PRACTICE_LIMIT_TAIL, WORD_QUIZ_TYPES, countDailyPractice, ensureTypeScore, itemStateOf, practiceCountToday, recordDayRound, typeScoresOf } from '../main/ets/logic/Score';
import { phonemeStateOf } from '../main/ets/logic/PhonemePlan';
import { dailySpotQuota, spotCandidates } from '../main/ets/logic/Graduation';
import {
  RoundContext,
  buildRound,
  ensureDailyPool,
  ensureRoundRows,
  holdNewAndSpot,
  learningPoolSize,
  markRoundWords,
  markWordMissed
} from '../main/ets/logic/RoundPlanner';

const USER = 'u1';
const DAY = '2026-01-01';
const DAY_MS = 24 * 60 * 60 * 1000;
const NOW = 20 * DAY_MS;
const DAY_START = NOW - 1000;
const DAY_END = DAY_START + DAY_MS;

function makeCtx(state: AppState, roundIndex: number, poolWords?: string[],
  poolPhonemes?: string[]): RoundContext {
  const words: string[] = [];
  if (poolWords === undefined) {
    for (const item of state.itemStates) {
      if (item.userId === USER) {
        words.push(item.wordKey);
      }
    }
    for (const word of state.graduatedWords) {
      if (word.userId === USER) {
        words.push(word.wordKey);
      }
    }
  } else {
    for (const key of poolWords) {
      words.push(key);
    }
  }
  return {
    state: state,
    userId: USER,
    day: DAY,
    dayStart: DAY_START,
    dayEnd: DAY_END,
    roundIndex: roundIndex,
    wordsPerSession: 12,
    maxSessionsPerDay: 3,
    newWordsPerDay: 0,
    newIntroducedToday: 0,
    phonemesPerDay: 0,
    phonemeEnabled: false,
    disabledTypes: [],
    newCandidates: [],
    dailyPhonemes: [],
    poolWords: words,
    poolPhonemes: poolPhonemes === undefined ? [] : poolPhonemes,
    now: NOW,
    random: () => 0.5
  };
}

function addEntry(state: AppState, word: string): void {
  state.dictionary.push({
    word: word,
    ipa: '',
    ipaUs: '',
    pos: '',
    meaning: 'm',
    meaningCn: '',
    example: '',
    builtin: true
  });
}

function addItem(state: AppState, key: string, createdDay: string = DAY): ItemState {
  const item: ItemState = {
    userId: USER,
    wordKey: key,
    passDays: 0,
    lastPassDay: '',
    showCount: 0,
    lastAt: 0,
    createdDay: createdDay,
    errorCount: 0,
    correctStreak: 0, correctCount: 0, wrongStreak: 0
  };
  state.itemStates.push(item);
  return item;
}

function addScore(state: AppState, key: string, type: string, score: number, passDay: string): TypeScore {
  const row = ensureTypeScore(state, USER, key, type);
  row.score = score;
  row.passDay = passDay;
  return row;
}

// 让前 passed 个题型通过，其余未通过且分数为 unpassedScore
function seedTypes(state: AppState, key: string, passed: number, unpassedScore: number): void {
  for (let i = 0; i < WORD_QUIZ_TYPES.length; i++) {
    addScore(state, key, WORD_QUIZ_TYPES[i], i < passed ? 10 : unpassedScore, i < passed ? DAY : '');
  }
}

function addGraduated(
  state: AppState,
  key: string,
  graduated: number,
  graduatedAt: number,
  lastCheckAt: number = 0,
  pendingRecheck: number = 0
): GraduatedWord {
  const word: GraduatedWord = {
    userId: USER,
    wordKey: key,
    graduated: graduated,
    fiveTypesDoneAt: graduatedAt,
    graduatedAt: graduatedAt,
    checkCount: 0,
    lastCheckAt: lastCheckAt,
    lastCheckType: '',
    pendingRecheck: pendingRecheck,
    failCount: 0,
    errorCount: 0,
    correctStreak: 0, correctCount: 0, wrongStreak: 0
  };
  state.graduatedWords.push(word);
  return word;
}

function passAllTypes(state: AppState, key: string): void {
  for (const type of WORD_QUIZ_TYPES) {
    addScore(state, key, type, 5, DAY);
  }
}

function indexOf(words: string[], key: string): number {
  return words.indexOf(key);
}

export default function queueTest() {
  describe('RoundPlanner', () => {
    // 未毕业词按当天练习次数升序：练得少的先
    it('unfinished_sorted_by_practice_count', 0, () => {
      const state = createEmptyState();
      const a = addItem(state, 'a');
      const b = addItem(state, 'b');
      addItem(state, 'c');
      a.dayPracticeDay = DAY;
      a.dayPracticeCount = 2;
      b.dayPracticeDay = DAY;
      b.dayPracticeCount = 1;
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.words[0]).assertEqual('c');
      expect(plan.words[1]).assertEqual('b');
      expect(plan.words[2]).assertEqual('a');
    });

    // 次数相同时，上次出场早的先
    it('unfinished_ties_break_by_last_at', 0, () => {
      const state = createEmptyState();
      const first = addItem(state, 'first');
      const second = addItem(state, 'second');
      first.lastAt = NOW - 1000;
      second.lastAt = NOW;
      const plan = buildRound(makeCtx(state, 2));
      expect(indexOf(plan.words, 'first') < indexOf(plan.words, 'second')).assertTrue();
    });

    it('includes_every_ungraduated_word', 0, () => {
      const state = createEmptyState();
      addItem(state, 'a');
      addItem(state, 'b');
      seedTypes(state, 'a', 1, 0);
      seedTypes(state, 'b', 4, 0);
      const plan = buildRound(makeCtx(state, 1));
      expect(plan.words.includes('a')).assertTrue();
      expect(plan.words.includes('b')).assertTrue();
      // 卡位不足时允许同轮重复，但每个词最多两份：2 词 → 4 张，不会铺满 12 格
      expect(plan.words.length).assertEqual(4);
    });

    // 抽查循环中的词（二次毕业、刚抽完在 7 天冷却内）不能当普通毕业词凑卡位
    it('cooling_spot_word_does_not_fill_slots', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'g2', 1, NOW - 30 * DAY_MS, NOW - 1000);
      word.graduateCount = 3;
      const plan = buildRound(makeCtx(state, 2, ['g2']));
      expect(plan.words.includes('g2')).assertFalse();
    });

    // 池内可抽词用尽时不再从池外补：本轮只能排出池内那一个词
    it('pool_exhausted_does_not_pull_outside_spots', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 20; i++) {
        addGraduated(state, `s${i}`, 1, NOW - 8 * DAY_MS);
      }
      const plan = buildRound(makeCtx(state, 2, ['s0']));
      expect(plan.words.includes('s0')).assertTrue();
      for (let i = 1; i < 20; i++) {
        expect(plan.words.includes(`s${i}`)).assertFalse();
      }
    });

    // 已退役（等级 5）的毕业词也不再补位：轮次只从学习池取词，卡位不足就短轮
    it('retired_word_does_not_fill_slots', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'g5', 1, NOW - 30 * DAY_MS, NOW - 1000);
      word.graduateCount = 5;
      const plan = buildRound(makeCtx(state, 2, ['g5']));
      expect(plan.words.includes('g5')).assertFalse();
    });

    // 卡位填不满时放宽当日练次上限：宁可让已练满的词多练一次，也不让卡位空着
    it('short_round_relaxes_daily_practice_limit', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 8; i++) {
        addItem(state, `free${i}`);
      }
      for (let i = 0; i < 12; i++) {
        const capped = addItem(state, `cap${i}`);
        countDailyPractice(capped, DAY, 1);
        countDailyPractice(capped, DAY, 2);
        countDailyPractice(capped, DAY, 3);
      }
      const plan = buildRound(makeCtx(state, 2));
      // 8 个未满额 + 4 个放宽进来的：卡位不空着
      expect(plan.words.length).assertEqual(12);
      let relaxed = 0;
      for (const key of plan.words) {
        if (key.startsWith('cap')) {
          relaxed += 1;
        }
      }
      expect(relaxed > 0).assertTrue();
    });

    // 卡位充足时，当天练满 3 次的词不再进新轮；跨天重新计数
    it('daily_practice_limit_skips_word_in_new_round', 0, () => {
      const state = createEmptyState();
      const cat = addItem(state, 'cat');
      for (let i = 0; i < 13; i++) {
        addItem(state, `w${i}`);
      }
      countDailyPractice(cat, DAY, 1);
      countDailyPractice(cat, DAY, 2);
      countDailyPractice(cat, DAY, 3);
      expect(practiceCountToday(cat, DAY)).assertEqual(3);
      const plan = buildRound(makeCtx(state, 4));
      expect(plan.words.includes('cat')).assertFalse();
      expect(plan.words.length).assertEqual(12);
      // 换天：昨天的 3 次不压今天的抽卡
      const nextDay = '2026-01-02';
      expect(practiceCountToday(cat, nextDay)).assertEqual(0);
      const ctx = makeCtx(state, 1);
      ctx.day = nextDay;
      expect(buildRound(ctx).words.includes('cat')).assertTrue();
    });

    // 上一轮失败的词在下一轮优先补考
    it('failed_round_word_gets_priority', 0, () => {
      const state = createEmptyState();
      const failed = addItem(state, 'failed');
      addItem(state, 'fresh');
      seedTypes(state, 'failed', 0, 0);
      seedTypes(state, 'fresh', 0, 0);
      recordDayRound(failed, DAY, false);
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.words.indexOf('failed')).assertEqual(0);
      expect(plan.words.includes('fresh')).assertTrue();
    });

    // 当天两轮都没净胜：卡位有富余时不回来，只剩空位时才按进度回填
    it('exhausted_word_fills_leftover_slots_by_progress', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 11; i++) {
        const key = `w${i}`;
        addItem(state, key);
        seedTypes(state, key, 0, 0);
      }
      const behind = addItem(state, 'behind');
      seedTypes(state, 'behind', 6, 0);
      behind.passDays = 2;
      recordDayRound(behind, DAY, false);
      recordDayRound(behind, DAY, false);
      // 只测「用满轮数的词回填卡位」，清掉上轮失败标记避免按补考额外名额出场（补考另有测试）
      behind.dayLastRoundFailed = 0;
      const plan = buildRound(makeCtx(state, 3));
      // 12 个卡位里有 11 个 0 轮词 → 第 12 个回填给进度最高的 behind
      expect(plan.words.includes('behind')).assertTrue();
      expect(plan.words.length).assertEqual(12);
    });

    // 当天练满上限的词不再进新轮
    it('word_at_daily_limit_stays_out_of_new_round', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 14; i++) {
        const key = `w${i}`;
        addItem(state, key);
        seedTypes(state, key, 0, 0);
      }
      const maxed = state.itemStates[0];
      maxed.dayPracticeDay = DAY;
      maxed.dayPracticeCount = DAILY_PRACTICE_LIMIT;
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.words.includes(maxed.wordKey)).assertFalse();
      expect(plan.words.length).assertEqual(12);
    });

    // 没有抽查候选时，预留卡位要还给复习词，不能白扣
    it('no_spot_candidates_releases_reserved_slots', 0, () => {
      const state = createEmptyState();
      const keys: string[] = [];
      for (let i = 0; i < 10; i++) {
        const key = `w${i}`;
        keys.push(key);
        addItem(state, key);
        seedTypes(state, key, 1, 0);
      }
      // 刚毕业的词不满足 7 天闸门，进不了抽查候选
      addGraduated(state, 'old', 1, NOW - 1000);
      const plan = buildRound(makeCtx(state, 2));
      for (const key of keys) {
        expect(plan.words.includes(key)).assertTrue();
      }
    });

    it('missing_word_keeps_show_count', 0, () => {
      const state = createEmptyState();
      const a = addItem(state, 'a');
      seedTypes(state, 'a', 4, 1);
      a.showCount = 1;
      a.lastAt = 100;
      markWordMissed(state, USER, 'a', 500);
      const stored = itemStateOf(state, USER, 'a');
      if (stored) {
        expect(stored.showCount).assertEqual(1);
        expect(stored.lastAt).assertEqual(500);
      }
    });

    it('first_three_rounds_guarantee_one_phoneme', 0, () => {
      const state = createEmptyState();
      const keys: string[] = [];
      for (let i = 0; i < 12; i++) {
        keys.push(`w${i}`);
      }
      const first = makeCtx(state, 1, keys, ['aɪ', 'iː', 'uː']);
      first.phonemeEnabled = true;
      first.random = () => 0;
      // 随机到 0 个，但前三轮保底 1 个
      expect(buildRound(first).phonemes.length).assertEqual(1);
      const later = makeCtx(state, 4, keys, ['aɪ', 'iː', 'uː']);
      later.phonemeEnabled = true;
      later.random = () => 0;
      // 第四轮起允许 0 个（单词足够填满卡位时不再用音标补位）
      expect(buildRound(later).phonemes.length).assertEqual(0);
    });

    it('untouched_review_words_come_before_touched', 0, () => {
      const state = createEmptyState();
      const fresh = addItem(state, 'fresh');
      fresh.lastAt = 0;
      const seen = addItem(state, 'seen');
      seen.lastAt = DAY_START + 5;
      const plan = buildRound(makeCtx(state, 2));
      // 今天一次没出现过的复习词排在今天已出现过的前面
      expect(indexOf(plan.words, 'fresh') < indexOf(plan.words, 'seen')).assertTrue();
    });

    // 当日抽查额度：取「2 倍轮数」与「20% 卡位总量」的较小值
    it('daily_spot_quota_caps_by_rounds_or_share', 0, () => {
      expect(dailySpotQuota(12, 10)).assertEqual(20);
      expect(dailySpotQuota(12, 3)).assertEqual(6);
      expect(dailySpotQuota(6, 10)).assertEqual(12);
      // 退化参数也不能返回 0：额度为 0 会让抽查永远进不了轮次
      expect(dailySpotQuota(12, 0)).assertEqual(2);
    });

    // 池子按容量填满：新词保底 6，剩余空位按 3:7 分给新词，新词拿 30%
    it('daily_pool_fills_to_capacity_by_ratio', 0, () => {
      const state = createEmptyState();
      const candidates: string[] = [];
      for (let i = 0; i < 200; i++) {
        candidates.push(`n${i}`);
        // 缺词的候选会被池子直接过滤掉，这里给前 60 个建词条
        if (i < 60) {
          addEntry(state, `n${i}`);
        }
      }
      const pool = ensureDailyPool(state, USER, DAY, NOW, [], candidates);
      // 抽查没有候选，余额全部转给新词：候选只有 60 条，池子填到 60
      expect(pool.words.length).assertEqual(60);
      expect(pool.words[0]).assertEqual('n0');
      expect(pool.words.includes('n59')).assertTrue();
    });

    // 第一天：没有未毕业旧词也没有抽查词，余下空位全部由新词填满
    it('first_day_pool_is_all_new_words', 0, () => {
      const state = createEmptyState();
      const candidates: string[] = [];
      for (let i = 0; i < 200; i++) {
        candidates.push(`n${i}`);
        addEntry(state, `n${i}`);
      }
      const pool = ensureDailyPool(state, USER, DAY, NOW, [], candidates);
      expect(pool.words.length).assertEqual(learningPoolSize(12, 10));
      for (const key of pool.words) {
        expect(key.startsWith('n')).assertTrue();
      }
    });

    // 抽查同样有保底，剩余空位按滑块占比分：抽查 / 新词 = pct : (100 − pct)
    it('daily_pool_splits_remaining_by_spot_percent', 0, () => {
      const spotKeys: string[] = [];
      const candidates: string[] = [];
      for (let i = 0; i < 100; i++) {
        spotKeys.push(`s${i}`);
        candidates.push(`n${i}`);
      }
      const spotFirstState = createEmptyState();
      spotFirstState.settings.refillSpotPercent = 70;
      addGraduated(spotFirstState, 'seed', 1, NOW - DAY_MS);
      for (const key of spotKeys) {
        addEntry(spotFirstState, key);
        addGraduated(spotFirstState, key, 1, NOW - 8 * DAY_MS);
      }
      for (const key of candidates) {
        addEntry(spotFirstState, key);
      }
      const spotFirstPool = ensureDailyPool(spotFirstState, USER, DAY, NOW, [], candidates).words;
      let spotFirstSpots = 0;
      let spotFirstNews = 0;
      for (const key of spotFirstPool) {
        if (key.startsWith('s')) {
          spotFirstSpots += 1;
        } else if (key.startsWith('n')) {
          spotFirstNews += 1;
        }
      }
      // 新词 6 + 28 = 34；抽查 20 + 66 = 86；合计 120
      expect(spotFirstNews).assertEqual(34);
      expect(spotFirstSpots).assertEqual(86);

      const newFirstState = createEmptyState();
      newFirstState.settings.refillSpotPercent = 30;
      addGraduated(newFirstState, 'seed', 1, NOW - DAY_MS);
      for (const key of spotKeys) {
        addEntry(newFirstState, key);
        addGraduated(newFirstState, key, 1, NOW - 8 * DAY_MS);
      }
      for (const key of candidates) {
        addEntry(newFirstState, key);
      }
      const newFirstPool = ensureDailyPool(newFirstState, USER, DAY, NOW, [], candidates).words;
      let newFirstSpots = 0;
      let newFirstNews = 0;
      for (const key of newFirstPool) {
        if (key.startsWith('s')) {
          newFirstSpots += 1;
        } else if (key.startsWith('n')) {
          newFirstNews += 1;
        }
      }
      // 抽查 30%：抽查 20 + 28 = 48，新词 6 + 66 = 72
      expect(newFirstNews).assertEqual(72);
      expect(newFirstSpots).assertEqual(48);
    });

    // 池子当天只建一次：再调用不会变
    it('daily_pool_is_fixed_within_the_day', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'seed', 1, NOW - DAY_MS);
      const first = ensureDailyPool(state, USER, DAY, NOW, [], ['a', 'b']);
      const second = ensureDailyPool(state, USER, DAY, NOW, [], ['a', 'b', 'c']);
      expect(second.words.length).assertEqual(first.words.length);
      expect(second.words.includes('c')).assertFalse();
    });

    // 头天没有词毕业：当天不引新词、不加抽查词，只练现存未毕业词
    // 前一天没毕业不再构成停止条件：只要池子还有空位，就引入新词与抽查词
    it('no_graduation_yesterday_still_adds_new_and_spot_when_room', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 10; i++) {
        addItem(state, `w${i}`, '2025-12-01');
        addEntry(state, `w${i}`);
      }
      addGraduated(state, 'g', 1, NOW - 30 * DAY_MS);
      addEntry(state, 'g');
      addEntry(state, 'n0');
      addEntry(state, 'n1');
      const pool = ensureDailyPool(state, USER, DAY, NOW, [], ['n0', 'n1']);
      // 10 个旧词 + 2 个新词 + 1 个到期抽查词
      expect(pool.words.length).assertEqual(13);
      expect(pool.words.includes('n0')).assertTrue();
      expect(pool.words.includes('g')).assertTrue();
    });

    // 第一天学习：没有任何历史与积压，必须引入新词，不能因「昨天没毕业」而停止引入
    it('first_day_still_introduces_new_words', 0, () => {
      const state = createEmptyState();
      // 全新用户：没有 item_state、也没有毕业词
      addEntry(state, 'n0');
      addEntry(state, 'n1');
      addEntry(state, 'n2');
      const pool = ensureDailyPool(state, USER, DAY, NOW, [], ['n0', 'n1', 'n2']);
      expect(pool.words.includes('n0')).assertTrue();
      // 停止引入判断也要返回 false，否则组卡同样取不到新词
      expect(holdNewAndSpot(state, USER, NOW)).assertFalse();
    });

    // 昨天有毕业，但现存未毕业词已达池子上限：同样不添加任何词
    it('full_backlog_holds_new_and_spot', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'seed', 1, NOW - DAY_MS);
      addGraduated(state, 'old', 1, NOW - 30 * DAY_MS);
      for (let i = 0; i < 120; i++) {
        addItem(state, `w${i}`, '2025-12-01');
        addEntry(state, `w${i}`);
      }
      addEntry(state, 'n0');
      const pool = ensureDailyPool(state, USER, DAY, NOW, [], ['n0']);
      expect(pool.words.length).assertEqual(120);
      expect(pool.words.includes('n0')).assertFalse();
      expect(pool.words.includes('old')).assertFalse();
    });

    // 停止引入的当天：卡位之外不再从池外追加抽查词
    it('hold_back_adds_no_extra_spot_from_outside_pool', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'g0', 1, NOW - 8 * DAY_MS);
      addGraduated(state, 'g1', 1, NOW - 8 * DAY_MS);
      const pool: string[] = [];
      for (let i = 0; i < 12; i++) {
        addItem(state, `o${i}`, '2025-12-01');
        pool.push(`o${i}`);
      }
      const ctx = makeCtx(state, 1, pool);
      ctx.random = () => 0.5;
      ctx.holdBack = true;
      const plan = buildRound(ctx);
      // 池外有到期抽查词也不拉进来：轮次严格等于卡位
      expect(plan.words.length).assertEqual(plan.wordSlots);
      expect(plan.words.includes('g0') || plan.words.includes('g1')).assertFalse();
    });

    // 池内有可抽查词时，即使随机下限给了 0，本轮也至少有 1 个抽查词
    it('every_round_has_spot_even_when_random_gives_zero', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'g', 1, NOW - 8 * DAY_MS);
      for (let i = 0; i < 12; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const ctx = makeCtx(state, 1);
      ctx.random = () => 0;
      const plan = buildRound(ctx);
      expect(plan.words.includes('g')).assertTrue();
    });

    // 池内没有毕业词时也不从池外补：轮次只由池内未毕业词构成
    it('no_pool_spot_means_no_extra_word', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'g', 1, NOW - 8 * DAY_MS);
      const pool: string[] = [];
      for (let i = 0; i < 12; i++) {
        addItem(state, `o${i}`, '2025-12-01');
        pool.push(`o${i}`);
      }
      const plan = buildRound(makeCtx(state, 1, pool));
      expect(plan.words.includes('g')).assertFalse();
      expect(plan.words.length).assertEqual(plan.wordSlots);
    });

    // 唯一可抽查的词今天已经抽查过：本轮没有可选的抽查词，允许不抽
    it('no_spot_when_only_candidate_checked_today', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'g', 1, NOW - 8 * DAY_MS, NOW - 1000);
      for (let i = 0; i < 12; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      // 池子用 12 个未毕业词填满，排除补位干扰
      const ctx = makeCtx(state, 1,
        ['o0', 'o1', 'o2', 'o3', 'o4', 'o5', 'o6', 'o7', 'o8', 'o9', 'o10', 'o11']);
      const plan = buildRound(ctx);
      expect(plan.words.includes('g')).assertFalse();
    });

    // 每轮至少 60% 的卡位留给当天练次最少的词：
    // 抽查 / 即将毕业 / 负分词合计不超过卡位的 40%
    it('low_practice_words_keep_sixty_percent_of_slots', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 20; i++) {
        addItem(state, `low${i}`, '2025-12-01');
      }
      for (let i = 0; i < 5; i++) {
        addGraduated(state, `s${i}`, 1, NOW - 8 * DAY_MS);
      }
      for (let i = 0; i < 5; i++) {
        const nearing = addItem(state, `near${i}`, '2025-12-01');
        nearing.graduationScore = 95;
        countDailyPractice(nearing, DAY, 1);
      }
      const ctx = makeCtx(state, 2);
      ctx.random = () => 0.99;
      const plan = buildRound(ctx);
      expect(plan.words.length).assertEqual(12);
      let untouched = 0;
      for (const key of plan.words) {
        if (key.startsWith('low')) {
          untouched += 1;
        }
      }
      // 12 × 60% = 7.2 → 保底 8 个练次最低的词
      expect(untouched >= 8).assertTrue();
    });

    it('pool_returns_to_capacity_ten_times_per_round', 0, () => {
      // 容量 = 每轮词数 × 10；不需要学音标时全给单词
      expect(learningPoolSize(12)).assertEqual(120);
      expect(learningPoolSize(8)).assertEqual(80);
    });

    it('pool_cap_stops_new_words', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 120; i++) {
        addItem(state, `w${i}`, '2025-12-01');
      }
      const ctx = makeCtx(state, 1);
      ctx.newCandidates = ['fresh'];
      ctx.newWordsPerDay = 2;
      const plan = buildRound(ctx);
      // 未毕业词池已达 120，不再引入新词
      expect(plan.newWords.length).assertEqual(0);
      expect(plan.words.includes('fresh')).assertFalse();
    });

    it('recheck_takes_last_round_failures_at_most_two', 0, () => {
      const state = createEmptyState();
      const a = addItem(state, 'a');
      const b = addItem(state, 'b');
      const c = addItem(state, 'c');
      a.dayRoundDay = DAY;
      a.dayLastRoundFailed = 1;
      b.dayRoundDay = DAY;
      b.dayLastRoundFailed = 1;
      c.dayRoundDay = DAY;
      c.dayLastRoundFailed = 1;
      const second = buildRound(makeCtx(state, 2));
      // 上轮失败的词最多补考 2 个，且排在最前
      expect(second.recheckWords.length).assertEqual(2);
      expect(second.recheckWords.includes('a')).assertTrue();
      expect(second.recheckWords.includes('b')).assertTrue();
      expect(second.words[0]).assertEqual('a');
      // 第一轮没有上一轮，不补考
      const first = buildRound(makeCtx(state, 1));
      expect(first.recheckWords.length).assertEqual(0);
    });

    // 补考词占卡位之外的名额：本轮实际比设置多 1 个
    it('recheck_word_is_extra_beyond_slots', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 12; i++) {
        const item = addItem(state, `o${i}`, '2025-12-01');
        if (i === 0) {
          item.dayRoundDay = DAY;
          item.dayLastRoundFailed = 1;
        }
      }
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.recheckWords.length).assertEqual(1);
      expect(plan.words[0]).assertEqual('o0');
      // 12 个词都在时，补考词额外占 1 个名额，本轮 13 个
      expect(plan.words.length).assertEqual(plan.wordSlots + 1);
    });

    // 同一天已抽查过的毕业词不再固定追加：同日不做重复抽查
    it('same_day_spot_word_is_not_appended_again', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'g', 1, NOW - 8 * DAY_MS, DAY_START + 10);
      for (let i = 0; i < 12; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.words.length).assertEqual(plan.wordSlots);
      expect(plan.words.includes('g')).assertFalse();
    });

    it('unfinished_word_appears_in_later_rounds', 0, () => {
      const state = createEmptyState();
      // 题型全部通过但未满 3 天：后面轮次仍然可以抽到，学习不会提前结束
      addItem(state, 'w', '2025-12-01');
      addGraduated(state, 'w', 0, 0);
      passAllTypes(state, 'w');
      const first = buildRound(makeCtx(state, 1));
      expect(first.words.includes('w')).assertTrue();
      const second = buildRound(makeCtx(state, 2));
      expect(second.words.includes('w')).assertTrue();
    });

    it('fills_round_when_content_runs_out', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 3; i++) {
        addGraduated(state, `g${i}`, 1, NOW - 30 * DAY_MS);
      }
      const plan = buildRound(makeCtx(state, 5));
      // 只剩已毕业词时用重复条目补位，但每个词最多两份
      expect(plan.words.length >= 3).assertTrue();
      expect(plan.words.length <= 6).assertTrue();
      expect(plan.words.includes('g0')).assertTrue();
      expect(plan.words.includes('g2')).assertTrue();
    });

    // 补考（上轮失败）排最前 → 抽查 → 其余按练习次数升序
    it('recheck_first_then_spot_then_practice_order', 0, () => {
      const state = createEmptyState();
      const r = addItem(state, 'r');
      r.dayRoundDay = DAY;
      r.dayLastRoundFailed = 1;
      addGraduated(state, 's', 1, NOW - 8 * DAY_MS);
      const w = addItem(state, 'w');
      w.dayPracticeDay = DAY;
      w.dayPracticeCount = 2;
      const plan = buildRound(makeCtx(state, 2));
      expect(indexOf(plan.words, 'r')).assertEqual(0);
      expect(indexOf(plan.words, 's') > 0).assertTrue();
      expect(indexOf(plan.words, 'w') > indexOf(plan.words, 's')).assertTrue();
    });

    it('new_words_reappear_in_later_rounds', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 20; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      // 今天新建的词：即使当天没在最前面，后续轮次也要强制复现一次
      addItem(state, 'fresh');
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.words.includes('fresh')).assertTrue();
    });

    it('spot_check_uses_half_round_average', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 5; i++) {
        addGraduated(state, `s${i}`, 1, NOW - 8 * DAY_MS);
      }
      for (let i = 0; i < 60; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const ctxFirst = makeCtx(state, 1);
      ctxFirst.random = () => 0.99;
      const first = buildRound(ctxFirst);
      let firstSpot = 0;
      for (const key of first.words) {
        if (key.startsWith('s')) {
          firstSpot += 1;
        }
      }
      // 当天 5 个抽查词、3 轮：每轮上限 = ceil(5 / (3 / 2)) = 4
      expect(firstSpot).assertEqual(4);
      // 模拟当天已抽查 3 个：当天抽查总数仍是 5，本轮只剩 2 个候选
      for (let i = 0; i < 3; i++) {
        state.graduatedWords[i].lastCheckAt = DAY_START + 10;
      }
      const ctxSecond = makeCtx(state, 2);
      ctxSecond.random = () => 0.99;
      const second = buildRound(ctxSecond);
      let secondSpot = 0;
      for (const key of second.words) {
        if (key.startsWith('s')) {
          secondSpot += 1;
        }
      }
      expect(secondSpot).assertEqual(2);
    });

    it('few_graduated_words_stay_within_slots', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'g0', 1, NOW - 8 * DAY_MS);
      addGraduated(state, 'g1', 1, NOW - 8 * DAY_MS);
      for (let i = 0; i < 12; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const ctx = makeCtx(state, 1);
      ctx.random = () => 0.5;
      const plan = buildRound(ctx);
      // 池内抽查词占卡位，总额不超设置
      expect(plan.words.length).assertEqual(plan.wordSlots);
      expect(plan.words.includes('g0') || plan.words.includes('g1')).assertTrue();
    });

    it('graduated_word_retires_at_level_five', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'g', 1, NOW - 30 * DAY_MS);
      word.graduateCount = 5;
      // 达到退役等级后不再进入抽查候选
      expect(spotCandidates(state, USER, NOW).length).assertEqual(0);
    });

    // 毕业 1 级（降过级）的词也在抽查循环里，首次毕业次日起可抽
    it('level_one_word_is_spot_candidate', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'g', 1, NOW - DAY_MS - 1000);
      word.graduateCount = 1;
      expect(spotCandidates(state, USER, NOW).length).assertEqual(1);
      // 卡位之外也能固定追加：刚毕业就进本轮
      for (let i = 0; i < 12; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const plan = buildRound(makeCtx(state, 1));
      expect(plan.words.includes('g')).assertTrue();
    });

    // 首次毕业看「次日起」，二次毕业起看上次完成循环后 7 天
    it('spot_due_rules_by_level', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'g', 1, NOW - DAY_MS - 1000);
      word.graduateCount = 4;
      expect(spotCandidates(state, USER, NOW).length).assertEqual(1);
      // 当天毕业（无论等级）不进抽查
      word.graduatedAt = NOW - 1000;
      expect(spotCandidates(state, USER, NOW).length).assertEqual(0);
      // 重新毕业后的冷却期内不抽
      word.lastCheckAt = NOW - 1000;
      expect(spotCandidates(state, USER, NOW).length).assertEqual(0);
      word.lastCheckAt = NOW - 8 * DAY_MS;
      expect(spotCandidates(state, USER, NOW).length).assertEqual(1);
    });

    // 1 级词距上次抽查仍需满 7 天：毕业时间免限不等于抽查间隔免限
    it('level_one_word_still_requires_check_interval', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'g', 1, NOW - 30 * DAY_MS, NOW - 1000);
      word.graduateCount = 1;
      expect(spotCandidates(state, USER, NOW).length).assertEqual(0);
    });

    it('thin_pool_raises_spot_limit', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 5; i++) {
        addGraduated(state, `s${i}`, 1, NOW - 8 * DAY_MS);
      }
      for (let i = 0; i < 3; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const plan = buildRound(makeCtx(state, 1));
      // 抽查排在复习词之后：池子填不满时，5 个候选都应进本轮
      let spotInPlan = 0;
      for (const key of plan.words) {
        if (key.startsWith('s')) {
          spotInPlan += 1;
        }
      }
      expect(spotInPlan >= 5).assertTrue();
    });

    it('full_pool_uses_half_round_spot_average', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 5; i++) {
        addGraduated(state, `s${i}`, 1, NOW - 8 * DAY_MS);
      }
      for (let i = 0; i < 60; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const ctx = makeCtx(state, 1);
      ctx.random = () => 0.99;
      const plan = buildRound(ctx);
      // 当天 5 个抽查词、3 轮：每轮上限 4，而不是固定 2
      let spotInPlan = 0;
      for (const key of plan.words) {
        if (key.startsWith('s')) {
          spotInPlan += 1;
        }
      }
      expect(spotInPlan).assertEqual(4);
      // 抽查排在其余复习词之前
      expect(plan.words[0].startsWith('s')).assertTrue();
    });

    it('limits_derive_from_pool_cap', 0, () => {
      // 池子容量只由「每轮词数 × 10」决定，音标不再单独预留名额
      expect(learningPoolSize(12)).assertEqual(120);
      expect(learningPoolSize(6)).assertEqual(60);
    });

    it('phoneme_quota_is_at_most_one_per_round', 0, () => {
      const state = createEmptyState();
      const keys: string[] = [];
      for (let i = 0; i < 12; i++) {
        keys.push(`w${i}`);
      }
      const ctx = makeCtx(state, 1, keys, ['aɪ', 'iː', 'uː']);
      ctx.phonemeEnabled = true;
      // random 接近 1 → 每轮上限仍是 1 个
      ctx.random = () => 0.99;
      expect(buildRound(ctx).phonemes.length).assertEqual(1);
      // random 为 0 时前三轮保底 1
      ctx.random = () => 0;
      expect(buildRound(ctx).phonemes.length).assertEqual(1);
    });

    it('disabled_phonemes_give_slots_to_words', 0, () => {
      const state = createEmptyState();
      const off = makeCtx(state, 1, ['a', 'b']);
      off.phonemeEnabled = false;
      const plan = buildRound(off);
      expect(plan.phonemeQuota).assertEqual(0);
      expect(plan.wordSlots).assertEqual(12);
      expect(plan.phonemes.length).assertEqual(0);
      // 只有 2 个词：每个词最多两份，不会再铺满 12 张
      expect(plan.words.length).assertEqual(4);
      // 词量足够时，音标仍按每轮 0~1 个抽，不会被拿来填空
      const keys: string[] = [];
      for (let i = 0; i < 12; i++) {
        keys.push(`w${i}`);
      }
      const on = makeCtx(state, 1, keys, ['aɪ', 'iː', 'uː']);
      on.phonemeEnabled = true;
      const planOn = buildRound(on);
      // 每轮最多 1 个音标：random = 0.5 → 1 个
      expect(planOn.phonemeQuota).assertEqual(1);
      expect(planOn.wordSlots).assertEqual(11);
      expect(planOn.phonemes.length).assertEqual(1);
    });

    // 单词填不满卡位时，音标要把剩下的位置填进来（否则尾局只剩几个词反复出现）
    it('phonemes_fill_the_round_when_words_run_short', 0, () => {
      const state = createEmptyState();
      const will = addItem(state, 'will');
      will.graduationScore = 40;
      const plan = makeCtx(state, 6, ['will'], ['θ', 'dr', 'ts']);
      plan.phonemeEnabled = true;
      const round = buildRound(plan);
      expect(round.phonemes.length).assertEqual(3);
      expect(round.phonemes.includes('θ')).assertTrue();
      expect(round.phonemes.includes('dr')).assertTrue();
      expect(round.phonemes.includes('ts')).assertTrue();
      // 音标占住卡位后，单词去重填充的目标同步缩小
      expect(round.wordSlots).assertEqual(9);
      expect(round.phonemeQuota).assertEqual(3);
    });

    // 当日额度用光的音标不再补位：不能靠填空绕过每天 2 轮
    it('phonemes_at_daily_cap_do_not_fill_the_round', 0, () => {
      const state = createEmptyState();
      addItem(state, 'will');
      for (const symbol of ['θ', 'dr']) {
        state.phonemeStates.push({
          userId: USER, symbol: symbol, score: 0, showCount: 2, lastAt: DAY_START + 10,
          lastResult: 0, errorCount: 0, correctStreak: 0, correctCount: 0, wrongStreak: 0, studyDays: 0,
          dayRoundDay: DAY, dayRoundCount: 2
        });
      }
      const ctx = makeCtx(state, 6, ['will'], ['θ', 'dr']);
      ctx.phonemeEnabled = true;
      expect(buildRound(ctx).phonemes.length).assertEqual(0);
    });

    it('phonemes_come_only_from_the_daily_set', 0, () => {
      const state = createEmptyState();
      const ctx = makeCtx(state, 1, [], []);
      ctx.phonemeEnabled = true;
      const plan = buildRound(ctx);
      // 池内没有音标时不再回退到 48 个音标全池
      expect(plan.phonemeQuota).assertEqual(0);
      expect(plan.phonemes.length).assertEqual(0);
      expect(plan.wordSlots).assertEqual(12);
    });

    // 音标可以重复练，但同一音标一天最多两轮
    it('phoneme_repeats_capped_at_two_rounds', 0, () => {
      const state = createEmptyState();
      state.phonemeStates.push({
        userId: USER, symbol: 'aɪ', score: 1, showCount: 2, lastAt: DAY_START + 10,
        lastResult: 1, errorCount: 0, correctStreak: 0, correctCount: 0, wrongStreak: 0, studyDays: 0,
        dayRoundDay: DAY, dayRoundCount: 2
      });
      const ctx = makeCtx(state, 3, [], ['aɪ', 'iː']);
      ctx.phonemeEnabled = true;
      ctx.random = () => 0.99;
      const plan = buildRound(ctx);
      // aɪ 当天已排两轮：只剩 iː 可选
      expect(plan.phonemes.length).assertEqual(1);
      expect(plan.phonemes[0]).assertEqual('iː');
    });

    // 补考机制取消后，待补考不再占抽查额度
    it('cancelled_rechecks_no_longer_eat_quota', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 60; i++) {
        addItem(state, `w${i}`);
      }
      addGraduated(state, 'due', 1, NOW - 30 * DAY_MS, 0, 0);
      expect(buildRound(makeCtx(state, 1)).words.includes('due')).assertTrue();
    });

    it('introduced_today_counts_by_created_day_removed', 0, () => {
      // 新词闸门已改为 120 学习池上限，这里仅保留占位说明
      expect(true).assertTrue();
    });

    // 重开同一轮时 show_count 不再自增，但行必须建好：缺了 item_state
    // 这一轮的练次与题型进度都无处可记，词还会被当成没学过再引一次
    it('reopen_round_still_creates_rows', 0, () => {
      const state = createEmptyState();
      addEntry(state, 'old');
      addEntry(state, 'fresh');
      markRoundWords(state, USER, ['old', 'fresh'], ['fresh'], DAY, NOW, false);
      const old = itemStateOf(state, USER, 'old');
      const fresh = itemStateOf(state, USER, 'fresh');
      if (old === undefined || fresh === undefined) {
        expect(false).assertTrue();
        return;
      }
      expect(old.showCount).assertEqual(0);
      expect(fresh.showCount).assertEqual(0);
      expect(old.createdDay).assertEqual(DAY);
      expect(fresh.createdDay).assertEqual(DAY);
    });

    it('first_open_counts_show_once', 0, () => {
      const state = createEmptyState();
      addEntry(state, 'old');
      addEntry(state, 'fresh');
      markRoundWords(state, USER, ['old', 'fresh'], ['fresh'], DAY, NOW, true);
      const old = itemStateOf(state, USER, 'old');
      const fresh = itemStateOf(state, USER, 'fresh');
      if (old === undefined || fresh === undefined) {
        expect(false).assertTrue();
        return;
      }
      expect(old.showCount).assertEqual(1);
      expect(fresh.showCount).assertEqual(1);
    });

    // 已毕业词不在池内建行也不记出场，只走抽查/补考逻辑
    it('round_rows_skip_graduated_words', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'done', 1, NOW);
      markRoundWords(state, USER, ['done'], [], DAY, NOW, true);
      expect(itemStateOf(state, USER, 'done') === undefined).assertTrue();
    });

    // 恢复快照的轮次不经过 startRound：行必须在这里补齐，否则练次无处可记
    it('ensure_round_rows_fills_item_and_phoneme', 0, () => {
      const state = createEmptyState();
      addEntry(state, 'old');
      ensureRoundRows(state, USER, ['old', 'ghost'], ['iː'], DAY);
      expect(itemStateOf(state, USER, 'old') === undefined).assertFalse();
      // 词条已删除的不凭空造行
      expect(itemStateOf(state, USER, 'ghost') === undefined).assertTrue();
      expect(phonemeStateOf(state, USER, 'iː') === undefined).assertFalse();
    });

    it('ensure_round_rows_skips_graduated', 0, () => {
      const state = createEmptyState();
      addEntry(state, 'done');
      addGraduated(state, 'done', 1, NOW);
      ensureRoundRows(state, USER, ['done'], [], DAY);
      expect(itemStateOf(state, USER, 'done') === undefined).assertTrue();
    });

    // 第一轮以外：分数超过 80 的词优先回收，分数高的先，每轮最多 2 个；
    // 高分词不能从「其余按练次升序」那一步挤回来，否则配额形同虚设
    it('nearing_words_lead_rounds_after_the_first', 0, () => {
      const state = createEmptyState();
      const low1 = addItem(state, 'a');
      low1.graduationScore = 50;
      const low2 = addItem(state, 'b');
      low2.graduationScore = 50;
      // 补足词量，让本轮不进入尾局（尾局不保护高分词）
      for (let i = 0; i < 8; i++) {
        const filler = addItem(state, `f${i}`);
        filler.graduationScore = 50;
      }
      const high1 = addItem(state, 'x');
      high1.graduationScore = 90;
      const high2 = addItem(state, 'y');
      high2.graduationScore = 85;
      const high3 = addItem(state, 'z');
      high3.graduationScore = 82;
      const second = buildRound(makeCtx(state, 2));
      // 分数降序：90 与 85 占前两位
      expect(second.words[0]).assertEqual('x');
      expect(second.words[1]).assertEqual('y');
      // 第三高的 82 不能绕过配额混进来
      expect(second.words.includes('z')).assertFalse();
      expect(second.words.length).assertEqual(12);
    });

    // 第一轮不加「即将毕业」档：高分词和其他词一样按字母序/练次排
    it('nearing_quota_is_skipped_on_the_first_round', 0, () => {
      const state = createEmptyState();
      const low1 = addItem(state, 'a');
      low1.graduationScore = 50;
      const high = addItem(state, 'z');
      high.graduationScore = 95;
      const first = buildRound(makeCtx(state, 1));
      // 第一轮不保护：两者都按 key 字母序，a 在 z 前面
      expect(first.words[0]).assertEqual('a');
      expect(first.words.includes('z')).assertTrue();
    });

    // 默认分值下分数只会落在 0/40/80/100，80 必须算「即将毕业」，
    // 用 > 会把整档漏空
    it('nearing_includes_exactly_80_points', 0, () => {
      const state = createEmptyState();
      const low1 = addItem(state, 'a');
      low1.graduationScore = 40;
      const low2 = addItem(state, 'b');
      low2.graduationScore = 40;
      const edge = addItem(state, 'z');
      edge.graduationScore = 80;
      const second = buildRound(makeCtx(state, 2));
      expect(second.words[0]).assertEqual('z');
    });

    // 阈值可调（50–99）：调低到 50 后，60 分与 50 分的词都算即将毕业
    it('nearing_threshold_follows_the_setting', 0, () => {
      const state = createEmptyState();
      state.settings.nearingProgress = 50;
      const low1 = addItem(state, 'a');
      low1.graduationScore = 50;
      const low2 = addItem(state, 'b');
      low2.graduationScore = 40;
      const mid = addItem(state, 'c');
      mid.graduationScore = 60;
      const second = buildRound(makeCtx(state, 2));
      // 都达阈值，按分数降序：60 在 50 前面
      expect(second.words[0]).assertEqual('c');
      expect(second.words[1]).assertEqual('a');
    });

    // 尾局：三个词都打满了当日 3 次，仍要被排出来（上限抬到 TAIL），且每词最多两份
    it('tail_round_brings_back_limit_reached_words', 0, () => {
      const state = createEmptyState();
      const at = new Date(2026, 0, 1, 12, 0, 0).getTime();
      for (let i = 0; i < 114; i++) {
        // 退役词不再抽到，排除抽查干扰（保留尾局语义）
        const g = addGraduated(state, `g${i}`, 1, at);
        g.graduateCount = 5;
      }
      const will = addItem(state, 'will');
      will.graduationScore = 40;
      const year = addItem(state, 'year');
      year.graduationScore = 80;
      const also = addItem(state, 'also');
      also.graduationScore = 80;
      for (const item of [will, year, also]) {
        countDailyPractice(item, DAY, 1);
        countDailyPractice(item, DAY, 2);
        countDailyPractice(item, DAY, 3);
      }
      const plan = buildRound(makeCtx(state, 22, ['will', 'year', 'also']));
      // 3 个词 × 最多两份 = 6 张，而不是把 3 个词铺满 12 格
      expect(plan.words.length).assertEqual(6);
      expect(plan.words.includes('will')).assertTrue();
      expect(plan.words.includes('year')).assertTrue();
      expect(plan.words.includes('also')).assertTrue();
      const counts: Map<string, number> = new Map<string, number>();
      for (const key of plan.words) {
        const used = counts.get(key);
        counts.set(key, used === undefined ? 1 : used + 1);
      }
      counts.forEach((value: number) => {
        expect(value <= 2).assertTrue();
      });
    });

    // 尾局硬上限取消：池内唯一的未毕业词练满 TAIL 次后仍要进轮次，
    // 否则用户只能开「0 张卡」的空轮（同轮重复仍限 2 份）
    it('tail_limit_no_longer_ends_the_day', 0, () => {
      const state = createEmptyState();
      const at = new Date(2026, 0, 1, 12, 0, 0).getTime();
      for (let i = 0; i < 114; i++) {
        // 退役词不再抽到，排除抽查干扰（保留尾局语义）
        const g = addGraduated(state, `g${i}`, 1, at);
        g.graduateCount = 5;
      }
      const will = addItem(state, 'will');
      will.graduationScore = 40;
      for (let i = 1; i <= DAILY_PRACTICE_LIMIT_TAIL; i++) {
        countDailyPractice(will, DAY, i);
      }
      const plan = buildRound(makeCtx(state, 22, ['will']));
      expect(plan.words.includes('will')).assertTrue();
      expect(plan.words.length).assertEqual(2);
    });

    // 尾局不再保护高分词：未毕业词一轮装得下时，80 分以上的词也能进补齐段
    it('tail_round_lets_nearing_words_fill_the_round', 0, () => {
      const state = createEmptyState();
      const keys: string[] = [];
      for (let i = 0; i < 12; i++) {
        const key = `w${i}`;
        const item = addItem(state, key);
        item.graduationScore = i === 0 ? 40 : 80;
        keys.push(key);
      }
      const plan = buildRound(makeCtx(state, 22, keys));
      expect(plan.words.length).assertEqual(12);
      for (const key of keys) {
        expect(plan.words.includes(key)).assertTrue();
      }
    });
  });
}
