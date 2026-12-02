export interface PhonemeInfo {
  symbol: string;
  // 美式符号；与英式相同时留空。音标卡统一按「英·美」显示
  symbolUs?: string;
  group: string;
  // 具体发音类型：短元音、爆破音、摩擦音等
  type: string;
  typeCn: string;
  // 常见字母拼写形式
  spellings: string[];
  description: string;
  fallback: string[];
}

export const PHONEME_GROUPS: string[] = ['Short Vowels', 'Long Vowels', 'Diphthongs', 'Consonants'];

export const PHONEMES: PhonemeInfo[] = [
  { symbol: 'ɪ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['i', 'y', 'ui', 'e'], description: 'short i, as in fish', fallback: ['fish', 'milk', 'big'] },
  { symbol: 'e', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['e', 'ea', 'a', 'ai'], description: 'short e, as in pen', fallback: ['pen', 'red', 'desk'] },
  { symbol: 'æ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['a'], description: 'short a, as in cat', fallback: ['cat', 'bag', 'hand'] },
  { symbol: 'ʌ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['u', 'o', 'ou', 'oo'], description: 'short u, as in sun', fallback: ['sun', 'bus', 'run'] },
  { symbol: 'ɒ', symbolUs: 'ɑː', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['o', 'a', 'ou'], description: 'short o, as in dog', fallback: ['dog', 'hot', 'orange'] },
  { symbol: 'ʊ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['oo', 'u', 'ou', 'o'], description: 'short oo, as in book', fallback: ['book', 'foot', 'good'] },
  { symbol: 'ə', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['a', 'e', 'o', 'u', 'i'], description: 'schwa, as in teacher', fallback: ['teacher', 'water', 'banana'] },

  { symbol: 'iː', symbolUs: 'i', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['ee', 'ea', 'e', 'ie', 'y'], description: 'long ee, as in green', fallback: ['green', 'three', 'teacher'] },
  { symbol: 'ɑː', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['ar', 'a', 'al', 'ear'], description: 'long a, as in car', fallback: ['car', 'arm', 'father'] },
  { symbol: 'ɔː', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['or', 'aw', 'ough', 'oor', 'al', 'ore'], description: 'long aw, as in horse', fallback: ['horse', 'door', 'tall'] },
  { symbol: 'uː', symbolUs: 'u', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['oo', 'u', 'ue', 'ui', 'ew', 'ou'], description: 'long oo, as in moon', fallback: ['moon', 'school', 'room'] },
  { symbol: 'ɜː', symbolUs: 'ɝ', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['ir', 'er', 'ur', 'or', 'ear'], description: 'long er, as in bird', fallback: ['bird', 'girl', 'nurse'] },

  { symbol: 'eɪ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['a', 'ai', 'ay', 'ea', 'ey'], description: 'as in cake', fallback: ['cake', 'train', 'play'] },
  { symbol: 'aɪ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['i', 'igh', 'y', 'ie', 'i-e'], description: 'as in bike', fallback: ['five', 'bike', 'tiger'] },
  { symbol: 'ɔɪ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['oi', 'oy'], description: 'as in boy', fallback: ['boy', 'toy', 'coin'] },
  { symbol: 'əʊ', symbolUs: 'oʊ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['o', 'oa', 'ow', 'oe', 'ou'], description: 'as in nose', fallback: ['nose', 'home', 'snow'] },
  { symbol: 'aʊ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['ou', 'ow'], description: 'as in house', fallback: ['house', 'mouth', 'flower'] },
  { symbol: 'ɪə', symbolUs: 'ɪr', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['ear', 'eer', 'ere', 'ier'], description: 'as in ear', fallback: ['ear', 'near', 'idea'] },
  { symbol: 'eə', symbolUs: 'er', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['air', 'are', 'ear', 'ere'], description: 'as in chair', fallback: ['chair', 'pear', 'bear'] },
  { symbol: 'ʊə', symbolUs: 'ʊr', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['ure', 'our', 'oor'], description: 'as in tour', fallback: ['tour', 'sure', 'poor'] },

  { symbol: 'p', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['p', 'pp'], description: 'as in pen', fallback: ['pen', 'apple', 'panda'] },
  { symbol: 'b', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['b', 'bb'], description: 'as in book', fallback: ['book', 'bag', 'big'] },
  { symbol: 't', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['t', 'tt', 'ed'], description: 'as in tiger', fallback: ['tiger', 'cat', 'ten'] },
  { symbol: 'd', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['d', 'dd', 'ed'], description: 'as in dog', fallback: ['dog', 'desk', 'door'] },
  { symbol: 'k', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['k', 'c', 'ck', 'ch', 'q'], description: 'as in cat', fallback: ['cat', 'cake', 'school'] },
  { symbol: 'ɡ', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['g', 'gg', 'gu'], description: 'as in good', fallback: ['good', 'green', 'dog'] },
  { symbol: 'f', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['f', 'ff', 'ph', 'gh'], description: 'as in fish', fallback: ['fish', 'five', 'foot'] },
  { symbol: 'v', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['v', 've'], description: 'as in five', fallback: ['five', 'river', 'love'] },
  { symbol: 'θ', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['th'], description: 'as in three', fallback: ['three', 'mouth', 'thank you'] },
  { symbol: 'ð', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['th', 'the'], description: 'as in father', fallback: ['father', 'mother', 'brother'] },
  { symbol: 's', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['s', 'ss', 'c', 'sc'], description: 'as in sun', fallback: ['sun', 'school', 'bus'] },
  { symbol: 'z', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['z', 's', 'zz', 'se'], description: 'as in zoo', fallback: ['nose', 'zoo', 'zero'] },
  { symbol: 'ʃ', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['sh', 'ti', 'ci', 's', 'ch'], description: 'as in ship', fallback: ['fish', 'ship', 'she'] },
  { symbol: 'ʒ', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['s', 'si', 'ge'], description: 'as in measure', fallback: ['measure', 'television', 'usually'] },
  { symbol: 'h', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['h', 'wh'], description: 'as in hand', fallback: ['hand', 'happy', 'horse'] },
  { symbol: 'tʃ', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['ch', 'tch', 't'], description: 'as in chair', fallback: ['chair', 'teacher', 'lunch'] },
  { symbol: 'dʒ', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['j', 'g', 'dge'], description: 'as in juice', fallback: ['juice', 'jump', 'orange'] },
  { symbol: 'tr', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['tr'], description: 'as in tree', fallback: ['tree', 'train', 'try'] },
  { symbol: 'dr', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['dr'], description: 'as in draw', fallback: ['draw', 'drink', 'dress'] },
  { symbol: 'ts', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['ts', 'tes'], description: 'as in cats', fallback: ['cats', 'hats', 'sits'] },
  { symbol: 'dz', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['ds'], description: 'as in beds', fallback: ['beds', 'hands', 'birds'] },
  { symbol: 'm', group: 'Consonants', type: 'Nasal', typeCn: '鼻音', spellings: ['m', 'mm', 'mb'], description: 'as in monkey', fallback: ['monkey', 'milk', 'mouth'] },
  { symbol: 'n', group: 'Consonants', type: 'Nasal', typeCn: '鼻音', spellings: ['n', 'nn', 'kn'], description: 'as in nose', fallback: ['nose', 'night', 'sun'] },
  { symbol: 'ŋ', group: 'Consonants', type: 'Nasal', typeCn: '鼻音', spellings: ['ng', 'n', 'nk'], description: 'as in sing', fallback: ['sing', 'morning', 'evening'] },
  { symbol: 'l', group: 'Consonants', type: 'Lateral', typeCn: '舌侧音', spellings: ['l', 'll', 'le'], description: 'as in lion', fallback: ['lion', 'milk', 'school'] },
  { symbol: 'r', group: 'Consonants', type: 'Approximant', typeCn: '近音', spellings: ['r', 'rr', 'wr'], description: 'as in red', fallback: ['red', 'run', 'rain'] },
  { symbol: 'j', group: 'Consonants', type: 'Semi-vowel', typeCn: '半元音', spellings: ['y', 'i', 'u'], description: 'as in yellow', fallback: ['yellow', 'yes', 'you'] },
  { symbol: 'w', group: 'Consonants', type: 'Semi-vowel', typeCn: '半元音', spellings: ['w', 'wh', 'u'], description: 'as in water', fallback: ['water', 'wind', 'window'] }
];

const SORTED_SYMBOLS: string[] = PHONEMES.map((p: PhonemeInfo) => p.symbol).sort((a: string, b: string) => b.length - a.length);

export function displayPhoneme(symbol: string): string {
  const us = symbolUsOf(symbol);
  if (us !== symbol) {
    return `/${symbol}·${us}/`;
  }
  return `/${symbol}/`;
}

// 对应的美式符号；没有差异时返回英式本身
export function symbolUsOf(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  if (info && info.symbolUs !== undefined && info.symbolUs.length > 0) {
    return info.symbolUs;
  }
  return symbol;
}

// 双音标文本比单音标长很多，大字展示时按长度缩一档，避免溢出
// 只用于英·美不同的那几个符号
export function phonemeFontSize(symbol: string, base: number): number {
  return symbolUsOf(symbol) !== symbol ? Math.floor(base * 0.62) : base;
}

// TTS 无法朗读音标字符，用该音标的代表例词来代替发音
export function phonemeSampleWord(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  if (!info || info.fallback.length === 0) {
    return '';
  }
  return info.fallback[0];
}

interface PhonemeAudioItem {
  symbol: string;
  file: string;
}

// 48 个音标录音来自 symboldb.org，存放在 rawfile/audio 下
const PHONEME_AUDIO: PhonemeAudioItem[] = [
  { symbol: 'iː', file: 'vowel-i-long' }, { symbol: 'ɪ', file: 'vowel-i-short' },
  { symbol: 'e', file: 'vowel-e-short' }, { symbol: 'æ', file: 'vowel-ae-short' },
  { symbol: 'ɑː', file: 'vowel-a-long' }, { symbol: 'ɒ', file: 'vowel-o-short' },
  { symbol: 'ɔː', file: 'vowel-aw-long' }, { symbol: 'ʊ', file: 'vowel-u-short' },
  { symbol: 'uː', file: 'vowel-u-long' }, { symbol: 'ʌ', file: 'vowel-uh-short' },
  { symbol: 'ɜː', file: 'vowel-er-long' }, { symbol: 'ə', file: 'vowel-schwa-short' },
  { symbol: 'eɪ', file: 'diphthong-ei' }, { symbol: 'aɪ', file: 'diphthong-ai' },
  { symbol: 'ɔɪ', file: 'diphthong-oi' }, { symbol: 'əʊ', file: 'diphthong-ou' },
  { symbol: 'aʊ', file: 'diphthong-au' }, { symbol: 'ɪə', file: 'diphthong-ear' },
  { symbol: 'eə', file: 'diphthong-air' }, { symbol: 'ʊə', file: 'diphthong-ure' },
  { symbol: 'p', file: 'consonant-p' }, { symbol: 'b', file: 'consonant-b' },
  { symbol: 't', file: 'consonant-t' }, { symbol: 'd', file: 'consonant-d' },
  { symbol: 'k', file: 'consonant-k' }, { symbol: 'ɡ', file: 'consonant-g' },
  { symbol: 'f', file: 'consonant-f' }, { symbol: 'v', file: 'consonant-v' },
  { symbol: 'θ', file: 'consonant-th-soft' }, { symbol: 'ð', file: 'consonant-th-voice' },
  { symbol: 's', file: 'consonant-s' }, { symbol: 'z', file: 'consonant-z' },
  { symbol: 'ʃ', file: 'consonant-sh' }, { symbol: 'ʒ', file: 'consonant-zh' },
  { symbol: 'h', file: 'consonant-h' }, { symbol: 'tʃ', file: 'consonant-ch' },
  { symbol: 'dʒ', file: 'consonant-j' }, { symbol: 'tr', file: 'consonant-tr' },
  { symbol: 'dr', file: 'consonant-dr' }, { symbol: 'ts', file: 'consonant-ts' },
  { symbol: 'dz', file: 'consonant-dz' }, { symbol: 'm', file: 'consonant-m' },
  { symbol: 'n', file: 'consonant-n' }, { symbol: 'ŋ', file: 'consonant-ng' },
  { symbol: 'l', file: 'consonant-l' }, { symbol: 'r', file: 'consonant-r' },
  { symbol: 'j', file: 'consonant-y' }, { symbol: 'w', file: 'consonant-w' }
];

export function phonemeAudioFile(symbol: string): string {
  const item = PHONEME_AUDIO.find((p: PhonemeAudioItem) => p.symbol === symbol);
  return item ? `audio/${item.file}.mp3` : '';
}

// 没有录音的音标不可播放，界面上的 Listen 应保持灰色
export function canPlayPhoneme(symbol: string): boolean {
  return phonemeAudioFile(symbol).length > 0;
}

let darkTheme = false;

export function setPhonemeTheme(dark: boolean): void {
  darkTheme = dark;
}

export function phonemeGroupBg(group: string): string {
  if (darkTheme) {
    if (group === 'Short Vowels') {
      return '#3A2418';
    }
    if (group === 'Long Vowels') {
      return '#1C2A4A';
    }
    if (group === 'Diphthongs') {
      return '#382F14';
    }
    return '#16302A';
  }
  if (group === 'Short Vowels') {
    return '#FFF0E8';
  }
  if (group === 'Long Vowels') {
    return '#E9F1FF';
  }
  if (group === 'Diphthongs') {
    return '#FFF6DE';
  }
  return '#E7F7EF';
}

export function phonemeGroupColor(group: string): string {
  if (darkTheme) {
    if (group === 'Short Vowels') {
      return '#F2A97A';
    }
    if (group === 'Long Vowels') {
      return '#9DBBFF';
    }
    if (group === 'Diphthongs') {
      return '#E5C97A';
    }
    return '#7FE0B4';
  }
  if (group === 'Short Vowels') {
    return '#C4501E';
  }
  if (group === 'Long Vowels') {
    return '#2F5FD0';
  }
  if (group === 'Diphthongs') {
    return '#A97400';
  }
  return '#1B8A5E';
}

export function phonemeColorFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeGroupColor(info.group) : '#17203A';
}

export function phonemeBgFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeGroupBg(info.group) : '#EEF1F8';
}

// 按具体发音类型着色（短元音、爆破音、摩擦音等）
export function phonemeTypeBg(type: string): string {
  if (darkTheme) {
    if (type === 'Short vowel') {
      return '#3A2418';
    }
    if (type === 'Long vowel') {
      return '#1C2A4A';
    }
    if (type === 'Diphthong') {
      return '#382F14';
    }
    if (type === 'Plosive') {
      return '#3A1A16';
    }
    if (type === 'Fricative') {
      return '#122F33';
    }
    if (type === 'Affricate') {
      return '#2B1A3A';
    }
    if (type === 'Nasal') {
      return '#16302A';
    }
    if (type === 'Lateral') {
      return '#1A2340';
    }
    if (type === 'Approximant') {
      return '#332414';
    }
    return '#38182A';
  }
  if (type === 'Short vowel') {
    return '#FFF0E8';
  }
  if (type === 'Long vowel') {
    return '#E9F1FF';
  }
  if (type === 'Diphthong') {
    return '#FFF6DE';
  }
  if (type === 'Plosive') {
    return '#FFECEA';
  }
  if (type === 'Fricative') {
    return '#E4F6F8';
  }
  if (type === 'Affricate') {
    return '#F3EAFB';
  }
  if (type === 'Nasal') {
    return '#E7F7EF';
  }
  if (type === 'Lateral') {
    return '#E9EEFB';
  }
  if (type === 'Approximant') {
    return '#F7EEDF';
  }
  return '#FCE9F1';
}

export function phonemeTypeColor(type: string): string {
  if (darkTheme) {
    if (type === 'Short vowel') {
      return '#F2A97A';
    }
    if (type === 'Long vowel') {
      return '#9DBBFF';
    }
    if (type === 'Diphthong') {
      return '#E5C97A';
    }
    if (type === 'Plosive') {
      return '#FF9B8A';
    }
    if (type === 'Fricative') {
      return '#6FD8E6';
    }
    if (type === 'Affricate') {
      return '#C9A6F0';
    }
    if (type === 'Nasal') {
      return '#7FE0B4';
    }
    if (type === 'Lateral') {
      return '#A8BCE8';
    }
    if (type === 'Approximant') {
      return '#D8B07A';
    }
    return '#F2A0C4';
  }
  if (type === 'Short vowel') {
    return '#C4501E';
  }
  if (type === 'Long vowel') {
    return '#2F5FD0';
  }
  if (type === 'Diphthong') {
    return '#A97400';
  }
  if (type === 'Plosive') {
    return '#C0392B';
  }
  if (type === 'Fricative') {
    return '#0F7B8A';
  }
  if (type === 'Affricate') {
    return '#7A3FB0';
  }
  if (type === 'Nasal') {
    return '#1B8A5E';
  }
  if (type === 'Lateral') {
    return '#3B5BA5';
  }
  if (type === 'Approximant') {
    return '#8A5A1B';
  }
  return '#B03A6B';
}

export function phonemeTypeColorFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeTypeColor(info.type) : '#17203A';
}

export function phonemeTypeBgFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeTypeBg(info.type) : '#EEF1F8';
}

// 词典用括号表示可省略的音，也会夹带 (for v.)、(be) 这类说明；
// 纯音标的括注只去掉括号，说明性括注整段删除
function unwrapOptionalSounds(ipa: string): string {
  let result = '';
  let i = 0;
  while (i < ipa.length) {
    const ch = ipa.charAt(i);
    if (ch !== '(') {
      result += ch;
      i += 1;
      continue;
    }
    const end = ipa.indexOf(')', i + 1);
    if (end < 0) {
      result += ipa.substring(i);
      break;
    }
    const text = ipa.substring(i + 1, end).trim();
    // (r) 是英式非卷舌的可选连读 r，沿用原有约定直接去掉
    if (text.length > 0 && text !== 'r' && isPhonemeSequence(text)) {
      result += text;
    }
    i = end + 1;
  }
  return result;
}

function isPhonemeSequence(text: string): boolean {
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SORTED_SYMBOLS) {
      const chunk = text.substring(i, i + symbol.length);
      if (chunk.length === symbol.length && fluentChunk(chunk) === symbol) {
        matched = symbol;
        break;
      }
    }
    if (matched.length === 0) {
      return false;
    }
    i += matched.length;
  }
  return true;
}

// 词典里混用了美式和简写音标，统一成应用的 48 音标写法，避免双字符音标被拆开
function normalizeNotation(ipa: string): string {
  return unwrapOptionalSounds(ipa)
    // 双元音的简写 / 美式写法
    .replace(/oʊ/g, 'əʊ')
    .replace(/əu/g, 'əʊ')
    .replace(/ei/g, 'eɪ')
    .replace(/ai/g, 'aɪ')
    // widespread 等个别词把 /aɪ/ 写成 ʌɪ，不归一会拆成 ʌ + ɪ
    .replace(/ʌɪ/g, 'aɪ')
    .replace(/au/g, 'aʊ')
    .replace(/oi/g, 'ɔɪ')
    .replace(/ɔi/g, 'ɔɪ')
    // 词典里的 boy /bɒɪ/ 系列写法，不归一会拆成 ɒ + ɪ，导致 /ɔɪ/ 漏词、loyal 误算进 /ɪə/
    .replace(/ɒɪ/g, 'ɔɪ')
    .replace(/iə/g, 'ɪə')
    .replace(/uə/g, 'ʊə')
    // 词典里大量 -ing / -ed / -ly 与词尾 happy 元音把 /ɪ/ 写成裸 i；
    // 不归一会在分词时被当成未知字符丢掉，导致该词匹配不到任何音标。
    // 守卫要同时排除 : 与 ː：normalizeNotation 跑在冒号转长音符之前。
    .replace(/i(?![:ː])/g, 'ɪ')
    // 其他元音 / 卷舌写法
    .replace(/əː/g, 'ɜː')
    .replace(/aː/g, 'ɑː')
    .replace(/ɛː/g, 'eə')
    .replace(/ɔr/g, 'ɔːr')
    .replace(/ɑr/g, 'ɑːr')
    .replace(/ou/g, 'aʊ')
    // 美式词典写法的裸 u 就是 /uː/（computer /kəmˈpjutə/、absolutely /ˈæbsəlutli/）；
    // 必须在 ou→aʊ 之后，否则音标 audio /ˈɔːdiou/ 会被拆成 aʊ + uː
    .replace(/u(?![:ː])/g, 'uː')
    .replace(/o(?![uʊː])/g, 'əʊ')
    .replace(/ɛ/g, 'e')
    .replace(/ɚ/g, 'ə')
    .replace(/ɝ/g, 'ɜː')
    .replace(/ɜ(?!ː)/g, 'ɜː')
    .replace(/y/g, 'j')
    // 双字符辅音的连写形式
    .replace(/ʧ/g, 'tʃ')
    .replace(/ʤ/g, 'dʒ')
    .replace(/ʦ/g, 'ts')
    .replace(/ʣ/g, 'dz')
    .replace(/ʳ/g, '')
    .replace(/[\u0300-\u036F]/g, '')
    .replace(/[\u200B-\u200D\uFEFF]/g, '');
}

// 词典里还有少量未纳入自动归一化的写法：裸 ɔ（不带 ː、不是 ɔɪ），
// 如 Boston /ˈbɔstən/、Hong Kong /hɔŋ/、washed /wɔʃt/、Florida /ˈflɔridə/。
// 它既可能是英式短音 /ɒ/，也可能是英式长音 /ɔː/，自动映射容易改错，因此保持原样；
// 词典页的「音标待规范」过滤会列出这些词条，供人工修订。
// ɔr 混了美式卷舌 r（英式应为 ɔː），美式符号 oʊ / ɝ / ɚ 混进英式，同样无法自动判定，一并列出。
export function ipaNeedsNotationReview(ipa: string): boolean {
  if (ipa.trim().length === 0) {
    return false;
  }
  if (/ɔ(?!ː|ɪ)/.test(ipa)) {
    return true;
  }
  return /oʊ|ɝ|ɚ/.test(ipa);
}

// 美式音标写法备注；与英式写法相同的音标返回空串
export function phonemeUsNote(symbol: string): string {
  if (symbol === 'e') {
    return 'US: /ɛ/';
  }
  if (symbol === 'ɒ') {
    return 'US: /ɑː/';
  }
  if (symbol === 'ɔː') {
    return 'US: /ɔː/ (often /ɑː/)';
  }
  if (symbol === 'ɜː') {
    return 'US: /ɝ/ (or /ɜr/)';
  }
  if (symbol === 'ə') {
    return 'US: /ə/; stressed /ɚ/';
  }
  if (symbol === 'əʊ') {
    return 'US: /oʊ/';
  }
  if (symbol === 'ɪə') {
    return 'US: /ɪr/';
  }
  if (symbol === 'eə') {
    return 'US: /er/';
  }
  if (symbol === 'ʊə') {
    return 'US: /ʊr/';
  }
  return '';
}

function normalizeIpa(ipa: string): string {
  // 保留 ˈ ˌ 和空格：它们是音节 / 词与词之间的边界，不能让双字符音标跨过去匹配。
  // 例如 outside /ˌaʊtˈsaɪd/ 去掉重音后会变成 aʊtsaɪd，t + s 会被误判成 /ts/。
  return normalizeNotation(ipa)
    .replace(/\//g, '')
    .replace(/:/g, 'ː')
    .replace(/g/g, 'ɡ');
}

export function ipaPhonemes(ipa: string): string[] {
  const text = normalizeIpa(ipa);
  const result: string[] = [];
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SORTED_SYMBOLS) {
      if (text.startsWith(symbol, i)) {
        matched = symbol;
        break;
      }
    }
    if (matched.length === 0) {
      i += 1;
    } else {
      result.push(matched);
      i += matched.length;
    }
  }
  return result;
}

export function containsPhoneme(ipa: string, symbol: string): boolean {
  return ipaPhonemes(ipa).includes(symbol);
}

export interface IpaSegment {
  text: string;
  symbol: string;
}

function fluentChunk(chunk: string): string {
  return chunk.replace(/g/g, 'ɡ').replace(/:/g, 'ː');
}

export function ipaSegments(ipa: string): IpaSegment[] {
  // 先统一音标写法，保证界面显示的也是应用使用的音标符号
  const text = normalizeNotation(ipa);
  const segments: IpaSegment[] = [];
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SORTED_SYMBOLS) {
      const chunk = text.substring(i, i + symbol.length);
      if (chunk.length === symbol.length && fluentChunk(chunk) === symbol) {
        matched = symbol;
        break;
      }
    }
    if (matched.length > 0) {
      segments.push({ text: text.substring(i, i + matched.length), symbol: matched });
      i += matched.length;
    } else {
      const ch = text.charAt(i);
      const last = segments.length > 0 ? segments[segments.length - 1] : undefined;
      if (last && last.symbol.length === 0) {
        last.text += ch;
      } else {
        segments.push({ text: ch, symbol: '' });
      }
      i += 1;
    }
  }
  return segments;
}
