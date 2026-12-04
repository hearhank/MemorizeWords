import { describe, expect, it } from '@ohos/hypium';
import { AppState, GraduatedWord, ItemState, TypeScore, createEmptyState } from '../main/ets/model/Models';
import { WORD_QUIZ_TYPES, countDailyPractice, ensureTypeScore, itemStateOf, practiceCountToday, recordDayRound, typeScoresOf } from '../main/ets/logic/Score';
import { phonemeStateOf } from '../main/ets/logic/PhonemePlan';
import { dailySpotQuota } from '../main/ets/logic/Graduation';
import {
  RoundContext,
  buildRound,
  ensureDailyPool,
  ensureRoundRows,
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
    spotRatio: 20,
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
    // ADR 0005 §2：未通过题型数降序 → 最低分升序 → show_count 升序 → last_at 升序
    it('unfinished_sorted_by_difficulty', 0, () => {
      const state = createEmptyState();
      addItem(state, 'a');
      addItem(state, 'b');
      addItem(state, 'c');
      // a：4 个题型未通过，最低分 -3；b：1 个未通过，最低分 10；c：4 个未通过，最低分 0
      seedTypes(state, 'a', 1, -3);
      seedTypes(state, 'b', 4, 10);
      seedTypes(state, 'c', 1, 0);
      const plan = buildRound(makeCtx(state, 1));
      // 未通过多的排前面；同为 4 个时最低分低的在前
      expect(plan.words[0]).assertEqual('a');
      expect(plan.words[1]).assertEqual('c');
      expect(plan.words[2]).assertEqual('b');
    });

    it('unfinished_ties_break_by_show_count_then_last_at', 0, () => {
      const state = createEmptyState();
      const first = addItem(state, 'first');
      const second = addItem(state, 'second');
      seedTypes(state, 'first', 2, 0);
      seedTypes(state, 'second', 2, 0);
      // 同样难度：少展示的优先
      first.showCount = 3;
      second.showCount = 1;
      let plan = buildRound(makeCtx(state, 1));
      expect(indexOf(plan.words, 'second') < indexOf(plan.words, 'first')).assertTrue();
      // 展示次数也一样时，更早出现过的优先
      first.showCount = 1;
      first.lastAt = NOW - 1000;
      second.lastAt = NOW;
      plan = buildRound(makeCtx(state, 1));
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
      // 内容不足卡位时允许重复，保证每轮数量固定
      expect(plan.words.length).assertEqual(12);
    });

    // 当天练满 3 次的词不再进新轮；跨天重新计数
    it('daily_practice_limit_skips_word_in_new_round', 0, () => {
      const state = createEmptyState();
      const cat = addItem(state, 'cat');
      addItem(state, 'dog');
      seedTypes(state, 'cat', 0, 0);
      seedTypes(state, 'dog', 0, 0);
      countDailyPractice(cat, DAY, 1);
      countDailyPractice(cat, DAY, 2);
      countDailyPractice(cat, DAY, 3);
      countDailyPractice(cat, DAY, 3);
      expect(practiceCountToday(cat, DAY)).assertEqual(3);
      const plan = buildRound(makeCtx(state, 4));
      expect(plan.words.includes('cat')).assertFalse();
      expect(plan.words.includes('dog')).assertTrue();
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
      const plan = buildRound(makeCtx(state, 3));
      // 12 个卡位里有 11 个 0 轮词 → 第 12 个回填给进度最高的 behind
      expect(plan.words.includes('behind')).assertTrue();
      expect(plan.words.length).assertEqual(12);
    });

    // 当天已净胜的词收工：不再进入新轮（即使卡位还空着）
    it('won_today_word_stays_out_of_new_round', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 14; i++) {
        const key = `w${i}`;
        addItem(state, key);
        seedTypes(state, key, 0, 0);
      }
      const won = state.itemStates[0];
      recordDayRound(won, DAY, true);
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.words.includes(won.wordKey)).assertFalse();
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
      const first = makeCtx(state, 1, [], ['aɪ', 'iː', 'uː']);
      first.phonemeEnabled = true;
      first.random = () => 0;
      // 随机到 0 个，但前三轮保底 1 个
      expect(buildRound(first).phonemes.length).assertEqual(1);
      const later = makeCtx(state, 4, [], ['aɪ', 'iː', 'uː']);
      later.phonemeEnabled = true;
      later.random = () => 0;
      // 第四轮起允许 0 个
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

    // 池子：先装当日新词，不够容量就用更多新词补满
    it('daily_pool_takes_new_words_then_fills_to_cap', 0, () => {
      const state = createEmptyState();
      const candidates: string[] = [];
      for (let i = 0; i < 200; i++) {
        candidates.push(`n${i}`);
      }
      const pool = ensureDailyPool(state, USER, DAY, NOW, [], candidates);
      // 不学音标时容量 = 12 × 10 = 120
      expect(pool.words.length).assertEqual(120);
      expect(pool.words[0]).assertEqual('n0');
      expect(pool.words.includes('n119')).assertTrue();
      expect(pool.words.includes('n120')).assertFalse();
    });

    // 池子当天只建一次：再调用不会变
    it('daily_pool_is_fixed_within_the_day', 0, () => {
      const state = createEmptyState();
      const first = ensureDailyPool(state, USER, DAY, NOW, [], ['a', 'b']);
      const second = ensureDailyPool(state, USER, DAY, NOW, [], ['a', 'b', 'c']);
      expect(second.words.length).assertEqual(first.words.length);
      expect(second.words.includes('c')).assertFalse();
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

    it('recheck_stays_first', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'w', 1, 0, 0, 1);
      const plan = buildRound(makeCtx(state, 2));
      expect(plan.words[0]).assertEqual('w');
      expect(plan.recheckWords.includes('w')).assertTrue();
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
      // 只剩已毕业词时用重复条目把卡位补满
      expect(plan.words.length).assertEqual(12);
      expect(plan.words.includes('g0')).assertTrue();
      expect(plan.words.includes('g2')).assertTrue();
    });

    // ADR 0005 的构成顺序：补考 → 当天新词复现 → 待满日保底 → 抽查 → 旧词
    it('recheck_then_pending_graduation_then_spot', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'r', 1, 0, 0, 1);
      // 待满日按毕业进度 > 90% 判定：需要题型全过 + 3 个学习日 + 成功轮次占优
      const w = addItem(state, 'w');
      w.passDays = 3;
      w.roundSuccess = 2;
      addGraduated(state, 'w', 0, 0);
      passAllTypes(state, 'w');
      addGraduated(state, 's', 1, NOW - 8 * DAY_MS);
      const plan = buildRound(makeCtx(state, 1));
      expect(indexOf(plan.words, 'r')).assertEqual(0);
      // 待满日词保证进入本轮，且排在抽查之前
      expect(indexOf(plan.words, 'w') > 0).assertTrue();
      expect(indexOf(plan.words, 'w') < indexOf(plan.words, 's')).assertTrue();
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

    it('spot_check_respects_per_round_and_daily_quota', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 5; i++) {
        addGraduated(state, `s${i}`, 1, NOW - 8 * DAY_MS);
      }
      // 学习列表填到下限以上（120 × 50% = 60），抽查才走「每轮 2 个」的正常规则
      for (let i = 0; i < 60; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const first = buildRound(makeCtx(state, 1));
      let firstSpot = 0;
      for (const key of first.words) {
        if (key.startsWith('s')) {
          firstSpot += 1;
        }
      }
      expect(firstSpot).assertEqual(2);
      // 模拟当天已抽查 3 个
      for (let i = 0; i < 3; i++) {
        state.graduatedWords[i].lastCheckAt = DAY_START + 10;
      }
      const second = buildRound(makeCtx(state, 2));
      let secondSpot = 0;
      for (const key of second.words) {
        if (key.startsWith('s')) {
          secondSpot += 1;
        }
      }
      expect(secondSpot).assertEqual(2);
      expect(dailySpotQuota(12, 3)).assertEqual(6);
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
      // 抽查排在复习词之后：只要名额放宽，5 个候选都应进本轮
      let spotInPlan = 0;
      for (const key of plan.words) {
        if (key.startsWith('s')) {
          spotInPlan += 1;
        }
      }
      expect(spotInPlan >= 5).assertTrue();
    });

    it('full_pool_keeps_spot_limit_at_two', 0, () => {
      const state = createEmptyState();
      for (let i = 0; i < 5; i++) {
        addGraduated(state, `s${i}`, 1, NOW - 8 * DAY_MS);
      }
      for (let i = 0; i < 60; i++) {
        addItem(state, `o${i}`, '2025-12-01');
      }
      const plan = buildRound(makeCtx(state, 1));
      // 正常额度下抽查只出 2 个，无论排在哪
      let spotInPlan = 0;
      for (const key of plan.words) {
        if (key.startsWith('s')) {
          spotInPlan += 1;
        }
      }
      expect(spotInPlan).assertEqual(2);
      // 抽查排在复习词之后
      expect(plan.words[0].startsWith('s')).assertFalse();
    });

    it('limits_derive_from_pool_cap', 0, () => {
      // 池子容量只由「每轮词数 × 10」决定，音标不再单独预留名额
      expect(learningPoolSize(12)).assertEqual(120);
      expect(learningPoolSize(6)).assertEqual(60);
    });

    it('phoneme_quota_is_random_within_daily_total', 0, () => {
      const state = createEmptyState();
      const ctx = makeCtx(state, 1, [], ['aɪ', 'iː', 'uː']);
      ctx.phonemeEnabled = true;
      // random 接近 1 → 取满池内音标
      ctx.random = () => 0.99;
      expect(buildRound(ctx).phonemes.length).assertEqual(3);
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
      expect(plan.words.length).assertEqual(12);
      const on = makeCtx(state, 1, ['a', 'b'], ['aɪ', 'iː', 'uː']);
      on.phonemeEnabled = true;
      const planOn = buildRound(on);
      // random = 0.5 → floor(0.5 × (3+1)) = 2 个音标
      expect(planOn.phonemeQuota).assertEqual(2);
      expect(planOn.wordSlots).assertEqual(10);
      expect(planOn.phonemes.length).assertEqual(2);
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
      expect(dailySpotQuota(12, 3)).assertEqual(6);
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
  });
}
