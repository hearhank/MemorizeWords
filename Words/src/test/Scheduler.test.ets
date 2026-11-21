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
  allPhonemesIntroduced,
  applyGrade,
  buildStudyPlan,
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
      expect(plan.cards.length).assertLarger(0);
      for (const card of plan.cards) {
        expect(card.kind).assertEqual(ItemKind.PHONEME);
      }
    });

    it('sounds_first_unlocks_words_after_all_sounds', 0, () => {
      const state = baseState();
      state.settings.studyMode = 'sounds';
      const future = Date.now() + 60 * 60 * 1000;
      state.reviews = PHONEMES.map((p: PhonemeInfo) => {
        const review = reviewOf(p.symbol, 'c1');
        review.kind = ItemKind.PHONEME;
        review.dueAt = future;
        return review;
      });
      expect(allPhonemesIntroduced(state, 'c1')).assertTrue();
      const plan = buildStudyPlan(state, 'c1', Date.now());
      expect(plan.cards.some((card: SessionCard) => card.kind === ItemKind.WORD)).assertTrue();
    });

    it('mixed_mode_reserves_seventy_percent_for_sounds', 0, () => {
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
      expect(sounds).assertEqual(7);
      expect(words).assertEqual(2);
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
  });
}
