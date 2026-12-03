import { describe, expect, it } from '@ohos/hypium';
import { AppState, ItemState, TypeScore, createEmptyState } from '../main/ets/model/Models';
import {
  RoundAttempts,
  WORD_QUIZ_TYPES,
  allRequiredPassed,
  allTypesNA,
  ensureTypeScore,
  isNA,
  itemStateOf,
  pickType,
  recordFallback,
  recordRoundOutcome,
  requiredTypes,
  resetFallback,
  settleDay,
  tallyAttempt,
  typeScoreOf
} from '../main/ets/logic/Score';

const USER = 'u1';
const DAY = '2026-01-01';
const DAY2 = '2026-01-02';

function addItem(state: AppState, key: string, passDays: number = 0): ItemState {
  const item: ItemState = {
    userId: USER,
    wordKey: key,
    passDays: passDays,
    lastPassDay: '',
    showCount: 0,
    lastAt: 0,
    createdDay: DAY,
    errorCount: 0,
    correctStreak: 0, correctCount: 0, wrongStreak: 0
  };
  state.itemStates.push(item);
  return item;
}

function addScore(
  state: AppState,
  key: string,
  type: string,
  score: number,
  passDay: string = '',
  fallbackCount: number = 0
): TypeScore {
  const row = ensureTypeScore(state, USER, key, type);
  row.score = score;
  row.passDay = passDay;
  row.fallbackCount = fallbackCount;
  return row;
}

function mustScore(state: AppState, key: string, type: string): TypeScore {
  const row = typeScoreOf(state, USER, key, type);
  if (!row) {
    throw new Error(`missing type score ${key}/${type}`);
  }
  return row;
}

// 给一个词写入五个题型，全部通过
function passAllTypes(state: AppState, key: string, day: string, score: number = 5): void {
  for (const type of WORD_QUIZ_TYPES) {
    addScore(state, key, type, score, day);
  }
}

export default function scoreTest() {
  describe('Score', () => {
    it('one_correct_settles_as_pass', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat');
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY, 0);
      settleDay(state, USER, DAY);
      const row = mustScore(state, 'cat', 'meaning');
      expect(row.score).assertEqual(1);
      expect(row.passDay).assertEqual(DAY);
      expect(row.passCount).assertEqual(1);
      const item = itemStateOf(state, USER, 'cat');
      expect(item === undefined).assertFalse();
      if (item) {
        expect(item.passDays).assertEqual(1);
        expect(item.lastPassDay).assertEqual(DAY);
      }
    });

    // 题型通过要「累计答对多于答错」：1 对 1 错只是抵消，不算过
    it('wrong_then_correct_is_not_enough', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat');
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', false);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY, 0);
      settleDay(state, USER, DAY);
      const row = mustScore(state, 'cat', 'meaning');
      expect(row.score).assertEqual(0);
      expect(row.passDay).assertEqual('');
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        // 本轮打成平局，不算成功轮，当天也不涨天数
        expect(item.passDays).assertEqual(0);
      }
    });

    it('two_wrongs_then_correct_does_not_pass', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat');
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', false);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', false);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY, 0);
      settleDay(state, USER, DAY);
      const row = mustScore(state, 'cat', 'meaning');
      expect(row.score).assertEqual(-1);
      expect(row.passDay).assertEqual('');
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.passDays).assertEqual(0);
      }
    });

    it('settle_same_day_twice_is_idempotent', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat');
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY, 0);
      const first = settleDay(state, USER, DAY);
      const second = settleDay(state, USER, DAY);
      expect(first.rows).assertEqual(1);
      expect(second.rows).assertEqual(0);
      const row = mustScore(state, 'cat', 'meaning');
      expect(row.score).assertEqual(1);
      expect(row.passCount).assertEqual(1);
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.passDays).assertEqual(1);
      }
    });

    it('settles_each_day_separately', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat');
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY, 0);
      settleDay(state, USER, DAY);
      tallyAttempt(state, USER, DAY2, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY2, 0);
      settleDay(state, USER, DAY2);
      const row = mustScore(state, 'cat', 'meaning');
      expect(row.score).assertEqual(2);
      expect(row.passCount).assertEqual(2);
      expect(row.passDay).assertEqual(DAY);
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.passDays).assertEqual(2);
        expect(item.lastPassDay).assertEqual(DAY2);
      }
    });

    it('pass_days_increases_once_per_day', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat');
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', true);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, DAY, 0);
      settleDay(state, USER, DAY);
      // 同一天第二轮的胜局不再累加天数
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', true, 2);
      recordRoundOutcome(state, USER, DAY, 2);
      settleDay(state, USER, DAY);
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.passDays).assertEqual(1);
      }
      expect(mustScore(state, 'cat', 'audio').passDay).assertEqual(DAY);
      expect(mustScore(state, 'cat', 'meaning').passDay).assertEqual(DAY);
    });

    // 一天里赢一轮输一轮是平局：不算成功天
    it('tied_day_does_not_count', 0, () => {
      const state = createEmptyState();
      addItem(state, 'cat');
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', true, 1);
      recordRoundOutcome(state, USER, DAY, 1);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', false, 2);
      recordRoundOutcome(state, USER, DAY, 2);
      settleDay(state, USER, DAY);
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.passDays).assertEqual(0);
      }
    });

    it('rejects_fourth_attempt_in_same_round', 0, () => {
      const attempts = new RoundAttempts();
      expect(attempts.record('cat', 'meaning')).assertTrue();
      expect(attempts.record('cat', 'meaning')).assertTrue();
      expect(attempts.record('cat', 'meaning')).assertTrue();
      expect(attempts.record('cat', 'meaning')).assertFalse();
      // 换题型不受影响
      expect(attempts.record('cat', 'spelling')).assertTrue();
    });

    it('picks_lowest_unpassed_type', 0, () => {
      const state = createEmptyState();
      addScore(state, 'cat', 'audio', 6, DAY);
      addScore(state, 'cat', 'meaning', 3);
      addScore(state, 'cat', 'spelling', 2);
      addScore(state, 'cat', 'sound', 1);
      addScore(state, 'cat', 'listen-spell', 0);
      const scores = state.typeScores;
      expect(pickType(scores, [])).assertEqual('listen-spell');
    });

    it('breaks_ties_by_fixed_type_order', 0, () => {
      const state = createEmptyState();
      addScore(state, 'cat', 'audio', 6, DAY);
      addScore(state, 'cat', 'meaning', 2);
      addScore(state, 'cat', 'spelling', 2);
      addScore(state, 'cat', 'sound', 4, DAY);
      addScore(state, 'cat', 'listen-spell', 3);
      const scores = state.typeScores;
      expect(pickType(scores, [])).assertEqual('meaning');
    });

    it('hidden_type_is_not_picked_or_required', 0, () => {
      const state = createEmptyState();
      addScore(state, 'cat', 'audio', 4, DAY);
      addScore(state, 'cat', 'meaning', 0);
      addScore(state, 'cat', 'spelling', 4, DAY);
      addScore(state, 'cat', 'sound', 4, DAY);
      addScore(state, 'cat', 'listen-spell', 3, DAY);
      addScore(state, 'cat', 'listen-word', 5, DAY);
      const scores = state.typeScores;
      const disabled = ['meaning'];
      expect(pickType(scores, disabled)).assertEqual('listen-spell');
      expect(requiredTypes(scores, disabled).includes('meaning')).assertFalse();
      expect(allRequiredPassed(scores, disabled)).assertTrue();
    });

    it('re_enabled_type_with_pass_record_takes_effect', 0, () => {
      const state = createEmptyState();
      passAllTypes(state, 'cat', DAY, 5);
      addScore(state, 'cat', 'audio', 6, DAY);
      addScore(state, 'cat', 'listen-spell', 3, DAY);
      const scores = state.typeScores;
      // audio 一直通过，只是曾被隐藏；重新启用后立刻算 required 且已通过
      expect(requiredTypes(scores, ['audio']).includes('audio')).assertFalse();
      expect(requiredTypes(scores, []).includes('audio')).assertTrue();
      expect(allRequiredPassed(scores, [])).assertTrue();
      expect(pickType(scores, [])).assertEqual('listen-spell');
    });

    it('three_fallbacks_mark_na_and_reset_clears_it', 0, () => {
      const state = createEmptyState();
      const row = addScore(state, 'cat', 'meaning', 0);
      recordFallback(row);
      recordFallback(row);
      expect(isNA(row)).assertFalse();
      recordFallback(row);
      expect(isNA(row)).assertTrue();
      expect(requiredTypes(state.typeScores, []).includes('meaning')).assertFalse();
      resetFallback(row);
      expect(isNA(row)).assertFalse();
      expect(row.fallbackCount).assertEqual(0);
      expect(requiredTypes(state.typeScores, []).includes('meaning')).assertTrue();
    });

    it('all_types_na_counts_as_complete', 0, () => {
      const state = createEmptyState();
      for (const type of WORD_QUIZ_TYPES) {
        addScore(state, 'cat', type, 0, '', 3);
      }
      expect(allTypesNA(state.typeScores, [])).assertTrue();
      expect(allRequiredPassed(state.typeScores, [])).assertFalse();
    });
  });
}
