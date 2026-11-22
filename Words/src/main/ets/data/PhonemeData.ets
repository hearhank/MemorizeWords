export interface PhonemeInfo {
  symbol: string;
  group: string;
  description: string;
  fallback: string[];
}

export const PHONEME_GROUPS: string[] = ['Short Vowels', 'Long Vowels', 'Diphthongs', 'Consonants'];

export const PHONEMES: PhonemeInfo[] = [
  { symbol: 'ɪ', group: 'Short Vowels', description: 'short i, as in fish', fallback: ['fish', 'milk', 'big'] },
  { symbol: 'e', group: 'Short Vowels', description: 'short e, as in pen', fallback: ['pen', 'red', 'desk'] },
  { symbol: 'æ', group: 'Short Vowels', description: 'short a, as in cat', fallback: ['cat', 'bag', 'hand'] },
  { symbol: 'ʌ', group: 'Short Vowels', description: 'short u, as in sun', fallback: ['sun', 'bus', 'run'] },
  { symbol: 'ɒ', group: 'Short Vowels', description: 'short o, as in dog', fallback: ['dog', 'hot', 'orange'] },
  { symbol: 'ʊ', group: 'Short Vowels', description: 'short oo, as in book', fallback: ['book', 'foot', 'good'] },
  { symbol: 'ə', group: 'Short Vowels', description: 'schwa, as in teacher', fallback: ['teacher', 'water', 'banana'] },

  { symbol: 'iː', group: 'Long Vowels', description: 'long ee, as in green', fallback: ['green', 'three', 'teacher'] },
  { symbol: 'ɑː', group: 'Long Vowels', description: 'long a, as in car', fallback: ['car', 'arm', 'father'] },
  { symbol: 'ɔː', group: 'Long Vowels', description: 'long aw, as in horse', fallback: ['horse', 'door', 'tall'] },
  { symbol: 'uː', group: 'Long Vowels', description: 'long oo, as in moon', fallback: ['moon', 'school', 'room'] },
  { symbol: 'ɜː', group: 'Long Vowels', description: 'long er, as in bird', fallback: ['bird', 'girl', 'nurse'] },

  { symbol: 'eɪ', group: 'Diphthongs', description: 'as in cake', fallback: ['cake', 'train', 'play'] },
  { symbol: 'aɪ', group: 'Diphthongs', description: 'as in bike', fallback: ['five', 'bike', 'tiger'] },
  { symbol: 'ɔɪ', group: 'Diphthongs', description: 'as in boy', fallback: ['boy', 'toy', 'coin'] },
  { symbol: 'əʊ', group: 'Diphthongs', description: 'as in nose', fallback: ['nose', 'home', 'snow'] },
  { symbol: 'aʊ', group: 'Diphthongs', description: 'as in house', fallback: ['house', 'mouth', 'flower'] },
  { symbol: 'ɪə', group: 'Diphthongs', description: 'as in ear', fallback: ['ear', 'near', 'idea'] },
  { symbol: 'eə', group: 'Diphthongs', description: 'as in chair', fallback: ['chair', 'pear', 'bear'] },
  { symbol: 'ʊə', group: 'Diphthongs', description: 'as in tour', fallback: ['tour', 'sure', 'poor'] },

  { symbol: 'p', group: 'Consonants', description: 'as in pen', fallback: ['pen', 'apple', 'panda'] },
  { symbol: 'b', group: 'Consonants', description: 'as in book', fallback: ['book', 'bag', 'big'] },
  { symbol: 't', group: 'Consonants', description: 'as in tiger', fallback: ['tiger', 'cat', 'ten'] },
  { symbol: 'd', group: 'Consonants', description: 'as in dog', fallback: ['dog', 'desk', 'door'] },
  { symbol: 'k', group: 'Consonants', description: 'as in cat', fallback: ['cat', 'cake', 'school'] },
  { symbol: 'ɡ', group: 'Consonants', description: 'as in good', fallback: ['good', 'green', 'dog'] },
  { symbol: 'f', group: 'Consonants', description: 'as in fish', fallback: ['fish', 'five', 'foot'] },
  { symbol: 'v', group: 'Consonants', description: 'as in five', fallback: ['five', 'river', 'love'] },
  { symbol: 'θ', group: 'Consonants', description: 'as in three', fallback: ['three', 'mouth', 'thank you'] },
  { symbol: 'ð', group: 'Consonants', description: 'as in father', fallback: ['father', 'mother', 'brother'] },
  { symbol: 's', group: 'Consonants', description: 'as in sun', fallback: ['sun', 'school', 'bus'] },
  { symbol: 'z', group: 'Consonants', description: 'as in zoo', fallback: ['nose', 'zoo', 'zero'] },
  { symbol: 'ʃ', group: 'Consonants', description: 'as in ship', fallback: ['fish', 'ship', 'she'] },
  { symbol: 'ʒ', group: 'Consonants', description: 'as in measure', fallback: ['measure', 'television', 'usually'] },
  { symbol: 'h', group: 'Consonants', description: 'as in hand', fallback: ['hand', 'happy', 'horse'] },
  { symbol: 'tʃ', group: 'Consonants', description: 'as in chair', fallback: ['chair', 'teacher', 'lunch'] },
  { symbol: 'dʒ', group: 'Consonants', description: 'as in juice', fallback: ['juice', 'jump', 'orange'] },
  { symbol: 'tr', group: 'Consonants', description: 'as in tree', fallback: ['tree', 'train', 'try'] },
  { symbol: 'dr', group: 'Consonants', description: 'as in draw', fallback: ['draw', 'drink', 'dress'] },
  { symbol: 'ts', group: 'Consonants', description: 'as in cats', fallback: ['cats', 'hats', 'sits'] },
  { symbol: 'dz', group: 'Consonants', description: 'as in beds', fallback: ['beds', 'hands', 'birds'] },
  { symbol: 'm', group: 'Consonants', description: 'as in monkey', fallback: ['monkey', 'milk', 'mouth'] },
  { symbol: 'n', group: 'Consonants', description: 'as in nose', fallback: ['nose', 'night', 'sun'] },
  { symbol: 'ŋ', group: 'Consonants', description: 'as in sing', fallback: ['sing', 'morning', 'evening'] },
  { symbol: 'l', group: 'Consonants', description: 'as in lion', fallback: ['lion', 'milk', 'school'] },
  { symbol: 'r', group: 'Consonants', description: 'as in red', fallback: ['red', 'run', 'rain'] },
  { symbol: 'j', group: 'Consonants', description: 'as in yellow', fallback: ['yellow', 'yes', 'you'] },
  { symbol: 'w', group: 'Consonants', description: 'as in water', fallback: ['water', 'wind', 'window'] }
];

const SORTED_SYMBOLS: string[] = PHONEMES.map((p: PhonemeInfo) => p.symbol).sort((a: string, b: string) => b.length - a.length);

export function displayPhoneme(symbol: string): string {
  return `/${symbol}/`;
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

function normalizeIpa(ipa: string): string {
  return ipa
    .replace(/\//g, '')
    .replace(/ˈ/g, '')
    .replace(/ˌ/g, '')
    .replace(/\(r\)/g, '')
    .replace(/\s/g, '')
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
  const segments: IpaSegment[] = [];
  let i = 0;
  while (i < ipa.length) {
    let matched = '';
    for (const symbol of SORTED_SYMBOLS) {
      const chunk = ipa.substring(i, i + symbol.length);
      if (chunk.length === symbol.length && fluentChunk(chunk) === symbol) {
        matched = symbol;
        break;
      }
    }
    if (matched.length > 0) {
      segments.push({ text: ipa.substring(i, i + matched.length), symbol: matched });
      i += matched.length;
    } else {
      const ch = ipa.charAt(i);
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
