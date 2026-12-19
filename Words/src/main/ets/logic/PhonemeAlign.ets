import { PHONEMES, PhonemeInfo, ipaPhonemes } from '../data/PhonemeData';

// 一个字母块：symbol 为空串表示这串字母不发音
export interface WordPiece {
  text: string;
  symbol: string;
  silent: boolean;
  // 这块字母在音标序列里的下标；不发音的块为 -1
  slot?: number;
  // 这个字母块顺带承担的其它音标：没有字母可对应的音标会挂到前一块上，
  // 例如 executive 的 /z/ 与 /ə/、sexual 的 /ʃ/
  extras?: string[];
  // extras 在音标序列里的下标，与 extras 一一对应
  extraSlots?: number[];
}

const NEG_SCORE: number = -1000000;
const MAX_SYMBOLS: number = 24;
// 主分数放大倍数：低位留给「同分时的偏好」，两者一起存进同一个分数格子
const SCORE_UNIT: number = 1000;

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
  const info: PhonemeInfo | undefined = phonemeInfoOf(symbol);
  return info === undefined ? [] : info.spellings;
}

function phonemeInfoOf(symbol: string): PhonemeInfo | undefined {
  for (const info of PHONEMES) {
    if (info.symbol === symbol || (info.symbolUs !== undefined && info.symbolUs === symbol)) {
      return info;
    }
  }
  return undefined;
}

// 元音（单元音、双元音）才会「读出」词尾 e；辅音结尾才会把 e 当拼写附属
function isVowelSymbol(symbol: string): boolean {
  const info: PhonemeInfo | undefined = phonemeInfoOf(symbol);
  if (info === undefined) {
    return false;
  }
  return info.type === 'Long Vowels' || info.type === 'Short Vowels' ||
    info.type === 'Closing Diphthongs' || info.type === 'Centring Diphthongs';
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

// 同分时的偏好分：拼写表越短（这个音标越「专一」）分越高。
// 否则 /ə/ 这种万能拼写会抢走 u，executive 的 /j/ 就一个字母都分不到
function specificityBonus(spellingCount: number): number {
  const left: number = 12 - spellingCount;
  return left > 0 ? left : 0;
}

// 拼读规则的加权提示（单位与 specificityBonus 同量级，远小于一次字母匹配的 1000）。
// 只在同分时决定胜负，因此不会压过拼写证据：sceptic、cello、get 这类例外仍按词典音标走
const HINT: number = 300;

function contextHint(lower: string, index: number, symbol: string): number {
  const letter: string = lower.charAt(index);
  const next: string = index + 1 < lower.length ? lower.charAt(index + 1) : '';
  const soft: boolean = next === 'e' || next === 'i' || next === 'y';
  if (letter === 'c') {
    // c 后接 e/i/y 发软音 /s/，其余发硬音 /k/
    if (soft) {
      return symbol === 's' ? HINT : (symbol === 'k' ? -HINT : 0);
    }
    return symbol === 'k' ? HINT : (symbol === 's' ? -HINT : 0);
  }
  if (letter === 'g') {
    // g 同理发 /dʒ/ 或 /ɡ/；get、give 是常见例外，罚分轻一些让词典数据能翻盘
    if (soft) {
      return symbol === 'dʒ' ? HINT : (symbol === 'ɡ' ? -HINT / 3 : 0);
    }
    return symbol === 'ɡ' ? HINT : (symbol === 'dʒ' ? -HINT / 3 : 0);
  }
  if (letter === 'x') {
    // 词首 x 发 /z/（xylophone），词中词尾发 /ks/、/ɡz/
    if (index === 0) {
      return symbol === 'z' ? HINT : (symbol === 'k' || symbol === 'ɡ' ? -HINT : 0);
    }
    return symbol === 'k' || symbol === 'ɡ' ? HINT / 2 : (symbol === 'z' ? -HINT / 2 : 0);
  }
  if (letter === 'y') {
    // 词首 y 是辅音 /j/，词中词尾是元音 /aɪ/、/iː/、/ɪ/
    const vowel: boolean = symbol === 'aɪ' || symbol === 'iː' || symbol === 'ɪ';
    if (index === 0) {
      return symbol === 'j' ? HINT : (vowel ? -HINT : 0);
    }
    return vowel ? HINT / 2 : (symbol === 'j' ? -HINT : 0);
  }
  return 0;
}

// 对齐结果缓存：卡片每帧都要问好几次（字母块、虚线圈、点线各一次），
// 而同一个 word + 音标 + 分词序列的对齐结果是确定的，按这三者缓存。
// 只缓存已经算完的最终结果，map 里的块对象调用方一律只读
const PIECE_CACHE_LIMIT: number = 2000;
const pieceCache: Map<string, WordPiece[]> = new Map<string, WordPiece[]>();

function pieceCacheKey(word: string, ipa: string, preSplit?: string[]): string {
  const split: string = preSplit === undefined ? '' : preSplit.join(' ');
  return `${word}\u0001${ipa}\u0001${split}`;
}

// 把单词切成「音标 ↔ 字母块」，按音标顺序对齐；对不上的字母单独成块并标记不发音。
// 多词短语按空格拆开逐词对齐，词间插入一个空格块；音标被连读写成一段时整句一起对齐，
// 空格只作屏障——单个音标块不会跨词吃掉字母。其余分段数量对不上的情况返回空数组。
// preSplit 是已按词素边界拆好的音素序列（phonemesForWord），用于把 bedroom 的 dr
// 拆成 d + r；不传时按整条音标串最长匹配
export function wordPieces(word: string, ipa: string, preSplit?: string[]): WordPiece[] {
  const key: string = pieceCacheKey(word, ipa, preSplit);
  const cached: WordPiece[] | undefined = pieceCache.get(key);
  if (cached !== undefined) {
    return cached;
  }
  const computed: WordPiece[] = computePieces(word, ipa, preSplit);
  if (pieceCache.size >= PIECE_CACHE_LIMIT) {
    pieceCache.clear();
  }
  pieceCache.set(key, computed);
  return computed;
}

function computePieces(word: string, ipa: string, preSplit?: string[]): WordPiece[] {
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

// 被同一个字母块顺带覆盖的音标（executive 的 /z/、/ə/，sexual 的 /ʃ/）：音标行据此标出来，
// 否则那些格子看起来像「没有对应字母」
export function coveredSymbols(word: string, ipa: string, preSplit?: string[]): string[] {
  const out: string[] = [];
  for (const piece of wordPieces(word, ipa, preSplit)) {
    const extras: string[] | undefined = piece.extras;
    if (extras === undefined) {
      continue;
    }
    for (const symbol of extras) {
      if (symbol.length > 0 && !out.includes(symbol)) {
        out.push(symbol);
      }
    }
  }
  return out;
}

// 虚线音标的「归属」：形如 主音标|音标下标，例如 j|6、ɡ|1。
// 音标行靠下标只给真的没有字母的那一格画虚线：同一个音标在词里出现多次时，
// 不能因为其中一个没有字母就把整列都标上（particular 的两个 ar 都是 ə）
export function coveredOwners(word: string, ipa: string, preSplit?: string[]): string[] {
  const out: string[] = [];
  for (const piece of wordPieces(word, ipa, preSplit)) {
    const slots: number[] | undefined = piece.extraSlots;
    if (slots === undefined) {
      continue;
    }
    for (const slot of slots) {
      out.push(`${piece.symbol}|${slot}`);
    }
  }
  return out;
}

// 统一规则：某个音标在所有字母里都找不到对应字母时，把它并到前面最近的字母块上。
// executive 的 /z/（x 发 /ɡz/）、/ə/（u 发 /jə/），sexual 的 /ʃ/（x 发 /kʃ/）都靠这条，
// 不再为某个字母单独写特例。连续几个孤立音标会依次并入同一块
function attachOrphanSymbols(pieces: WordPiece[], pieceSymbol: number[], symbols: string[]): void {
  for (let k = 0; k < symbols.length; k++) {
    if (pieceSymbol.includes(k)) {
      continue;
    }
    let cursor: number = k - 1;
    let target: number = -1;
    while (cursor >= 0) {
      const index: number = pieceSymbol.indexOf(cursor);
      if (index >= 0) {
        target = index;
        break;
      }
      cursor -= 1;
    }
    // 第一个音标就没有字母可挂：保持原样，不硬塞给谁
    if (target < 0) {
      continue;
    }
    const piece: WordPiece = pieces[target];
    if (piece.extras === undefined) {
      piece.extras = [];
    }
    piece.extras.push(symbols[k]);
    if (piece.extraSlots === undefined) {
      piece.extraSlots = [];
    }
    piece.extraSlots.push(k);
  }
}

// 词尾 e 跟在辅音后一律算不发音：ve / se / ce / ge 这些拼写会把 e 并进辅音块，
// 不拆出来的话 have、orange、use 的词尾 e 会跟着辅音一起着色，看不出它是 silent e。
// e 自己发音的词（be、cafe、recipe）最后一个音标是元音，不受影响
function demoteSilentTailE(pieces: WordPiece[]): void {
  if (pieces.length === 0) {
    return;
  }
  const last: WordPiece = pieces[pieces.length - 1];
  if (last.silent) {
    return;
  }
  const text: string = last.text;
  if (text.length < 2) {
    return;
  }
  const tail: string = text.charAt(text.length - 1);
  if (tail !== 'e' && tail !== 'E') {
    return;
  }
  if (isVowelSymbol(last.symbol)) {
    return;
  }
  last.text = text.substring(0, text.length - 1);
  pieces.push({ text: tail, symbol: '', silent: true });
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
        const value: number = base + (spelling.length * 2 + 3) * SCORE_UNIT +
          specificityBonus(tables[j].length) + contextHint(lower, i, symbols[j]);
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
  // 与 pieces 一一对应：每块承担的音标下标，-1 表示这块字母不发音
  const pieceSymbol: number[] = [];
  let start: number = 0;
  for (let k = 1; k <= letters; k++) {
    if (k === letters || owner[k] !== owner[start]) {
      const symbol: number = owner[start];
      pieces.push({
        text: source.substring(start, k),
        symbol: symbol >= 0 ? symbols[symbol] : '',
        silent: symbol < 0,
        slot: symbol
      });
      pieceSymbol.push(symbol);
      start = k;
    }
  }
  attachOrphanSymbols(pieces, pieceSymbol, symbols);
  demoteSilentTailE(pieces);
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
