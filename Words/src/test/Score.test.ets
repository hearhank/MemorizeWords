import { describe, expect, it } from '@ohos/hypium';
import { AppState, DayState, GraduatedWord, ItemKind, ItemState, QuizItem, TypeScore,
  createEmptyState } from '../main/ets/model/Models';
import {
  RoundAttempts,
  UNAVAILABLE_TYPE,
  WORD_QUIZ_TYPES,
  WORD_SHADOW_TYPE,
  PHONEME_SHADOW_TYPE,
  SHADOW_EXCELLENT,
  SHADOW_FAIR,
  SHADOW_GOOD,
  SHADOW_POOR,
  shadowCorrect,
  shadowDelta,
  withShadowDisabled,
  allRequiredPassed,
  allTypesNA,
  clampNearingProgress,
  clampQuizPoints,
  ensureTypeScore,
  isNA,
  itemStateOf,
  nextGraduationScore,
  nearingProgressOf,
  pickType,
  recordFallback,
  recordRoundOutcome,
  requiredTypes,
  quizPointsOf,
  resetFallback,
  settleDay,
  tallyAttempt,
  typeDayTallies,
  typeScoreOf,
  typeScoresOf,
  pickRoundType,
  poolTypeVolumes,
  quizTypeVolumes,
  resetPoolTypeProgress,
  bumpTypeVolume,
  parseTypeVolumes,
  dayTypeVolumes,
  dayPhonemePracticeCount,
  countGraduatedPractice,
  crossedScoreMax,
  graduatedPracticeCountToday,
  studyWordKindOf,
  studyWordKindsOf
} from '../main/ets/logic/Score';

const USER = 'u1';
const DAY = '2026-01-01';
const DAY2 = '2026-01-02';

// 当日行：结算页的今日完成量存在这里，不走 day_score
function addDay(state: AppState, day: string): DayState {
  const row: DayState = {
    key: `${USER}|${day}`,
    userId: USER,
    date: day,
    sessions: 0,
    rounds: 0,
    studyRounds: 0,
    newIntroduced: 0,
    phonemes: [],
    phonemesShown: [],
    phonemesSettled: 0,
    poolWords: [],
    poolPhonemes: [],
    poolReady: 0
  };
  state.days.push(row);
  return row;
}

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

// 一道练习题：本轮题型统计只关心 question.type
function quizItemOf(type: string, key: string): QuizItem {
  return {
    question: {
      kind: ItemKind.WORD,
      type: type,
      key: key,
      prompt: key,
      hint: '',
      options: [],
      correctIndex: 0
    },
    attempts: 0,
    firstTry: -1,
    resolved: false
  };
}

function addGraduated(state: AppState, key: string, pendingRecheck: number): GraduatedWord {
  const word: GraduatedWord = {
    userId: USER,
    wordKey: key,
    graduated: 1,
    fiveTypesDoneAt: 1000,
    graduatedAt: 2000,
    checkCount: 0,
    lastCheckAt: 0,
    lastCheckType: '',
    pendingRecheck: pendingRecheck,
    failCount: 0,
    errorCount: 0,
    correctStreak: 0,
    correctCount: 0,
    wrongStreak: 0
  };
  state.graduatedWords.push(word);
  return word;
}

export default function scoreTest() {
  describe('Score', () => {
    it('word_kind_marks_spot_recheck_new_and_review', 0, () => {
      const state = createEmptyState();
      // 毕业词统一是抽查（新模型不再有毕业词补考）
      addGraduated(state, 'spot', 0);
      expect(studyWordKindOf(state, USER, 'spot', DAY)).assertEqual('spot');
      addGraduated(state, 're', 1);
      expect(studyWordKindOf(state, USER, 're', DAY)).assertEqual('spot');
      // 未毕业词：上一轮失败为补；今天引入为新；更早引入为复
      const failed = addItem(state, 'failed');
      failed.dayRoundDay = DAY;
      failed.dayLastRoundFailed = 1;
      expect(studyWordKindOf(state, USER, 'failed', DAY)).assertEqual('recheck');
      const fresh = addItem(state, 'fresh');
      expect(studyWordKindOf(state, USER, 'fresh', DAY)).assertEqual('new');
      const old = addItem(state, 'old');
      old.createdDay = '2025-12-31';
      expect(studyWordKindOf(state, USER, 'old', DAY)).assertEqual('review');
      // 还没建行：视为新词
      expect(studyWordKindOf(state, USER, 'ghost', DAY)).assertEqual('new');
    });

    // 抽查词当天练过不止一次（如短时巩固里再练到同一批词）：加一个「复」标签，抽+复同时显示
    it('spot_word_adds_review_tag_after_first_practice', 0, () => {
      const state = createEmptyState();
      addGraduated(state, 'spot', 0);
      expect(studyWordKindsOf(state, USER, 'spot', DAY, 0)).assertDeepEquals(['spot']);
      expect(studyWordKindsOf(state, USER, 'spot', DAY, 1)).assertDeepEquals(['spot']);
      expect(studyWordKindsOf(state, USER, 'spot', DAY, 2)).assertDeepEquals(['spot', 'review']);
      // 其他类型只有一个标签，不因练次变化
      const old = addItem(state, 'old');
      old.createdDay = '2025-12-31';
      expect(studyWordKindsOf(state, USER, 'old', DAY, 3)).assertDeepEquals(['review']);
      expect(studyWordKindsOf(state, USER, 'ghost', DAY, 0)).assertDeepEquals(['new']);
    });

    // 当天首次引入的卡：第一轮之前算新卡，当天完成过一轮后再次出现算复习
    it('same_day_word_turns_review_after_first_round', 0, () => {
      const state = createEmptyState();
      const item = addItem(state, 'k');
      item.dayRoundDay = DAY;
      item.dayRoundCount = 0;
      item.dayLastRoundFailed = 0;
      expect(studyWordKindOf(state, USER, 'k', DAY)).assertEqual('new');
      // 完成第一轮（未失败）后再次出现：复习
      item.dayRoundCount = 1;
      expect(studyWordKindOf(state, USER, 'k', DAY)).assertEqual('review');
      // 第一轮答错再次出现：补考
      item.dayLastRoundFailed = 1;
      expect(studyWordKindOf(state, USER, 'k', DAY)).assertEqual('recheck');
    });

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

    it('balances_by_pass_count_even_when_passed', 0, () => {
      const state = createEmptyState();
      // audio 已通过，但通过次数最少：仍应作为目标题型，否则题型会一路后移
      const audio = addScore(state, 'cat', 'audio', 1, DAY);
      audio.passCount = 1;
      const meaning = addScore(state, 'cat', 'meaning', 8, DAY);
      meaning.passCount = 8;
      const spelling = addScore(state, 'cat', 'spelling', 8, DAY);
      spelling.passCount = 8;
      expect(pickType(state.typeScores, [])).assertEqual('audio');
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
      addScore(state, 'cat', 'form', 5, DAY);
      addScore(state, 'cat', WORD_SHADOW_TYPE, 5, DAY);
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

    // 当日题型统计：次数与净分按（词、题型）聚合，跨词跨天隔离
    it('type_day_tallies_sum_attempts_and_net', 0, () => {
      const state = createEmptyState();
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', true);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', true);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'audio', false);
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', false);
      tallyAttempt(state, USER, DAY, 'word', 'dog', 'audio', true);
      tallyAttempt(state, USER, DAY2, 'word', 'cat', 'audio', true);
      const tallies = typeDayTallies(state, USER, DAY, 'cat', 'word');
      const audio = tallies.get('audio');
      expect(audio === undefined).assertFalse();
      if (audio) {
        expect(audio.count).assertEqual(3);
        expect(audio.net).assertEqual(1);
      }
      const meaning = tallies.get('meaning');
      expect(meaning === undefined).assertFalse();
      if (meaning) {
        expect(meaning.count).assertEqual(1);
        expect(meaning.net).assertEqual(-1);
      }
      expect(tallies.get('spelling') === undefined).assertTrue();
    });
    // 毕业词也要按会话计当日练次
    it('graduated_practice_counts_once_per_session', 0, () => {
      const word: GraduatedWord = {
        userId: USER, wordKey: 'cat', graduated: 1, fiveTypesDoneAt: 0, graduatedAt: 0,
        checkCount: 0, lastCheckAt: 0, lastCheckType: '', pendingRecheck: 0, failCount: 0,
        errorCount: 0, correctStreak: 0, correctCount: 0, wrongStreak: 0
      };
      expect(graduatedPracticeCountToday(word, DAY)).assertEqual(0);
      countGraduatedPractice(word, DAY, 7);
      expect(graduatedPracticeCountToday(word, DAY)).assertEqual(1);
      countGraduatedPractice(word, DAY, 7);
      expect(graduatedPracticeCountToday(word, DAY)).assertEqual(1);
      countGraduatedPractice(word, DAY, 8);
      expect(graduatedPracticeCountToday(word, DAY)).assertEqual(2);
      expect(graduatedPracticeCountToday(word, DAY2)).assertEqual(0);
    });

    // 本轮题型分配：先取本词 passCount 最少的题型
    it('round_type_prefers_the_least_practiced_type', 0, () => {
      const state = createEmptyState();
      ensureTypeScore(state, USER, 'cat', 'audio').passCount = 3;
      ensureTypeScore(state, USER, 'cat', 'meaning').passCount = 1;
      ensureTypeScore(state, USER, 'cat', 'spelling').passCount = 2;
      const picked = pickRoundType(typeScoresOf(state, USER, 'cat'), [], new Map<string, number>());
      expect(picked).assertEqual('meaning');
    });

    // 最少的题型有多个时，排除本轮已抽得最多的那一种再随机
    it('round_type_skips_the_most_used_type_of_the_round', 0, () => {
      const state = createEmptyState();
      ensureTypeScore(state, USER, 'cat', 'audio');
      ensureTypeScore(state, USER, 'cat', 'meaning');
      const used = new Map<string, number>();
      used.set('audio', 3);
      used.set('meaning', 1);
      const picked = pickRoundType(typeScoresOf(state, USER, 'cat'), [], used, () => 0);
      expect(picked).assertEqual('meaning');
    });

    // 只剩一种最少次数的题型时不排除
    it('round_type_keeps_the_only_least_type', 0, () => {
      const state = createEmptyState();
      ensureTypeScore(state, USER, 'cat', 'audio').passCount = 1;
      ensureTypeScore(state, USER, 'cat', 'meaning').passCount = 5;
      const used = new Map<string, number>();
      used.set('audio', 4);
      const picked = pickRoundType(typeScoresOf(state, USER, 'cat'), [], used, () => 0);
      expect(picked).assertEqual('audio');
    });

    // 没有可抽取题型时返回空串，交给调用方回退
    it('round_type_returns_empty_without_usable_types', 0, () => {
      expect(pickRoundType([], [], new Map<string, number>())).assertEqual('');
    });

    // 整轮 12 个全 0 新词：各启用题型应被均匀铺开，差不超过 1
    it('round_types_balance_across_fresh_words', 0, () => {
      const state = createEmptyState();
      const disabled: string[] = [WORD_SHADOW_TYPE];
      const used = new Map<string, number>();
      for (let i = 0; i < 12; i++) {
        const key = `w${i}`;
        for (const type of WORD_QUIZ_TYPES) {
          ensureTypeScore(state, USER, key, type);
        }
        const picked = pickRoundType(typeScoresOf(state, USER, key), disabled, used, () => 0.5);
        used.set(picked, (used.get(picked) || 0) + 1);
      }
      let total = 0;
      for (const type of WORD_QUIZ_TYPES) {
        if (type === WORD_SHADOW_TYPE) {
          expect(used.has(type)).assertFalse();
          continue;
        }
        const count = used.get(type) || 0;
        expect(count).assertEqual(2);
        total += count;
      }
      expect(total).assertEqual(12);
    });

    // pickType 传入 random 时并列不再固定落到 audio；不传时保持原固定顺序
    it('pick_type_random_tie_break_leaves_audio', 0, () => {
      const state = createEmptyState();
      addScore(state, 'cat', 'audio', 0);
      addScore(state, 'cat', 'meaning', 0);
      addScore(state, 'cat', 'spelling', 0);
      const scores = typeScoresOf(state, USER, 'cat');
      expect(pickType(scores, [], () => 0.99)).assertEqual('spelling');
      expect(pickType(scores, [])).assertEqual('audio');
    });

    // 结算页的今日题型完成量：只统计当天，多的在前，零量不出现
    it('day_type_volumes_counts_every_attempt_of_today', 0, () => {
      const state = createEmptyState();
      addDay(state, DAY).typeVolumes = 'audio:5;spelling:1;meaning:0';
      addDay(state, DAY2).typeVolumes = 'meaning:9';
      const volumes = dayTypeVolumes(state, USER, DAY);
      expect(volumes.length).assertEqual(2);
      expect(volumes[0].type).assertEqual('audio');
      expect(volumes[0].count).assertEqual(5);
      expect(volumes[1].type).assertEqual('spelling');
      expect(volumes[1].count).assertEqual(1);
    });

    // 每次作答累加一次：同题型累加，新题型追加
    it('day_type_volume_bumps_on_every_attempt', 0, () => {
      let text = bumpTypeVolume('', 'audio');
      text = bumpTypeVolume(text, 'audio');
      text = bumpTypeVolume(text, 'spelling');
      const volumes = parseTypeVolumes(text);
      expect(volumes.length).assertEqual(2);
      expect(volumes[0].type).assertEqual('audio');
      expect(volumes[0].count).assertEqual(2);
      expect(volumes[1].type).assertEqual('spelling');
      expect(volumes[1].count).assertEqual(1);
    });

    // 轮末结算会清零 day_score 的 correct/wrong，今日完成量必须不受影响
    it('day_type_volumes_survive_day_settlement', 0, () => {
      const state = createEmptyState();
      const dayRow = addDay(state, DAY);
      dayRow.typeVolumes = bumpTypeVolume(dayRow.typeVolumes, 'audio');
      state.dayScores.push({ userId: USER, day: DAY, kind: 'word', itemKey: 'cat', type: 'audio',
        correct: 1, wrong: 0, settled: 0 });
      settleDay(state, USER, DAY);
      expect(state.dayScores[0].correct).assertEqual(0);
      const volumes = dayTypeVolumes(state, USER, DAY);
      expect(volumes.length).assertEqual(1);
      expect(volumes[0].type).assertEqual('audio');
      expect(volumes[0].count).assertEqual(1);
    });

    // 题型练次按「池内词的 practiceCount」汇总：池外的词不计，且跨轮次累积
    it('pool_type_volumes_sum_practice_counts_of_pool_words', 0, () => {
      const state = createEmptyState();
      const dayRow = addDay(state, DAY);
      dayRow.poolWords = ['cat', 'dog'];
      ensureTypeScore(state, USER, 'cat', 'audio').practiceCount = 3;
      ensureTypeScore(state, USER, 'cat', 'meaning').practiceCount = 1;
      ensureTypeScore(state, USER, 'dog', 'audio').practiceCount = 2;
      // 池外的词不该出现在统计里
      ensureTypeScore(state, USER, 'fox', 'audio').practiceCount = 9;
      const volumes = poolTypeVolumes(state, USER, DAY);
      expect(volumes.length).assertEqual(2);
      expect(volumes[0].type).assertEqual('audio');
      expect(volumes[0].count).assertEqual(5);
      expect(volumes[1].type).assertEqual('meaning');
      expect(volumes[1].count).assertEqual(1);
    });

    // 本轮题型统计：只数这一轮的题目，同一考察项同型只算一次，说明卡不计
    it('quiz_type_volumes_count_current_round_only', 0, () => {
      const items: QuizItem[] = [
        quizItemOf('audio', 'cat'),
        // 同一个词同型出现两次：只算一次
        quizItemOf('audio', 'cat'),
        quizItemOf('audio', 'dog'),
        quizItemOf('meaning', 'fox'),
        quizItemOf(UNAVAILABLE_TYPE, 'owl')
      ];
      const volumes = quizTypeVolumes(items);
      expect(volumes.length).assertEqual(2);
      expect(volumes[0].type).assertEqual('audio');
      expect(volumes[0].count).assertEqual(2);
      expect(volumes[1].type).assertEqual('meaning');
      expect(volumes[1].count).assertEqual(1);
    });

    // 进池清零：只清指定词的 passCount 与 practiceCount，其它词与分数不受影响
    it('reset_pool_progress_clears_only_entering_words', 0, () => {
      const state = createEmptyState();
      const catAudio = ensureTypeScore(state, USER, 'cat', 'audio');
      catAudio.passCount = 4;
      catAudio.practiceCount = 7;
      catAudio.score = 60;
      const dogAudio = ensureTypeScore(state, USER, 'dog', 'audio');
      dogAudio.passCount = 2;
      dogAudio.practiceCount = 5;
      resetPoolTypeProgress(state, USER, ['cat']);
      expect(catAudio.passCount).assertEqual(0);
      expect(catAudio.practiceCount).assertEqual(0);
      // 分数是毕业判定用的累计值，不跟着练次一起清
      expect(catAudio.score).assertEqual(60);
      expect(dogAudio.passCount).assertEqual(2);
      expect(dogAudio.practiceCount).assertEqual(5);
    });

    // 音标今日练次：按音标累加，昨天记的不会并进今天
    it('day_phoneme_practice_counts_only_today', 0, () => {
      const state = createEmptyState();
      state.phonemeStates.push({ userId: USER, symbol: 'i:', score: 0, showCount: 1, lastAt: 0,
        lastResult: 1, errorCount: 0, correctStreak: 0, correctCount: 1, wrongStreak: 0, studyDays: 0,
        dayPracticeDay: DAY, dayPracticeCount: 3 });
      state.phonemeStates.push({ userId: USER, symbol: 'u:', score: 0, showCount: 1, lastAt: 0,
        lastResult: 1, errorCount: 0, correctStreak: 0, correctCount: 1, wrongStreak: 0, studyDays: 0,
        dayPracticeDay: DAY, dayPracticeCount: 2 });
      state.phonemeStates.push({ userId: USER, symbol: 'a:', score: 0, showCount: 1, lastAt: 0,
        lastResult: 1, errorCount: 0, correctStreak: 0, correctCount: 1, wrongStreak: 0, studyDays: 0,
        dayPracticeDay: DAY2, dayPracticeCount: 9 });
      expect(dayPhonemePracticeCount(state, USER, DAY)).assertEqual(5);
    });

    it('shadow_delta_uses_the_grade_ratio', 0, () => {
      expect(shadowDelta(60, SHADOW_EXCELLENT)).assertEqual(60);
      expect(shadowDelta(60, SHADOW_GOOD)).assertEqual(48);
      expect(shadowDelta(60, SHADOW_FAIR)).assertEqual(36);
      expect(shadowDelta(60, SHADOW_POOR)).assertEqual(0);
      expect(shadowCorrect(SHADOW_FAIR)).assertTrue();
      expect(shadowCorrect(SHADOW_POOR)).assertFalse();
    });

    it('shadow_master_switch_disables_both_shadow_types', 0, () => {
      const off = withShadowDisabled([], false);
      expect(off.includes(WORD_SHADOW_TYPE)).assertTrue();
      expect(off.includes(PHONEME_SHADOW_TYPE)).assertTrue();
      const on = withShadowDisabled([], true);
      expect(on.length).assertEqual(0);
    });

    // 题型分值：默认选择 20 / 拼写 30，可由用户改到 1–99
    it('quiz_points_default_to_choice_20_and_fill_30', 0, () => {
      const state = createEmptyState();
      expect(quizPointsOf(state, 'audio')).assertEqual(20);
      expect(quizPointsOf(state, 'meaning')).assertEqual(20);
      expect(quizPointsOf(state, 'listen-word')).assertEqual(20);
      expect(quizPointsOf(state, 'spelling')).assertEqual(30);
      expect(quizPointsOf(state, 'listen-spell')).assertEqual(30);
    });

    it('quiz_points_use_the_configured_value', 0, () => {
      const state = createEmptyState();
      state.quizPoints['meaning'] = 25;
      expect(quizPointsOf(state, 'meaning')).assertEqual(25);
      // 未配置的题型仍用默认值
      expect(quizPointsOf(state, 'audio')).assertEqual(20);
    });

    it('quiz_points_are_clamped_to_1_99', 0, () => {
      expect(clampQuizPoints(0)).assertEqual(1);
      expect(clampQuizPoints(1)).assertEqual(1);
      expect(clampQuizPoints(99)).assertEqual(99);
      expect(clampQuizPoints(150)).assertEqual(99);
      expect(clampQuizPoints(37.9)).assertEqual(37);
      const state = createEmptyState();
      state.quizPoints['audio'] = 500;
      expect(quizPointsOf(state, 'audio')).assertEqual(99);
    });

    // 毕业进度以 100 为分母，所以分值直接决定一次答对推进多少
    it('custom_points_drive_graduation_progress', 0, () => {
      expect(nextGraduationScore(0, 'meaning', true, 30)).assertEqual(30);
      expect(nextGraduationScore(30, 'meaning', true, 30)).assertEqual(60);
      expect(nextGraduationScore(60, 'meaning', false, 30)).assertEqual(30);
      expect(nextGraduationScore(90, 'meaning', true, 30)).assertEqual(100);
      expect(nextGraduationScore(-90, 'meaning', false, 30)).assertEqual(-100);
    });

    // 毕业达标提示只在「从 <100 跨到 >=100」时触发一次：已是满分的抽查词不能每答对一次弹一次
    it('crossed_score_max_fires_once', 0, () => {
      expect(crossedScoreMax(60, 100)).assertTrue();
      expect(crossedScoreMax(0, 100)).assertTrue();
      expect(crossedScoreMax(undefined, 100)).assertTrue();
      expect(crossedScoreMax(100, 100)).assertFalse();
      expect(crossedScoreMax(100, undefined)).assertFalse();
      expect(crossedScoreMax(60, 90)).assertFalse();
      expect(crossedScoreMax(100, 60)).assertFalse();
    });

    // 「即将毕业」阈值可调，范围 50–99；缺省与越界都回退默认 80
    it('nearing_progress_is_clamped_to_50_99', 0, () => {
      expect(clampNearingProgress(10)).assertEqual(50);
      expect(clampNearingProgress(50)).assertEqual(50);
      expect(clampNearingProgress(99)).assertEqual(99);
      expect(clampNearingProgress(120)).assertEqual(99);
      const settings = createEmptyState().settings;
      expect(nearingProgressOf(settings)).assertEqual(80);
      settings.nearingProgress = 60;
      expect(nearingProgressOf(settings)).assertEqual(60);
      settings.nearingProgress = 10;
      expect(nearingProgressOf(settings)).assertEqual(80);
    });
  });
}
