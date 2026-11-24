import { DictEntry } from '../model/Models';

export interface LetterInfo {
  letter: string;
  ipa: string;
  ipaUs: string;
  example: string;
}

// 26 个字母按 A–Z 排列；音标为字母名称的读音，卡片沿用单词卡样式展示
export const ALPHABET: LetterInfo[] = [
  { letter: 'A', ipa: '/eɪ/', ipaUs: '/eɪ/', example: 'A is for apple.' },
  { letter: 'B', ipa: '/biː/', ipaUs: '/biː/', example: 'B is for ball.' },
  { letter: 'C', ipa: '/siː/', ipaUs: '/siː/', example: 'C is for cat.' },
  { letter: 'D', ipa: '/diː/', ipaUs: '/diː/', example: 'D is for dog.' },
  { letter: 'E', ipa: '/iː/', ipaUs: '/iː/', example: 'E is for egg.' },
  { letter: 'F', ipa: '/ef/', ipaUs: '/ef/', example: 'F is for fish.' },
  { letter: 'G', ipa: '/dʒiː/', ipaUs: '/dʒiː/', example: 'G is for goat.' },
  { letter: 'H', ipa: '/eɪtʃ/', ipaUs: '/eɪtʃ/', example: 'H is for hat.' },
  { letter: 'I', ipa: '/aɪ/', ipaUs: '/aɪ/', example: 'I is for ink.' },
  { letter: 'J', ipa: '/dʒeɪ/', ipaUs: '/dʒeɪ/', example: 'J is for jam.' },
  { letter: 'K', ipa: '/keɪ/', ipaUs: '/keɪ/', example: 'K is for kite.' },
  { letter: 'L', ipa: '/el/', ipaUs: '/el/', example: 'L is for lion.' },
  { letter: 'M', ipa: '/em/', ipaUs: '/em/', example: 'M is for milk.' },
  { letter: 'N', ipa: '/en/', ipaUs: '/en/', example: 'N is for nose.' },
  { letter: 'O', ipa: '/əʊ/', ipaUs: '/oʊ/', example: 'O is for orange.' },
  { letter: 'P', ipa: '/piː/', ipaUs: '/piː/', example: 'P is for pen.' },
  { letter: 'Q', ipa: '/kjuː/', ipaUs: '/kjuː/', example: 'Q is for queen.' },
  { letter: 'R', ipa: '/ɑː/', ipaUs: '/ɑːr/', example: 'R is for red.' },
  { letter: 'S', ipa: '/es/', ipaUs: '/es/', example: 'S is for sun.' },
  { letter: 'T', ipa: '/tiː/', ipaUs: '/tiː/', example: 'T is for tree.' },
  { letter: 'U', ipa: '/juː/', ipaUs: '/juː/', example: 'U is for umbrella.' },
  { letter: 'V', ipa: '/viː/', ipaUs: '/viː/', example: 'V is for van.' },
  { letter: 'W', ipa: '/ˈdʌbljuː/', ipaUs: '/ˈdʌbljuː/', example: 'W is for window.' },
  { letter: 'X', ipa: '/eks/', ipaUs: '/eks/', example: 'X is for xylophone.' },
  { letter: 'Y', ipa: '/waɪ/', ipaUs: '/waɪ/', example: 'Y is for yellow.' },
  { letter: 'Z', ipa: '/zed/', ipaUs: '/ziː/', example: 'Z is for zoo.' }
];

const LETTER_ORDINALS: string[] = ['first', 'second', 'third', 'fourth', 'fifth', 'sixth', 'seventh', 'eighth',
  'ninth', 'tenth', 'eleventh', 'twelfth', 'thirteenth', 'fourteenth', 'fifteenth', 'sixteenth', 'seventeenth',
  'eighteenth', 'nineteenth', 'twentieth', 'twenty-first', 'twenty-second', 'twenty-third', 'twenty-fourth',
  'twenty-fifth', 'twenty-sixth'];

export function findLetter(letter: string): LetterInfo | undefined {
  const key = letter.trim().toUpperCase();
  if (key.length !== 1) {
    return undefined;
  }
  return ALPHABET.find((item: LetterInfo) => item.letter === key);
}

export function isLetterKey(letter: string): boolean {
  return findLetter(letter) !== undefined;
}

// 字母按单词卡展示：用字母名称音标与释义构造一个只用于展示的词条
export function letterEntry(letter: string): DictEntry | undefined {
  const info = findLetter(letter);
  if (info === undefined) {
    return undefined;
  }
  const index = ALPHABET.indexOf(info);
  return {
    word: info.letter,
    ipa: info.ipa,
    ipaUs: info.ipaUs,
    pos: '',
    meaning: `the ${LETTER_ORDINALS[index]} letter of the English alphabet`,
    meaningCn: `英文字母表的第${index + 1}个字母`,
    example: info.example,
    builtin: true
  };
}

export function letterIpa(letter: string, accent: string): string {
  const info = findLetter(letter);
  if (info === undefined) {
    return '';
  }
  return accent === 'us' && info.ipaUs.length > 0 ? info.ipaUs : info.ipa;
}

// 字母名称恰好等于单个音标的字母（如 A 读 /eɪ/），音标详情卡会显示该字母
const LETTER_NAME_SOUNDS: string[][] = [['A', 'eɪ'], ['E', 'iː'], ['I', 'aɪ'], ['O', 'əʊ'], ['R', 'ɑː']];

export function letterNameForPhoneme(symbol: string): string {
  for (const item of LETTER_NAME_SOUNDS) {
    if (item[1] === symbol) {
      return item[0];
    }
  }
  return '';
}
