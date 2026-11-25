import { describe, expect, it } from '@ohos/hypium';
import { AppState, CardTarget, DictEntry, ItemKind, Library, REASON_NO_LEARNED, ReviewState, Unit,
  UserProfile, createEmptyState, defaultSettings } from '../main/ets/model/Models';
import { buildMixedQuiz, flattenRounds, favoriteItems, orderRounds, phonemeItemsOnly, RoundRecord,
  sliceFrom, weakItems, wordItemsOnly } from '../main/ets/logic/Records';

function review(kind: string, key: string, weakScore: number, lapses: number, userId: string = 'u1'): ReviewState {
  return {
    userId: userId,
    kind: kind as ItemKind,
    key: key,
    ease: 2.5,
    intervalDays: 1,
    reps: 1,
    dueAt: 0,
    lastGrade: 2,
    goodStreak: 0,
    mastered: false,
    lastAt: 0,
    lapses: lapses,
    weakScore: weakScore
  };
}

function round(startedAt: number, items: CardTarget[]): RoundRecord {
  return { userId: 'u1', startedAt: startedAt, items: items };
}

// 混合练习需要真实字典与词库：音标题依赖含该音标的词条做选项
function quizState(): AppState {
  const state = createEmptyState();
  state.settings = defaultSettings();
  const user: UserProfile = { id: 'u1', name: 'Test', color: '#4F7CFF', createdAt: 0 };
  state.users = [user];
  state.activeUserId = 'u1';
  const cat: DictEntry = {
    word: 'cat', ipa: '/kæt/', ipaUs: '/kæt/', pos: 'n.', meaning: 'a small animal', meaningCn: '猫',
    example: '', builtin: true
  };
  const dog: DictEntry = {
    word: 'dog', ipa: '/dɒɡ/', ipaUs: '/dɔːɡ/', pos: 'n.', meaning: 'a pet', meaningCn: '狗',
    example: '', builtin: true
  };
  state.dictionary = [cat, dog];
  const unit: Unit = { id: 'uA', title: 'Unit', words: ['cat', 'dog'] };
  const library: Library = { id: 'lA', userId: 'u1', name: 'Lib', units: [unit] };
  state.libraries = [library];
  return state;
}

export default function recordsTest() {
  describe('Records', () => {
    it('orders_rounds_newest_first_and_keeps_the_latest_copy_of_an_item', 0, () => {
      const rounds = [
        round(100, [{ kind: ItemKind.WORD, key: 'apple' }, { kind: ItemKind.WORD, key: 'bear' }]),
        round(200, [{ kind: ItemKind.WORD, key: 'cat' }]),
        round(300, [{ kind: ItemKind.WORD, key: 'apple' }])
      ];
      const ordered = orderRounds(rounds);
      expect(ordered.length).assertEqual(3);
      expect(ordered[0].startedAt).assertEqual(300);
      expect(ordered[0].items.length).assertEqual(1);
      expect(ordered[0].items[0].key).assertEqual('apple');
      // 第一轮里的 apple 被最后一轮覆盖，只剩 bear
      expect(ordered[2].startedAt).assertEqual(100);
      expect(ordered[2].items.length).assertEqual(1);
      expect(ordered[2].items[0].key).assertEqual('bear');
    });

    it('drops_rounds_that_are_fully_overwritten', 0, () => {
      const rounds = [
        round(100, [{ kind: ItemKind.WORD, key: 'apple' }]),
        round(200, [{ kind: ItemKind.WORD, key: 'apple' }])
      ];
      const ordered = orderRounds(rounds);
      expect(ordered.length).assertEqual(1);
      expect(ordered[0].startedAt).assertEqual(200);
    });

    it('keeps_phonemes_and_words_apart_when_deduplicating', 0, () => {
      const rounds = [
        round(100, [{ kind: ItemKind.PHONEME, key: 'aɪ' }, { kind: ItemKind.WORD, key: 'aɪ' }])
      ];
      const ordered = orderRounds(rounds);
      expect(ordered[0].items.length).assertEqual(2);
    });

    it('flattens_in_the_same_order_as_the_list', 0, () => {
      const rounds = [
        round(100, [{ kind: ItemKind.WORD, key: 'a' }, { kind: ItemKind.WORD, key: 'b' }]),
        round(200, [{ kind: ItemKind.WORD, key: 'c' }])
      ];
      const flat = flattenRounds(orderRounds(rounds));
      expect(flat.length).assertEqual(3);
      expect(flat[0].key).assertEqual('c');
      expect(flat[1].key).assertEqual('a');
      expect(flat[2].key).assertEqual('b');
    });

    it('sorts_weak_items_by_score_then_lapses', 0, () => {
      const reviews = [
        review(ItemKind.WORD, 'low', 1, 9),
        review(ItemKind.WORD, 'high', 5, 2),
        review(ItemKind.PHONEME, 'aɪ', 5, 4),
        review(ItemKind.WORD, 'healthy', 0, 0),
        review(ItemKind.WORD, 'other', 3, 1, 'u2')
      ];
      const items = weakItems(reviews, 'u1');
      expect(items.length).assertEqual(3);
      // 同分 5 时失败次数多的音标在前
      expect(items[0].key).assertEqual('aɪ');
      expect(items[0].kind).assertEqual(ItemKind.PHONEME);
      expect(items[1].key).assertEqual('high');
      expect(items[2].key).assertEqual('low');
    });

    it('shows_the_latest_favorites_first', 0, () => {
      const items = favoriteItems([
        { kind: ItemKind.WORD, key: 'first' },
        { kind: ItemKind.WORD, key: 'second' }
      ]);
      expect(items[0].key).assertEqual('second');
      expect(items[1].key).assertEqual('first');
    });

    it('slices_from_the_tapped_card_and_truncates_at_the_end', 0, () => {
      const items: CardTarget[] = [
        { kind: ItemKind.WORD, key: 'a' },
        { kind: ItemKind.WORD, key: 'b' },
        { kind: ItemKind.WORD, key: 'c' }
      ];
      expect(sliceFrom(items, 1, 2).length).assertEqual(2);
      expect(sliceFrom(items, 1, 2)[0].key).assertEqual('b');
      expect(sliceFrom(items, 2, 5).length).assertEqual(1);
      expect(sliceFrom(items, 3, 2).length).assertEqual(0);
      expect(sliceFrom(items, -1, 2).length).assertEqual(0);
      expect(sliceFrom(items, 0, 0).length).assertEqual(0);
    });

    it('splits_words_from_phonemes_for_practice', 0, () => {
      const items: CardTarget[] = [
        { kind: ItemKind.WORD, key: 'apple' },
        { kind: ItemKind.PHONEME, key: 'aɪ' },
        { kind: ItemKind.LETTER, key: 'A' }
      ];
      expect(wordItemsOnly(items).length).assertEqual(1);
      expect(phonemeItemsOnly(items).length).assertEqual(1);
    });
  });

  describe('MixedQuiz', () => {
    it('keeps_word_and_phoneme_questions_in_card_order', 0, () => {
      const plan = buildMixedQuiz(quizState(), 'u1', [
        { kind: ItemKind.WORD, key: 'cat' },
        { kind: ItemKind.PHONEME, key: 'æ' },
        { kind: ItemKind.WORD, key: 'dog' }
      ]);
      expect(plan.questions.length).assertEqual(3);
      expect(plan.questions[0].kind).assertEqual(ItemKind.WORD);
      expect(plan.questions[1].kind).assertEqual(ItemKind.PHONEME);
      expect(plan.questions[1].type).assertEqual('phoneme');
      expect(plan.questions[2].kind).assertEqual(ItemKind.WORD);
    });

    it('skips_letters_and_words_without_a_dictionary_entry', 0, () => {
      const plan = buildMixedQuiz(quizState(), 'u1', [
        { kind: ItemKind.LETTER, key: 'A' },
        { kind: ItemKind.WORD, key: 'zzz' },
        { kind: ItemKind.WORD, key: 'cat' }
      ]);
      expect(plan.questions.length).assertEqual(1);
      expect(plan.questions[0].key).assertEqual('cat');
    });

    it('reports_why_nothing_could_be_built', 0, () => {
      const plan = buildMixedQuiz(quizState(), 'u1', [{ kind: ItemKind.LETTER, key: 'A' }]);
      expect(plan.questions.length).assertEqual(0);
      expect(plan.reason).assertEqual(REASON_NO_LEARNED);
    });
  });
}
