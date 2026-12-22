import { describe, expect, it } from '@ohos/hypium';
import { AppState, CardTarget, DictEntry, ItemKind, UserProfile, createEmptyState } from '../main/ets/model/Models';
import {
  dailySettings,
  dayKeyOf,
  dayStartOf,
  newWordCandidates,
  nextRoundIndex,
  questionTypeFor,
  startConsolidationAfterRound
} from '../main/ets/logic/Scheduler';
import { buildRoundPlan, ensureDailyPool } from '../main/ets/logic/RoundPlanner';
import { SCORE_MAX, WORD_QUIZ_TYPES, WORD_SHADOW_TYPE, ensureTypeScore, graduatedOf, itemStateOf,
  materializeWord, recordRoundOutcome, tallyAttempt } from '../main/ets/logic/Score';
import { ensureGraduated, settleAndGraduate } from '../main/ets/logic/Graduation';
import { CONSOLIDATION_SAMPLE, chainsOf, completeFirst, completeSecond } from '../main/ets/logic/Consolidation';
import { claimRoundCount } from '../main/ets/logic/Scheduler';

const USER = 'u1';

function addUser(state: AppState): UserProfile {
  const user: UserProfile = { id: USER, name: 'U', color: '#000', createdAt: 0 };
  state.users.push(user);
  return user;
}

function addEntry(state: AppState, word: string): DictEntry {
  const entry: DictEntry = {
    word: word,
    ipa: '',
    ipaUs: '',
    pos: '',
    meaning: 'm',
    meaningCn: '',
    example: '',
    builtin: true
  };
  state.dictionary.push(entry);
  return entry;
}

function addScore(state: AppState, key: string, type: string, score: number, passDay: string): void {
  const row = ensureTypeScore(state, USER, key, type);
  row.score = score;
  row.passDay = passDay;
}

function passAll(state: AppState, key: string, passDay: string): void {
  for (const type of WORD_QUIZ_TYPES) {
    addScore(state, key, type, 5, passDay);
  }
}

export default function schedulerFlowTest() {
  describe('SchedulerFlow', () => {
    it('daily_settings_defaults_and_overrides', 0, () => {
      const state = createEmptyState();
      const defaults = dailySettings(state, 'nobody');
      expect(defaults.wordsPerSession).assertEqual(12);
      expect(defaults.maxSessionsPerDay).assertEqual(24);
      expect(defaults.newWordsPerDay).assertEqual(6);
      expect(defaults.phonemeEnabled).assertTrue();
      expect(defaults.phonemesPerDay).assertEqual(3);
      expect(defaults.consolidationMode).assertEqual('full');
      expect(defaults.consolidationSize).assertEqual(6);

      const user = addUser(state);
      user.wordsPerSession = 16;
      user.maxSessionsPerDay = 6;
      user.newWordsPerDay = 0;
      user.phonemeEnabled = false;
      user.phonemesPerDay = 0;
      const custom = dailySettings(state, USER);
      expect(custom.wordsPerSession).assertEqual(16);
      expect(custom.maxSessionsPerDay).assertEqual(6);
      expect(custom.newWordsPerDay).assertEqual(0);
      expect(custom.phonemeEnabled).assertFalse();
      expect(custom.phonemesPerDay).assertEqual(0);
    });

    // 上限放宽后仍要夹住越界值；音标额度故意保持原限
    it('clamps_round_settings_to_widened_ranges', 0, () => {
      const state = createEmptyState();
      const user = addUser(state);
      user.wordsPerSession = 30;
      user.maxSessionsPerDay = 100;
      user.newWordsPerDay = 30;
      const ok = dailySettings(state, USER);
      expect(ok.wordsPerSession).assertEqual(30);
      expect(ok.maxSessionsPerDay).assertEqual(100);
      expect(ok.newWordsPerDay).assertEqual(30);
      // 越界值向内夹紧
      user.wordsPerSession = 40;
      user.maxSessionsPerDay = 200;
      user.newWordsPerDay = 50;
      const high = dailySettings(state, USER);
      expect(high.wordsPerSession).assertEqual(30);
      expect(high.maxSessionsPerDay).assertEqual(100);
      expect(high.newWordsPerDay).assertEqual(30);
      // 下限：每轮词数不再允许 8 以下
      user.wordsPerSession = 1;
      expect(dailySettings(state, USER).wordsPerSession).assertEqual(6);
      // 音标额度不变：仍为 0–6
      user.phonemesPerDay = 9;
      expect(dailySettings(state, USER).phonemesPerDay).assertEqual(6);
    });

    // 池子当天只建一次：复习轮也会把今日新词装进池子，之后轮次不再扩充
    it('round_plan_adds_new_words_until_daily_quota', 0, () => {
      const state = createEmptyState();
      const user = addUser(state);
      user.newWordsPerDay = 2;
      user.phonemesPerDay = 0;
      state.libraries.push({
        id: 'lib',
        userId: USER,
        name: 'L',
        units: [{ id: 'unit', title: 'U', words: ['a', 'b', 'c'] }]
      });
      state.cursors.push({ userId: USER, libraryId: 'lib', unitId: 'unit', updatedAt: 0 });
      addEntry(state, 'a');
      addEntry(state, 'b');
      addEntry(state, 'c');
      const now = Date.now();
      const day = dayKeyOf(now);
      // 头天有词毕业，当天才继续引入新词
      const seed = ensureGraduated(state, USER, 'seed');
      seed.graduated = 1;
      seed.graduatedAt = dayStartOf(now) - 1;
      // 第一轮（复习入口没有候选）也会建池：新词保底 2，剩余空位还能把第 3 个词带进来
      const review = buildRoundPlan(state, USER, now, 1, []);
      expect(review.newWords.length).assertEqual(3);
      // 引入后池子不变，后续轮次不再引新词
      for (const key of review.newWords) {
        materializeWord(state, USER, key, day);
      }
      const second = buildRoundPlan(state, USER, now, 2, ['a', 'b', 'c']);
      expect(second.newWords.length).assertEqual(0);
      expect(second.words.length > 0).assertTrue();
    });

    it('question_type_picks_lowest_passed_type', 0, () => {
      const state = createEmptyState();
      addUser(state);
      addScore(state, 'cat', 'audio', 5, '2026-01-01');
      addScore(state, 'cat', 'meaning', 0, '');
      addScore(state, 'cat', 'spelling', 5, '2026-01-01');
      addScore(state, 'cat', 'sound', 5, '2026-01-01');
      addScore(state, 'cat', 'listen-spell', 5, '2026-01-01');
      expect(questionTypeFor(state, USER, 'cat')).assertEqual('meaning');
      // 毕业词同样按最低分题型，不再冻结补考题型
      const word = ensureGraduated(state, USER, 'cat');
      word.lastCheckType = 'spelling';
      expect(questionTypeFor(state, USER, 'cat')).assertEqual('meaning');
    });

    it('settle_and_graduate_reports_new_graduates', 0, () => {
      const state = createEmptyState();
      addUser(state);
      const now = Date.now();
      const day = dayKeyOf(now);
      state.itemStates.push({
        userId: USER,
        wordKey: 'cat',
        passDays: 3,
        lastPassDay: '2026-01-01',
        showCount: 3,
        lastAt: 100,
        createdDay: day,
        errorCount: 0,
        correctStreak: 0, correctCount: 0, wrongStreak: 0,
        roundSuccess: 2, roundFail: 0
      });
      passAll(state, 'cat', '2026-01-01');
      // 分数满 100 才毕业，同一条路径下把分数也拉满
      const cat = itemStateOf(state, USER, 'cat');
      if (cat !== undefined) {
        cat.graduationScore = 100;
      }
      tallyAttempt(state, USER, day, 'word', 'cat', 'meaning', true);
      recordRoundOutcome(state, USER, day, 0);
      const outcome = settleAndGraduate(state, USER, day, now);
      expect(outcome.settled).assertEqual(1);
      expect(outcome.graduated.includes('cat')).assertTrue();
      expect(itemStateOf(state, USER, 'cat') === undefined).assertTrue();
      const word = ensureGraduated(state, USER, 'cat');
      expect(word.graduated).assertEqual(1);
    });

    it('consolidation_after_round_freezes_word_types', 0, () => {
      const state = createEmptyState();
      addUser(state);
      const now = Date.now();
      const day = dayKeyOf(now);
      state.itemStates.push({
        userId: USER,
        wordKey: 'cat',
        passDays: 0,
        lastPassDay: '',
        showCount: 1,
        lastAt: now,
        createdDay: day,
        errorCount: 0,
        correctStreak: 0, correctCount: 0, wrongStreak: 0
      });
      addScore(state, 'cat', 'audio', 5, day);
      addScore(state, 'cat', 'meaning', 0, '');
      addScore(state, 'cat', 'spelling', 5, day);
      addScore(state, 'cat', 'sound', 5, day);
      addScore(state, 'cat', 'listen-spell', 5, day);
      const cards: CardTarget[] = [
        { kind: ItemKind.WORD, key: 'cat' },
        { kind: ItemKind.PHONEME, key: 'æ' }
      ];
      const chain = startConsolidationAfterRound(state, USER, 1, now, cards, true, [], () => 0.5);
      expect(chain === null).assertFalse();
      if (chain) {
        expect(chain.day).assertEqual(day);
        expect(chain.pack.length).assertEqual(2);
        let frozen = '';
        for (const item of chain.pack) {
          if (item.kind === ItemKind.WORD) {
            frozen = item.type;
          }
        }
        expect(frozen).assertEqual('meaning');
      }
    });

    // 新词巩固链也要整链均衡：不能全部冻结成固定顺序第一个的 audio
    it('consolidation_types_balance_across_fresh_words', 0, () => {
      const state = createEmptyState();
      addUser(state);
      const now = Date.now();
      const day = dayKeyOf(now);
      const cards: CardTarget[] = [];
      for (let i = 0; i < 12; i++) {
        const key = `w${i}`;
        addEntry(state, key);
        materializeWord(state, USER, key, day);
        cards.push({ kind: ItemKind.WORD, key: key });
      }
      const disabled: string[] = [WORD_SHADOW_TYPE];
      const chain = startConsolidationAfterRound(state, USER, 1, now, cards, false, disabled,
        () => 0.5, day);
      expect(chain === null).assertFalse();
      const counts = new Map<string, number>();
      const frozen: string[] = [];
      if (chain) {
        for (const item of chain.pack) {
          frozen.push(item.type);
          if (item.kind === ItemKind.WORD) {
            counts.set(item.type, (counts.get(item.type) || 0) + 1);
          }
        }
        for (const type of WORD_QUIZ_TYPES) {
          if (type === WORD_SHADOW_TYPE) {
            expect(counts.has(type)).assertFalse();
            continue;
          }
          expect(counts.get(type) || 0).assertEqual(2);
        }
      }
      // 同一轮再次生成直接复用已有链，冻结题型不重摇
      const again = startConsolidationAfterRound(state, USER, 1, now, cards, false, disabled,
        () => 0.1, day);
      expect(again === null).assertFalse();
      if (again) {
        expect(again.pack.length).assertEqual(frozen.length);
        for (let i = 0; i < again.pack.length; i++) {
          expect(again.pack[i].type).assertEqual(frozen[i]);
        }
      }
    });

    it('consolidation_pack_covers_every_card_in_round', 0, () => {
      const state = createEmptyState();
      addUser(state);
      const cards: CardTarget[] = [];
      for (let i = 0; i < 14; i++) {
        cards.push({ kind: ItemKind.WORD, key: `w${i}` });
      }
      cards.push({ kind: ItemKind.PHONEME, key: 'æ' });
      const chain = startConsolidationAfterRound(state, USER, 1, Date.now(), cards, false, [], () => 0.5);
      expect(chain === null).assertFalse();
      if (chain) {
        // 整轮回归：候选全部进包，不按固定数量截断
        expect(chain.pack.length).assertEqual(15);
      }
    });

    it('sample_mode_limits_pack_from_settings', 0, () => {
      const state = createEmptyState();
      addUser(state);
      state.settings.consolidationMode = CONSOLIDATION_SAMPLE;
      state.settings.consolidationSize = 4;
      const cards: CardTarget[] = [];
      for (let i = 0; i < 14; i++) {
        cards.push({ kind: ItemKind.WORD, key: `w${i}` });
      }
      const chain = startConsolidationAfterRound(state, USER, 1, Date.now(), cards, false, [], () => 0.5);
      expect(chain === null).assertFalse();
      if (chain) {
        // 设置里的抽查数量真的限制了包长
        expect(chain.pack.length).assertEqual(4);
      }
    });

    it('new_word_candidates_skip_introduced_and_graduated', 0, () => {
      const state = createEmptyState();
      addUser(state);
      state.libraries.push({
        id: 'lib',
        userId: USER,
        name: 'L',
        units: [{ id: 'unit', title: 'U', words: ['a', 'b', 'c'] }]
      });
      state.cursors.push({ userId: USER, libraryId: 'lib', unitId: 'unit', updatedAt: 0 });
      addEntry(state, 'a');
      addEntry(state, 'b');
      addEntry(state, 'c');
      state.itemStates.push({
        userId: USER,
        wordKey: 'a',
        passDays: 0,
        lastPassDay: '',
        showCount: 1,
        lastAt: 0,
        createdDay: dayKeyOf(Date.now()),
        errorCount: 0,
        correctStreak: 0, correctCount: 0, wrongStreak: 0
      });
      ensureGraduated(state, USER, 'b').graduated = 1;
      const candidates = newWordCandidates(state, USER);
      expect(candidates.length).assertEqual(1);
      expect(candidates[0]).assertEqual('c');
    });

    // 新词从选中单元往下取，选中单元上面的单元一律忽略
    it('new_word_candidates_start_from_selected_unit', 0, () => {
      const state = createEmptyState();
      addUser(state);
      state.libraries.push({
        id: 'lib',
        userId: USER,
        name: 'L',
        units: [
          { id: 'u1', title: 'U1', words: ['a'] },
          { id: 'u2', title: 'U2', words: ['b'] },
          { id: 'u3', title: 'U3', words: ['c'] }
        ]
      });
      state.cursors.push({ userId: USER, libraryId: 'lib', unitId: 'u2', updatedAt: 0 });
      addEntry(state, 'a');
      addEntry(state, 'b');
      addEntry(state, 'c');
      const candidates = newWordCandidates(state, USER);
      expect(candidates.length).assertEqual(2);
      expect(candidates[0]).assertEqual('b');
      expect(candidates[1]).assertEqual('c');
      expect(candidates.includes('a')).assertFalse();
    });

    it('new_word_candidates_stay_in_current_library', 0, () => {
      const state = createEmptyState();
      addUser(state);
      state.libraries.push({
        id: 'lib1',
        userId: USER,
        name: 'A',
        units: [{ id: 'u1', title: 'U1', words: ['a'] }]
      });
      state.libraries.push({
        id: 'lib2',
        userId: USER,
        name: 'B',
        units: [{ id: 'u2', title: 'U2', words: ['b'] }]
      });
      state.cursors.push({ userId: USER, libraryId: 'lib1', unitId: 'u1', updatedAt: 0 });
      addEntry(state, 'a');
      addEntry(state, 'b');
      const candidates = newWordCandidates(state, USER);
      // 只在当前词库内取新词，不跳到另一个词库
      expect(candidates.includes('a')).assertTrue();
      expect(candidates.includes('b')).assertFalse();
    });

    // 一个单元装不下当天新词定额时，继续从后继单元取
    it('daily_pool_fills_across_units_of_different_sizes', 0, () => {
      const state = createEmptyState();
      const user = addUser(state);
      user.phonemeEnabled = false;
      // 把当天新词定额抬到上限 30，才能跨单元取
      user.newWordsPerDay = 30;
      const words = (prefix: string, count: number): string[] => {
        const out: string[] = [];
        for (let i = 0; i < count; i++) {
          out.push(`${prefix}${i}`);
        }
        return out;
      };
      const u1 = words('a', 20);
      const u2 = words('b', 40);
      const u3 = words('c', 50);
      state.libraries.push({
        id: 'lib', userId: USER, name: 'L',
        units: [
          { id: 'u1', title: 'U1', words: u1 },
          { id: 'u2', title: 'U2', words: u2 },
          { id: 'u3', title: 'U3', words: u3 }
        ]
      });
      state.cursors.push({ userId: USER, libraryId: 'lib', unitId: 'u1', updatedAt: 0 });
      for (const list of [u1, u2, u3]) {
        for (const word of list) {
          addEntry(state, word);
        }
      }
      const now = Date.now();
      // 头天有词毕业，当天才继续引入新词
      const seed = ensureGraduated(state, USER, 'seed');
      seed.graduated = 1;
      seed.graduatedAt = dayStartOf(now) - 1;
      // 缺词的词条不会进池：给 seed 建一条词条，才能验证抽查占位
      addEntry(state, 'seed');
      const pool = ensureDailyPool(state, USER, dayKeyOf(now), now, []);
      // 抽查只有 1 个候选，余额全部转给新词：3 个单元共 110 个候选全部进池
      let news = 0;
      for (const key of pool.words) {
        if (key.startsWith('a') || key.startsWith('b') || key.startsWith('c')) {
          news += 1;
        }
      }
      expect(news).assertEqual(110);
      expect(pool.words.length).assertEqual(111);
      expect(pool.words.includes('a19')).assertTrue();
      expect(pool.words.includes('b0')).assertTrue();
      expect(pool.words.includes('b37')).assertTrue();
      expect(pool.words.includes('c49')).assertTrue();
    });

    it('next_round_index_follows_study_rounds', 0, () => {
      const state = createEmptyState();
      const now = Date.now();
      const day = dayKeyOf(now);
      state.days.push({
        key: `${USER}|${day}`,
        userId: USER,
        date: day,
        sessions: 2,
        rounds: 4,
        studyRounds: 2,
        newIntroduced: 4,
        phonemes: [],
        phonemesShown: [],
        phonemesSettled: 0
      });
      expect(nextRoundIndex(state, USER, day)).assertEqual(3);
    });

    it('round_count_keys_are_idempotent', 0, () => {
      const state = createEmptyState();
      const day = dayKeyOf(Date.now());
      // 出题计数与完成计数各只生效一次
      expect(claimRoundCount(state, USER, day, 1, 'normal', 'plan')).assertTrue();
      expect(claimRoundCount(state, USER, day, 1, 'normal', 'plan')).assertFalse();
      expect(claimRoundCount(state, USER, day, 1, 'normal', 'done')).assertTrue();
      expect(claimRoundCount(state, USER, day, 1, 'normal', 'done')).assertFalse();
      // 跨日清理旧键：换到另一天后，当天旧键被清掉
      expect(claimRoundCount(state, USER, '2020-01-01', 2, 'normal', 'done')).assertTrue();
      let stale = false;
      for (const key of state.countedRounds) {
        if (key.includes(`${day}#`)) {
          stale = true;
        }
      }
      expect(stale).assertFalse();
    });

    it('one_word_graduates_immediately_then_spot_records_failure', 0, () => {
      const state = createEmptyState();
      addUser(state);
      const now = Date.now();
      const day = dayKeyOf(now);
      const word = 'cat';

      // 1. 学习：首次排进学习，写 item_state 与全部题型
      materializeWord(state, USER, word, day);
      expect(itemStateOf(state, USER, word) === undefined).assertFalse();
      expect(state.typeScores.length).assertEqual(WORD_QUIZ_TYPES.length);

      // 2. 练习：分数打满，轮末记一轮胜局
      const fresh = itemStateOf(state, USER, word);
      if (fresh !== undefined) {
        fresh.graduationScore = 100;
      }
      for (const type of WORD_QUIZ_TYPES) {
        tallyAttempt(state, USER, day, 'word', word, type, true);
      }
      recordRoundOutcome(state, USER, day, 0);

      // 3. 结算：题型全过即毕业，等级 2，item_state 删除
      const outcome = settleAndGraduate(state, USER, day, now);
      expect(outcome.graduated.includes(word)).assertTrue();
      const grad = graduatedOf(state, USER, word);
      expect(grad === undefined).assertFalse();
      if (grad) {
        expect(grad.graduated).assertEqual(1);
        expect(grad.graduateCount).assertEqual(2);
      }
      expect(itemStateOf(state, USER, word) === undefined).assertTrue();

      // 4. 毕业保留满格分数：毕业当天的结算不会被当成完成一轮抽查（防重）
      const spotRow = graduatedOf(state, USER, word);
      expect(spotRow === undefined).assertFalse();
      if (spotRow) {
        expect(spotRow.graduationScore).assertEqual(SCORE_MAX);
        settleAndGraduate(state, USER, day, now + 1000, []);
        expect(spotRow.graduateCount).assertEqual(2);
        // 被抽进学习池：分数清零，开始新一轮 0 → 100
        spotRow.graduationScore = 0;
        spotRow.lastCheckAt = 0;
        // 新一轮答满 100 → 再毕业，等级 +1，分数仍保留满格
        spotRow.graduationScore = SCORE_MAX;
        // 升级要由当天真实作答产生：补一条当天的练次
        spotRow.dayPracticeDay = day;
        spotRow.dayPracticeCount = 1;
        settleAndGraduate(state, USER, day, now + 2000, []);
        expect(spotRow.graduateCount).assertEqual(3);
        expect(spotRow.graduationScore).assertEqual(SCORE_MAX);
      }

      // 5. 第 1 轮结束生成巩固链，两次完成进入 done
      const chain = startConsolidationAfterRound(state, USER, 1, now,
        [{ kind: ItemKind.WORD, key: word }], true, [], () => 0.5);
      expect(chain === null).assertFalse();
      if (chain) {
        completeFirst(chain, now + 6 * 60 * 1000);
        completeSecond(chain);
        const stored = chainsOf(state, USER)[0];
        expect(stored === undefined).assertFalse();
        if (stored) {
          expect(stored.stage).assertEqual('done');
        }
      }
    });
  });
}
