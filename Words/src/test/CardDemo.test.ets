import { describe, it, expect } from '@ohos/hypium';
import { AppState, DictEntry, ItemKind, Session, SessionCard, createEmptyState, defaultSettings } from '../main/ets/model/Models';
import {
  DEMO_CARDS,
  DEMO_QUIZ_AUDIO,
  DEMO_QUIZ_LISTEN_SPELL,
  DEMO_QUIZ_LISTEN_WORD,
  DEMO_QUIZ_MEANING,
  DEMO_QUIZ_SOUND,
  DEMO_QUIZ_SPELLING,
  DEMO_SOUND_CARD,
  DEMO_STUDY_PHONEME,
  DEMO_STUDY_WORD,
  DEMO_WORD_CARD,
  demoCardWords,
  demoPhonemeSymbols,
  demoPickEntries,
  demoQuiz,
  demoQuizQuestions,
  demoQuizType,
  demoSession,
  demoStudyCards
} from '../main/ets/logic/CardDemo';
import { PHONEMES, PhonemeInfo } from '../main/ets/data/PhonemeData';

function entry(word: string, ipa: string, meaning: string): DictEntry {
  return {
    word: word,
    ipa: ipa,
    ipaUs: ipa,
    pos: 'n.',
    meaning: meaning,
    meaningCn: '',
    example: '',
    builtin: true
  };
}

// 干扰项要够 3 个，audio / meaning / sound 才不会被降级
function baseState(): AppState {
  const state = createEmptyState();
  state.settings = defaultSettings();
  state.dictionary = [
    entry('cat', '/kæt/', 'a small pet animal'),
    entry('dog', '/dɒɡ/', 'a loyal pet'),
    entry('sun', '/sʌn/', 'the star of our sky'),
    entry('map', '/mæp/', 'a drawing of an area'),
    entry('pen', '/pen/', 'a tool for writing'),
    entry('cup', '/kʌp/', 'a small container'),
    entry('box', '/bɒks/', 'a square container'),
    entry('net', '/net/', 'woven string for catching'),
    entry('jam', '/dʒæm/', 'sweet fruit spread'),
    entry('log', '/lɒɡ/', 'a cut piece of wood'),
    entry('tin', '/tɪn/', 'a metal container'),
    entry('hat', '/hæt/', 'clothing for the head'),
    entry('nop', '', 'no ipa at all'),
    entry('blank', '/blæŋk/', '')
  ];
  return state;
}

export default function cardDemoTest() {
  describe('cardDemo', () => {
    it('every_demo_card_has_a_unique_id_and_bilingual_labels', 0, () => {
      const seen = new Set<string>();
      for (const card of DEMO_CARDS) {
        expect(seen.has(card.id)).assertFalse();
        seen.add(card.id);
        expect(card.labelEn.length > 0).assertTrue();
        expect(card.labelZh.length > 0).assertTrue();
      }
      expect(DEMO_CARDS.length).assertEqual(10);
    });

    it('quiz_cards_carry_a_two_char_alias', 0, () => {
      for (const card of DEMO_CARDS) {
        const isQuiz = card.id.indexOf('quiz-') === 0 || card.id === DEMO_SOUND_CARD;
        if (isQuiz) {
          expect(card.aliasZh.length).assertEqual(2);
          expect(card.aliasEn.length > 0).assertTrue();
        } else {
          expect(card.aliasZh.length).assertEqual(0);
          expect(card.aliasEn.length).assertEqual(0);
        }
      }
    });

    it('quiz_id_maps_to_the_underlying_type', 0, () => {
      expect(demoQuizType(DEMO_QUIZ_AUDIO)).assertEqual('audio');
      expect(demoQuizType(DEMO_QUIZ_MEANING)).assertEqual('meaning');
      expect(demoQuizType(DEMO_QUIZ_SPELLING)).assertEqual('spelling');
      expect(demoQuizType(DEMO_QUIZ_SOUND)).assertEqual('sound');
      expect(demoQuizType(DEMO_QUIZ_LISTEN_WORD)).assertEqual('listen-word');
      expect(demoQuizType(DEMO_QUIZ_LISTEN_SPELL)).assertEqual('listen-spell');
      expect(demoQuizType(DEMO_STUDY_WORD)).assertEqual('');
      expect(demoQuizType(DEMO_WORD_CARD)).assertEqual('');
      expect(demoQuizType(DEMO_SOUND_CARD)).assertEqual('');
    });

    it('pick_entries_skips_words_without_ipa', 0, () => {
      const state = baseState();
      const picked = demoPickEntries(state, 20, true, true);
      expect(picked.length > 0).assertTrue();
      for (const item of picked) {
        expect(item.ipa.length > 0).assertTrue();
        expect(item.meaning.length > 0).assertTrue();
        expect(item.word === 'nop').assertFalse();
        expect(item.word === 'blank').assertFalse();
      }
    });

    it('pick_entries_never_returns_duplicates', 0, () => {
      const state = baseState();
      const picked = demoPickEntries(state, 50, false, false);
      const seen = new Set<string>();
      for (const item of picked) {
        expect(seen.has(item.word)).assertFalse();
        seen.add(item.word);
      }
    });

    it('quiz_questions_keep_the_requested_type', 0, () => {
      const state = baseState();
      const types: string[] = ['audio', 'meaning', 'spelling', 'sound', 'listen-word', 'listen-spell'];
      for (const type of types) {
        const questions = demoQuizQuestions(state, type, 5);
        expect(questions.length > 0).assertTrue();
        for (const question of questions) {
          expect(question.type).assertEqual(type);
          expect(question.key.length > 0).assertTrue();
        }
      }
    });

    it('sound_question_carries_the_phoneme_for_colour_and_audio', 0, () => {
      const state = baseState();
      const questions = demoQuizQuestions(state, 'sound', 5);
      expect(questions.length > 0).assertTrue();
      for (const question of questions) {
        expect(question.type).assertEqual('sound');
        expect(question.phoneme !== undefined).assertTrue();
        if (question.phoneme !== undefined) {
          expect(question.phoneme.length > 0).assertTrue();
          expect(question.prompt).assertEqual('/' + question.phoneme + '/');
        }
      }
    });

    it('quiz_questions_are_empty_for_an_unknown_type', 0, () => {
      const state = baseState();
      expect(demoQuizQuestions(state, '', 5).length).assertEqual(0);
      expect(demoQuizQuestions(state, 'nonsense', 5).length).assertEqual(0);
    });

    it('quiz_questions_are_empty_without_a_dictionary', 0, () => {
      const state = createEmptyState();
      expect(demoQuizQuestions(state, 'meaning', 5).length).assertEqual(0);
    });

    it('study_cards_for_words_carry_content', 0, () => {
      const state = baseState();
      const cards: SessionCard[] = demoStudyCards(state, ItemKind.WORD);
      expect(cards.length > 0).assertTrue();
      for (const card of cards) {
        expect(card.kind).assertEqual(ItemKind.WORD);
        expect(card.word.length > 0).assertTrue();
        expect(card.ipa.length > 0).assertTrue();
        expect(card.meaning.length > 0).assertTrue();
      }
    });

    it('study_cards_for_phonemes_use_the_sound_kind', 0, () => {
      const state = baseState();
      const cards: SessionCard[] = demoStudyCards(state, ItemKind.PHONEME);
      expect(cards.length > 0).assertTrue();
      for (const card of cards) {
        expect(card.kind).assertEqual(ItemKind.PHONEME);
        expect(PHONEMES.some((info: PhonemeInfo) => info.symbol === card.key)).assertTrue();
      }
    });

    it('phoneme_symbols_are_unique', 0, () => {
      const symbols = demoPhonemeSymbols(5);
      const seen = new Set<string>();
      for (const symbol of symbols) {
        expect(seen.has(symbol)).assertFalse();
        seen.add(symbol);
      }
      expect(symbols.length).assertEqual(5);
    });

    it('session_starts_on_the_demo_mode', 0, () => {
      const session: Session = demoSession('u1', []);
      expect(session.mode).assertEqual('demo');
      expect(session.index).assertEqual(0);
      expect(session.revealed).assertFalse();
      expect(session.results.length).assertEqual(0);
    });

    it('quiz_is_flagged_as_no_round_and_not_resumable', 0, () => {
      const state = baseState();
      const quiz = demoQuiz('u1', demoQuizQuestions(state, 'meaning', 3));
      expect(quiz.items.length > 0).assertTrue();
      expect(quiz.roundDone).assertTrue();
      expect(quiz.noRound).assertTrue();
      expect(quiz.resumable).assertFalse();
      expect(quiz.index).assertEqual(0);
      expect(quiz.answered).assertFalse();
      for (const item of quiz.items) {
        expect(item.attempts).assertEqual(0);
        expect(item.firstTry).assertEqual(-1);
        expect(item.resolved).assertFalse();
      }
    });

    it('card_words_respect_the_dictionary_only', 0, () => {
      const state = baseState();
      const words = demoCardWords(state);
      expect(words.length > 0).assertTrue();
      for (const word of words) {
        expect(state.dictionary.some((item: DictEntry) => item.word === word)).assertTrue();
      }
    });
  });
}
