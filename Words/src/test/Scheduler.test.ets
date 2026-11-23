import { describe, it, expect } from '@ohos/hypium';
import {
  AppState,
  ChildProfile,
  DayState,
  DictEntry,
  Grade,
  ItemKind,
  Library,
  ReviewState,
  SessionCard,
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
  allPhonemesMastered,
  alignPhonemeChunks,
  applyGrade,
  buildPhonemeFillPlan,
  buildQuiz,
  buildFillPlan,
  buildSoundQuestion,
  buildStudyPlan,
  buildWordQuestion,
  completeRound,
  dueWordBuckets,
  dueWordKeys,
  effectiveSettings,
  freshMilestones,
  getDayState,
  milestoneKey,
  markBackupDone,
  needsBackupReminder,
  reachedMilestones,
  rebuildQuestion,
  reminderDaysOfWeek,
  roundsFinishedToday,
  serializeBackup,
  weakWordCards,
  withWeakWords
} from '../main/ets/logic/Scheduler';
import { PHONEMES, PhonemeInfo } from '../main/ets/data/PhonemeData';

function reviewOf(key: string, childId: string): ReviewState {
  return {
    childId: childId,
    kind: ItemKind.WORD,
    key: key,
    ease: 2.5,
    intervalDays: 0,
    reps: 0,
    dueAt: 0,
    lastGrade: Grade.GOOD,
    goodStreak: 0,
    mastered: false,
    lastAt: 0,
    lapses: 0,
    weakScore: 0
  };
}

function baseState(): AppState {
  const state = createEmptyState();
  state.settings = defaultSettings();
  const child: ChildProfile = { id: 'c1', name: 'Test', color: '#4F7CFF', createdAt: 0 };
  state.children = [child];
  state.activeChildId = 'c1';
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
  const library: Library = { id: 'l1', childId: 'c1', name: 'Library', units: [unit] };
  state.libraries = [library];
  return state;
}

// 造最近 days 天的完成记录，用于连续天数相关用例
function addStreak(state: AppState, childId: string, days: number): void {
  const dayMs = 24 * 60 * 60 * 1000;
  for (let offset = 0; offset < days; offset++) {
    const d = new Date(Date.now() - offset * dayMs);
    const m = d.getMonth() + 1;
    const dd = d.getDate();
    const date = `${d.getFullYear()}-${m < 10 ? '0' : ''}${m}-${dd < 10 ? '0' : ''}${dd}`;
    const item: DayState = {
      key: `${childId}|${date}`,
      childId: childId,
      date: date,
      sessions: 1,
      rounds: 1,
      newIntroduced: 0,
      lastUnmasteredRatio: 0
    };
    state.days.push(item);
  }
}

export default function schedulerTest() {
  describe('scheduler', () => {
    it('again_resets_and_delays_ten_minutes', 0, () => {
      const review = reviewOf('cat', 'c1');
      review.reps = 3;
      review.intervalDays = 10;
      review.mastered = true;
      review.goodStreak = 3;
      applyGrade(review, Grade.AGAIN, 100000);
      expect(review.reps).assertEqual(0);
      expect(review.intervalDays).assertEqual(0);
      expect(review.mastered).assertFalse();
      expect(review.lapses).assertEqual(1);
      expect(review.weakScore).assertEqual(2);
      expect(review.dueAt).assertEqual(100000 + 10 * 60 * 1000);
    });

    it('good_moves_through_intervals_and_mastery', 0, () => {
      const review = reviewOf('cat', 'c1');
      applyGrade(review, Grade.GOOD, 1000);
      expect(review.reps).assertEqual(1);
      expect(review.intervalDays).assertEqual(1);
      expect(review.mastered).assertFalse();
      applyGrade(review, Grade.GOOD, 2000);
      expect(review.reps).assertEqual(2);
      expect(review.intervalDays).assertEqual(3);
      expect(review.mastered).assertTrue();
    });

    it('hard_softens_weak_score_without_mastery', 0, () => {
      const review = reviewOf('cat', 'c1');
      review.weakScore = 3;
      applyGrade(review, Grade.HARD, 1000);
      expect(review.weakScore).assertEqual(2);
      expect(review.mastered).assertFalse();
      expect(review.intervalDays).assertEqual(1);
    });

    it('child_settings_override_global_defaults', 0, () => {
      const state = baseState();
      state.settings.wordsPerSession = 12;
      state.children[0].wordsPerSession = 6;
      state.children[0].maxSessionsPerDay = 2;
      state.children[0].pauseNewRatio = 0.4;
      const cfg = effectiveSettings(state, 'c1');
      expect(cfg.wordsPerSession).assertEqual(6);
      expect(cfg.maxSessionsPerDay).assertEqual(2);
      expect(cfg.pauseNewRatio).assertEqual(0.4);
      const globalCfg = effectiveSettings(state, 'missing');
      expect(globalCfg.wordsPerSession).assertEqual(12);
    });

    it('sounds_only_plan_returns_phoneme_cards_without_library', 0, () => {
      const state = baseState();
      state.settings.studyMode = 'sounds';
      state.libraries = [];
      const plan = buildStudyPlan(state, 'c1', Date.now());
      // 音标优先每轮数量等于用户设置（默认 12），应一次引入 12 个新音标
      expect(plan.cards.length).assertEqual(12);
      const symbols = new Set<string>();
      for (const card of plan.cards) {
        expect(card.kind).assertEqual(ItemKind.PHONEME);
        symbols.add(card.key);
      }
      expect(symbols.size).assertEqual(plan.cards.length);
    });

    it('sounds_first_unlocks_words_after_all_sounds', 0, () => {
      const state = baseState();
      state.settings.studyMode = 'sounds';
      const future = Date.now() + 60 * 60 * 1000;
      state.reviews = PHONEMES.map((p: PhonemeInfo) => {
        const review = reviewOf(p.symbol, 'c1');
        review.kind = ItemKind.PHONEME;
        review.dueAt = future;
        review.mastered = true;
        return review;
      });
      expect(allPhonemesMastered(state, 'c1')).assertTrue();
      const plan = buildStudyPlan(state, 'c1', Date.now());
      expect(plan.cards.some((card: SessionCard) => card.kind === ItemKind.WORD)).assertTrue();
    });

    it('sounds_first_has_no_words_until_sounds_mastered', 0, () => {
      const state = baseState();
      state.settings.studyMode = 'sounds';
      const now = Date.now();
      state.reviews = PHONEMES.map((p: PhonemeInfo) => {
        const review = reviewOf(p.symbol, 'c1');
        review.kind = ItemKind.PHONEME;
        review.dueAt = now - 1000;
        return review;
      });
      expect(allPhonemesMastered(state, 'c1')).assertFalse();
      const plan = buildStudyPlan(state, 'c1', now);
      expect(plan.cards.length).assertLarger(0);
      for (const card of plan.cards) {
        expect(card.kind).assertEqual(ItemKind.PHONEME);
      }
    });

    it('mixed_mode_keeps_word_majority_with_sounds', 0, () => {
      const state = baseState();
      state.settings.studyMode = 'mixed';
      state.settings.wordsPerSession = 10;
      const now = Date.now();
      state.reviews = PHONEMES.slice(0, 10).map((p: PhonemeInfo) => {
        const review = reviewOf(p.symbol, 'c1');
        review.kind = ItemKind.PHONEME;
        review.dueAt = now - 1000;
        return review;
      });
      const plan = buildStudyPlan(state, 'c1', now);
      const sounds = plan.cards.filter((card: SessionCard) => card.kind === ItemKind.PHONEME).length;
      const words = plan.cards.filter((card: SessionCard) => card.kind === ItemKind.WORD).length;
      // 单词只有 2 个，音标名额先扩张到 6，再由多出的音标补足到每轮 10 个
      expect(plan.cards.length).assertEqual(10);
      expect(sounds).assertEqual(8);
      expect(words).assertEqual(2);
    });

    it('mixed_mode_includes_new_sounds_and_words', 0, () => {
      const state = baseState();
      state.settings.studyMode = 'mixed';
      state.settings.wordsPerSession = 10;
      const plan = buildStudyPlan(state, 'c1', Date.now());
      const sounds = plan.cards.filter((card: SessionCard) => card.kind === ItemKind.PHONEME).length;
      const words = plan.cards.filter((card: SessionCard) => card.kind === ItemKind.WORD).length;
      // 单词只有 2 个，其余名额用新音标补足，保证一轮不少于设置的数量
      expect(plan.cards.length).assertEqual(10);
      expect(sounds).assertEqual(8);
      expect(words).assertEqual(2);
    });

    it('practice_available_after_learning_in_other_unit', 0, () => {
      const state = baseState();
      const now = Date.now();
      const learned = reviewOf('cat', 'c1');
      learned.reps = 1;
      learned.lastAt = now - 1000;
      learned.dueAt = now + 24 * 60 * 60 * 1000;
      state.reviews = [learned];
      const plan = buildQuiz(state, 'c1', now);
      expect(plan.reason).assertEqual('');
      expect(plan.questions.length).assertLarger(0);
    });

    it('due_word_keys_respect_due_time', 0, () => {
      const state = baseState();
      const now = Date.now();
      const due = reviewOf('cat', 'c1');
      due.dueAt = now - 1000;
      const later = reviewOf('dog', 'c1');
      later.dueAt = now + 60 * 60 * 1000;
      state.reviews = [due, later];
      const keys = dueWordKeys(state, 'c1', now);
      expect(keys.includes('cat')).assertTrue();
      expect(keys.includes('dog')).assertFalse();
    });

    it('weak_words_sorted_by_weak_score', 0, () => {
      const state = baseState();
      const low = reviewOf('cat', 'c1');
      low.weakScore = 2;
      const high = reviewOf('dog', 'c1');
      high.weakScore = 6;
      state.reviews = [low, high];
      const cards = weakWordCards(state, 'c1', 10);
      expect(cards.length).assertEqual(2);
      expect(cards[0].key).assertEqual('dog');
      expect(cards[1].key).assertEqual('cat');
    });

    it('weak_word_leaves_after_graduation', 0, () => {
      const state = baseState();
      const weak = reviewOf('cat', 'c1');
      weak.weakScore = 2;
      state.reviews = [weak];
      applyGrade(weak, Grade.GOOD, 1000);
      expect(weak.weakScore).assertEqual(0);
      expect(weakWordCards(state, 'c1', 10).length).assertEqual(0);
    });

    it('sounds_first_expansion_capped_at_thirty_percent', 0, () => {
      const state = baseState();
      state.settings.studyMode = 'sounds';
      state.settings.wordsPerSession = 12;
      const now = Date.now();
      state.reviews = PHONEMES.map((p: PhonemeInfo) => {
        const review = reviewOf(p.symbol, 'c1');
        review.kind = ItemKind.PHONEME;
        review.dueAt = now - 1000;
        return review;
      });
      const plan = buildStudyPlan(state, 'c1', now);
      // 到期音标超过设置值时最多增加 30%：12 + floor(12 * 0.3) = 15
      expect(plan.cards.length).assertEqual(15);
      for (const card of plan.cards) {
        expect(card.kind).assertEqual(ItemKind.PHONEME);
      }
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

    it('extra_round_fills_with_old_learned_words', 0, () => {
      const state = baseState();
      const now = Date.now();
      const cat = reviewOf('cat', 'c1');
      cat.mastered = true;
      cat.dueAt = now + 3 * 24 * 60 * 60 * 1000;
      cat.lastAt = now - 3000;
      const dog = reviewOf('dog', 'c1');
      dog.mastered = true;
      dog.dueAt = now + 5 * 24 * 60 * 60 * 1000;
      dog.lastAt = now - 1000;
      state.reviews = [cat, dog];
      // 标签成今天已完成一轮，额外轮次没有新词也没有到期词
      const day = getDayState(state, 'c1', todayKey());
      day.rounds = 1;
      const plan = buildStudyPlan(state, 'c1', now);
      const words = plan.cards
        .filter((card: SessionCard) => card.kind === ItemKind.WORD)
        .map((card: SessionCard) => card.key);
      // 用最久没碰过的旧词补足，且按 lastAt 从早到晚
      expect(words.includes('cat')).assertTrue();
      expect(words.includes('dog')).assertTrue();
      expect(words[0]).assertEqual('cat');
    });

    it('first_round_fills_short_plan_with_old_words', 0, () => {
      const state = baseState();
      const now = Date.now();
      const cat = reviewOf('cat', 'c1');
      cat.mastered = true;
      cat.dueAt = now + 3 * 24 * 60 * 60 * 1000;
      state.reviews = [cat];
      const plan = buildStudyPlan(state, 'c1', now);
      const words = plan.cards
        .filter((card: SessionCard) => card.kind === ItemKind.WORD)
        .map((card: SessionCard) => card.key);
      // 首轮只有 1 个新词，名额不足时用已学但未到期的旧词补足，且排在已选词之后
      expect(words[0]).assertEqual('dog');
      expect(words.includes('cat')).assertTrue();
    });

    it('due_buckets_group_words_by_day', 0, () => {
      const state = baseState();
      const now = new Date();
      now.setHours(10, 0, 0, 0);
      const today = now.getTime();
      const overdue = reviewOf('cat', 'c1');
      overdue.dueAt = today - 24 * 60 * 60 * 1000;
      const later = reviewOf('dog', 'c1');
      later.dueAt = today + 1000;
      state.reviews = [overdue, later];
      const buckets = dueWordBuckets(state, 'c1', [], today);
      expect(buckets[0].includes('cat')).assertTrue();
      expect(buckets[1].includes('dog')).assertTrue();
      expect(buckets[2].length).assertEqual(0);
    });

    it('due_buckets_honour_period_days', 0, () => {
      const state = baseState();
      const now = new Date();
      now.setHours(10, 0, 0, 0);
      const today = now.getTime();
      const day = 24 * 60 * 60 * 1000;
      const near = reviewOf('cat', 'c1');
      near.dueAt = today + 4 * day + 1000;
      const far = reviewOf('dog', 'c1');
      far.dueAt = today + 20 * day;
      state.reviews = [near, far];
      // 5 天周期：逾期 + 今天 + 5 天 = 7 个桶，20 天后的不统计
      const buckets = dueWordBuckets(state, 'c1', [], today, 5);
      expect(buckets.length).assertEqual(7);
      expect(buckets[5].includes('cat')).assertTrue();
      expect(buckets.some((bucket: string[]) => bucket.includes('dog'))).assertFalse();
    });

    it('weak_words_merge_without_duplicates', 0, () => {
      const weak: SessionCard[] = [
        { kind: ItemKind.WORD, key: 'cat', word: 'cat', ipa: '', pos: '', meaning: '' },
        { kind: ItemKind.WORD, key: 'dog', word: 'dog', ipa: '', pos: '', meaning: '' }
      ];
      const merged = withWeakWords(['cat'], weak);
      expect(merged.length).assertEqual(2);
      expect(merged[0]).assertEqual('cat');
      expect(merged[1]).assertEqual('dog');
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
      state.libraries = [{ id: 'l1', childId: 'c1', name: 'Library', units: [unit] }];
      const reviews: ReviewState[] = [];
      for (const word of words) {
        const review = reviewOf(word, 'c1');
        review.mastered = true;
        reviews.push(review);
      }
      state.reviews = reviews;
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
      const child = baseState().children[0];
      expect(ttsRateOf(child)).assertEqual(1.0);
      expect(ttsPersonOf(child)).assertEqual(0);
      expect(clampTtsRate(0.1)).assertEqual(MIN_TTS_RATE);
      expect(clampTtsRate(2.5)).assertEqual(MAX_TTS_RATE);
      expect(clampTtsRate(0.92)).assertEqual(0.92);
      child.ttsRate = 1.2;
      child.ttsPerson = 8;
      expect(ttsRateOf(child)).assertEqual(1.2);
      expect(ttsPersonOf(child)).assertEqual(8);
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

    it('fill_plan_masks_half_but_keeps_first_letter', 0, () => {
      const plan = buildFillPlan('apple', () => 0.5);
      if (plan === null) {
        expect(false).assertTrue();
        return;
      }
      expect(plan.maskedWord.length).assertEqual(5);
      expect(plan.maskedWord.charAt(0)).assertEqual('a');
      let blanks = 0;
      for (let i = 0; i < plan.maskedWord.length; i++) {
        if (plan.maskedWord.charAt(i) === '_') {
          blanks += 1;
        }
      }
      expect(blanks).assertEqual(3);
      // 3 个空位 + 1 个干扰项
      expect(plan.options.length).assertEqual(4);
    });

    it('fill_options_cover_every_blank', 0, () => {
      const plan = buildFillPlan('banana', () => 0.5);
      if (plan === null) {
        expect(false).assertTrue();
        return;
      }
      let blanks = 0;
      for (let i = 0; i < plan.maskedWord.length; i++) {
        if (plan.maskedWord.charAt(i) === '_') {
          blanks += 1;
        }
      }
      const available = plan.options.slice();
      let missing = 0;
      for (let i = 0; i < plan.maskedWord.length; i++) {
        const ch = plan.maskedWord.charAt(i);
        if (ch !== '_') {
          continue;
        }
        const need = 'banana'.charAt(i);
        const at = available.indexOf(need);
        if (at < 0) {
          missing += 1;
        } else {
          available.splice(at, 1);
        }
      }
      expect(blanks > 0).assertTrue();
      expect(missing).assertEqual(0);
    });

    it('fill_distractors_stay_within_range', 0, () => {
      const plan = buildFillPlan('elephant', () => 0.5);
      if (plan === null) {
        expect(false).assertTrue();
        return;
      }
      let blanks = 0;
      for (let i = 0; i < plan.maskedWord.length; i++) {
        if (plan.maskedWord.charAt(i) === '_') {
          blanks += 1;
        }
      }
      const distractors = plan.options.length - blanks;
      expect(distractors >= 1).assertTrue();
      expect(distractors <= Math.ceil(blanks * 0.5)).assertTrue();
    });

    it('fill_falls_back_for_short_words', 0, () => {
      expect(buildFillPlan('I') === null).assertTrue();
      expect(buildFillPlan('a') === null).assertTrue();
    });

    it('fill_keeps_spaces_and_punctuation', 0, () => {
      const word = "teacher's desk";
      const plan = buildFillPlan(word, () => 0.5);
      if (plan === null) {
        expect(false).assertTrue();
        return;
      }
      expect(plan.maskedWord.length).assertEqual(word.length);
      expect(plan.maskedWord.charAt(7)).assertEqual("'");
      expect(plan.maskedWord.charAt(9)).assertEqual(' ');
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
        expect(question.maskedWord).assertEqual('c__');
      }
      expect(question.options.length >= 3).assertTrue();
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

    it('recall_seconds_default_to_thirty', 0, () => {
      expect(recallSecondsOf(undefined)).assertEqual(DEFAULT_RECALL_SECONDS);
      const child: ChildProfile = { id: 'c2', name: 'Kid', color: '#000000', createdAt: 0 };
      expect(recallSecondsOf(child)).assertEqual(30);
    });

    it('recall_seconds_follow_child_setting', 0, () => {
      const child: ChildProfile = { id: 'c2', name: 'Kid', color: '#000000', createdAt: 0, recallSeconds: 45 };
      expect(recallSecondsOf(child)).assertEqual(45);
      child.recallSeconds = 0;
      expect(recallSecondsOf(child)).assertEqual(DEFAULT_RECALL_SECONDS);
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
      const plan = buildPhonemeFillPlan('cat', '/kæt/', () => 0.5);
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
        expect(plan.options.length > 3).assertTrue();
      }
      // 单音标词不做分块
      expect(buildPhonemeFillPlan('a', '/ə/')).assertEqual(null);
    });
  });
}
