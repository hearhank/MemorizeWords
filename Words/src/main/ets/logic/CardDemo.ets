import {
  AppState,
  DictEntry,
  ItemKind,
  QuizItem,
  QuizQuestion,
  QuizSession,
  Session,
  SessionCard,
  cardShowsChinese,
  ipaFor,
  meaningFor,
  normWord
} from '../model/Models';
import { PHONEMES, PhonemeInfo } from '../data/PhonemeData';
import { buildPhonemeQuestionOfType, buildWordQuestionOfType, phonemeCard } from './Scheduler';
import { PHONEME_SHADOW_TYPE } from './Score';

export const DEMO_STUDY_WORD: string = 'study-word';
export const DEMO_STUDY_PHONEME: string = 'study-phoneme';
export const DEMO_QUIZ_AUDIO: string = 'quiz-audio';
export const DEMO_QUIZ_FORM: string = 'quiz-form';
export const DEMO_QUIZ_MEANING: string = 'quiz-meaning';
export const DEMO_QUIZ_SPELLING: string = 'quiz-spelling';
export const DEMO_QUIZ_SOUND: string = 'quiz-sound';
export const DEMO_QUIZ_LISTEN_WORD: string = 'quiz-listen-word';
export const DEMO_QUIZ_LISTEN_SPELL: string = 'quiz-listen-spell';
export const DEMO_QUIZ_SHADOW: string = 'quiz-shadow';
export const DEMO_QUIZ_SOUND_SHADOW: string = 'quiz-sound-shadow';
export const DEMO_SOUND_CARD: string = 'sound-card';
export const DEMO_WORD_CARD: string = 'word-card';
// 音标卡：CardView 的音标形态，浏览用，带常见拼写与示例单词
export const DEMO_SOUND_VIEW_CARD: string = 'sound-view-card';

export interface DemoCardInfo {
  id: string;
  // 音形义两字别名：源 → 目标；学习卡与浏览卡为空
  aliasEn: string;
  aliasZh: string;
  labelEn: string;
  labelZh: string;
  noteEn: string;
  noteZh: string;
}

export const DEMO_CARDS: DemoCardInfo[] = [
  {
    id: DEMO_STUDY_WORD,
    aliasEn: '',
    aliasZh: '',
    labelEn: 'Word study card',
    labelZh: '单词学习卡',
    noteEn: 'Flip to reveal the meaning, tap to hear it',
    noteZh: '翻卡看释义，点喇叭听发音'
  },
  {
    id: DEMO_STUDY_PHONEME,
    aliasEn: '',
    aliasZh: '',
    labelEn: 'Phoneme study card',
    labelZh: '音标学习卡',
    noteEn: 'Symbol, recording and example words',
    noteZh: '符号、真人录音与例词'
  },
  {
    id: DEMO_QUIZ_AUDIO,
    aliasEn: 'Sound→Meaning',
    aliasZh: '音义',
    labelEn: 'Listen and choose the meaning',
    labelZh: '听音选义',
    noteEn: 'Hear the word, choose the English meaning',
    noteZh: '听单词，选出对应的英文释义'
  },
  {
    id: DEMO_QUIZ_FORM,
    aliasEn: 'Form→Meaning',
    aliasZh: '形义',
    labelEn: 'See the form and choose the meaning',
    labelZh: '看形选义',
    noteEn: 'Read the word and its IPA, choose the English meaning',
    noteZh: '看单词拼写与音标，选出对应的英文释义'
  },
  {
    id: DEMO_QUIZ_MEANING,
    aliasEn: 'Meaning→Form',
    aliasZh: '义形',
    labelEn: 'Choose the word for a meaning',
    labelZh: '看义选词',
    noteEn: 'Read the meaning, choose the spelling',
    noteZh: '看释义，选出对应的单词'
  },
  {
    id: DEMO_QUIZ_SPELLING,
    aliasEn: 'Meaning→Form',
    aliasZh: '义形',
    labelEn: 'Spell from the meaning',
    labelZh: '看义拼词',
    noteEn: 'Fill in the missing letters',
    noteZh: '看释义补全缺失的字母'
  },
  {
    id: DEMO_QUIZ_SOUND,
    aliasEn: 'Sound→Form',
    aliasZh: '音形',
    labelEn: 'Choose the word with a sound',
    labelZh: '音标辨词',
    noteEn: 'Read the phoneme, choose a word containing it',
    noteZh: '看音标，选出含该音标的单词'
  },
  {
    id: DEMO_QUIZ_LISTEN_WORD,
    aliasEn: 'Sound→Form',
    aliasZh: '音形',
    labelEn: 'Listen and choose the word',
    labelZh: '听音选词',
    noteEn: 'Hear the word, choose the spelling',
    noteZh: '听单词，选出对应的拼写'
  },
  {
    id: DEMO_QUIZ_LISTEN_SPELL,
    aliasEn: 'Sound→Form',
    aliasZh: '音形',
    labelEn: 'Spell from the sound',
    labelZh: '听音拼词',
    noteEn: 'One block per phoneme, no keyboard needed',
    noteZh: '一个音标一个字母块，无需键盘'
  },
  {
    id: DEMO_QUIZ_SHADOW,
    aliasEn: 'Sound→Sound',
    aliasZh: '音音',
    labelEn: 'Word shadowing',
    labelZh: '单词跟读',
    noteEn: 'Hear the word, record yourself and rate the take',
    noteZh: '听原词，录音回放，自评优/良/中/差'
  },
  {
    id: DEMO_QUIZ_SOUND_SHADOW,
    aliasEn: 'Sound→Sound',
    aliasZh: '音音',
    labelEn: 'Sound shadowing',
    labelZh: '音标跟读',
    noteEn: 'Hear the sound, or its example word when there is no recording',
    noteZh: '听音标；没有录音时听例词，录音回放并自评'
  },
  {
    id: DEMO_WORD_CARD,
    aliasEn: '',
    aliasZh: '',
    labelEn: 'Word info card',
    labelZh: '单词信息卡',
    noteEn: 'Browse card with paging and audio',
    noteZh: '可翻页、可发音的浏览卡'
  },
  {
    id: DEMO_SOUND_VIEW_CARD,
    aliasEn: '',
    aliasZh: '',
    labelEn: 'Phoneme example card',
    labelZh: '音标例词卡',
    noteEn: 'US spelling note, common spellings and example words',
    noteZh: '美式写法、常见拼写与例词'
  },
  {
    id: DEMO_SOUND_CARD,
    aliasEn: '',
    aliasZh: '',
    labelEn: 'Phoneme pre-practice',
    labelZh: '音标预练习卡',
    noteEn: 'Hear the phoneme and pick a word that has it; not counted in rounds',
    noteZh: '听音标，选出带此音标的词或句；不计入正式轮次'
  }
];

const DEMO_STUDY_COUNT = 5;
const DEMO_QUIZ_COUNT = 5;
const DEMO_CARD_COUNT = 3;
const DEMO_PICK_TRIES = 600;

export function demoQuizType(id: string): string {
  if (id.indexOf('quiz-') === 0) {
    return id.substring(5);
  }
  return '';
}

function usableEntry(entry: DictEntry, needIpa: boolean, needMeaning: boolean): boolean {
  if (needIpa && entry.ipa.trim().length === 0) {
    return false;
  }
  if (needMeaning && entry.meaning.trim().length === 0) {
    return false;
  }
  return true;
}

// 从系统词库随机抽词；按题型自己挑池子，缺音标或缺释义的词不会被抽到
export function demoPickEntries(state: AppState, count: number, needIpa: boolean,
  needMeaning: boolean): DictEntry[] {
  const result: DictEntry[] = [];
  const pool = state.dictionary;
  if (pool.length === 0 || count <= 0) {
    return result;
  }
  const seen = new Set<string>();
  for (let tries = 0; tries < DEMO_PICK_TRIES && result.length < count; tries++) {
    const entry = pool[Math.floor(Math.random() * pool.length)];
    const key = normWord(entry.word);
    if (seen.has(key)) {
      continue;
    }
    if (!usableEntry(entry, needIpa, needMeaning)) {
      continue;
    }
    seen.add(key);
    result.push(entry);
  }
  return result;
}

// 抽词后要先试生成：题型被降级的词（缺音标、释义不足）会退化成别的题型，
// 那样卡片标题和实际内容就不一致了，直接换下一个词
export function demoQuizQuestions(state: AppState, type: string, count: number): QuizQuestion[] {
  const result: QuizQuestion[] = [];
  const pool = state.dictionary;
  if (pool.length === 0 || type.length === 0 || count <= 0) {
    return result;
  }
  if (type === PHONEME_SHADOW_TYPE) {
    const seenSymbols = new Set<string>();
    for (let tries = 0; tries < DEMO_PICK_TRIES && result.length < count; tries++) {
      const symbol = PHONEMES[Math.floor(Math.random() * PHONEMES.length)].symbol;
      if (seenSymbols.has(symbol)) {
        continue;
      }
      seenSymbols.add(symbol);
      const question = buildPhonemeQuestionOfType(state, 'demo', symbol, PHONEME_SHADOW_TYPE);
      if (question !== null) {
        result.push(question);
      }
    }
    return result;
  }
  const seen: Set<string> = new Set<string>();
  for (let tries = 0; tries < DEMO_PICK_TRIES && result.length < count; tries++) {
    const entry = pool[Math.floor(Math.random() * pool.length)];
    const key = normWord(entry.word);
    if (seen.has(key)) {
      continue;
    }
    seen.add(key);
    const question = buildWordQuestionOfType(state, entry, type);
    if (question === null || question.type !== type) {
      continue;
    }
    result.push(question);
  }
  return result;
}

export function demoPhonemeSymbols(count: number): string[] {
  const result: string[] = [];
  const seen = new Set<string>();
  for (let tries = 0; tries < 200 && result.length < count; tries++) {
    const info: PhonemeInfo = PHONEMES[Math.floor(Math.random() * PHONEMES.length)];
    if (seen.has(info.symbol)) {
      continue;
    }
    seen.add(info.symbol);
    result.push(info.symbol);
  }
  return result;
}

export function demoStudyCards(state: AppState, kind: string): SessionCard[] {
  const cards: SessionCard[] = [];
  if (kind === ItemKind.PHONEME) {
    for (const symbol of demoPhonemeSymbols(DEMO_STUDY_COUNT)) {
      cards.push(phonemeCard(symbol));
    }
    return cards;
  }
  const showCn = cardShowsChinese(state.settings.showMeaningCn, state.settings.uiLanguage);
  for (const entry of demoPickEntries(state, DEMO_STUDY_COUNT, true, true)) {
    cards.push({
      kind: ItemKind.WORD,
      key: normWord(entry.word),
      word: entry.word,
      ipa: ipaFor(entry, state.settings.ipaAccent),
      pos: entry.pos,
      meaning: meaningFor(entry, showCn)
    });
  }
  return cards;
}

export function demoCardWords(state: AppState): string[] {
  const words: string[] = [];
  for (const entry of demoPickEntries(state, DEMO_CARD_COUNT, true, true)) {
    words.push(entry.word);
  }
  return words;
}

export function demoSession(userId: string, cards: SessionCard[]): Session {
  return {
    userId: userId,
    mode: 'demo',
    cards: cards,
    index: 0,
    revealed: false,
    results: [],
    startedAt: Date.now()
  };
}

export function demoQuiz(userId: string, questions: QuizQuestion[]): QuizSession {
  const items: QuizItem[] = [];
  for (const question of questions) {
    items.push({ question: question, attempts: 0, firstTry: -1, resolved: false });
  }
  return {
    userId: userId,
    items: items,
    index: 0,
    answered: false,
    picked: -1,
    typed: '',
    reviewing: null,
    roundDone: true,
    noRound: true,
    startedAt: Date.now(),
    resumable: false
  };
}
