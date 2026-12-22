import {
  AppState,
  UserProfile,
  CardTarget,
  ConsolidationChain,
  ConsolidationItem,
  Cursor,
  DayState,
  DictEntry,
  ItemKind,
  ItemState,
  Library,
  QuizPlan,
  QuizQuestion,
  REASON_NONE,
  REASON_NO_USER,
  REASON_NO_LIBRARY,
  REASON_NO_LEARNED,
  Settings,
  SessionCard,
  Unit,
  cardShowsChinese,
  consolidationModeOfUser,
  consolidationSizeOfUser,
  ipaFor,
  meaningFor,
  meaningMissing,
  normWord,
  showMeaningCnOf
} from '../model/Models';
import { PHONEMES, PhonemeInfo, containsPhoneme, displayPhoneme, exampleMatchesUk, exampleMatchesUs, ipaPhonemes } from '../data/PhonemeData';
import { needsUsIpaReview } from '../data/IpaUsReview';
import { dictionaryIndexFor } from './DictionaryIndex';
import { wordsForSymbol, indexWordPool } from './PhonemeIndex';
import { frozenKeys } from './SpecMark';
import { isWordChars, wordPieces } from './PhonemeAlign';
import { derivedEntryFor, resolveBaseForm } from './WordForms';
import { enabledTypes, graduatedOf, itemStateOf, pickRoundType, pickType, typeScoresOf,
  PHONEME_SHADOW_TYPE, PHONEME_SOUND_TYPE, UNAVAILABLE_TYPE, WORD_QUIZ_TYPES, WORD_SHADOW_TYPE } from './Score';
import { spotCandidates } from './Graduation';
import { CONSOLIDATION_SAMPLE, startConsolidation } from './Consolidation';
import { IpaSource, phonemesForWord } from './PhonemeSplit';

const DAY_MS = 24 * 60 * 60 * 1000;

export function getDayState(state: AppState, userId: string, date: string): DayState {
  const key = `${userId}|${date}`;
  let day = state.days.find((d: DayState) => d.key === key);
  if (!day) {
    day = {
      key: key,
      userId: userId,
      date: date,
      sessions: 0,
      rounds: 0,
      studyRounds: 0,
      newIntroduced: 0,
      phonemes: [],
      phonemesShown: [],
      phonemesSettled: 0,
      poolWords: [],
      poolPhonemes: [],
      poolReady: 0
    };
    state.days.push(day);
  }
  return day;
}

// 完成一轮（学习 + 练习 + 小结）后计入当天轮次；调用方负责幂等
export function completeRound(state: AppState, userId: string, date: string): DayState {
  const day = getDayState(state, userId, date);
  day.rounds += 1;
  day.studyRounds += 1;
  // sessions 继续保留给连续天数与周/月统计
  day.sessions += 1;
  return day;
}

export function userLibraries(state: AppState, userId: string): Library[] {
  return state.libraries.filter((l: Library) => l.userId === userId);
}

export function getCursor(state: AppState, userId: string): Cursor | undefined {
  return state.cursors.find((c: Cursor) => c.userId === userId);
}

export function ensureCursor(state: AppState, userId: string, now: number): Cursor | null {
  const libs = userLibraries(state, userId);
  if (libs.length === 0 || libs[0].units.length === 0) {
    return null;
  }
  let cursor = getCursor(state, userId);
  if (!cursor) {
    cursor = {
      userId: userId,
      libraryId: libs[0].id,
      unitId: libs[0].units[0].id,
      updatedAt: now
    };
    state.cursors.push(cursor);
    return cursor;
  }
  const current = cursor;
  let library: Library | undefined = undefined;
  for (const item of libs) {
    if (item.id === current.libraryId) {
      library = item;
      break;
    }
  }
  if (!library) {
    current.libraryId = libs[0].id;
    current.unitId = libs[0].units.length > 0 ? libs[0].units[0].id : '';
    return current;
  }
  let unit: Unit | undefined = undefined;
  for (const item of library.units) {
    if (item.id === current.unitId) {
      unit = item;
      break;
    }
  }
  if (!unit) {
    current.unitId = library.units.length > 0 ? library.units[0].id : '';
  }
  return current;
}

export function findUnit(state: AppState, userId: string, libraryId: string, unitId: string): Unit | undefined {
  const library = userLibraries(state, userId).find((l: Library) => l.id === libraryId);
  if (!library) {
    return undefined;
  }
  return library.units.find((u: Unit) => u.id === unitId);
}

export function currentLibrary(state: AppState, userId: string): Library | undefined {
  const cursor = getCursor(state, userId);
  if (!cursor) {
    return undefined;
  }
  return userLibraries(state, userId).find((l: Library) => l.id === cursor.libraryId);
}

export function currentUnit(state: AppState, userId: string): Unit | undefined {
  const cursor = getCursor(state, userId);
  if (!cursor) {
    return undefined;
  }
  return findUnit(state, userId, cursor.libraryId, cursor.unitId);
}

export function unitDictEntries(state: AppState, unit: Unit): DictEntry[] {
  const entries: DictEntry[] = [];
  for (const spelling of unit.words) {
    const entry = findEntry(state, spelling);
    if (entry) {
      entries.push(entry);
    }
  }
  return entries;
}

// 词典查询走共享索引（O(1)），索引按词典数组变化自动失效
// 未收录的变形词自动挂到词库里的原形（如 studies -> study），不要求把每个形态都建成词条
export function findEntry(state: AppState, spelling: string): DictEntry | undefined {
  const index = dictionaryIndexFor(state.dictionary);
  const exact = index.find(spelling);
  if (exact) {
    return exact;
  }
  const baseWord = resolveBaseForm(spelling, (candidate: string) => index.find(candidate) !== undefined);
  if (baseWord.length === 0) {
    return undefined;
  }
  const base = index.find(baseWord);
  return base ? derivedEntryFor(base, spelling) : undefined;
}

// 毕业口径：单元内已毕业的词数（词典未收录的词不计入）
export function masteredCount(state: AppState, userId: string, unit: Unit): number {
  let count = 0;
  for (const spelling of unit.words) {
    if (!findEntry(state, spelling)) {
      continue;
    }
    const word = graduatedOf(state, userId, normWord(spelling));
    if (word && word.graduated === 1) {
      count += 1;
    }
  }
  return count;
}

function nextUnit(state: AppState, userId: string, libraryId: string, unitId: string): Cursor | null {
  const libs = userLibraries(state, userId);
  const libIndex = libs.findIndex((l: Library) => l.id === libraryId);
  if (libIndex < 0) {
    return null;
  }
  const library = libs[libIndex];
  const unitIndex = library.units.findIndex((u: Unit) => u.id === unitId);
  for (let i = unitIndex + 1; i < library.units.length; i++) {
    return { userId: userId, libraryId: libraryId, unitId: library.units[i].id, updatedAt: Date.now() };
  }
  for (let i = libIndex + 1; i < libs.length; i++) {
    if (libs[i].units.length > 0) {
      return { userId: userId, libraryId: libs[i].id, unitId: libs[i].units[0].id, updatedAt: Date.now() };
    }
  }
  return null;
}

export function setCursor(state: AppState, userId: string, libraryId: string, unitId: string, now: number): void {
  let cursor = getCursor(state, userId);
  if (!cursor) {
    cursor = { userId: userId, libraryId: libraryId, unitId: unitId, updatedAt: now };
    state.cursors.push(cursor);
    return;
  }
  cursor.libraryId = libraryId;
  cursor.unitId = unitId;
  cursor.updatedAt = now;
}

export function phonemeCard(symbol: string): SessionCard {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return {
    kind: ItemKind.PHONEME,
    key: symbol,
    word: displayPhoneme(symbol),
    ipa: '',
    pos: 'sound',
    meaning: info ? info.description : 'Listen and say this sound.'
  };
}

function dateKeyOffset(days: number): string {
  const d = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
  const m = d.getMonth() + 1;
  const day = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const dd = day < 10 ? `0${day}` : `${day}`;
  return `${d.getFullYear()}-${mm}-${dd}`;
}

export function streakDays(state: AppState, userId: string): number {
  const active = (offset: number): boolean =>
    state.days.some((d: DayState) => d.userId === userId && d.date === dateKeyOffset(offset) && d.sessions > 0);
  let start = 0;
  if (!active(0)) {
    if (!active(1)) {
      return 0;
    }
    start = 1;
  }
  let count = 0;
  let offset = start;
  while (offset < 3650 && active(offset)) {
    count += 1;
    offset += 1;
  }
  return count;
}

export interface Milestone {
  // streak 连续天数，mastered 已掌握单词数
  type: string;
  value: number;
}

const STREAK_MILESTONES: number[] = [7, 30, 100];
const MASTERED_MILESTONES: number[] = [100, 500, 1000];

export function masteredWordTotal(state: AppState, userId: string): number {
  let count = 0;
  for (const library of userLibraries(state, userId)) {
    for (const unit of library.units) {
      count += masteredCount(state, userId, unit);
    }
  }
  return count;
}

// 当前已经达到的所有里程碑（含之前提示过的）
export function reachedMilestones(state: AppState, userId: string): Milestone[] {
  const result: Milestone[] = [];
  if (!userId) {
    return result;
  }
  const streak = streakDays(state, userId);
  for (const value of STREAK_MILESTONES) {
    if (streak >= value) {
      result.push({ type: 'streak', value: value });
    }
  }
  const mastered = masteredWordTotal(state, userId);
  for (const value of MASTERED_MILESTONES) {
    if (mastered >= value) {
      result.push({ type: 'mastered', value: value });
    }
  }
  return result;
}

export function milestoneKey(userId: string, milestone: Milestone): string {
  return `${userId}|${milestone.type}|${milestone.value}`;
}

// 过滤掉已经提示过的里程碑，保证同一档只弹一次
export function freshMilestones(state: AppState, userId: string): Milestone[] {
  const result: Milestone[] = [];
  for (const milestone of reachedMilestones(state, userId)) {
    if (!state.milestones.includes(milestoneKey(userId, milestone))) {
      result.push(milestone);
    }
  }
  return result;
}

const BACKUP_REMINDER_MS = 30 * DAY_MS;

// 导出成功后清除备份提醒；单独抽出便于测试
export function markBackupDone(state: AppState, now: number): void {
  state.lastBackupAt = now;
  state.dirtySinceBackup = false;
}

// 序列化备份内容：文件里记录本次导出时间，但不改变运行中的实时状态
export function serializeBackup(state: AppState, now: number): string {
  const prevAt = state.lastBackupAt;
  const prevDirty = state.dirtySinceBackup;
  state.lastBackupAt = now;
  state.dirtySinceBackup = false;
  const text = JSON.stringify(state, null, 2);
  state.lastBackupAt = prevAt;
  state.dirtySinceBackup = prevDirty;
  return text;
}

// 导入或恢复后有新数据，或超过 30 天没导出，或从未备份但已有学习记录时提醒
export function needsBackupReminder(state: AppState, now: number): boolean {
  if (state.users.length === 0) {
    return false;
  }
  if (state.dirtySinceBackup) {
    return true;
  }
  if (state.lastBackupAt === 0) {
    return state.days.some((d: DayState) => d.rounds > 0);
  }
  return now - state.lastBackupAt > BACKUP_REMINDER_MS;
}

// 当天的学习轮次是否已经完成，用于决定提醒是否跳过今天
export function roundsFinishedToday(state: AppState, userId: string, date: string): boolean {
  const key = `${userId}|${date}`;
  const day = state.days.find((d: DayState) => d.key === key);
  if (!day) {
    return false;
  }
  return day.rounds >= effectiveSettings(state, userId).maxSessionsPerDay;
}

// todayWeekday 用 JS 的 0=周日..6=周六；返回系统提醒用的 1=周一..7=周日
export function reminderDaysOfWeek(todayWeekday: number, skipToday: boolean): number[] {
  const isoToday = todayWeekday === 0 ? 7 : todayWeekday;
  const days: number[] = [];
  for (let day = 1; day <= 7; day++) {
    if (skipToday && day === isoToday) {
      continue;
    }
    days.push(day);
  }
  return days;
}

export function effectiveSettings(state: AppState, userId: string): Settings {
  const base = state.settings;
  const result: Settings = {
    wordsPerSession: base.wordsPerSession,
    maxSessionsPerDay: base.maxSessionsPerDay,
    consolidationMode: base.consolidationMode,
    consolidationSize: base.consolidationSize,
    uiLanguage: base.uiLanguage,
    studyMode: base.studyMode,
    ipaAccent: base.ipaAccent,
    showMeaningCn: base.showMeaningCn,
    autoSpeakOnCard: base.autoSpeakOnCard !== false,
    reminderEnabled: base.reminderEnabled,
    reminderHour: base.reminderHour,
    reminderMinute: base.reminderMinute,
    reminderId: base.reminderId,
    pinSettings: base.pinSettings,
    pinDelete: base.pinDelete,
    pinReset: base.pinReset,
    pinDisabled: base.pinDisabled,
    lookupSource: base.lookupSource,
    lookupUrl: base.lookupUrl,
    lookupHosts: base.lookupHosts,
    shadowEnabled: base.shadowEnabled !== false,
    nearingProgress: base.nearingProgress
  };
  const user = state.users.find((c: UserProfile) => c.id === userId);
  if (user) {
    if (user.wordsPerSession !== undefined) {
      result.wordsPerSession = user.wordsPerSession;
    }
    if (user.maxSessionsPerDay !== undefined) {
      result.maxSessionsPerDay = user.maxSessionsPerDay;
    }
  }
  return result;
}

function shuffle<T>(items: T[]): T[] {
  return shuffleWith(items, Math.random);
}

function shuffleWith<T>(items: T[], random: () => number): T[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

// 字母填空：保留首字母，挖掉约一半字母，选项池 = 全部空缺字母 + 30%~50% 干扰字母
// 字母填空：保留首字母，挖掉约一半字母
export interface FillPlan {
  maskedWord: string;
  options: string[];
  // 与 options 等长：每个选项对应的音标
  optionSymbols: string[];
  // 与 maskedWord 等长：固定字符对应的音标，'#' 表示不发音字母
  maskSymbols: string[];
}

interface FillTile {
  text: string;
  symbol: string;
}

// 音标 → 常见字母组合，用于把单词按音标切块
function spellingsOf(symbol: string): string[] {
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      return info.spellings;
    }
  }
  return [];
}

// 近似音标：元音之间互相混淆，辅音按同一分组找
const VOWEL_GROUPS: string[] = ['Long Vowels', 'Short Vowels', 'Closing Diphthongs',
  'Centring Diphthongs', 'R-colored Vowels'];

function confusableSymbols(symbol: string): string[] {
  const pool: string[] = [];
  let base: PhonemeInfo | undefined = undefined;
  for (const info of PHONEMES) {
    if (info.symbol === symbol) {
      base = info;
      break;
    }
  }
  if (!base) {
    return pool;
  }
  const vowel = VOWEL_GROUPS.includes(base.group);
  for (const other of PHONEMES) {
    if (other.symbol === symbol) {
      continue;
    }
    if (vowel ? VOWEL_GROUPS.includes(other.group) : other.group === base.group) {
      pool.push(other.symbol);
    }
  }
  return pool;
}

// 递归尝试字母块切分，失败时回退到较短的拼写或跳过静音字母
function alignFrom(lower: string, symbols: string[], index: number, pos: number,
  pending: string, chunks: string[]): string[] | null {
  if (index >= symbols.length) {
    const tail = lower.substring(pos);
    if (tail.length > 2 || (tail.length > 0 && chunks.length === 0)) {
      return null;
    }
    const result = chunks.slice();
    if (tail.length > 0) {
      result[result.length - 1] = result[result.length - 1] + tail;
    }
    return result;
  }
  const spellings = spellingsOf(symbols[index]).slice()
    .sort((a: string, b: string) => b.length - a.length);
  if (spellings.length === 0) {
    return null;
  }
  for (const candidate of spellings) {
    if (!lower.startsWith(candidate, pos)) {
      continue;
    }
    const remainingLetters = lower.length - (pos + candidate.length);
    const remainingSymbols = symbols.length - index - 1;
    if (remainingLetters < remainingSymbols) {
      continue;
    }
    const next = chunks.slice();
    next.push(pending + candidate);
    const solved = alignFrom(lower, symbols, index + 1, pos + candidate.length, '', next);
    if (solved !== null) {
      return solved;
    }
  }
  // 没有匹配时把一个静音字母挂到下一块，最多连续两个
  if (pending.length < 2 && pos < lower.length) {
    return alignFrom(lower, symbols, index, pos + 1, pending + lower.charAt(pos), chunks);
  }
  return null;
}

// 按音标顺序把单词切成字母块；无法可靠对齐时返回 null
export function alignPhonemeChunks(word: string, symbols: string[]): string[] | null {
  const lower = word.toLowerCase();
  if (lower.length === 0 || symbols.length === 0 || symbols.length > 12) {
    return null;
  }
  for (let i = 0; i < lower.length; i++) {
    const code = lower.charCodeAt(i);
    if (code < 97 || code > 122) {
      return null;
    }
  }
  return alignFrom(lower, symbols, 0, 0, '', []);
}

// 音标分块填空：一个可发音字母块一个选项，保留的提示块不进选项池
// practiceCount 越大提示越少，实现同一个词「先易后难」
export function buildPhonemeFillPlan(word: string, ipa: string,
  random: () => number = Math.random, practiceCount: number = 0,
  preSplit?: string[]): FillPlan | null {
  const pieces = wordPieces(word, ipa, preSplit);
  if (pieces.length === 0) {
    return null;
  }
  const fillable: number[] = [];
  for (let i = 0; i < pieces.length; i++) {
    if (!pieces[i].silent && pieces[i].symbol.length > 0 && pieces[i].text.trim().length > 0) {
      fillable.push(i);
    }
  }
  // 只有一个可填块也能出题：干扰项会补到 6 个，形同选择题但作答方式是拼词
  if (fillable.length === 0) {
    return null;
  }
  // 可填块 ≤3 全填；更多时随机固定约 30%，并至少留一个空
  let keep = 0;
  if (fillable.length > 3) {
    keep = Math.max(1, Math.round(fillable.length * 0.3));
    keep = Math.min(keep, fillable.length - 1);
  }
  const order = shuffleIndexes(fillable, random);
  const kept = new Set<number>();
  for (let i = 0; i < keep; i++) {
    kept.add(order[i]);
  }
  let masked = '';
  const maskSymbols: string[] = [];
  const blanks: FillTile[] = [];
  for (let i = 0; i < pieces.length; i++) {
    const piece = pieces[i];
    const isSpace = piece.text.trim().length === 0;
    // 只挖有音标的块：撇号、句点这类不发音的符号保持原样，不能被当成待填的空
    if (!piece.silent && !isSpace && piece.symbol.length > 0 && !kept.has(i)) {
      masked += '_';
      maskSymbols.push('');
      blanks.push({ text: piece.text, symbol: piece.symbol });
      continue;
    }
    for (let k = 0; k < piece.text.length; k++) {
      masked += piece.text.charAt(k);
      maskSymbols.push(piece.silent ? '#' : piece.symbol);
    }
  }
  // 干扰项至少 3 个；2–3 个音标的短词必须凑足 6 个选项
  let wanted = Math.max(3, Math.min(5, Math.ceil(blanks.length * 0.5)));
  if (blanks.length + wanted < 6) {
    wanted = 6 - blanks.length;
  }
  const used: Set<string> = new Set<string>();
  for (const tile of blanks) {
    used.add(tile.text);
  }
  const near: FillTile[] = [];
  const nearSeen: Set<string> = new Set<string>();
  for (const tile of blanks) {
    for (const similar of confusableSymbols(tile.symbol)) {
      collectSpellings(similar, used, nearSeen, near);
    }
  }
  const chosen: FillTile[] = [];
  for (const tile of shuffleTiles(near, random)) {
    if (chosen.length >= wanted) {
      break;
    }
    chosen.push(tile);
  }
  if (chosen.length < wanted) {
    const rest: FillTile[] = [];
    const restSeen: Set<string> = new Set<string>();
    for (const tile of near) {
      restSeen.add(tile.text);
    }
    for (const info of PHONEMES) {
      collectSpellings(info.symbol, used, restSeen, rest);
    }
    for (const tile of shuffleTiles(rest, random)) {
      if (chosen.length >= wanted) {
        break;
      }
      chosen.push(tile);
    }
  }
  const tiles: FillTile[] = [];
  for (const tile of blanks) {
    tiles.push(tile);
  }
  for (const tile of chosen) {
    tiles.push(tile);
  }
  const mixed = shuffleTiles(tiles, random);
  const options: string[] = [];
  const optionSymbols: string[] = [];
  for (const tile of mixed) {
    options.push(tile.text);
    optionSymbols.push(tile.symbol);
  }
  return { maskedWord: masked, options: options, optionSymbols: optionSymbols, maskSymbols: maskSymbols };
}

function isLetterSpelling(text: string): boolean {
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

function collectSpellings(symbol: string, used: Set<string>, seen: Set<string>, out: FillTile[]): void {
  for (const spelling of spellingsOf(symbol)) {
    if (!isLetterSpelling(spelling) || used.has(spelling) || seen.has(spelling)) {
      continue;
    }
    seen.add(spelling);
    out.push({ text: spelling, symbol: symbol });
  }
}

// 从已提交的答案反推每个空位用了哪个选项；对不上时返回 null，界面上保持空白
// 选项文本在出题时已去重，所以按文本匹配不会摇摆
export function restoreFillTiles(maskedWord: string, options: string[], answer: string): number[] | null {
  if (maskedWord.length === 0 || answer.length === 0) {
    return null;
  }
  const order = optionIndexes(options.length);
  order.sort((a: number, b: number) => options[b].length - options[a].length);
  const picked: number[] = [];
  if (matchFillFrom(maskedWord, options, answer, 0, 0, order, picked)) {
    return picked;
  }
  return null;
}

function matchFillFrom(maskedWord: string, options: string[], answer: string,
  mi: number, ai: number, order: number[], picked: number[]): boolean {
  if (mi >= maskedWord.length) {
    return ai === answer.length;
  }
  if (maskedWord.charAt(mi) !== '_') {
    if (ai >= answer.length || answer.charAt(ai) !== maskedWord.charAt(mi)) {
      return false;
    }
    return matchFillFrom(maskedWord, options, answer, mi + 1, ai + 1, order, picked);
  }
  for (const tile of order) {
    if (picked.includes(tile)) {
      continue;
    }
    const text = options[tile];
    if (text.length === 0 || ai + text.length > answer.length) {
      continue;
    }
    if (answer.substring(ai, ai + text.length) !== text) {
      continue;
    }
    picked.push(tile);
    if (matchFillFrom(maskedWord, options, answer, mi + 1, ai + text.length, order, picked)) {
      return true;
    }
    picked.pop();
  }
  return false;
}

function optionIndexes(count: number): number[] {
  const out: number[] = [];
  for (let i = 0; i < count; i++) {
    out.push(i);
  }
  return out;
}

function shuffleIndexes(items: number[], random: () => number): number[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

function shuffleTiles(items: FillTile[], random: () => number): FillTile[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

function practiceWordKeys(state: AppState, userId: string): string[] {
  // 已学过的词不限于当前单元：按最近出现时间取前 10 个
  const frozen = frozenKeys(state);
  const learned = state.itemStates
    .filter((item: ItemState) => item.userId === userId && item.showCount > 0)
    .sort((a: ItemState, b: ItemState) => b.lastAt - a.lastAt);
  const keys: string[] = [];
  for (const item of learned) {
    if (frozen.has(item.wordKey) || !findEntry(state, item.wordKey) || keys.includes(item.wordKey)) {
      continue;
    }
    keys.push(item.wordKey);
  }
  return keys.slice(0, 10);
}

export function buildQuiz(state: AppState, userId: string, now: number,
  disabledTypes: string[] = []): QuizPlan {
  if (!userId) {
    return { questions: [], reason: REASON_NO_USER };
  }
  if (userLibraries(state, userId).length === 0) {
    return { questions: [], reason: REASON_NO_LIBRARY };
  }
  const keys = practiceWordKeys(state, userId);
  if (keys.length === 0) {
    return { questions: [], reason: REASON_NO_LEARNED };
  }
  return buildQuizForKeys(state, userId, keys, disabledTypes);
}

const QUIZ_SAMPLE_TRIES = 240;

// 从整本词典随机抽样干扰项，避免每道题都复制并全量遍历上万条词条
function sampleWordDistractors(dictionary: DictEntry[], correctKey: string, count: number,
  excludePhoneme: string): string[] {
  const picked: string[] = [];
  if (dictionary.length === 0) {
    return picked;
  }
  const seen = new Set<string>();
  for (let tries = 0; tries < QUIZ_SAMPLE_TRIES && picked.length < count; tries++) {
    const item = dictionary[Math.floor(Math.random() * dictionary.length)];
    const wordKey = normWord(item.word);
    if (wordKey === correctKey || seen.has(wordKey)) {
      continue;
    }
    if (excludePhoneme.length > 0 && containsPhoneme(item.ipa, excludePhoneme)) {
      continue;
    }
    seen.add(wordKey);
    picked.push(item.word);
  }
  if (picked.length < count) {
    for (const item of dictionary) {
      if (picked.length >= count) {
        break;
      }
      const wordKey = normWord(item.word);
      if (wordKey === correctKey || seen.has(wordKey)) {
        continue;
      }
      if (excludePhoneme.length > 0 && containsPhoneme(item.ipa, excludePhoneme)) {
        continue;
      }
      seen.add(wordKey);
      picked.push(item.word);
    }
  }
  return picked;
}

// 释义干扰项随机抽样：与正确项同一语言（跟随「卡片释义显示中文」开关），用 Set 去重
function sampleMeaningDistractors(dictionary: DictEntry[], correctText: string, count: number,
  showCn: boolean): string[] {
  const picked: string[] = [];
  if (dictionary.length === 0 || correctText.length === 0) {
    return picked;
  }
  const seen = new Set<string>();
  seen.add(correctText);
  const usable = (item: DictEntry): string => {
    const text = meaningFor(item, showCn);
    if (meaningMissing(text)) {
      return '';
    }
    return text;
  };
  for (let tries = 0; tries < QUIZ_SAMPLE_TRIES && picked.length < count; tries++) {
    const item = dictionary[Math.floor(Math.random() * dictionary.length)];
    const text = usable(item);
    if (text.length === 0 || seen.has(text)) {
      continue;
    }
    seen.add(text);
    picked.push(text);
  }
  if (picked.length < count) {
    for (const item of dictionary) {
      if (picked.length >= count) {
        break;
      }
      const text = usable(item);
      if (text.length === 0 || seen.has(text)) {
        continue;
      }
      seen.add(text);
      picked.push(text);
    }
  }
  return picked;
}

// 累计答对次数：越大说明这个词练得越熟，填空时的提示越少
function practiceCountOf(state: AppState, key: string): number {
  const item = itemStateOf(state, state.activeUserId, key);
  return item ? item.correctCount : 0;
}

// 按指定题型生成单词练习，选项每次重新洗牌，重试时保持一致题型
function wordQuestionOfType(state: AppState, entry: DictEntry, type: string): QuizQuestion | null {
  const key = normWord(entry.word);
  // 素材不足时返回 null，由 buildWordQuestionOfType 在「已启用题型」里挑下一个，
  // 不能在这里直接换题型，否则会越过用户在设置里关掉的题型
  // sound 是音标辩词，只用于音标卡与出题演示，不进题型设置与毕业判定
  if (!WORD_QUIZ_TYPES.includes(type) && type !== 'sound') {
    return null;
  }
  if (type === WORD_SHADOW_TYPE) {
    return {
      kind: ItemKind.WORD,
      type: WORD_SHADOW_TYPE,
      key: key,
      prompt: entry.word,
      hint: ipaFor(entry, state.settings.ipaAccent),
      options: [],
      correctIndex: -1
    };
  }
  if (type === 'audio') {
    // 选项用释义：跟随「卡片释义显示中文」开关，中文缺失时自动退回英文
    const showCn = cardShowsChinese(showMeaningCnOf(state, state.activeUserId), state.settings.uiLanguage);
    const correctText = meaningFor(entry, showCn);
    if (!meaningMissing(correctText)) {
      const extras = sampleMeaningDistractors(state.dictionary, correctText, 3, showCn);
      if (extras.length >= 1) {
        const texts: string[] = [correctText];
        for (const text of extras) {
          texts.push(text);
        }
        const options = shuffle(texts);
        let correct = 0;
        for (let j = 0; j < options.length; j++) {
          if (options[j] === correctText) {
            correct = j;
          }
        }
        return {
          kind: ItemKind.WORD,
          type: 'audio',
          key: key,
          prompt: entry.word,
          hint: ipaFor(entry, state.settings.ipaAccent),
          options: options,
          correctIndex: correct
        };
      }
    }
    return null;
  }
  if (type === 'form') {
    // 看形选义：直接给出单词拼写与音标，选项跟随开关显示中文释义
    const showCn = cardShowsChinese(showMeaningCnOf(state, state.activeUserId), state.settings.uiLanguage);
    const correctText = meaningFor(entry, showCn);
    if (!meaningMissing(correctText)) {
      const extras = sampleMeaningDistractors(state.dictionary, correctText, 3, showCn);
      if (extras.length >= 1) {
        const texts: string[] = [correctText];
        for (const text of extras) {
          texts.push(text);
        }
        const options = shuffle(texts);
        let correct = 0;
        for (let j = 0; j < options.length; j++) {
          if (options[j] === correctText) {
            correct = j;
          }
        }
        return {
          kind: ItemKind.WORD,
          type: 'form',
          key: key,
          prompt: entry.word,
          hint: ipaFor(entry, state.settings.ipaAccent),
          options: options,
          correctIndex: correct
        };
      }
    }
    return null;
  }
  if (type === 'meaning') {
    const others = sampleWordDistractors(state.dictionary, key, 3, '');
    const words: string[] = [entry.word];
    for (const word of others) {
      words.push(word);
    }
    const options = shuffle(words);
    let correct = 0;
    for (let j = 0; j < options.length; j++) {
      if (normWord(options[j]) === key) {
        correct = j;
      }
    }
    return {
      kind: ItemKind.WORD,
      type: 'meaning',
      key: key,
      prompt: meaningFor(entry, cardShowsChinese(showMeaningCnOf(state, state.activeUserId),
        state.settings.uiLanguage)),
      hint: entry.pos,
      options: options,
      correctIndex: correct
    };
  }
  if (type === 'sound') {
    // 音标表是英式体系：符号统一取英式，显示时由 displayPhoneme 补出美式
    const symbols = ipaPhonemes(entry.ipa);
    if (symbols.length > 0) {
      const others = sampleWordDistractors(state.dictionary, key, 3, symbols[0]);
      if (others.length >= 3) {
        const options = shuffle([entry.word, others[0], others[1], others[2]]);
        let correct = 0;
        for (let j = 0; j < options.length; j++) {
          if (normWord(options[j]) === key) {
            correct = j;
          }
        }
        return {
          kind: ItemKind.WORD,
          type: 'sound',
          key: key,
          prompt: displayPhoneme(symbols[0]),
          hint: '',
          options: options,
          correctIndex: correct,
          phoneme: symbols[0]
        };
      }
    }
    return null;
  }
  if (type === 'listen-word') {
    // 听单词发音，从单词选项中选出正确的那个
    const others = sampleWordDistractors(state.dictionary, key, 3, '');
    if (others.length >= 1) {
      const words: string[] = [entry.word];
      for (const word of others) {
        words.push(word);
      }
      const options = shuffle(words);
      let correct = 0;
      for (let j = 0; j < options.length; j++) {
        if (normWord(options[j]) === key) {
          correct = j;
        }
      }
      return {
        kind: ItemKind.WORD,
        type: 'listen-word',
        key: key,
        prompt: entry.word,
        hint: '',
        options: options,
        correctIndex: correct
      };
    }
    return null;
  }
  if (type === 'listen-spell') {
    // 选项一律按音标分块：每块对应一个音标，不发音字母不挖空
    const fillIpa = ipaFor(entry, state.settings.ipaAccent);
    const plan = buildPhonemeFillPlan(entry.word, fillIpa, Math.random, practiceCountOf(state, key),
      phonemesForWord(entry.word, fillIpa, ipaSourceOf(state)));
    if (plan !== null) {
      return {
        kind: ItemKind.WORD,
        type: 'listen-spell',
        key: key,
        prompt: entry.word,
        hint: '',
        options: plan.options,
        correctIndex: -1,
        maskedWord: plan.maskedWord,
        optionSymbols: plan.optionSymbols,
        maskSymbols: plan.maskSymbols
      };
    }
    // 生成不了音标填空就不出这道题，交给调用方换题型
    return null;
  }
  const spellIpa = ipaFor(entry, state.settings.ipaAccent);
  const fill = buildPhonemeFillPlan(entry.word, spellIpa, Math.random, practiceCountOf(state, key),
    phonemesForWord(entry.word, spellIpa, ipaSourceOf(state)));
  if (fill !== null) {
    return {
      kind: ItemKind.WORD,
      type: 'spelling',
      key: key,
      prompt: meaningFor(entry, cardShowsChinese(showMeaningCnOf(state, state.activeUserId),
        state.settings.uiLanguage)),
      // 拼词题的标题不给整词音标：那等于把要拼的词念出来
      hint: '',
      options: fill.options,
      correctIndex: -1,
      maskedWord: fill.maskedWord,
      optionSymbols: fill.optionSymbols,
      maskSymbols: fill.maskSymbols
    };
  }
  // 生成不了音标填空就不出这道题，交给调用方换题型
  return null;
}

export function buildWordQuestion(state: AppState, key: string, typeIndex: number,
  disabledTypes: string[] = []): QuizQuestion | null {
  const entry = findEntry(state, key);
  if (!entry) {
    return null;
  }
  const allowed = enabledTypes(disabledTypes);
  const pool = allowed.length > 0 ? allowed : WORD_QUIZ_TYPES;
  const size = pool.length;
  const offset = ((typeIndex % size) + size) % size;
  // 降级顺序从当前位次往后轮转，避免素材不足的卡全部落到固定顺序第一个题型上
  const prefer: string[] = [];
  for (let step = 1; step < size; step++) {
    prefer.push(pool[(offset + step) % size]);
  }
  return buildWordQuestionOfType(state, entry, pool[offset], allowed, prefer);
}

// 已启用题型全部凑不出素材时的说明卡：不计分、不计练习次数、不进巩固链
export function unavailableQuestion(state: AppState, entry: DictEntry): QuizQuestion {
  return {
    kind: ItemKind.WORD,
    type: UNAVAILABLE_TYPE,
    key: normWord(entry.word),
    prompt: entry.word,
    hint: ipaFor(entry, state.settings.ipaAccent),
    options: [],
    correctIndex: -1
  };
}

// 目标题型为什么出不了题：只在真的降级时调用，供日志排查。
// 返回值是稳定的短码，改文案时不影响既有的日志检索。
export function unbuildableReason(state: AppState, entry: DictEntry, type: string): string {
  if (type === 'spelling' || type === 'listen-spell') {
    const ipa = ipaFor(entry, state.settings.ipaAccent);
    if (ipa.trim().length === 0) {
      return 'no-ipa';
    }
    // 词组：连读写法（音标只有一段）可以整句对齐，只有分成多段又对不上词数时才无法对齐
    const words = entry.word.trim().split(/\s+/);
    const readings = ipa.replace(/^\/+|\/+$/g, '').trim().split(/\s+/);
    if (words.length > 1 && readings.length > 1 && words.length !== readings.length) {
      return 'phrase-split';
    }
    // 词形里有字母、撇号、连字符、句点以外的字符（B.C. 里的点是允许的）
    if (!isWordChars(entry.word.trim().toLowerCase())) {
      return 'word-chars';
    }
    // 音标与拼写对不齐（未收录的音标符号、超长词）
    return 'fill-plan';
  }
  if (type === 'audio' || type === 'form') {
    const showCn = cardShowsChinese(showMeaningCnOf(state, state.activeUserId), state.settings.uiLanguage);
    return meaningMissing(meaningFor(entry, showCn)) ? 'no-meaning' : 'no-distractor';
  }
  if (type === 'meaning' || type === 'listen-word') {
    return 'no-distractor';
  }
  return 'unknown';
}

// 指定题型的单题生成：目标题型凑不出素材时只在 allowed 里换，全都凑不出返回 null。
// allowed 为空表示不限（旧调用方与测试）
// prefer 是调用方给的降级顺序（本轮用得少的题型排前面）：不传时沿用固定题型顺序，
// 那样所有降级卡都会挤到同一个题型上，整轮看起来只有一种题。
export function buildWordQuestionOfType(state: AppState, entry: DictEntry, type: string,
  allowed: string[] = [], prefer: string[] = []): QuizQuestion | null {
  const order: string[] = [];
  const add = (candidate: string): void => {
    if (candidate.length > 0 && !order.includes(candidate)) {
      order.push(candidate);
    }
  };
  add(type);
  for (const candidate of prefer) {
    if (allowed.length === 0 || allowed.includes(candidate)) {
      add(candidate);
    }
  }
  for (const candidate of (allowed.length > 0 ? allowed : WORD_QUIZ_TYPES)) {
    add(candidate);
  }
  for (const candidate of order) {
    const question = wordQuestionOfType(state, entry, candidate);
    if (question !== null) {
      return question;
    }
  }
  return null;
}

// 音标判定需要拼写：复合词与弱读音节要按词素边界拆开簇
// 用词典注入，避免纯逻辑层直接拿整个 AppState 做字符串查表
class DictionaryIpaSource implements IpaSource {
  private state: AppState;

  constructor(state: AppState) {
    this.state = state;
  }

  ipaOf(word: string): string {
    const entry = findEntry(this.state, word);
    return entry ? entry.ipa : '';
  }
}

export function ipaSourceOf(state: AppState): IpaSource {
  return new DictionaryIpaSource(state);
}

// 音标练习：播放音标，从选项中选出含有该音标的单词
// 找满这么多个候选就停
const SOUND_CANDIDATES: number = 8;
// 音标判定要拆整条音标串（约 35 条正则 + 词素切分），单次公测约 0.3~1ms，
// 扫完整本词典（6 万词）在主线程上要几十秒（appfreeze THREAD_BLOCK_6S）。
// 下面三个上限把单次出题钉在数十毫秒内；索引就绪后这些降级路径基本不会走到
const SOUND_SCAN_LIMIT: number = 120;
const SOUND_SAMPLE_TRIES: number = 80;
// 干扰项先用用户词库；库内凑不满时才扫词典，同样封顶
const DISTRACTOR_SCAN_LIMIT: number = 60;

// 索引就绪时直接用预建好的例词，随机取一批避免每次出题都是同样那几个最简单的词
function indexedSoundWords(state: AppState, symbol: string): string[] {
  const words = wordsForSymbol(state.dictionary, symbol, state.settings.ipaAccent);
  if (words.length === 0) {
    return [];
  }
  if (words.length <= SOUND_CANDIDATES) {
    return words;
  }
  const picked: string[] = [];
  const seen: Set<number> = new Set<number>();
  const tries = SOUND_CANDIDATES * 4;
  for (let i = 0; i < tries && picked.length < SOUND_CANDIDATES; i++) {
    const at = Math.floor(Math.random() * words.length);
    if (seen.has(at)) {
      continue;
    }
    seen.add(at);
    picked.push(words[at]);
  }
  return picked;
}

export function buildSoundQuestion(state: AppState, userId: string, symbol: string): QuizQuestion | null {
  const candidates: string[] = [];
  const accent = state.settings.ipaAccent === 'uk' ? 'uk' : 'us';
  // 正确答案的例词按当前口音匹配：英式只认英式字段（ɒ 与 ɑː 互不串词），
  // 美式先看美式字段，一个都找不到时才退回英式。美式音标已知有噪声的词不当正确答案。
  const hasSymbolUs = (entry: DictEntry): boolean =>
    !needsUsIpaReview(entry.word, entry.ipaUs) && exampleMatchesUs(entry.ipa, entry.ipaUs, symbol);
  const hasSymbolUk = (entry: DictEntry): boolean => exampleMatchesUk(entry.ipa, symbol);
  // 干扰项要排除两侧都算在内的词：只要含这个音就不能当错误选项
  const hasSymbol = (entry: DictEntry): boolean => hasSymbolUs(entry) || hasSymbolUk(entry);
  const libraryKeys: string[] = [];
  for (const library of userLibraries(state, userId)) {
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        libraryKeys.push(spelling);
      }
    }
  }
  for (const word of indexedSoundWords(state, symbol)) {
    const key = normWord(word);
    if (!candidates.includes(key)) {
      candidates.push(key);
    }
  }
  // 索引没就绪（或这个音标在索引里没词）时才走库内与词典抽样
  const fill = (accept: (entry: DictEntry) => boolean): void => {
    if (candidates.length === 0 && libraryKeys.length > 0) {
      const seen = new Set<string>();
      const tries = Math.min(libraryKeys.length, SOUND_SCAN_LIMIT);
      for (let i = 0; i < tries; i++) {
        if (candidates.length >= SOUND_CANDIDATES) {
          break;
        }
        const key = normWord(libraryKeys[Math.floor(Math.random() * libraryKeys.length)]);
        if (seen.has(key)) {
          continue;
        }
        seen.add(key);
        const entry = findEntry(state, key);
        if (entry && accept(entry)) {
          candidates.push(key);
        }
      }
    }
    if (candidates.length === 0) {
      const total = state.dictionary.length;
      for (let tries = 0; tries < SOUND_SAMPLE_TRIES && total > 0; tries++) {
        if (candidates.length >= SOUND_CANDIDATES) {
          break;
        }
        const at = Math.floor(Math.random() * total);
        if (at >= total) {
          continue;
        }
        const entry: DictEntry = state.dictionary[at];
        const key = normWord(entry.word);
        if (candidates.includes(key)) {
          continue;
        }
        if (accept(entry)) {
          candidates.push(key);
        }
      }
    }
  };
  if (accent === 'uk') {
    fill(hasSymbolUk);
  } else {
    fill(hasSymbolUs);
    if (candidates.length === 0) {
      fill(hasSymbolUk);
    }
  }
  if (candidates.length === 0) {
    const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
    if (info) {
      for (const word of info.fallback) {
        const entry = findEntry(state, word);
        if (entry && !candidates.includes(normWord(entry.word))) {
          candidates.push(normWord(entry.word));
        }
      }
    }
  }
  if (candidates.length === 0) {
    return null;
  }
  const correctEntry = findEntry(state, candidates[Math.floor(Math.random() * candidates.length)]);
  if (!correctEntry) {
    return null;
  }
  const correctKey = normWord(correctEntry.word);
  // 干扰项优先用用户自己词库里不含这个音标的词，避免选项全是词典里的生词
  const distractors: string[] = [];
  const seenDistractor: Set<string> = new Set<string>();
  seenDistractor.add(correctKey);
  if (libraryKeys.length > 0) {
    const tries = Math.min(libraryKeys.length, SOUND_SCAN_LIMIT);
    for (let i = 0; i < tries; i++) {
      if (distractors.length >= 3) {
        break;
      }
      const key = normWord(libraryKeys[Math.floor(Math.random() * libraryKeys.length)]);
      if (seenDistractor.has(key)) {
        continue;
      }
      seenDistractor.add(key);
      const entry = findEntry(state, key);
      if (entry === undefined || hasSymbol(entry)) {
        continue;
      }
      distractors.push(entry.word);
    }
  }
  if (distractors.length < 3) {
    // 再退到索引词池：教材级别的简单词，不会出现词典开头的说明性短语
    const pool = indexWordPool(state.dictionary);
    if (pool.length > 0) {
      const tries = Math.min(pool.length, DISTRACTOR_SCAN_LIMIT * 2);
      for (let i = 0; i < tries; i++) {
        if (distractors.length >= 3) {
          break;
        }
        const key = normWord(pool[Math.floor(Math.random() * pool.length)]);
        if (seenDistractor.has(key)) {
          continue;
        }
        seenDistractor.add(key);
        const entry = findEntry(state, key);
        if (entry === undefined || hasSymbol(entry)) {
          continue;
        }
        distractors.push(entry.word);
      }
    }
  }
  if (distractors.length < 3) {
    let scanned = 0;
    for (const entry of state.dictionary) {
      if (distractors.length >= 3 || scanned >= DISTRACTOR_SCAN_LIMIT) {
        break;
      }
      scanned += 1;
      const key = normWord(entry.word);
      if (seenDistractor.has(key)) {
        continue;
      }
      seenDistractor.add(key);
      if (hasSymbol(entry)) {
        continue;
      }
      distractors.push(entry.word);
    }
  }
  const words: string[] = [correctEntry.word];
  for (const word of distractors) {
    words.push(word);
  }
  const options = shuffle(words);
  let correct = 0;
  for (let j = 0; j < options.length; j++) {
    if (normWord(options[j]) === correctKey) {
      correct = j;
    }
  }
  return {
    kind: ItemKind.PHONEME,
    type: PHONEME_SOUND_TYPE,
    key: symbol,
    prompt: displayPhoneme(symbol),
    hint: '',
    options: options,
    correctIndex: correct
  };
}

export function buildPhonemeQuestionOfType(state: AppState, userId: string, symbol: string,
  type: string): QuizQuestion | null {
  if (type === PHONEME_SHADOW_TYPE) {
    return {
      kind: ItemKind.PHONEME,
      type: PHONEME_SHADOW_TYPE,
      key: symbol,
      prompt: displayPhoneme(symbol),
      hint: '',
      options: [],
      correctIndex: -1,
      phoneme: symbol
    };
  }
  return buildSoundQuestion(state, userId, symbol);
}

// 答错重新入队时复用原题型，只重新洗牌选项
export function rebuildQuestion(state: AppState, userId: string, question: QuizQuestion): QuizQuestion {
  if (question.kind === ItemKind.PHONEME) {
    const rebuilt = buildPhonemeQuestionOfType(state, userId, question.key, question.type);
    if (rebuilt) {
      return rebuilt;
    }
    return question;
  }
  // 填空题重试时沿用同一挖空位置，只重新洗牌选项
  if ((question.type === 'spelling' || question.type === 'listen-spell') &&
    question.maskedWord !== undefined && question.maskedWord.length > 0) {
    const tileOrder = shuffleIndexes(optionIndexes(question.options.length), Math.random);
    const options: string[] = [];
    const symbols: string[] = [];
    const sourceSymbols: string[] = question.optionSymbols !== undefined ? question.optionSymbols : [];
    for (const index of tileOrder) {
      options.push(question.options[index]);
      symbols.push(index < sourceSymbols.length ? sourceSymbols[index] : '');
    }
    return {
      kind: question.kind,
      type: question.type,
      key: question.key,
      prompt: question.prompt,
      hint: question.hint,
      options: options,
      correctIndex: question.correctIndex,
      maskedWord: question.maskedWord,
      optionSymbols: symbols,
      maskSymbols: question.maskSymbols
    };
  }
  const entry = findEntry(state, question.key);
  if (!entry) {
    return question;
  }
  // 同一轮里答错重来必须还是同一题型：allowed 只给原题型，
  // 否则素材凑不出时会换题型，甚至换到已关闭的题型上
  const rebuilt = buildWordQuestionOfType(state, entry, question.type, [question.type]);
  return rebuilt === null ? question : rebuilt;
}

export function buildQuizForKeys(state: AppState, userId: string, keys: string[],
  disabledTypes: string[] = []): QuizPlan {
  if (keys.length === 0) {
    return { questions: [], reason: REASON_NO_LEARNED };
  }
  const questions: QuizQuestion[] = [];
  for (let i = 0; i < keys.length; i++) {
    const entry = findEntry(state, keys[i]);
    if (!entry) {
      continue;
    }
    const question = buildWordQuestion(state, keys[i], i, disabledTypes);
    questions.push(question === null ? unavailableQuestion(state, entry) : question);
  }
  return { questions: questions, reason: questions.length > 0 ? REASON_NONE : REASON_NO_LEARNED };
}

// ─────────────────────────────────────────────────────────────
// 新排程层（P3）：按《每日学习流程》第 1 节组合五个纯逻辑模块。
// ─────────────────────────────────────────────────────────────

// 每日学习节奏：新字段按 >= 0 判断"已设置"，0 是合法值
export interface DailySettings {
  wordsPerSession: number;
  maxSessionsPerDay: number;
  newWordsPerDay: number;
  phonemeEnabled: boolean;
  phonemesPerDay: number;
  consolidationMode: string;
  consolidationSize: number;
}

export const DEFAULT_WORDS_PER_SESSION: number = 12;
export const DEFAULT_SESSIONS_PER_DAY: number = 24;
export const DEFAULT_NEW_WORDS_PER_DAY: number = 6;
export const DEFAULT_PHONEMES_PER_DAY: number = 3;

// 可调范围的唯一定义处：设置页的加减按钮与 dailySettings 的 clamp 必须同源，
// 否则界面能调、实际被静默改回，用户只会觉得设置不生效。
export const WORDS_PER_SESSION_MIN: number = 6;
export const WORDS_PER_SESSION_MAX: number = 30;
export const SESSIONS_PER_DAY_MIN: number = 1;
export const SESSIONS_PER_DAY_MAX: number = 100;
export const NEW_WORDS_PER_DAY_MIN: number = 0;
export const NEW_WORDS_PER_DAY_MAX: number = 30;
export const PHONEMES_PER_DAY_MIN: number = 0;
export const PHONEMES_PER_DAY_MAX: number = 6;
export const CONSOLIDATION_SIZE_MIN: number = 3;
export const CONSOLIDATION_SIZE_MAX: number = 20;

function clampSetting(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, Math.floor(value)));
}

export function dailySettings(state: AppState, userId: string): DailySettings {
  const user = state.users.find((item: UserProfile) => item.id === userId);
  let words = DEFAULT_WORDS_PER_SESSION;
  let rounds = DEFAULT_SESSIONS_PER_DAY;
  let newWords = DEFAULT_NEW_WORDS_PER_DAY;
  let phonemeEnabled = true;
  let phonemes = DEFAULT_PHONEMES_PER_DAY;
  if (user) {
    // 旧语义里 0 表示未设置；这里按 0 回退默认值
    if (user.wordsPerSession !== undefined && user.wordsPerSession > 0) {
      words = clampSetting(user.wordsPerSession, WORDS_PER_SESSION_MIN, WORDS_PER_SESSION_MAX);
    }
    if (user.maxSessionsPerDay !== undefined && user.maxSessionsPerDay > 0) {
      rounds = clampSetting(user.maxSessionsPerDay, SESSIONS_PER_DAY_MIN, SESSIONS_PER_DAY_MAX);
    }
    if (user.newWordsPerDay !== undefined && user.newWordsPerDay >= 0) {
      newWords = clampSetting(user.newWordsPerDay, NEW_WORDS_PER_DAY_MIN, NEW_WORDS_PER_DAY_MAX);
    }
    if (user.phonemeEnabled !== undefined) {
      phonemeEnabled = user.phonemeEnabled;
    }
    if (user.phonemesPerDay !== undefined && user.phonemesPerDay >= 0) {
      phonemes = clampSetting(user.phonemesPerDay, PHONEMES_PER_DAY_MIN, PHONEMES_PER_DAY_MAX);
    }
  }
  // 巩固范围与数量按用户存：用户没设置过就回退 state.settings 的设备级默认
  const mode = consolidationModeOfUser(state, userId);
  const size = consolidationSizeOfUser(state, userId);
  return {
    wordsPerSession: words,
    maxSessionsPerDay: rounds,
    newWordsPerDay: newWords,
    phonemeEnabled: phonemeEnabled,
    phonemesPerDay: phonemes,
    consolidationMode: mode,
    consolidationSize: size
  };
}

export function dayKeyOf(now: number): string {
  const d = new Date(now);
  const m = d.getMonth() + 1;
  const day = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const dd = day < 10 ? `0${day}` : `${day}`;
  return `${d.getFullYear()}-${mm}-${dd}`;
}

// 巩固链的日期：会话自带就用它，旧会话没带才退回开始那一刻的日期。
// 跨零点开始练习时两者不同，用后者会查不到链（链属于轮次结束那天）。
export function resolveChainDay(quizDay: string | undefined, startedAt: number): string {
  return quizDay !== undefined && quizDay.length > 0 ? quizDay : dayKeyOf(startedAt);
}

export function dayStartOf(now: number): number {
  const d = new Date(now);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

export function dayEndOf(now: number): number {
  const d = new Date(now);
  d.setHours(0, 0, 0, 0);
  return d.getTime() + DAY_MS;
}

// 当天已完成的普通轮数 + 1
export function nextRoundIndex(state: AppState, userId: string, day: string): number {
  return getDayState(state, userId, day).studyRounds + 1;
}

// 尚未学过的词：只在用户当前选中的词库里，从选中单元往下取，
// 选中单元上面的单元一律忽略（用户往回翻不代表要从头再学）。
// 不跳词库：用户选了哪个词库就只学哪个，跨库会让人以为在学别的书。
export function newWordCandidates(state: AppState, userId: string): string[] {
  const keys: string[] = [];
  const collect = (unit: Unit | undefined): void => {
    if (!unit) {
      return;
    }
    for (const spelling of unit.words) {
      const key = normWord(spelling);
      if (keys.includes(key)) {
        continue;
      }
      if (!findEntry(state, spelling)) {
        continue;
      }
      if (itemStateOf(state, userId, key) || graduatedOf(state, userId, key)) {
        continue;
      }
      keys.push(key);
    }
  };
  // 没有游标时退到用户的第一个词库，避免完全取不到新词
  let library = currentLibrary(state, userId);
  if (!library) {
    const libraries = userLibraries(state, userId);
    library = libraries.length > 0 ? libraries[0] : undefined;
  }
  if (!library) {
    collect(currentUnit(state, userId));
    return keys;
  }
  const current = currentUnit(state, userId);
  let start = 0;
  if (current !== undefined) {
    const index = library.units.findIndex((unit: Unit) => unit.id === current.id);
    if (index >= 0) {
      start = index;
    }
  }
  for (let i = start; i < library.units.length; i++) {
    collect(library.units[i]);
  }
  return keys;
}

// 抽卡入口已搬到 logic/RoundPlanner.ets（buildRoundPlan / buildRound）

// 出题题型：取最低分的未通过已启用题型
export function questionTypeFor(
  state: AppState,
  userId: string,
  wordKey: string,
  disabledTypes: string[] = []
): string {
  return pickType(typeScoresOf(state, userId, wordKey), disabledTypes);
}

// 结算入口已搬到 logic/Graduation.ets（settleAndGraduate）

// 第 1 轮结束后生成巩固链；题型在此冻结，恢复会话时不再随机重建
export function startConsolidationAfterRound(
  state: AppState,
  userId: string,
  roundIndex: number,
  roundEndAt: number,
  cards: CardTarget[],
  singleRoundDay: boolean,
  disabledTypes: string[] = [],
  random?: () => number,
  roundDay?: string,
  phonemeType: string = PHONEME_SOUND_TYPE
): ConsolidationChain | null {
  const cfg = dailySettings(state, userId);
  // 完全复习传 0（不截断）；抽查才使用设置的数量
  const size = cfg.consolidationMode === CONSOLIDATION_SAMPLE ? cfg.consolidationSize : 0;
  // 链归属轮开始那天：跨零点结束时用结束日会让链和 session 的 chainDay 对不上
  const day = roundDay !== undefined && roundDay.length > 0 ? roundDay : dayKeyOf(roundEndAt);
  const candidates: ConsolidationItem[] = [];
  const newKeys: string[] = [];
  for (const card of cards) {
    if (card.kind === ItemKind.WORD) {
      candidates.push({ kind: ItemKind.WORD, key: card.key, type: '' });
      const item = itemStateOf(state, userId, card.key);
      if (item && item.createdDay === day) {
        newKeys.push(card.key);
      }
    } else if (card.kind === ItemKind.PHONEME) {
      candidates.push({ kind: ItemKind.PHONEME, key: card.key, type: phonemeType });
    }
  }
  const chain = startConsolidation(
    state,
    userId,
    day,
    roundIndex,
    roundEndAt,
    candidates,
    size,
    newKeys,
    singleRoundDay,
    random
  );
  if (chain !== null) {
    // 抽样后的实际包内做整链均衡；已有链的题型是冻结值，不重新分配
    const used: Map<string, number> = new Map<string, number>();
    for (const item of chain.pack) {
      if (item.kind !== ItemKind.WORD || item.type.length > 0) {
        continue;
      }
      let type = pickRoundType(typeScoresOf(state, userId, item.key), disabledTypes, used,
        random === undefined ? Math.random : random);
      if (type === '') {
        type = 'meaning';
      }
      item.type = type;
      used.set(type, (used.get(type) || 0) + 1);
    }
  }
  return chain;
}

// ─────────────────────────────────────────────────────────────
// 今日指标（视图用）
// ─────────────────────────────────────────────────────────────

// 已进入学习但尚未毕业的词数；item_state 在毕业时删除
export function ungraduatedCount(state: AppState, userId: string): number {
  let count = 0;
  for (const item of state.itemStates) {
    if (item.userId === userId) {
      count += 1;
    }
  }
  return count;
}

// 今日待抽查：未退役且不在重新毕业冷却期内的毕业词
export function spotDueCount(state: AppState, userId: string, now: number): number {
  return spotCandidates(state, userId, now).length;
}

// 单元毕业推进与轮次计数（P4 接线用）
// ─────────────────────────────────────────────────────────────

// 单元内所有词典收录的单词都已毕业；空单元不算完成，避免游标空转
export function isUnitGraduated(state: AppState, userId: string, unit: Unit): boolean {
  let studied = 0;
  for (const spelling of unit.words) {
    if (!findEntry(state, spelling)) {
      continue;
    }
    studied += 1;
    const word = graduatedOf(state, userId, normWord(spelling));
    if (!word || word.graduated !== 1) {
      return false;
    }
  }
  return studied > 0;
}

// 全部单元都已毕业
export function allUnitsGraduated(state: AppState, userId: string): boolean {
  const libs = userLibraries(state, userId);
  if (libs.length === 0) {
    return false;
  }
  for (const library of libs) {
    for (const unit of library.units) {
      if (unit.words.length === 0) {
        continue;
      }
      if (!isUnitGraduated(state, userId, unit)) {
        return false;
      }
    }
  }
  return true;
}

// 新模型下按毕业结果推进游标，取代旧的 review.mastered 判定
export function advanceCursorIfGraduated(state: AppState, userId: string, now: number): void {
  const cursor = ensureCursor(state, userId, now);
  if (!cursor) {
    return;
  }
  let guard = 0;
  while (guard < 500) {
    guard += 1;
    const unit = findUnit(state, userId, cursor.libraryId, cursor.unitId);
    if (!unit) {
      const next = nextUnit(state, userId, cursor.libraryId, cursor.unitId);
      if (!next) {
        return;
      }
      cursor.libraryId = next.libraryId;
      cursor.unitId = next.unitId;
      continue;
    }
    if (!isUnitGraduated(state, userId, unit)) {
      return;
    }
    const next = nextUnit(state, userId, cursor.libraryId, cursor.unitId);
    if (!next) {
      return;
    }
    cursor.libraryId = next.libraryId;
    cursor.unitId = next.unitId;
    cursor.updatedAt = now;
  }
}

// 轮次计数键：用户|日期#轮次#类型#阶段；phase 区分“出题计数”与“完成计数”
export function roundCountKey(userId: string, day: string, roundIndex: number, kind: string,
  phase: string): string {
  return `${userId}|${day}#${roundIndex}#${kind}#${phase}`;
}

function countKeyDayOf(key: string): string {
  const bar = key.indexOf('|');
  const rest = bar < 0 ? key : key.substring(bar + 1);
  const hash = rest.indexOf('#');
  return hash < 0 ? rest : rest.substring(0, hash);
}

// 同一个键只计一次，同时清掉非当天的键
export function claimRoundCount(state: AppState, userId: string, day: string, roundIndex: number,
  kind: string, phase: string): boolean {
  state.countedRounds = state.countedRounds.filter((key: string) => countKeyDayOf(key) === day);
  const key = roundCountKey(userId, day, roundIndex, kind, phase);
  if (state.countedRounds.includes(key)) {
    return false;
  }
  state.countedRounds.push(key);
  return true;
}

// 删档/重置时清掉该用户的计数键
export function dropCountedRoundsOf(state: AppState, userId: string): void {
  state.countedRounds = state.countedRounds.filter((key: string) => !key.startsWith(`${userId}|`));
}
