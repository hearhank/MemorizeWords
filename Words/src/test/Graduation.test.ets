import { describe, expect, it } from '@ohos/hypium';
import { AppState, GraduatedWord, ItemState, TypeScore, createEmptyState } from '../main/ets/model/Models';
import { WORD_QUIZ_TYPES, ensureTypeScore, graduatedOf, itemStateOf, recordRoundOutcome, settleDay, tallyAttempt, typeScoresOf } from '../main/ets/logic/Score';
import {
  GRADUATE_STUDY_DAYS,
  SPOT_INTERVAL_MS,
  applyRecheckResult,
  applySpotResult,
  checksToday,
  dailySpotQuota,
  decayStudyDays,
  sortSpotCandidates,
  spotBacklog,
  spotCandidates,
  syncGraduation
} from '../main/ets/logic/Graduation';

const USER = 'u1';
const DAY = '2026-01-01';
const DAY_MS = 24 * 60 * 60 * 1000;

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
    it('required_done_but_two_days_is_not_graduated', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 2);
      passAllTypes(state, 'cat', DAY);
      const graduated = syncGraduation(state, USER, 'cat', [], 1000);
      expect(graduated).assertFalse();
      const row = mustGraduated(state, 'cat');
      expect(row.graduated).assertEqual(0);
      expect(row.fiveTypesDoneAt).assertEqual(1000);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertFalse();
      expect(item.passDays).assertEqual(2);
    });

    it('study_days_graduates_and_removes_item_state', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', GRADUATE_STUDY_DAYS);
      passAllTypes(state, 'cat', DAY);
      const graduated = syncGraduation(state, USER, 'cat', [], 2000);
      expect(graduated).assertTrue();
      const row = mustGraduated(state, 'cat');
      expect(row.graduated).assertEqual(1);
      expect(row.graduatedAt).assertEqual(2000);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    it('all_types_passed_day_one_graduates_without_deadlock', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', 0);
      const days = ['2026-01-01', '2026-01-02', '2026-01-03', '2026-01-04'];
      let graduated = false;
      for (let i = 0; i < days.length; i++) {
        for (const type of WORD_QUIZ_TYPES) {
          tallyAttempt(state, USER, days[i], 'word', 'cat', type, true, 1);
        }
        // 轮末结算要在 settleDay 清零 correct/wrong 之前
        recordRoundOutcome(state, USER, days[i], 1);
        settleDay(state, USER, days[i]);
        graduated = syncGraduation(state, USER, 'cat', [], 1000 + i);
        if (i < days.length - 1) {
          expect(graduated).assertFalse();
          expect(mustGraduated(state, 'cat').graduated).assertEqual(0);
        }
      }
      expect(graduated).assertTrue();
      expect(mustGraduated(state, 'cat').graduated).assertEqual(1);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    it('study_days_decay_on_idle_days', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 3);
      // 没学的日子 −1
      decayStudyDays(state, USER, '2026-01-05');
      expect(item.passDays).assertEqual(2);
      // 同一自然日重复调用不再减
      decayStudyDays(state, USER, '2026-01-05');
      expect(item.passDays).assertEqual(2);
      // 当天学过（lastPassDay 已更新）不减
      item.lastPassDay = '2026-01-06';
      decayStudyDays(state, USER, '2026-01-06');
      expect(item.passDays).assertEqual(2);
      // 降到 0 后不再变负
      for (const day of ['2026-01-07', '2026-01-08', '2026-01-09']) {
        decayStudyDays(state, USER, day);
      }
      expect(item.passDays).assertEqual(0);
    });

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

    it('no_graduation_without_round_advantage', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', GRADUATE_STUDY_DAYS);
      passAllTypes(state, 'cat', DAY);
      item.roundSuccess = 1;
      item.roundFail = 2;
      expect(syncGraduation(state, USER, 'cat', [], 5000)).assertFalse();
      item.roundFail = 0;
      expect(syncGraduation(state, USER, 'cat', [], 5000)).assertTrue();
    });

    it('ignored_type_does_not_block_graduation', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', GRADUATE_STUDY_DAYS);
      // 5 个题型通过，最后 1 个累计降级 3 次记 N/A（忽略）
      for (let i = 0; i < WORD_QUIZ_TYPES.length - 1; i++) {
        addScore(state, 'cat', WORD_QUIZ_TYPES[i], 5, DAY);
      }
      addScore(state, 'cat', WORD_QUIZ_TYPES[WORD_QUIZ_TYPES.length - 1], 0, '', 3);
      const graduated = syncGraduation(state, USER, 'cat', [], 6000);
      expect(graduated).assertTrue();
    });

    it('all_types_na_is_allowed_to_graduate', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', 0);
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, 0, '', 3);
      }
      const graduated = syncGraduation(state, USER, 'cat', [], 3000);
      expect(graduated).assertTrue();
      expect(mustGraduated(state, 'cat').graduated).assertEqual(1);
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
    });

    it('graduation_keeps_type_scores', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat', GRADUATE_STUDY_DAYS);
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

    it('spot_needs_seven_days_since_graduation', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      addGraduated(state, 'cat', 1, now - 6 * DAY_MS);
      expect(spotCandidates(state, USER, now).length).assertEqual(0);
      const row = mustGraduated(state, 'cat');
      row.graduatedAt = now - SPOT_INTERVAL_MS;
      expect(spotCandidates(state, USER, now).length).assertEqual(1);
    });

    it('spot_needs_seven_days_since_last_check', 0, () => {
      const state = createEmptyState();
      const now = 30 * DAY_MS;
      addGraduated(state, 'cat', 1, now - 20 * DAY_MS, now - 6 * DAY_MS);
      expect(spotCandidates(state, USER, now).length).assertEqual(0);
      mustGraduated(state, 'cat').lastCheckAt = now - 7 * DAY_MS;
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

    it('wrong_spot_answer_freezes_type_and_adds_recheck', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000);
      applySpotResult(state, USER, 'cat', 'spelling', false, 5000);
      expect(row.checkCount).assertEqual(1);
      expect(row.failCount).assertEqual(1);
      expect(row.pendingRecheck).assertEqual(1);
      expect(row.lastCheckType).assertEqual('spelling');
      // 挂补考后不会再进抽查候选，这里记下作答时间作排序与名额判定用
      expect(row.lastCheckAt).assertEqual(5000);
    });

    it('checks_today_ignores_rechecks_and_downgraded_words', 0, () => {
      const state = createEmptyState();
      // 正常抽查（已毕业、不在补考中）
      addGraduated(state, 'done', 1, 1000, 2000, 0);
      // 待补考：由 spotBacklog 计入，不重复计入 checksToday
      addGraduated(state, 'pending', 1, 1000, 2000, 1);
      // 降级后的词不算毕业词
      addGraduated(state, 'dropped', 0, 1000, 2000, 0);
      expect(checksToday(state, USER, 1500, 2500)).assertEqual(1);
      expect(spotBacklog(state, USER)).assertEqual(1);
    });

    it('recheck_correct_restores_without_new_check_count', 0, () => {
      const state = createEmptyState();
      const row = addGraduated(state, 'cat', 1, 1000, 0, 1);
      row.checkCount = 4;
      applyRecheckResult(state, USER, 'cat', true, 6000);
      expect(row.pendingRecheck).assertEqual(0);
      expect(row.checkCount).assertEqual(4);
      expect(row.lastCheckAt).assertEqual(6000);
    });

    it('recheck_wrong_downgrades_word', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'cat', 3, '2025-12-01');
      item.showCount = 9;
      item.lastAt = 77;
      const row = addGraduated(state, 'cat', 1, 1000, 0, 1);
      row.checkCount = 5;
      row.failCount = 2;
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, 7, DAY, 3);
      }
      applyRecheckResult(state, USER, 'cat', false, 7000);
      expect(row.graduated).assertEqual(0);
      expect(row.graduatedAt).assertEqual(0);
      expect(row.fiveTypesDoneAt).assertEqual(0);
      expect(row.pendingRecheck).assertEqual(0);
      expect(row.checkCount).assertEqual(5);
      expect(row.failCount).assertEqual(2);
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
      const row = addGraduated(state, 'cat', 1, 1000, 0, 1);
      addScore(state, 'cat', 'meaning', 3, DAY);
      applyRecheckResult(state, USER, 'cat', false, 8000);
      expect(row.graduated).assertEqual(0);
      const item = itemStateOf(state, USER, 'cat');
      expect(item === undefined).assertFalse();
      if (item) {
        expect(item.createdDay).assertEqual('');
      }
    });

    it('daily_spot_quota_uses_ratio_and_round_cap', 0, () => {
      expect(dailySpotQuota(12, 3)).assertEqual(6);
      expect(dailySpotQuota(10, 2)).assertEqual(4);
    });

    // 比例可调：提高比例只在没撞上「单轮 2 个」硬顶时才会真正扩容
    it('daily_spot_quota_follows_the_configurable_ratio', 0, () => {
      // 默认 20%：6 词 × 10 轮 → ceil(12) = 12，低于 2×10 的硬顶
      expect(dailySpotQuota(6, 10)).assertEqual(12);
      expect(dailySpotQuota(6, 10, 5)).assertEqual(3);
      expect(dailySpotQuota(6, 10, 60)).assertEqual(20);
      // 硬顶始终生效：2 × 轮数
      expect(dailySpotQuota(30, 2, 60)).assertEqual(4);
      // 越界百分比向内夹到 5–60
      expect(dailySpotQuota(6, 10, 999)).assertEqual(20);
      expect(dailySpotQuota(6, 10, 0)).assertEqual(3);
    });
  });
}
