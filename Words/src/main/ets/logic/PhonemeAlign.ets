import { PHONEMES, ipaPhonemes } from '../data/PhonemeData';

// 一个字母块：symbol 为空串表示这串字母不发音
export interface WordPiece {
  text: string;
  symbol: string;
  silent: boolean;
}

const NEG_SCORE: number = -1000000;
const MAX_SYMBOLS: number = 24;

function isLowerLetters(text: string): boolean {
  if (text.length === 0) {
    return false;
  }
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code < 97 || code > 122) {
      return false;
    }
  }
  return true;
}

// 不参与对齐、但要原样保留的字符：撇号、连字符、句点等缩写标点
function isKeptMark(code: number): boolean {
  return code === 39 || code === 45 || code === 46;
}

// 可参与对齐的字符；allowSpace 打开时接受词间空格（连读写法下整句一起对齐）
function isAlignedText(text: string, allowSpace: boolean): boolean {
  if (text.length === 0) {
    return false;
  }
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if ((code >= 97 && code <= 122) || isKeptMark(code)) {
      continue;
    }
    if (allowSpace && code === 32) {
      continue;
    }
    return false;
  }
  return true;
}

// 允许撇号、连字符与句点：它们不发音，但不应阻止整词打散
export function isWordChars(text: string): boolean {
  return isAlignedText(text, false);
}

function isAsciiLetterText(text: string): boolean {
  if (text.length === 0) {
    return false;
  }
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code < 97 || code > 122) {
      return false;
    }
  }
  return true;
}

function appendUnique(list: string[], value: string): void {
  if (!list.includes(value)) {
    list.push(value);
  }
}

function lookupSpellings(symbol: string): string[] {
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      return info.spellings;
    }
  }
  return [];
}

// 音标 → 可对齐的字母拼写，长的优先；单字母额外接受双写形式（accurate 的 cc = /k/）
function alignSpellings(symbol: string): string[] {
  const out: string[] = [];
  for (const raw of lookupSpellings(symbol)) {
    if (!isLowerLetters(raw)) {
      continue;
    }
    appendUnique(out, raw);
    if (raw.length === 1) {
      appendUnique(out, raw + raw);
    }
  }
  out.sort((a: string, b: string) => b.length - a.length);
  return out;
}

function allSilent(pieces: WordPiece[]): boolean {
  for (const piece of pieces) {
    if (!piece.silent) {
      return false;
    }
  }
  return true;
}

// 把单词切成「音标 ↔ 字母块」，按音标顺序对齐；对不上的字母单独成块并标记不发音。
// 多词短语按空格拆开逐词对齐，词间插入一个空格块；音标被连读写成一段时整句一起对齐，
// 空格只作屏障——单个音标块不会跨词吃掉字母。其余分段数量对不上的情况返回空数组。
// preSplit 是已按词素边界拆好的音素序列（phonemesForWord），用于把 bedroom 的 dr
// 拆成 d + r；不传时按整条音标串最长匹配
export function wordPieces(word: string, ipa: string, preSplit?: string[]): WordPiece[] {
  const source: string = word.trim();
  const parts: string[] = source.split(/\s+/);
  if (parts.length > 1) {
    const ipaParts: string[] = ipa.split(/\s+/).filter((part: string) => part.length > 0);
    if (ipaParts.length === parts.length) {
      const merged: WordPiece[] = [];
      for (let k = 0; k < parts.length; k++) {
        const sub: WordPiece[] = wordPieces(parts[k], ipaParts[k]);
        if (sub.length === 0) {
          return [];
        }
        if (k > 0) {
          merged.push({ text: ' ', symbol: '', silent: false });
        }
        for (const piece of sub) {
          merged.push(piece);
        }
      }
      return merged;
    }
    // 连读：音标只写成一段时整句一起对齐；分成两段以上又对不上词数，仍判无法对齐
    if (ipaParts.length !== 1) {
      return [];
    }
    return alignWord(source, ipaParts[0], preSplit, true);
  }
  return alignWord(source, ipa, preSplit, false);
}

// 整词对齐的动规主体；allowSpace 为 true 时词间空格只能当作不发音的空隙
function alignWord(source: string, ipa: string, preSplit: string[] | undefined,
  allowSpace: boolean): WordPiece[] {
  const symbols: string[] = preSplit !== undefined && preSplit.length > 0 ? preSplit : ipaPhonemes(ipa);
  const lower: string = source.toLowerCase();
  if (!isAlignedText(lower, allowSpace) || symbols.length === 0 || symbols.length > MAX_SYMBOLS) {
    return [];
  }
  const letters: number = lower.length;
  const count: number = symbols.length;
  const width: number = count + 1;
  const size: number = (letters + 1) * width;
  const score: number[] = [];
  const fromI: number[] = [];
  const fromJ: number[] = [];
  const fromSymbol: number[] = [];
  for (let i = 0; i < size; i++) {
    score.push(NEG_SCORE);
    fromI.push(-1);
    fromJ.push(-1);
    fromSymbol.push(-1);
  }
  const tables: string[][] = [];
  for (const symbol of symbols) {
    tables.push(alignSpellings(symbol));
  }
  score[0] = 0;
  for (let i = 0; i <= letters; i++) {
    for (let j = 0; j <= count; j++) {
      const current: number = i * width + j;
      const base: number = score[current];
      if (base === NEG_SCORE) {
        continue;
      }
      // 这个字母不发音
      if (i < letters) {
        const target: number = (i + 1) * width + j;
        if (base > score[target]) {
          score[target] = base;
          fromI[target] = i;
          fromJ[target] = j;
          fromSymbol[target] = -1;
        }
      }
      if (j >= count) {
        continue;
      }
      // 这个音标没有对应字母（词典里 (ə) 这类可选音被去掉后常见）
      const silentTarget: number = i * width + j + 1;
      if (base > score[silentTarget]) {
        score[silentTarget] = base;
        fromI[silentTarget] = i;
        fromJ[silentTarget] = j;
        fromSymbol[silentTarget] = -1;
      }
      // 音标吃字母
      for (const spelling of tables[j]) {
        if (!lower.startsWith(spelling, i)) {
          continue;
        }
        const target: number = (i + spelling.length) * width + j + 1;
        const value: number = base + spelling.length * 2 + 3;
        if (value > score[target]) {
          score[target] = value;
          fromI[target] = i;
          fromJ[target] = j;
          fromSymbol[target] = j;
        }
      }
      // x 一个字母对应 /ks/、/gz/ 两个音标，颜色跟第一个音标走
      if (i < letters && lower.charAt(i) === 'x' && j + 1 < count &&
        (symbols[j] === 'k' || symbols[j] === 'ɡ') && (symbols[j + 1] === 's' || symbols[j + 1] === 'z')) {
        const target: number = (i + 1) * width + j + 2;
        const value: number = base + 5;
        if (value > score[target]) {
          score[target] = value;
          fromI[target] = i;
          fromJ[target] = j;
          fromSymbol[target] = j;
        }
      }
    }
  }
  if (score[letters * width + count] === NEG_SCORE) {
    return [];
  }
  const owner: number[] = [];
  for (let i = 0; i < letters; i++) {
    owner.push(-1);
  }
  let i = letters;
  let j = count;
  while (i > 0 || j > 0) {
    const state: number = i * width + j;
    const prevI: number = fromI[state];
    if (prevI < 0) {
      break;
    }
    const symbol: number = fromSymbol[state];
    if (symbol >= 0) {
      for (let k = prevI; k < i; k++) {
        owner[k] = symbol;
      }
    }
    j = fromJ[state];
    i = prevI;
  }
  const pieces: WordPiece[] = [];
  let start: number = 0;
  for (let k = 1; k <= letters; k++) {
    if (k === letters || owner[k] !== owner[start]) {
      const symbol: number = owner[start];
      pieces.push({
        text: source.substring(start, k),
        symbol: symbol >= 0 ? symbols[symbol] : '',
        silent: symbol < 0
      });
      start = k;
    }
  }
  // 撇号、连字符不发音也不加删除线：保留原样，用正文色
  for (const piece of pieces) {
    if (piece.silent && !isAsciiLetterText(piece.text)) {
      piece.silent = false;
      piece.symbol = '';
    }
  }
  if (pieces.length === 0 || allSilent(pieces)) {
    return [];
  }
  return pieces;
}
