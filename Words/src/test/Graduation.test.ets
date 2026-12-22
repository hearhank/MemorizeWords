import { describe, expect, it } from '@ohos/hypium';
import { AppState, GraduatedWord, ItemState, TypeScore, createEmptyState } from '../main/ets/model/Models';
import { SCORE_MAX, SCORE_MIN, WORD_QUIZ_TYPES, countDailyPractice, ensureTypeScore, graduatedOf,
  graduatedPracticeCountToday, itemStateOf, nextGraduationScore, practiceCountToday, recordRoundOutcome, settleDay,
  tallyAttempt, typeScoresOf } from '../main/ets/logic/Score';
import {
  DEGRADE_IDLE_DAYS,
  DEGRADE_MAX_LEARN_DAYS,
  FIRST_GRADUATE_LEVEL,
  SPOT_INTERVAL_MS,
  SPOT_RETIRE_LEVEL,
  checksToday,
  daysBetweenDays,
  degradeStaleWords,
  downgradeToNewWord,
  localDayKeyOf,
  resetSpotCycleScores,
  settleAndGraduate,
  settleGraduatedWord,
  sortSpotCandidates,
  spotCandidates,
  syncGraduation
} from '../main/ets/logic/Graduation';

const USER = 'u1';
const DAY = '2026-01-01';
const DAY_MS = 24 * 60 * 60 * 1000;
// 断档衰减用的累计学习天数，与毕业判定无关
const STUDY_DAYS = 3;

function addItem(state: AppState, key: string, passDays: number, createdDay: string = DAY): ItemState {
  const item: ItemState = {
    userId: USER,
    wordKey: key,
    passDays: passDays,
    lastPassDay: passDays > 0 ? DAY : '',
    showCount: 0,
    lastAt: 0,
    createdDay: createdDay,
    errorCount: 0,
    correctStreak: 0, correctCount: 0, wrongStreak: 0,
    // 有学习天数就视为已有成功轮次，满足「成功 > 失败」
    roundSuccess: passDays,
    roundFail: 0
  };
  state.itemStates.push(item);
  return item;
}

function addScore(state: AppState, key: string, type: string, score: number, passDay: string, fallback: number = 0): TypeScore {
  const row = ensureTypeScore(state, USER, key, type);
  row.score = score;
  row.passDay = passDay;
  row.fallbackCount = fallback;
  return row;
}

function passAllTypes(state: AppState, key: string, passDay: string): void {
  for (const type of WORD_QUIZ_TYPES) {
    addScore(state, key, type, 5, passDay);
  }
  const item = itemStateOf(state, USER, key);
  if (item !== undefined) {
    item.graduationScore = SCORE_MAX;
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

function mustGraduated(state: AppState, key: string): GraduatedWord {
  const word = graduatedOf(state, USER, key);
  if (!word) {
    throw new Error(`missing graduated row ${key}`);
  }
  return word;
}

export default function graduationTest() {
  describe('Graduation', () => {
    it('fresh_graduate_keeps_full_score', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', STUDY_DAYS);
      passAllTypes(state, 'cat', DAY);
      expect(syncGraduation(state, USER, 'cat', [], 1000)).assertTrue();
      const row = mustGraduated(state, 'cat');
      // 毕业保留满分：记录页「已毕业」按分数判定，清零要等进池时再做
      expect(row.graduationScore).assertEqual(SCORE_MAX);
      expect(row.checkCount).assertEqual(0);
      expect(row.lastCheckAt).assertEqual(1000);
    });

    it('graduates_as_soon_as_types_pass', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', 2);
      passAllTypes(state, 'cat', DAY);
      const graduated = syncGraduation(state, USER, 'cat', [], 1000);
      expect(graduated).assertTrue();
      const row = mustGraduated(state, 'cat');
      expect(row.graduated).assertEqual(1);
      expect(row.graduatedAt).assertEqual(1000);
      expect(row.graduateCount).assertEqual(2);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    it('study_days_graduates_and_removes_item_state', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', STUDY_DAYS);
      passAllTypes(state, 'cat', DAY);
      const graduated = syncGraduation(state, USER, 'cat', [], 2000);
      expect(graduated).assertTrue();
      const row = mustGraduated(state, 'cat');
      expect(row.graduated).assertEqual(1);
      expect(row.graduatedAt).assertEqual(2000);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    it('graduates_on_first_day', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0);
      item.graduationScore = SCORE_MAX;
      for (const type of WORD_QUIZ_TYPES) {
        tallyAttempt(state, USER, DAY, 'word', 'cat', type, true, 1);
      }
      recordRoundOutcome(state, USER, DAY, 1);
      settleDay(state, USER, DAY);
      expect(syncGraduation(state, USER, 'cat', [], 1000)).assertTrue();
      expect(mustGraduated(state, 'cat').graduated).assertEqual(1);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

        // 连续断档 DEGRADE_IDLE_DAYS 天就退化为新词
    it('idle_days_degrade_to_new_word', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 2, '2026-01-01');
      item.lastPassDay = '2026-01-01';
      // 01-02 ~ 01-05：连续 4 天没练，还不降级
      for (let n = 2; n <= 5; n++) {
        degradeStaleWords(state, USER, `2026-01-0${n}`, 0);
        expect(item.passDays).assertEqual(2);
      }
      expect(item.noPassStreak === undefined ? -1 : item.noPassStreak).assertEqual(DEGRADE_IDLE_DAYS - 1);
      // 01-06：第 5 天 → 回炉
      degradeStaleWords(state, USER, '2026-01-06', 0);
      expect(item.passDays).assertEqual(0);
      expect(item.lastPassDay).assertEqual('');
    });

    // 学满 DEGRADE_MAX_LEARN_DAYS 天仍未毕业 → 退化为新词
    it('old_word_degrades_after_the_learn_day_limit', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 2, '2026-01-01');
      item.learnStartDay = '2026-01-01';
      expect(daysBetweenDays('2026-01-01', '2026-01-15')).assertEqual(DEGRADE_MAX_LEARN_DAYS - 1);
      item.lastPassDay = '2026-01-14';
      degradeStaleWords(state, USER, '2026-01-15', 0);
      expect(item.passDays).assertEqual(2);
      item.lastPassDay = '2026-01-15';
      degradeStaleWords(state, USER, '2026-01-16', 0);
      expect(item.passDays).assertEqual(0);
    });

    // 退化后清空学习起点：否则 created_day 一直老着，第二天又会被判 15 天，词永远学不动
    it('degraded_word_restarts_its_learn_clock', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0, '2026-01-01');
      item.learnStartDay = '2026-01-01';
      item.lastPassDay = '2026-01-01';
      for (let n = 2; n <= 6; n++) {
        degradeStaleWords(state, USER, `2026-01-0${n}`, 0);
      }
      expect(item.learnStartDay).assertEqual('');
      // 新周期从第一次练习重新起算
      countDailyPractice(item, '2026-01-20', 1);
      expect(item.learnStartDay).assertEqual('2026-01-20');
      item.lastPassDay = '2026-01-20';
      const score = ensureTypeScore(state, USER, 'cat', 'audio');
      score.score = 3;
      score.passDay = '2026-01-20';
      degradeStaleWords(state, USER, '2026-01-21', 0);
      expect(score.score).assertEqual(3);
      expect(item.learnStartDay).assertEqual('2026-01-20');
    });

    // 当天练成功把断档计数清零
    it('successful_day_resets_idle_streak', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 2, '2026-01-01');
      item.lastPassDay = '2026-01-05';
      item.noPassStreak = 4;
      degradeStaleWords(state, USER, '2026-01-05', 0);
      expect(item.noPassStreak === undefined ? -1 : item.noPassStreak).assertEqual(0);
      expect(item.passDays).assertEqual(2);
    });

    // 答了但错的那些天也算没练：断档满 5 天照样回炉
    it('wrong_days_count_as_idle', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 1, '2026-01-01');
      item.lastPassDay = '2026-01-03';
      item.noPassStreak = 4;
      degradeStaleWords(state, USER, '2026-01-05', 0);
      expect(item.passDays).assertEqual(0);
    });

    // 一天只在「成功轮多于失败轮」时累计天数
    it('day_counts_only_when_won_rounds_beat_lost_rounds', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0, '2026-01-01');
      // 第一轮 1 对 2 错 → 失败轮
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true, 1);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'spelling', false, 1);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', false, 1);
      recordRoundOutcome(state, USER, DAY, 1);
      settleDay(state, USER, DAY);
      expect(item.passDays).assertEqual(0);
      // 第二轮净胜：1 胜 1 负仍是平局
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', true, 2);
      recordRoundOutcome(state, USER, DAY, 2);
      settleDay(state, USER, DAY);
      expect(item.passDays).assertEqual(0);
      // 第三轮（放宽准入）再胜：2 胜 1 负，累计 1 天
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', true, 3);
      recordRoundOutcome(state, USER, DAY, 3);
      settleDay(state, USER, DAY);
      expect(item.passDays).assertEqual(1);
    });

    it('graduates_on_first_settled_day', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0);
      item.graduationScore = SCORE_MAX;
      const now = new Date(`${DAY}T09:00:00`).getTime();
      for (const type of WORD_QUIZ_TYPES) {
        tallyAttempt(state, USER, DAY, 'word', 'cat', type, true, 1);
      }
      recordRoundOutcome(state, USER, DAY, 1);
      settleAndGraduate(state, USER, DAY, now, []);
      expect(mustGraduated(state, 'cat').graduated).assertEqual(1);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    // 退化为新词时题型通过记录与轮次计数全部清零，created_day 保留
    it('degrade_clears_practice_data', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 1, '2026-01-01');
      item.showCount = 4;
      item.correctCount = 5;
      item.roundSuccess = 3;
      item.roundFail = 2;
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, 7, '2026-01-01');
      }
      // 01-02 ~ 01-06：连续 5 天没练成功
      for (let n = 2; n <= 6; n++) {
        degradeStaleWords(state, USER, `2026-01-0${n}`, 0);
      }
      expect(item.passDays).assertEqual(0);
      expect(item.showCount).assertEqual(0);
      expect(item.correctCount).assertEqual(0);
      expect(item.roundSuccess).assertEqual(0);
      expect(item.roundFail).assertEqual(0);
      expect(item.lastPassDay).assertEqual('');
      for (const score of typeScoresOf(state, USER, 'cat')) {
        expect(score.score).assertEqual(0);
        expect(score.passDay).assertEqual('');
        expect(score.lastPassDay).assertEqual('');
      }
      expect(item.createdDay).assertEqual('2026-01-01');
    });

    // 天数归零的老词当天答对：加回 1 天，不降级
    it('zero_days_correct_answer_adds_day', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0);
      item.lastPassDay = '2025-12-01';
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, 0, '2025-12-01');
      }
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY, 0);
      const outcome = settleAndGraduate(state, USER, DAY,
        new Date(`${DAY}T09:00:00`).getTime(), []);
      expect(outcome.downgraded.length).assertEqual(0);
      expect(item.passDays).assertEqual(1);
      expect(item.lastPassDay).assertEqual(DAY);
    });

    // 1 对 2 错 → 净分 −1，记一次失败轮
    it('round_net_zero_counts_as_failure', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0);
      // 1 对 2 错 → net = 2 × 1 − 2 = 0，不算成功
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true, 1);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', false, 1);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', false, 1);
      recordRoundOutcome(state, USER, DAY, 1);
      expect(item.roundSuccess === undefined ? 0 : item.roundSuccess).assertEqual(0);
      expect(item.roundFail === undefined ? 0 : item.roundFail).assertEqual(1);
      // 净分为正时记一次成功
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true, 2);
      recordRoundOutcome(state, USER, DAY, 2);
      expect(item.roundSuccess === undefined ? 0 : item.roundSuccess).assertEqual(1);
    });

    // 题型齐全即毕业，不再要求当天净胜
    it('graduation_ignores_today_outcome', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', STUDY_DAYS);
      passAllTypes(state, 'cat', DAY);
      expect(syncGraduation(state, USER, 'cat', [], 5000)).assertTrue();
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    // 分数满 100 即可毕业，不看题型——三个选择题全对就够了
    it('graduates_at_full_score', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0);
      item.graduationScore = nextGraduationScore(0, 'audio', true);
      expect(syncGraduation(state, USER, 'cat', [], 1000)).assertFalse();
      item.graduationScore = nextGraduationScore(item.graduationScore, 'meaning', true);
      expect(syncGraduation(state, USER, 'cat', [], 1000)).assertFalse();
      item.graduationScore = nextGraduationScore(item.graduationScore, 'listen-word', true);
      expect(item.graduationScore).assertEqual(SCORE_MAX);
      expect(syncGraduation(state, USER, 'cat', [], 1000)).assertTrue();
      // 毕业保留满分，进池时才清零
      expect(mustGraduated(state, 'cat').graduationScore).assertEqual(SCORE_MAX);
    });

    // 一次填词（60）+ 一次选择（40）正好 100
    it('fill_plus_choice_reaches_full', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0);
      item.graduationScore = nextGraduationScore(0, 'spelling', true);
      item.graduationScore = nextGraduationScore(item.graduationScore, 'audio', true);
      expect(item.graduationScore).assertEqual(SCORE_MAX);
      expect(syncGraduation(state, USER, 'cat', [], 1000)).assertTrue();
    });

    // 答错扣分，分数台阶向下，夹在 -100
    it('wrong_answer_subtracts_and_clamps', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 0);
      item.graduationScore = nextGraduationScore(0, 'audio', true);
      item.graduationScore = nextGraduationScore(item.graduationScore, 'audio', false);
      expect(item.graduationScore).assertEqual(0);
      item.graduationScore = nextGraduationScore(item.graduationScore, 'spelling', false);
      expect(item.graduationScore).assertEqual(-60);
      item.graduationScore = nextGraduationScore(item.graduationScore, 'listen-spell', false);
      expect(item.graduationScore).assertEqual(SCORE_MIN);
      // 继续答对：-100 +40 = -60，再 +60+60+40 = 100（夹住）
      item.graduationScore = nextGraduationScore(SCORE_MIN, 'audio', true);
      expect(item.graduationScore).assertEqual(-60);
      item.graduationScore = nextGraduationScore(item.graduationScore, 'spelling', true);
      item.graduationScore = nextGraduationScore(item.graduationScore, 'spelling', true);
      item.graduationScore = nextGraduationScore(item.graduationScore, 'audio', true);
      expect(item.graduationScore).assertEqual(SCORE_MAX);
    });

    // 毕业词分数跌到 -100 降一级，并把分数归零（防止连续降级）
    it('graduate_drops_one_level_at_min_score', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'cat', 1, 1000);
      word.graduateCount = 2;
      word.graduationScore = -60;
      // 结算只看当天有作答的词，先造一条 day_score
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', false);
      expect(settleAndGraduate(state, USER, DAY, 5000, []).downgraded.length).assertEqual(0);
      word.graduationScore = SCORE_MIN;
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', false);
      settleAndGraduate(state, USER, DAY, 5000, []);
      expect(word.graduateCount).assertEqual(1);
      expect(word.graduationScore).assertEqual(0);
    });

    // 等级降到 0 退回旧词：不再当新词，保留 created_day
    it('level_zero_returns_old_word_not_new', 0, () => {
      const state = createEmptyState();
      const word = addGraduated(state, 'cat', 1, 1000);
      word.graduateCount = 1;
      word.graduationScore = SCORE_MIN;
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', false);
      settleAndGraduate(state, USER, DAY, 5000, []);
      expect(word.graduated).assertEqual(0);
      expect(word.graduateCount).assertEqual(0);
      const item = itemStateOf(state, USER, 'cat');
      if (item === undefined) {
        expect(false).assertTrue();
        return;
      }
      expect(item.isNew).assertEqual(0);
    });

    // 毕业要删 item_state：当日练次必须先搬到毕业行，否则刚答对的那一次当场归零
    it('graduation_keeps_today_practice_count', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', STUDY_DAYS);
      passAllTypes(state, 'cat', DAY);
      countDailyPractice(item, DAY, 7);
      expect(syncGraduation(state, USER, 'cat', [], 5000)).assertTrue();
      const row = mustGraduated(state, 'cat');
      expect(row.dayPracticeDay).assertEqual(DAY);
      expect(row.dayPracticeCount).assertEqual(1);
      expect(row.dayPracticeMark).assertEqual(7);
      expect(graduatedPracticeCountToday(row, DAY)).assertEqual(1);
    });

    // 降级回新词会新建 item_state：当日练次要从毕业行搬过来，不能归零
    it('downgrade_keeps_today_practice_count', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduateCount = 1;
      row.dayPracticeDay = DAY;
      row.dayPracticeCount = 2;
      row.dayPracticeMark = 9;
      downgradeToNewWord(state, USER, 'cat', 9000);
      const item = itemStateOf(state, USER, 'cat');
      if (item === undefined) {
        expect(false).assertTrue();
        return;
      }
      expect(item.dayPracticeDay).assertEqual(DAY);
      expect(item.dayPracticeCount).assertEqual(2);
      expect(item.dayPracticeMark).assertEqual(9);
      expect(practiceCountToday(item, DAY)).assertEqual(2);
    });

    it('ignored_type_does_not_block_graduation', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', STUDY_DAYS);
      // 一个题型累计降级 3 次记 N/A（忽略），分数满 100 照样毕业
      for (let i = 0; i < WORD_QUIZ_TYPES.length - 1; i++) {
        addScore(state, 'cat', WORD_QUIZ_TYPES[i], 5, DAY);
      }
      addScore(state, 'cat', WORD_QUIZ_TYPES[WORD_QUIZ_TYPES.length - 1], 0, '', 3);
      item.graduationScore = SCORE_MAX;
      expect(syncGraduation(state, USER, 'cat', [], 6000)).assertTrue();
    });

    // 全题型 N/A 也直接毕业：题型条件满足即可
    it('all_types_na_graduates_immediately', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', 0);
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, 0, '', 3);
      }
      expect(syncGraduation(state, USER, 'cat', [], 3000)).assertTrue();
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    it('graduation_keeps_type_scores', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', STUDY_DAYS);
      let index = 1;
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, index, DAY);
        index += 1;
      }
      syncGraduation(state, USER, 'cat', [], 4000);
      const scores = typeScoresOf(state, USER, 'cat');
      expect(scores.length).assertEqual(WORD_QUIZ_TYPES.length);
      expect(scores[0].score).assertEqual(1);
      expect(scores[4].score).assertEqual(5);
    });

    it('retires_at_level_five', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      const row = addGraduated(state, 'cat', 1, now - 6 * DAY_MS);
      row.graduateCount = SPOT_RETIRE_LEVEL;
      expect(spotCandidates(state, USER, now).length).assertEqual(0);
    });

    // 首次毕业（lastCheckAt = 0）次日起才可抽：当天毕业当天不抽
    it('fresh_graduate_is_due_next_day', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      addGraduated(state, 'cat', 1, now);
      expect(spotCandidates(state, USER, now).length).assertEqual(0);
      expect(spotCandidates(state, USER, now + DAY_MS).length).assertEqual(1);
    });

    // 已完成过一轮抽查的词：距上次完成满 7 天才再抽
    it('spot_needs_seven_days_since_last_check', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      const row = addGraduated(state, 'cat', 1, now - 20 * DAY_MS, now - 6 * DAY_MS);
      row.checkCount = 1;
      expect(spotCandidates(state, USER, now).length).assertEqual(0);
      row.lastCheckAt = now - 7 * DAY_MS;
      expect(spotCandidates(state, USER, now).length).assertEqual(1);
    });

    it('sorts_spot_candidates_by_count_then_dates', 0, () => {
      const state = createEmptyState();
      const a = addGraduated(state, 'ape', 1, 1000);
      const b = addGraduated(state, 'bee', 1, 500);
      const c = addGraduated(state, 'cow', 1, 500, 100);
      const sorted = sortSpotCandidates([a, c, b]);
      expect(sorted[0].wordKey).assertEqual('bee');
      expect(sorted[1].wordKey).assertEqual('cow');
      expect(sorted[2].wordKey).assertEqual('ape');
    });

    // 分数满 100：重新毕业，等级 +1、分数归零并开始 7 天冷却
    it('full_score_regraduates_and_starts_cooldown', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduateCount = 2;
      row.graduationScore = SCORE_MAX;
      // 升级要由当天真实作答产生：先记一条当天的练次
      row.dayPracticeDay = localDayKeyOf(5000);
      row.dayPracticeCount = 1;
      expect(settleGraduatedWord(state, USER, 'cat', 5000)).assertEqual('regraduated');
      expect(row.graduateCount).assertEqual(3);
      expect(row.checkCount).assertEqual(1);
      // 满 100 只升级，分数留给界面看；下次被抽进池时再清零
      expect(row.graduationScore).assertEqual(SCORE_MAX);
      expect(row.lastCheckAt).assertEqual(5000);
      // 冷却期内不再抽到，满 7 天后重新进入候选
      expect(spotCandidates(state, USER, 5000 + SPOT_INTERVAL_MS - 1).length).assertEqual(0);
      expect(spotCandidates(state, USER, 5000 + SPOT_INTERVAL_MS).length).assertEqual(1);
    });

    // 满 100 但当天一次都没作答（词没被抽进池）：不能凭空升级
    it('full_score_without_practice_today_keeps_level', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduateCount = 2;
      row.checkCount = 1;
      row.lastCheckAt = 1000;
      row.graduationScore = SCORE_MAX;
      const now = 1000 + SPOT_INTERVAL_MS;
      expect(settleGraduatedWord(state, USER, 'cat', now)).assertEqual('none');
      expect(row.graduateCount).assertEqual(2);
      expect(row.lastCheckAt).assertEqual(1000);
      expect(row.graduationScore).assertEqual(SCORE_MAX);
    });

    // 满 100 保留满格，等下次被抽进学习池才清零；冷却期内的词不清
    it('resets_full_score_only_when_entering_pool', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      const row = addGraduated(state, 'cat', 1, now - DAY_MS);
      row.graduationScore = SCORE_MAX;
      // 不在池子里：不动分数
      expect(resetSpotCycleScores(state, USER, ['dog'], now)).assertFalse();
      expect(row.graduationScore).assertEqual(SCORE_MAX);
      // 冷却期只约束「完成过抽查循环」的词；首轮毕业的满格词进池就该清零
      row.checkCount = 1;
      row.lastCheckAt = now;
      expect(resetSpotCycleScores(state, USER, ['cat'], now + 1000)).assertFalse();
      expect(row.graduationScore).assertEqual(SCORE_MAX);
      // 冷却结束、被抽进池：清零，开始新一轮
      expect(resetSpotCycleScores(state, USER, ['cat'], now + SPOT_INTERVAL_MS)).assertTrue();
      expect(row.graduationScore).assertEqual(0);
      expect(row.lastCheckAt).assertEqual(0);
    });

    // 每轮开场都会重跑进池清零：当天刚毕业的词必须留住满格，否则记录页当天就掉回未毕业
    it('fresh_graduate_keeps_score_for_the_rest_of_the_day', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      const row = addGraduated(state, 'cat', 1, now);
      row.graduationScore = SCORE_MAX;
      expect(resetSpotCycleScores(state, USER, ['cat'], now + 60 * 1000)).assertFalse();
      expect(row.graduationScore).assertEqual(SCORE_MAX);
      expect(row.lastCheckAt).assertEqual(0);
    });

    // 毕业当天的满格分数只代表「已毕业」，不能被当成完成一轮抽查而升级
    it('fresh_graduate_is_not_settled_as_a_check', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      const row = addGraduated(state, 'cat', 1, now);
      row.graduateCount = FIRST_GRADUATE_LEVEL;
      row.graduationScore = SCORE_MAX;
      row.lastCheckAt = now;
      expect(settleGraduatedWord(state, USER, 'cat', now)).assertEqual('none');
      expect(row.graduateCount).assertEqual(FIRST_GRADUATE_LEVEL);
      expect(row.graduationScore).assertEqual(SCORE_MAX);
    });

    // 结算扫描全部毕业词：分数满 100 不依赖当日 day_score
    it('settle_regraduates_full_score_word', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduationScore = SCORE_MAX;
      row.dayPracticeDay = localDayKeyOf(6000);
      row.dayPracticeCount = 1;
      const outcome = settleAndGraduate(state, USER, DAY, 6000, []);
      expect(row.graduateCount).assertEqual(3);
      expect(row.graduationScore).assertEqual(SCORE_MAX);
      expect(row.lastCheckAt).assertEqual(6000);
      // 重新毕业要能上报给上层发一条进度消息，否则记录页上「答对却 0 分」无从解释
      expect(outcome.regraduated.includes('cat')).assertTrue();
      expect(outcome.downgraded.length).assertEqual(0);
    });

    // 第 4 级再满 100：升到 5 级退役，之后不再抽查
    it('regraduates_to_level_five_then_retires', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduateCount = SPOT_RETIRE_LEVEL - 1;
      row.graduationScore = SCORE_MAX;
      row.dayPracticeDay = localDayKeyOf(5000);
      row.dayPracticeCount = 1;
      expect(settleGraduatedWord(state, USER, 'cat', 5000)).assertEqual('regraduated');
      expect(row.graduateCount).assertEqual(SPOT_RETIRE_LEVEL);
      expect(row.checkCount).assertEqual(SPOT_RETIRE_LEVEL - 2);
      expect(spotCandidates(state, USER, 5000 + SPOT_INTERVAL_MS).length).assertEqual(0);
    });

    // 分数跌到 -100：降一级，分数归零（防止同一天连续掉级）
    it('min_score_drops_one_level', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduateCount = 2;
      row.graduationScore = SCORE_MIN;
      expect(settleGraduatedWord(state, USER, 'cat', 5000)).assertEqual('none');
      expect(row.graduateCount).assertEqual(1);
      expect(row.checkCount).assertEqual(0);
      expect(row.graduationScore).assertEqual(0);
    });

    it('checks_today_counts_graduated_words_only', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'done', 1, 1000, 2000, 0);
      addGraduated(state, 'other', 1, 1000, 2000, 0);
      addGraduated(state, 'dropped', 0, 1000, 2000, 0);
      expect(checksToday(state, USER, 1500, 2500)).assertEqual(2);
    });

    // 当天刚毕业的词只算「今天毕业」，不算「今天抽查过一次」
    it('checks_today_skips_fresh_graduate', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 2000);
      row.checkCount = 0;
      row.lastCheckAt = 2000;
      expect(checksToday(state, USER, 1500, 2500)).assertEqual(0);
      // 完成过一轮抽查循环的词照常计入
      row.checkCount = 1;
      expect(checksToday(state, USER, 1500, 2500)).assertEqual(1);
    });

    // 等级减到 0 退回旧词：答题数据清零，created_day 保留
    it('level_zero_downgrade_returns_old_word', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 3, '2025-12-01');
      item.showCount = 9;
      item.lastAt = 77;
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduateCount = 1;
      row.graduationScore = SCORE_MIN;
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, 7, DAY, 3);
      }
      expect(settleGraduatedWord(state, USER, 'cat', 7000)).assertEqual('downgraded');
      expect(row.graduated).assertEqual(0);
      expect(row.graduatedAt).assertEqual(0);
      expect(row.fiveTypesDoneAt).assertEqual(0);
      expect(row.checkCount).assertEqual(0);
      const scores = typeScoresOf(state, USER, 'cat');
      for (const score of scores) {
        expect(score.score).assertEqual(0);
        expect(score.passDay).assertEqual('');
        expect(score.fallbackCount).assertEqual(0);
      }
      const downgraded = itemStateOf(state, USER, 'cat');
      expect(downgraded === undefined).assertFalse();
      if (downgraded) {
        expect(downgraded.passDays).assertEqual(0);
        expect(downgraded.lastPassDay).assertEqual('');
        expect(downgraded.showCount).assertEqual(0);
        expect(downgraded.createdDay).assertEqual('2025-12-01');
      }
    });

    it('downgraded_word_does_not_take_today_new_quota', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      row.graduateCount = 1;
      row.graduationScore = SCORE_MIN;
      addScore(state, 'cat', 'meaning', 3, DAY);
      settleGraduatedWord(state, USER, 'cat', 8000);
      expect(row.graduated).assertEqual(0);
      const item = itemStateOf(state, USER, 'cat');
      expect(item === undefined).assertFalse();
      if (item) {
        expect(item.createdDay).assertEqual('');
      }
    });
  });
}
