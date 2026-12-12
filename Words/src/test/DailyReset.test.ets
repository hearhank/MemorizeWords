import { describe, expect, it } from '@ohos/hypium';
import {
  AppState,
  ConsolidationChain,
  DayScore,
  GraduatedWord,
  ItemState,
  PhonemeState,
  RoundLog,
  TypeScore,
  createEmptyState
} from '../main/ets/model/Models';
import { resetDailyPlan } from '../main/ets/logic/DailyReset';
import { getDayState } from '../main/ets/logic/Scheduler';

const USER = 'u1';
const OTHER = 'u2';
const DAY = '2026-01-01';
const YESTERDAY = '2025-12-31';
const DAY_NOON = new Date(2026, 0, 1, 12).getTime();
const YESTERDAY_NOON = new Date(2025, 11, 31, 12).getTime();

function addItem(state: AppState, key: string, userId: string = USER): ItemState {
  const item: ItemState = {
    userId: userId,
    wordKey: key,
    passDays: 3,
    lastPassDay: DAY,
    noPassStreak: 1,
    showCount: 5,
    lastAt: 999,
    createdDay: YESTERDAY,
    errorCount: 2,
    correctStreak: 1,
    correctCount: 4,
    wrongStreak: 1,
    roundSuccess: 2,
    roundFail: 1,
    lastDecayDay: DAY,
    dayPracticeDay: DAY,
    dayPracticeCount: 2,
    dayPracticeMark: 111,
    learnStartDay: YESTERDAY,
    dayRoundDay: DAY,
    dayRoundCount: 2,
    dayRoundsWon: 1,
    dayRoundsLost: 1,
    dayLastRoundFailed: 1,
    graduationScore: 60,
    isNew: 1
  };
  state.itemStates.push(item);
  return item;
}

function addScore(state: AppState, key: string, userId: string = USER): TypeScore {
  const row: TypeScore = {
    userId: userId,
    wordKey: key,
    type: 'audio',
    score: 80,
    passDay: DAY,
    passCount: 3,
    fallbackCount: 1,
    lastPassDay: DAY,
    practiceCount: 2
  };
  state.typeScores.push(row);
  return row;
}

function addGraduated(state: AppState, key: string, graduated: number, userId: string = USER): GraduatedWord {
  const word: GraduatedWord = {
    userId: userId,
    wordKey: key,
    graduated: graduated,
    fiveTypesDoneAt: 1000,
    graduatedAt: 2000,
    checkCount: 2,
    lastCheckAt: 3000,
    lastCheckType: 'audio',
    pendingRecheck: 0,
    failCount: 1,
    errorCount: 0,
    correctStreak: 0,
    correctCount: 0,
    wrongStreak: 0,
    graduateCount: 2,
    dayPracticeDay: DAY,
    dayPracticeCount: 3,
    dayPracticeMark: 222,
    graduationScore: 100
  };
  state.graduatedWords.push(word);
  return word;
}

function addPhoneme(state: AppState, symbol: string, userId: string = USER): PhonemeState {
  const row: PhonemeState = {
    userId: userId,
    symbol: symbol,
    score: 50,
    showCount: 3,
    lastAt: 100,
    lastResult: 1,
    errorCount: 0,
    correctStreak: 0,
    correctCount: 0,
    wrongStreak: 0,
    studyDays: 2,
    dayRoundDay: DAY,
    dayRoundCount: 2,
    dayPracticeDay: DAY,
    dayPracticeCount: 1,
    dayPracticeMark: 333
  };
  state.phonemeStates.push(row);
  return row;
}

function addDayScore(state: AppState, day: string, userId: string = USER): void {
  const row: DayScore = {
    userId: userId,
    day: day,
    kind: 'word',
    itemKey: 'w',
    type: 'audio',
    correct: 1,
    wrong: 0,
    settled: 0,
    roundIndex: 1
  };
  state.dayScores.push(row);
}

function addRoundLog(state: AppState, startedAt: number, userId: string = USER): void {
  const row: RoundLog = { id: `${userId}-${startedAt}`, userId: userId, startedAt: startedAt, items: [] };
  state.roundLogs.push(row);
}

function addChain(state: AppState, day: string, userId: string = USER): void {
  const chain: ConsolidationChain = {
    userId: userId,
    day: day,
    roundEndAt: 100,
    stage: 'waiting5',
    pack: [],
    firstDoneAt: 0,
    roundIndex: 1
  };
  state.consolidation.push(chain);
}

export default function dailyResetTest() {
  describe('DailyReset', () => {
    it('clears_ungraduated_word_state_but_keeps_created_day', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'w');
      addScore(state, 'w');
      resetDailyPlan(state, USER, DAY);
      expect(item.passDays).assertEqual(0);
      expect(item.lastPassDay).assertEqual('');
      expect(item.noPassStreak).assertEqual(0);
      expect(item.showCount).assertEqual(0);
      expect(item.lastAt).assertEqual(0);
      expect(item.errorCount).assertEqual(0);
      expect(item.correctStreak).assertEqual(0);
      expect(item.correctCount).assertEqual(0);
      expect(item.wrongStreak).assertEqual(0);
      expect(item.roundSuccess).assertEqual(0);
      expect(item.roundFail).assertEqual(0);
      expect(item.lastDecayDay).assertEqual('');
      expect(item.dayPracticeDay).assertEqual('');
      expect(item.dayPracticeCount).assertEqual(0);
      expect(item.dayPracticeMark).assertEqual(0);
      expect(item.learnStartDay).assertEqual('');
      expect(item.dayRoundDay).assertEqual('');
      expect(item.dayRoundCount).assertEqual(0);
      expect(item.dayRoundsWon).assertEqual(0);
      expect(item.dayRoundsLost).assertEqual(0);
      expect(item.dayLastRoundFailed).assertEqual(0);
      expect(item.graduationScore).assertEqual(0);
      expect(item.isNew).assertEqual(0);
      // createdDay 保留：不重新占用新词定额
      expect(item.createdDay).assertEqual(YESTERDAY);
      const score = state.typeScores[0];
      expect(score.score).assertEqual(0);
      expect(score.passDay).assertEqual('');
      // 练次不在每日重置里清：它只在词进入学习池时归零，否则多日才毕业的词每天都会从同一题型重来
      expect(score.passCount).assertEqual(3);
      expect(score.practiceCount).assertEqual(2);
      expect(score.fallbackCount).assertEqual(0);
      expect(score.lastPassDay).assertEqual('');
    });

    it('keeps_graduated_words_clears_daily_practice_and_drops_pending_rows', 0, () => {
      const state = createEmptyState();
      const done = addGraduated(state, 'done', 1);
      addGraduated(state, 'pending', 0);
      addScore(state, 'pending');
      resetDailyPlan(state, USER, DAY);
      // 已毕业词保留：状态与抽查记录不动，仅清当日练次
      expect(state.graduatedWords.length).assertEqual(1);
      expect(done.graduated).assertEqual(1);
      expect(done.checkCount).assertEqual(2);
      expect(done.lastCheckAt).assertEqual(3000);
      expect(done.graduationScore).assertEqual(100);
      expect(done.dayPracticeDay).assertEqual('');
      expect(done.dayPracticeCount).assertEqual(0);
      expect(done.dayPracticeMark).assertEqual(0);
      // 待满日词的毕业行删除，其题型分也清 0
      expect(state.graduatedWords.some((g: GraduatedWord) => g.wordKey === 'pending')).assertFalse();
      expect(state.typeScores[0].score).assertEqual(0);
    });

    it('keeps_graduated_type_progress_until_next_pool_entry', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'done', 1);
      const score = addScore(state, 'done');
      resetDailyPlan(state, USER, DAY);
      // 已毕业词的题型练次同样不按天清：进池那一刻才归零
      expect(score.passCount).assertEqual(3);
      expect(score.practiceCount).assertEqual(2);
      // 分数与通过日保留：毕业判定、报告页要用
      expect(score.score).assertEqual(80);
      expect(score.passDay).assertEqual(DAY);
      expect(score.lastPassDay).assertEqual(DAY);
    });

    it('clears_phoneme_daily_fields_but_keeps_score', 0, () => {
      const state = createEmptyState();
      const p = addPhoneme(state, 'a');
      resetDailyPlan(state, USER, DAY);
      expect(p.dayRoundDay).assertEqual('');
      expect(p.dayRoundCount).assertEqual(0);
      expect(p.dayPracticeDay).assertEqual('');
      expect(p.dayPracticeCount).assertEqual(0);
      expect(p.dayPracticeMark).assertEqual(0);
      expect(p.score).assertEqual(50);
      expect(p.studyDays).assertEqual(2);
    });

    it('clears_today_records_and_keeps_history', 0, () => {
      const state = createEmptyState();
      addDayScore(state, DAY);
      addDayScore(state, YESTERDAY);
      addRoundLog(state, DAY_NOON);
      addRoundLog(state, YESTERDAY_NOON);
      addChain(state, DAY);
      addChain(state, YESTERDAY);
      state.countedRounds.push(`${USER}|${DAY}#1#normal#plan`);
      state.countedRounds.push(`${USER}|${YESTERDAY}#1#normal#plan`);
      resetDailyPlan(state, USER, DAY);
      expect(state.dayScores.length).assertEqual(1);
      expect(state.dayScores[0].day).assertEqual(YESTERDAY);
      expect(state.roundLogs.length).assertEqual(1);
      expect(state.roundLogs[0].startedAt).assertEqual(YESTERDAY_NOON);
      expect(state.consolidation.length).assertEqual(1);
      expect(state.consolidation[0].day).assertEqual(YESTERDAY);
      expect(state.countedRounds.length).assertEqual(1);
      expect(state.countedRounds[0]).assertEqual(`${USER}|${YESTERDAY}#1#normal#plan`);
    });

    it('resets_day_state_and_marks_pool_for_rebuild', 0, () => {
      const state = createEmptyState();
      const dayState = getDayState(state, USER, DAY);
      dayState.sessions = 2;
      dayState.rounds = 3;
      dayState.studyRounds = 3;
      dayState.newIntroduced = 5;
      dayState.phonemes = ['a', 'b'];
      dayState.phonemesShown = ['a'];
      dayState.phonemesSettled = 1;
      dayState.poolWords = ['w1', 'w2'];
      dayState.poolPhonemes = ['a'];
      dayState.poolReady = 1;
      resetDailyPlan(state, USER, DAY);
      expect(dayState.sessions).assertEqual(0);
      expect(dayState.rounds).assertEqual(0);
      expect(dayState.studyRounds).assertEqual(0);
      expect(dayState.newIntroduced).assertEqual(0);
      expect(dayState.phonemesShown.length).assertEqual(0);
      expect(dayState.phonemesSettled).assertEqual(0);
      expect(dayState.poolWords === undefined || dayState.poolWords.length === 0).assertTrue();
      expect(dayState.poolReady).assertEqual(0);
      // 当天音标集合保留
      expect(dayState.phonemes.length).assertEqual(2);
    });

    it('does_not_touch_other_users', 0, () => {
      const state = createEmptyState();
      const mine = addItem(state, 'w', USER);
      const other = addItem(state, 'w', OTHER);
      addDayScore(state, DAY, OTHER);
      addChain(state, DAY, OTHER);
      state.countedRounds.push(`${OTHER}|${DAY}#1#normal#plan`);
      resetDailyPlan(state, USER, DAY);
      expect(mine.graduationScore).assertEqual(0);
      // 其他用户的词状态、作答、巩固链、计数键都不受影响
      expect(other.graduationScore).assertEqual(60);
      expect(other.passDays).assertEqual(3);
      expect(state.dayScores.length).assertEqual(1);
      expect(state.consolidation.length).assertEqual(1);
      expect(state.countedRounds.length).assertEqual(1);
    });
  });
}
