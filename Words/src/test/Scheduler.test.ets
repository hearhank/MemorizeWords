import { describe, it, expect } from '@ohos/hypium';
import {
  AppState,
  UserProfile,
  DayState,
  DictEntry,
  GraduatedWord,
  ItemKind,
  ItemState,
  Library,
  QuizQuestion,
  Unit,
  DEFAULT_RECALL_SECONDS,
  MAX_TTS_RATE,
  MIN_TTS_RATE,
  clampTtsRate,
  createEmptyState,
  defaultSettings,
  recallSecondsOf,
  todayKey,
  ttsPersonOf,
  ttsRateOf
} from '../main/ets/model/Models';
import {
  alignPhonemeChunks,
  buildPhonemeFillPlan,
  buildQuiz,
  buildSoundQuestion,
  buildWordQuestion,
  buildWordQuestionOfType,
  unavailableQuestion,
  completeRound,
  dayKeyOf,
  effectiveSettings,
  freshMilestones,
  getDayState,
  milestoneKey,
  markBackupDone,
  needsBackupReminder,
  reachedMilestones,
  rebuildQuestion,
  reminderDaysOfWeek,
  resolveChainDay,
  restoreFillTiles,
  roundsFinishedToday,
  serializeBackup,
  findEntry,
  ipaSourceOf
} from '../main/ets/logic/Scheduler';
import { wordHasPhoneme } from '../main/ets/logic/PhonemeSplit';
import { UNAVAILABLE_TYPE } from '../main/ets/logic/Score';
import { buildPhonemeIndex, clearPhonemeIndex, installPhonemeIndex } from '../main/ets/logic/PhonemeIndex';
import { wordPieces } from '../main/ets/logic/PhonemeAlign';

function blankCount(masked: string): number {
  let count = 0;
  for (let i = 0; i < masked.length; i++) {
    if (masked.charAt(i) === '_') {
      count += 1;
    }
  }
  return count;
}

// 可发音音标块的个数，与出题时的空间预算同口径
function fillableCount(word: string, ipa: string): number {
  let count = 0;
  for (const piece of wordPieces(word, ipa)) {
    if (!piece.silent) {
      count += 1;
    }
  }
  return count;
}

function baseState(): AppState {
  const state = createEmptyState();
  state.settings = defaultSettings();
  const user: UserProfile = { id: 'c1', name: 'Test', color: '#4F7CFF', createdAt: 0 };
  state.users = [user];
  state.activeUserId = 'c1';
  const cat: DictEntry = {
    word: 'cat', ipa: '/kæt/', ipaUs: '/kæt/', pos: 'n.', meaning: 'a small animal', meaningCn: '猫',
    example: '', builtin: true
  };
  const dog: DictEntry = {
    word: 'dog', ipa: '/dɒɡ/', ipaUs: '/dɔːɡ/', pos: 'n.', meaning: 'a pet', meaningCn: '狗',
    example: '', builtin: true
  };
  state.dictionary = [cat, dog];
  const unit: Unit = { id: 'u1', title: 'Unit 1', words: ['cat', 'dog'] };
  const library: Library = { id: 'l1', userId: 'c1', name: 'Library', units: [unit] };
  state.libraries = [library];
  return state;
}

// 造最近 days 天的完成记录，用于连续天数相关用例
function addStreak(state: AppState, userId: string, days: number): void {
  const dayMs = 24 * 60 * 60 * 1000;
  for (let offset = 0; offset < days; offset++) {
    const d = new Date(Date.now() - offset * dayMs);
    const m = d.getMonth() + 1;
    const dd = d.getDate();
    const date = `${d.getFullYear()}-${m < 10 ? '0' : ''}${m}-${dd < 10 ? '0' : ''}${dd}`;
    const item: DayState = {
      key: `${userId}|${date}`,
      userId: userId,
      date: date,
      sessions: 1,
      rounds: 1,
      studyRounds: 1,
      newIntroduced: 0,
      phonemes: [],
      phonemesShown: [],
      phonemesSettled: 0
    };
    state.days.push(item);
  }
}

export default function schedulerTest() {
  describe('scheduler', () => {
    it('user_settings_override_global_defaults', 0, () => {
      const state = baseState();
      state.settings.wordsPerSession = 12;
      state.users[0].wordsPerSession = 6;
      state.users[0].maxSessionsPerDay = 2;
      const cfg = effectiveSettings(state, 'c1');
      expect(cfg.wordsPerSession).assertEqual(6);
      expect(cfg.maxSessionsPerDay).assertEqual(2);
      const globalCfg = effectiveSettings(state, 'missing');
      expect(globalCfg.wordsPerSession).assertEqual(12);
    });

    it('practice_available_after_learning_in_other_unit', 0, () => {
      const state = baseState();
      const now = Date.now();
      const learned: ItemState = {
        userId: 'c1',
        wordKey: 'cat',
        passDays: 0,
        lastPassDay: '',
        showCount: 1,
        lastAt: now - 1000,
        createdDay: todayKey(),
        errorCount: 0,
        correctStreak: 0, correctCount: 0, wrongStreak: 0
      };
      state.itemStates = [learned];
      const plan = buildQuiz(state, 'c1', now);
      expect(plan.reason).assertEqual('');
      expect(plan.questions.length).assertLarger(0);
    });

    it('word_question_keeps_kind_and_type', 0, () => {
      const state = baseState();
      const question = buildWordQuestion(state, 'cat', 0);
      expect(question === null).assertFalse();
      if (question) {
        expect(question.kind).assertEqual(ItemKind.WORD);
        expect(question.type).assertEqual('audio');
        expect(question.options[question.correctIndex]).assertEqual('a small animal');
      }
    });

    it('sound_question_asks_for_word_with_symbol', 0, () => {
      const state = baseState();
      const question = buildSoundQuestion(state, 'c1', 'æ');
      expect(question === null).assertFalse();
      if (question) {
        expect(question.kind).assertEqual(ItemKind.PHONEME);
        expect(question.type).assertEqual('phoneme');
        expect(question.key).assertEqual('æ');
        expect(question.options.includes('cat')).assertTrue();
        expect(question.options[question.correctIndex]).assertEqual('cat');
      }
    });

    // 词典兜底抽样必须有上限：整本词典都不含目标音标时只能退回固定例词，
    // 不能像以前那样逐条扫（6 万词扫一遍在主线程上会卡死）
    it('sound_question_falls_back_on_large_dictionary', 0, () => {
      const state = baseState();
      const entries: DictEntry[] = [];
      for (let i = 0; i < 2000; i++) {
        const filler: DictEntry = {
          word: `w${i}`, ipa: '/kæt/', ipaUs: '/kæt/', pos: 'n.', meaning: `m${i}`,
          meaningCn: '', example: '', builtin: true
        };
        entries.push(filler);
      }
      const target: DictEntry = {
        word: 'measure', ipa: '/ˈmeʒə/', ipaUs: '/ˈmeʒər/', pos: 'v.', meaning: 'to gauge',
        meaningCn: '', example: '', builtin: true
      };
      entries.push(target);
      state.dictionary = entries;
      const question = buildSoundQuestion(state, 'c1', 'ʒ');
      expect(question === null).assertFalse();
      if (question) {
        expect(question.options.length).assertEqual(4);
        expect(question.options[question.correctIndex]).assertEqual('measure');
      }
    });

    // 越接近真实词典规模，越能卡住“又改回全量扫描”的回归。
    // 词典压到 6000 词：全量扫描在这里已经要几秒，而正确实现只有几十毫秒
    it('sound_question_never_scans_the_whole_dictionary', 0, () => {
      const state = baseState();
      const entries: DictEntry[] = [];
      for (let i = 0; i < 6000; i++) {
        // 每条的 ipa 都不同，否则会命中 ipaPhonemes 缓存，测不出真实开销
        const ipa = `/ˈkærəktər${i}/`;
        const filler: DictEntry = {
          word: `w${i}`, ipa: ipa, ipaUs: ipa, pos: 'n.', meaning: `m${i}`,
          meaningCn: '', example: '', builtin: true
        };
        entries.push(filler);
      }
      const target: DictEntry = {
        word: 'measure', ipa: '/ˈmeʒə/', ipaUs: '/ˈmeʒər/', pos: 'v.', meaning: 'to gauge',
        meaningCn: '', example: '', builtin: true
      };
      entries.push(target);
      state.dictionary = entries;
      findEntry(state, 'measure');
      const started = Date.now();
      const question = buildSoundQuestion(state, 'c1', 'ʒ');
      const elapsed = Date.now() - started;
      expect(question === null).assertFalse();
      expect(elapsed).assertLess(200);
      const source = ipaSourceOf(state);
      let hits = 0;
      for (const entry of state.dictionary) {
        if (wordHasPhoneme(entry.word, entry.ipa, 'ʒ', source)) {
          hits += 1;
        }
      }
      expect(hits).assertEqual(1);
    });

    // 索引就绪后，正确选项必须来自索引：不再拿整本词典乱抽生词
    it('sound_question_prefers_indexed_words', 0, () => {
      const state = baseState();
      const noise: DictEntry[] = [];
      for (let i = 0; i < 200; i++) {
        const item: DictEntry = {
          word: `noise${i}`, ipa: '/nɔɪz/', ipaUs: '/nɔɪz/', pos: 'n.', meaning: `m${i}`,
          meaningCn: '', example: '', builtin: true
        };
        noise.push(item);
      }
      const measured: DictEntry = {
        word: 'measure', ipa: '/ˈmeʒə/', ipaUs: '/ˈmeʒər/', pos: 'v.', meaning: 'to gauge',
        meaningCn: '', example: '', builtin: true
      };
      state.dictionary = noise.concat([measured]);
      installPhonemeIndex(state.dictionary, buildPhonemeIndex(state.dictionary));
      const question = buildSoundQuestion(state, 'c1', 'ʒ');
      clearPhonemeIndex();
      expect(question === null).assertFalse();
      if (question) {
        expect(question.options[question.correctIndex]).assertEqual('measure');
        expect(question.options.length).assertEqual(4);
      }
    });

    it('complete_round_marks_today_done', 0, () => {
      const state = baseState();
      // 完成一轮前：今日未完成
      expect(getDayState(state, 'c1', '2026-11-22').rounds).assertEqual(0);
      const day = completeRound(state, 'c1', '2026-11-22');
      expect(day.rounds).assertEqual(1);
      expect(day.sessions).assertEqual(1);
      // 同一天再完成一轮，计数累加
      completeRound(state, 'c1', '2026-11-22');
      expect(getDayState(state, 'c1', '2026-11-22').rounds).assertEqual(2);
    });

    it('milestones_include_streak_thresholds', 0, () => {
      const state = baseState();
      addStreak(state, 'c1', 8);
      const reached = reachedMilestones(state, 'c1');
      let hasSeven = false;
      let hasThirty = false;
      for (const milestone of reached) {
        if (milestone.type === 'streak' && milestone.value === 7) {
          hasSeven = true;
        }
        if (milestone.type === 'streak' && milestone.value === 30) {
          hasThirty = true;
        }
      }
      expect(hasSeven).assertTrue();
      expect(hasThirty).assertFalse();
    });

    it('milestones_include_mastered_threshold', 0, () => {
      const state = baseState();
      const words: string[] = [];
      for (let i = 0; i < 100; i++) {
        words.push(`w${i}`);
      }
      const unit: Unit = { id: 'u2', title: 'Big unit', words: words };
      state.libraries = [{ id: 'l1', userId: 'c1', name: 'Library', units: [unit] }];
      const graduated: GraduatedWord[] = [];
      for (const word of words) {
        state.dictionary.push({
          word: word, ipa: '', ipaUs: '', pos: 'n.', meaning: 'm', meaningCn: '义',
          example: '', builtin: true
        });
        graduated.push({
          userId: 'c1', wordKey: word, graduated: 1, fiveTypesDoneAt: 1, graduatedAt: 1,
          checkCount: 0, lastCheckAt: 0, lastCheckType: '', pendingRecheck: 0, failCount: 0,
          errorCount: 0, correctStreak: 0, correctCount: 0, wrongStreak: 0
        });
      }
      state.graduatedWords = graduated;
      const reached = reachedMilestones(state, 'c1');
      let hasHundred = false;
      for (const milestone of reached) {
        if (milestone.type === 'mastered' && milestone.value === 100) {
          hasHundred = true;
        }
      }
      expect(hasHundred).assertTrue();
    });

    it('shown_milestones_are_not_repeated', 0, () => {
      const state = baseState();
      addStreak(state, 'c1', 8);
      state.milestones = [milestoneKey('c1', { type: 'streak', value: 7 })];
      const fresh = freshMilestones(state, 'c1');
      let repeated = false;
      for (const milestone of fresh) {
        if (milestone.type === 'streak' && milestone.value === 7) {
          repeated = true;
        }
      }
      expect(repeated).assertFalse();
    });

    it('backup_reminder_after_import', 0, () => {
      const state = baseState();
      state.dirtySinceBackup = true;
      expect(needsBackupReminder(state, Date.now())).assertTrue();
    });

    it('backup_reminder_when_never_backed_up', 0, () => {
      const state = baseState();
      const day = getDayState(state, 'c1', todayKey());
      day.rounds = 1;
      expect(needsBackupReminder(state, Date.now())).assertTrue();
    });

    it('backup_reminder_quiet_when_recent', 0, () => {
      const state = baseState();
      state.lastBackupAt = Date.now() - 24 * 60 * 60 * 1000;
      const day = getDayState(state, 'c1', todayKey());
      day.rounds = 1;
      expect(needsBackupReminder(state, Date.now())).assertFalse();
    });

    it('backup_reminder_clears_after_export', 0, () => {
      const state = baseState();
      state.lastBackupAt = 0;
      state.dirtySinceBackup = true;
      markBackupDone(state, 1000);
      expect(needsBackupReminder(state, 1000)).assertFalse();
    });

    it('backup_serialization_stamps_export_time', 0, () => {
      const state = baseState();
      state.lastBackupAt = 0;
      state.dirtySinceBackup = true;
      const text = serializeBackup(state, 5000);
      const parsed = JSON.parse(text) as AppState;
      expect(parsed.lastBackupAt).assertEqual(5000);
      expect(parsed.dirtySinceBackup).assertFalse();
      expect(state.lastBackupAt).assertEqual(0);
      expect(state.dirtySinceBackup).assertTrue();
    });

    it('tts_rate_clamps_and_person_defaults_to_auto', 0, () => {
      const user = baseState().users[0];
      expect(ttsRateOf(user)).assertEqual(1.0);
      expect(ttsPersonOf(user)).assertEqual(0);
      expect(clampTtsRate(0.1)).assertEqual(MIN_TTS_RATE);
      expect(clampTtsRate(2.5)).assertEqual(MAX_TTS_RATE);
      expect(clampTtsRate(0.92)).assertEqual(0.92);
      user.ttsRate = 1.2;
      user.ttsPerson = 8;
      expect(ttsRateOf(user)).assertEqual(1.2);
      expect(ttsPersonOf(user)).assertEqual(8);
    });

    it('reminder_skips_today_after_rounds_done', 0, () => {
      const state = baseState();
      const day = getDayState(state, 'c1', todayKey());
      day.rounds = effectiveSettings(state, 'c1').maxSessionsPerDay;
      expect(roundsFinishedToday(state, 'c1', todayKey())).assertTrue();
    });

    it('reminder_stays_before_rounds_done', 0, () => {
      const state = baseState();
      const day = getDayState(state, 'c1', todayKey());
      day.rounds = 1;
      expect(roundsFinishedToday(state, 'c1', todayKey())).assertFalse();
    });

    it('reminder_days_skip_today', 0, () => {
      const skip = reminderDaysOfWeek(3, true);
      expect(skip.length).assertEqual(6);
      expect(skip.includes(3)).assertFalse();
      // 周日（0）对应系统里的 7
      const sunday = reminderDaysOfWeek(0, true);
      expect(sunday.length).assertEqual(6);
      expect(sunday.includes(7)).assertFalse();
      expect(reminderDaysOfWeek(0, false).length).assertEqual(7);
    });

    it('fill_plan_masks_every_pronounceable_chunk', 0, () => {
      // apple 有 3 个可发音音标（0.3 上限取整为 0），全部挖空
      const plan = buildPhonemeFillPlan('apple', '/ˈæp(ə)l/', () => 0.5, 0);
      expect(plan !== null).assertTrue();
      if (plan === null) {
        return;
      }
      let blanks = 0;
      for (let i = 0; i < plan.maskedWord.length; i++) {
        if (plan.maskedWord.charAt(i) === '_') {
          blanks += 1;
        }
      }
      expect(blanks >= 2).assertTrue();
      expect(plan.maskSymbols.length).assertEqual(plan.maskedWord.length);
      expect(plan.optionSymbols.length).assertEqual(plan.options.length);
      // 每个选项都必须对应一个音标
      for (const symbol of plan.optionSymbols) {
        expect(symbol.length > 0).assertTrue();
      }
    });

    it('fill_keeps_at_most_thirty_percent_hints', 0, () => {
      // 提示块上限 30%：可发音块里至少 70% 要被挖空
      const ipa = '/ˌedʒuˈkeɪʃ(ə)n/';
      const total = fillableCount('education', ipa);
      const plan = buildPhonemeFillPlan('education', ipa, () => 0.99, 0);
      expect(plan !== null).assertTrue();
      if (plan === null) {
        return;
      }
      const blanks = blankCount(plan.maskedWord);
      expect(total >= 4).assertTrue();
      expect(blanks >= total - Math.floor(total * 0.3)).assertTrue();
    });

    it('fill_distractors_are_at_least_three', 0, () => {
      const plan = buildPhonemeFillPlan('elephant', '/ˈelɪfənt/', () => 0.5, 0);
      expect(plan !== null).assertTrue();
      if (plan === null) {
        return;
      }
      expect(plan.options.length - blankCount(plan.maskedWord) >= 3).assertTrue();
    });

    it('short_words_offer_at_least_six_tiles', 0, () => {
      // 2–3 个音标的词：正确块 + 干扰块至少 6 个
      const cat = buildPhonemeFillPlan('cat', '/kæt/', () => 0.5, 0);
      expect(cat !== null).assertTrue();
      if (cat !== null) {
        expect(cat.options.length >= 6).assertTrue();
      }
      const dog = buildPhonemeFillPlan('dog', '/dɒɡ/', () => 0.3, 0);
      expect(dog !== null).assertTrue();
      if (dog !== null) {
        expect(dog.options.length >= 6).assertTrue();
      }
    });

    // 短语也要按音标块拼：空格固定，其余可填
    it('phrases_use_phoneme_fill', 0, () => {
      const plan = buildPhonemeFillPlan('pencil box', '/ˈpɛnsl bəks/', () => 0.5, 0);
      expect(plan !== null).assertTrue();
      if (plan === null) {
        return;
      }
      expect(plan.maskedWord.includes(' ')).assertTrue();
      expect(plan.maskedWord.includes('_')).assertTrue();
    });

    // ≤3 个可填块全部要填，不固定
    it('three_or_fewer_fillable_blocks_are_all_blanks', 0, () => {
      const plan = buildPhonemeFillPlan('cat', '/kæt/', () => 0.5, 0);
      expect(plan !== null).assertTrue();
      if (plan === null) {
        return;
      }
      expect(plan.maskedWord).assertEqual('___');
    });

    // 从卡片返回时题卡会重建：得能把已提交的字母块重新摆回空位
    it('restores_fill_tiles_from_submitted_answer', 0, () => {
      const plan = buildPhonemeFillPlan('listen', '/ˈlɪs(ə)n/', () => 0.5, 0);
      expect(plan !== null).assertTrue();
      if (plan === null) {
        return;
      }
      // 5 个可填块固定 2 个（约 30%），剩 3 个空
      const tiles = restoreFillTiles(plan.maskedWord, plan.options, 'listen');
      expect(tiles !== null).assertTrue();
      if (tiles === null) {
        return;
      }
      expect(tiles.length).assertEqual(3);
      // 对不上的答案不造假，返回 null 让界面空着
      expect(restoreFillTiles(plan.maskedWord, plan.options, 'xxxxxxx') === null).assertTrue();
      expect(restoreFillTiles(plan.maskedWord, plan.options, '') === null).assertTrue();
    });

    it('silent_letters_are_fixed_not_fillable', 0, () => {
      // listen 的 t 不发音：显示成固定字母，不进选项池
      const plan = buildPhonemeFillPlan('listen', '/ˈlɪs(ə)n/', () => 0.5, 0);
      expect(plan !== null).assertTrue();
      if (plan === null) {
        return;
      }
      expect(plan.maskedWord.includes('t')).assertTrue();
      expect(plan.options.includes('t')).assertFalse();
      let silent = 0;
      for (const symbol of plan.maskSymbols) {
        if (symbol === '#') {
          silent += 1;
        }
      }
      expect(silent > 0).assertTrue();
    });

    // 可填块超过 3 时固定约 30%，与练习次数无关
    it('hints_follow_the_thirty_percent_budget', 0, () => {
      const fresh = buildPhonemeFillPlan('comfortable', '/ˈkʌmftəbl/', () => 0.9, 0);
      const practised = buildPhonemeFillPlan('comfortable', '/ˈkʌmftəbl/', () => 0.9, 5);
      expect(fresh !== null).assertTrue();
      expect(practised !== null).assertTrue();
      if (fresh !== null && practised !== null) {
        expect(fresh.maskedWord).assertEqual(practised.maskedWord);
      }
    });

    it('spelling_question_uses_fill_tiles', 0, () => {
      const state = baseState();
      const question = buildWordQuestion(state, 'cat', 2);
      if (question === null) {
        expect(false).assertTrue();
        return;
      }
      expect(question.type).assertEqual('spelling');
      expect(question.maskedWord !== undefined).assertTrue();
      if (question.maskedWord !== undefined) {
        expect(question.maskedWord).assertEqual('___');
        expect(question.maskSymbols !== undefined).assertTrue();
        expect(question.maskSymbols !== undefined && question.maskSymbols.length).assertEqual(3);
      }
      expect(question.options.length >= 6).assertTrue();
      expect(question.optionSymbols !== undefined).assertTrue();
      expect(question.optionSymbols !== undefined && question.optionSymbols.length)
        .assertEqual(question.options.length);
    });

    it('fill_retry_keeps_mask_and_tile_count', 0, () => {
      const state = baseState();
      const question = buildWordQuestion(state, 'cat', 2);
      if (question === null) {
        expect(false).assertTrue();
        return;
      }
      const again = rebuildQuestion(state, 'c1', question);
      expect(again.maskedWord).assertEqual(question.maskedWord);
      expect(again.options.length).assertEqual(question.options.length);
    });

    // 同一轮答错重来必须还是同一题型：目标题型凑不出素材时保留原题，不降级
    it('retry_keeps_type_even_when_unbuildable', 0, () => {
      const state = baseState();
      const plain: DictEntry = {
        word: 'zzz', ipa: '', ipaUs: '', pos: 'n.', meaning: 'nothing', meaningCn: '无',
        example: '', builtin: true
      };
      state.dictionary.push(plain);
      const question: QuizQuestion = {
        kind: ItemKind.WORD,
        type: 'listen-spell',
        key: 'zzz',
        prompt: 'Listen and spell the word',
        hint: '',
        options: ['zzz'],
        correctIndex: 0
      };
      const again = rebuildQuestion(state, 'c1', question);
      expect(again.type).assertEqual('listen-spell');
    });

    it('recall_seconds_default_to_thirty', 0, () => {
      expect(recallSecondsOf(undefined)).assertEqual(DEFAULT_RECALL_SECONDS);
      const user: UserProfile = { id: 'c2', name: 'Kid', color: '#000000', createdAt: 0 };
      expect(recallSecondsOf(user)).assertEqual(30);
    });

    it('recall_seconds_follow_user_setting', 0, () => {
      const user: UserProfile = { id: 'c2', name: 'Kid', color: '#000000', createdAt: 0, recallSeconds: 45 };
      expect(recallSecondsOf(user)).assertEqual(45);
      // 0 表示跳过闭眼回想，直接进入练习
      user.recallSeconds = 0;
      expect(recallSecondsOf(user)).assertEqual(0);
    });

    // 冻结的词不再参与练习抽题
    it('freezing_a_word_drops_it_from_practice', 0, () => {
      const state = baseState();
      state.itemStates.push({
        userId: 'c1', wordKey: 'cat', passDays: 0, lastPassDay: '', showCount: 2, lastAt: 1,
        createdDay: '2026-01-01', errorCount: 0, correctStreak: 0, correctCount: 0, wrongStreak: 0
      });
      expect(buildQuiz(state, 'c1', 0).questions.length > 0).assertTrue();
      state.frozenWords = ['cat'];
      expect(buildQuiz(state, 'c1', 0).questions.length).assertEqual(0);
    });

    it('phoneme_chunks_follow_sounds', 0, () => {
      const cat = alignPhonemeChunks('cat', ['k', 'æ', 't']);
      expect(cat !== null).assertTrue();
      if (cat !== null) {
        expect(cat.length).assertEqual(3);
        expect(cat[0]).assertEqual('c');
        expect(cat[1]).assertEqual('a');
        expect(cat[2]).assertEqual('t');
      }
      const school = alignPhonemeChunks('school', ['s', 'k', 'uː', 'l']);
      expect(school !== null).assertTrue();
      if (school !== null) {
        expect(school.join('')).assertEqual('school');
        expect(school[1]).assertEqual('ch');
      }
      // 含空格或连字符的词不做音标对齐
      expect(alignPhonemeChunks('ice cream', ['aɪs', 'kriːm'])).assertEqual(null);
    });

    it('phoneme_fill_adds_confusable_distractors', 0, () => {
      const plan = buildPhonemeFillPlan('cat', '/kæt/', () => 0.5, 0);
      expect(plan !== null).assertTrue();
      if (plan !== null) {
        expect(plan.maskedWord).assertEqual('___');
        expect(plan.options.includes('c')).assertTrue();
        expect(plan.options.includes('a')).assertTrue();
        expect(plan.options.includes('t')).assertTrue();
        // 正确块只出现一次，另外还有干扰块
        let cCount = 0;
        for (const option of plan.options) {
          if (option === 'c') {
            cCount += 1;
          }
        }
        expect(cCount).assertEqual(1);
        expect(plan.options.length >= 6).assertTrue();
      }
      // 单音标词也能出题：一个空 + 五个干扰块，形同选择题但作答方式是拼词
      const single = buildPhonemeFillPlan('a', '/ə/');
      expect(single !== null).assertTrue();
      if (single !== null) {
        expect(single.maskedWord).assertEqual('_');
        expect(single.options.includes('a')).assertTrue();
        expect(single.options.length >= 6).assertTrue();
      }
      // 缩写里的句点当作不发音符号：整词仍可打散，句点保持可见、不参与挖空
      const abbrev = buildPhonemeFillPlan('Mr.', '/ˈmɪstə/', () => 0.5, 0);
      expect(abbrev !== null).assertTrue();
      if (abbrev !== null) {
        expect(abbrev.maskedWord.endsWith('.')).assertTrue();
        expect(abbrev.maskedWord.includes('_')).assertTrue();
      }
    });

    it('resolve_chain_day_prefers_quiz_day', 0, () => {
      // 链属于 11-30，练习跨零点 12-01 才开始：必须回到链那一天，否则结算时查不到链
      const afterMidnight = new Date(2026, 11, 1, 0, 2, 0).getTime();
      expect(resolveChainDay('2026-11-30', afterMidnight)).assertEqual('2026-11-30');
      // 旧会话没带链日期时才退回开始时刻的日期
      expect(resolveChainDay(undefined, afterMidnight)).assertEqual(dayKeyOf(afterMidnight));
      expect(resolveChainDay('', afterMidnight)).assertEqual(dayKeyOf(afterMidnight));
    });

    // 降级只能落在已启用题型里，绝不能越过设置去出关掉的题
    it('question_fallback_stays_inside_enabled_types', 0, () => {
      const state = baseState();
      const entry: DictEntry = {
        word: 'cat', ipa: '/kæt/', ipaUs: '/kæt/', pos: 'n.', meaning: '', meaningCn: '',
        example: '', builtin: true
      };
      // 中英释义都为空 → audio 出不了题；要么降级到已启用题型，要么直接返回 null
      const question = buildWordQuestionOfType(state, entry, 'audio', ['meaning', 'spelling']);
      if (question !== null) {
        expect(['meaning', 'spelling'].includes(question.type)).assertTrue();
      }
    });

    it('question_returns_null_when_enabled_types_cannot_build', 0, () => {
      const state = baseState();
      const entry: DictEntry = {
        word: 'zzx', ipa: '', ipaUs: '', pos: '', meaning: '', meaningCn: '', example: '', builtin: true
      };
      // 只启用 audio，而这个词中英释义都为空：没有任何可用题型，返回 null
      expect(buildWordQuestionOfType(state, entry, 'audio', ['audio']) === null).assertTrue();
    });

    // 中文释义存在、英文缺失时，audio 选项也要跟随开关给出中文
    it('audio_options_follow_the_meaning_switch', 0, () => {
      const state = baseState();
      state.settings.showMeaningCn = true;
      state.settings.uiLanguage = 'zh';
      for (let i = 0; i < 6; i++) {
        state.dictionary.push({
          word: `filler${i}`, ipa: '', ipaUs: '', pos: '', meaning: `m${i}`, meaningCn: `释义${i}`,
          example: '', builtin: true
        });
      }
      const entry: DictEntry = {
        word: 'cat', ipa: '/kæt/', ipaUs: '/kæt/', pos: 'n.', meaning: '', meaningCn: '猫',
        example: '', builtin: true
      };
      state.dictionary.push(entry);
      const question = buildWordQuestionOfType(state, entry, 'audio', ['audio']);
      expect(question !== null).assertTrue();
      if (question !== null) {
        expect(question.options.length > 1).assertTrue();
        expect(question.correctIndex >= 0).assertTrue();
        expect(question.options[question.correctIndex]).assertEqual('猫');
      }
    });

    // 出不了题时给的是说明卡，不是某个题型，也不带选项
    it('unavailable_question_carries_no_options', 0, () => {
      const state = baseState();
      const entry: DictEntry = {
        word: 'zzx', ipa: '/zzx/', ipaUs: '', pos: 'n.', meaning: '', meaningCn: '无',
        example: '', builtin: true
      };
      const question = unavailableQuestion(state, entry);
      expect(question.type).assertEqual(UNAVAILABLE_TYPE);
      expect(question.options.length).assertEqual(0);
      expect(question.correctIndex).assertEqual(-1);
      expect(question.prompt).assertEqual('zzx');
    });
  });
}
