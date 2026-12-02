import { describe, expect, it } from '@ohos/hypium';
import { AppState, CardTarget, DayState, DictEntry, ItemKind, Library, REASON_NO_LEARNED, TypeScore, Unit,
  UserProfile, createEmptyState, defaultSettings } from '../main/ets/model/Models';
import { buildMixedQuiz, favoriteItems, monthRounds, phonemeItemsOnly, sliceFrom, weekRounds,
  weakItems, wordItemsOnly } from '../main/ets/logic/Records';

function typeScore(wordKey: string, type: string, score: number, userId: string = 'u1'): TypeScore {
  return {
    userId: userId,
    wordKey: wordKey,
    type: type,
    score: score,
    passDay: '',
    passCount: 0,
    fallbackCount: 0,
    lastPassDay: ''
  };
}

function dayState(date: string, rounds: number): DayState {
  return {
    key: `u1|${date}`,
    userId: 'u1',
    date: date,
    sessions: rounds,
    rounds: rounds,
    studyRounds: rounds,
    newIntroduced: 0,
    phonemes: [],
    phonemesShown: [],
    phonemesSettled: 0
  };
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
    it('sorts_weak_items_by_negative_score', 0, () => {
      const scores = [
        typeScore('low', 'audio', -1),
        typeScore('high', 'spelling', -5),
        typeScore('high', 'audio', -2),
        typeScore('healthy', 'audio', 3),
        typeScore('other', 'audio', -6, 'u2')
      ];
      const items = weakItems(scores, 'u1');
      expect(items.length).assertEqual(2);
      // 负分越重越靠前；同一词只保留最差的一条
      expect(items[0].key).assertEqual('high');
      expect(items[0].kind).assertEqual(ItemKind.WORD);
      expect(items[1].key).assertEqual('low');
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

  describe('Rounds', () => {
    it('week_rounds_reads_each_day_of_the_last_seven', 0, () => {
      const state = createEmptyState();
      const now = new Date(2026, 0, 15, 12, 0, 0).getTime();
      state.days.push(dayState('2026-01-15', 3));
      state.days.push(dayState('2026-01-12', 2));
      const week = weekRounds(state, 'u1', now);
      expect(week.length).assertEqual(7);
      // 末位是今天，向前依次递减
      expect(week[6]).assertEqual(3);
      expect(week[3]).assertEqual(2);
      expect(week[0]).assertEqual(0);
    });

    it('week_rounds_ignores_other_users', 0, () => {
      const state = createEmptyState();
      const now = new Date(2026, 0, 15, 12, 0, 0).getTime();
      const other: DayState = dayState('2026-01-15', 5);
      other.userId = 'u2';
      other.key = 'u2|2026-01-15';
      state.days.push(other);
      const week = weekRounds(state, 'u1', now);
      expect(week[6]).assertEqual(0);
    });

    it('month_rounds_fills_every_day_of_the_month', 0, () => {
      const state = createEmptyState();
      const now = new Date(2026, 0, 15, 12, 0, 0).getTime();
      state.days.push(dayState('2026-01-15', 4));
      const month = monthRounds(state, 'u1', now);
      // 2026 年 1 月有 31 天
      expect(month.length).assertEqual(31);
      expect(month[14]).assertEqual(4);
      expect(month[0]).assertEqual(0);
      expect(month[30]).assertEqual(0);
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
