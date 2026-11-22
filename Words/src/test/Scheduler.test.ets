import { describe, it, expect } from '@ohos/hypium';
import {
  AppState,
  ChildProfile,
  DictEntry,
  Grade,
  ItemKind,
  Library,
  ReviewState,
  SessionCard,
  Unit,
  createEmptyState,
  defaultSettings
} from '../main/ets/model/Models';
import {
  allPhonemesMastered,
  applyGrade,
  buildQuiz,
  buildSoundQuestion,
  buildStudyPlan,
  buildWordQuestion,
  dueWordKeys,
  effectiveSettings,
  weakWordCards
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
  });
}
