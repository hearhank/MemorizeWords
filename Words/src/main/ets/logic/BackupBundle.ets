import {
  AppMessage, AppState, ConsolidationChain, Cursor, DayScore, DayState, DictEntry, GraduatedWord,
  ItemState, Library, PhonemeState, RoundLog, Settings, SpecQueueItem, TypeScore, UserProfile,
  copySettings, normWord
} from '../model/Models';

// 分区备份：zip 里只有「用户词库 / 用户信息 / 通用配置」三部分。
// 系统词库（随包词条）与已下载音频不再备份：词条随包装机就有，音频体积大且可重新下载。
// 用户信息按用户拆成单独文件，文件名就是用户名，便于单个用户迁移与查看。
export const BUNDLE_APP: string = 'memorize-bundle';
export const BUNDLE_VERSION: number = 1;

export const DOMAIN_USERWORDS: string = 'userwords';
export const DOMAIN_USERS: string = 'users';
export const DOMAIN_SETTINGS: string = 'settings';

export const FILE_USERWORDS: string = 'userwords.json';
export const FILE_SETTINGS: string = 'settings.json';
export const FILE_MANIFEST: string = 'manifest.json';
// 旧版的单文件用户信息：只在导入老备份时认得，导出不再生成
export const FILE_USERS: string = 'users.json';
// 每个用户一个文件，放这个子目录，文件名是用户名
export const DIR_USER_FILES: string = 'users';
const USER_FILE_SUFFIX: string = '.json';

export interface BundleManifest {
  app: string;
  version: number;
  exportedAt: number;
  domains: string[];
}

export interface UserWordsBundle {
  version: number;
  exportedAt: number;
  // 用户通过在线添加等方式新增的词（builtin 为 false）
  entries: DictEntry[];
  // 对系统词条的编辑副本；存在时界面显示它，不存在才回落到系统词条
  edits: DictEntry[];
  cleanupDone: string[];
  ipaReviewed: string[];
  calibrateSkipped: string[];
  // 合并进系统词库的词：导入后这些词不必再校准
  mergedWords: string[];
  frozenWords: string[];
  specQueue: SpecQueueItem[];
  specSeed: string;
}

// 一个用户的完整数据：档案与个人配置在 user 里，其余按 userId 关联
export interface UserBundle {
  version: number;
  exportedAt: number;
  user: UserProfile;
  libraries: Library[];
  itemStates: ItemState[];
  typeScores: TypeScore[];
  graduatedWords: GraduatedWord[];
  phonemeStates: PhonemeState[];
  dayScores: DayScore[];
  days: DayState[];
  consolidation: ConsolidationChain[];
  roundLogs: RoundLog[];
  cursors: Cursor[];
}

// 旧版单文件用户信息：只用于导入老备份
export interface UsersBundle {
  version: number;
  exportedAt: number;
  users: UserProfile[];
  activeUserId: string;
  parentPin: string;
  libraries: Library[];
  itemStates: ItemState[];
  typeScores: TypeScore[];
  graduatedWords: GraduatedWord[];
  phonemeStates: PhonemeState[];
  dayScores: DayScore[];
  days: DayState[];
  consolidation: ConsolidationChain[];
  roundLogs: RoundLog[];
  cursors: Cursor[];
}

export interface SettingsBundle {
  version: number;
  exportedAt: number;
  settings: Settings;
  messages: AppMessage[];
  milestones: string[];
  // 界面上「当前用户」随通用配置一起存；家长密码不进备份（导出置空，还原时缺省不动）
  activeUserId?: string;
  parentPin?: string;
}

export function domainForFile(file: string): string {
  if (file === FILE_USERWORDS) {
    return DOMAIN_USERWORDS;
  }
  if (file === FILE_USERS) {
    return DOMAIN_USERS;
  }
  if (file === FILE_SETTINGS) {
    return DOMAIN_SETTINGS;
  }
  return '';
}

// 压缩包内的相对路径是否是一个「按用户名命名」的用户文件
export function isUserFilePath(rel: string): boolean {
  return rel.indexOf(`${DIR_USER_FILES}/`) >= 0 && rel.endsWith(USER_FILE_SUFFIX);
}

// 用户文件名 → 用户名：只去扩展名，路径前缀不影响（zip 内层级由系统决定）
export function userNameOfFile(rel: string): string {
  const at = rel.lastIndexOf('/');
  const base = at < 0 ? rel : rel.substring(at + 1);
  return base.substring(0, base.length - USER_FILE_SUFFIX.length);
}

// 用户名 → 文件名：去掉路径分隔符等文件系统不接受的字符，空名留个兜底
export function cleanUserFileName(name: string): string {
  const trimmed = name.trim();
  const replaced = trimmed.replace(/[\\/:*?"<>|]/g, '_');
  return replaced.length > 0 ? replaced : 'user';
}

// 按压缩包里实际存在的文件推断可选域，不依赖 manifest 是否完整。
// zip 内层级由系统决定，固定文件按文件名比对，用户文件按 users/ 目录识别。
export function domainsFromFiles(files: string[]): string[] {
  const found: string[] = [];
  for (const rel of files) {
    const domain = isUserFilePath(rel) ? DOMAIN_USERS : domainForFile(baseNameOf(rel));
    if (domain.length > 0 && !found.includes(domain)) {
      found.push(domain);
    }
  }
  return found;
}

function baseNameOf(rel: string): string {
  const at = rel.lastIndexOf('/');
  return at < 0 ? rel : rel.substring(at + 1);
}

export function buildManifest(domains: string[], now: number): BundleManifest {
  return { app: BUNDLE_APP, version: BUNDLE_VERSION, exportedAt: now, domains: domains.slice() };
}

export function parseManifest(text: string): BundleManifest | null {
  try {
    const raw = JSON.parse(text) as BundleManifest;
    if (raw.app !== BUNDLE_APP || !Array.isArray(raw.domains)) {
      return null;
    }
    return raw;
  } catch (error) {
    return null;
  }
}

export function sliceUserWords(state: AppState, now: number): UserWordsBundle {
  return {
    version: BUNDLE_VERSION,
    exportedAt: now,
    entries: state.dictionary.filter((entry: DictEntry) => !entry.builtin),
    edits: state.dictionaryEdits.slice(),
    cleanupDone: state.cleanupDone.slice(),
    ipaReviewed: state.ipaReviewed.slice(),
    calibrateSkipped: state.calibrateSkipped.slice(),
    mergedWords: state.mergedWords.slice(),
    frozenWords: state.frozenWords.slice(),
    specQueue: state.specQueue.slice(),
    specSeed: state.specSeed
  };
}

// 一个用户的全部数据：档案、学习词库、进度、当日与历史记录
export function sliceUser(state: AppState, user: UserProfile, now: number): UserBundle {
  const id = user.id;
  return {
    version: BUNDLE_VERSION,
    exportedAt: now,
    user: copyUser(user, id),
    libraries: state.libraries.filter((row: Library) => row.userId === id),
    itemStates: state.itemStates.filter((row: ItemState) => row.userId === id),
    typeScores: state.typeScores.filter((row: TypeScore) => row.userId === id),
    graduatedWords: state.graduatedWords.filter((row: GraduatedWord) => row.userId === id),
    phonemeStates: state.phonemeStates.filter((row: PhonemeState) => row.userId === id),
    dayScores: state.dayScores.filter((row: DayScore) => row.userId === id),
    days: state.days.filter((row: DayState) => row.userId === id),
    consolidation: state.consolidation.filter((row: ConsolidationChain) => row.userId === id),
    roundLogs: state.roundLogs.filter((row: RoundLog) => row.userId === id),
    cursors: state.cursors.filter((row: Cursor) => row.userId === id)
  };
}

export function sliceSettings(state: AppState, now: number): SettingsBundle {
  return {
    version: BUNDLE_VERSION,
    exportedAt: now,
    settings: copySettings(state.settings),
    messages: state.messages.slice(),
    milestones: state.milestones.slice(),
    activeUserId: state.activeUserId,
    // 家长密码不写进备份：备份文件会被导出到用户自选位置，明文密码跟着走就是泄露
    parentPin: ''
  };
}

// 导入用户词库：只替换用户词与编辑副本，系统词条原样保留
export function applyUserWords(state: AppState, bundle: UserWordsBundle): void {
  const builtinEntries = state.dictionary.filter((entry: DictEntry) => entry.builtin);
  const userEntries = bundle.entries.filter((entry: DictEntry) => !entry.builtin);
  state.dictionary = builtinEntries.concat(userEntries);
  state.dictionaryEdits = bundle.edits.slice();
  state.cleanupDone = bundle.cleanupDone.slice();
  state.ipaReviewed = bundle.ipaReviewed.slice();
  state.calibrateSkipped = bundle.calibrateSkipped.slice();
  state.mergedWords = bundle.mergedWords === undefined ? [] : bundle.mergedWords.slice();
  state.frozenWords = bundle.frozenWords.slice();
  state.specQueue = bundle.specQueue.slice();
  state.specSeed = bundle.specSeed;
}

// 导入一个用户的文件：同名用户就地覆盖（沿用本地 id，当前用户等引用不断），
// 没有同名用户就新建；本人的旧数据先整体清掉，避免旧进度与新数据混在一起。
// 返回该用户在本地使用的 id。
export function applyUserBundle(state: AppState, bundle: UserBundle): string {
  const incoming = bundle.user;
  const name = incoming === undefined || incoming.name === undefined ? '' : incoming.name.trim();
  const existing = state.users.find((user: UserProfile) => user.name.trim() === name);
  const id = existing !== undefined ? existing.id : freeUserId(state, incoming.id);
  removeUserData(state, id);
  state.users = state.users.filter((user: UserProfile) => user.id !== id);
  state.users.push(copyUser(incoming, id));
  for (const row of bundle.libraries) {
    row.userId = id;
    state.libraries.push(row);
  }
  for (const row of bundle.itemStates) {
    row.userId = id;
    state.itemStates.push(row);
  }
  for (const row of bundle.typeScores) {
    row.userId = id;
    state.typeScores.push(row);
  }
  for (const row of bundle.graduatedWords) {
    row.userId = id;
    state.graduatedWords.push(row);
  }
  for (const row of bundle.phonemeStates) {
    row.userId = id;
    state.phonemeStates.push(row);
  }
  for (const row of bundle.dayScores) {
    row.userId = id;
    state.dayScores.push(row);
  }
  for (const row of bundle.days) {
    row.userId = id;
    // 当日行的主键带 userId，换 id 时必须一起改
    row.key = `${id}|${row.date}`;
    state.days.push(row);
  }
  for (const row of bundle.consolidation) {
    row.userId = id;
    state.consolidation.push(row);
  }
  for (const row of bundle.roundLogs) {
    row.userId = id;
    row.id = `${id}|${row.startedAt}`;
    state.roundLogs.push(row);
  }
  for (const row of bundle.cursors) {
    row.userId = id;
    state.cursors.push(row);
  }
  return id;
}

// 旧版单文件用户信息：整份覆盖，只给老备份用
export function applyUsers(state: AppState, bundle: UsersBundle): void {
  state.users = bundle.users.slice();
  state.activeUserId = bundle.activeUserId;
  state.parentPin = bundle.parentPin;
  state.libraries = bundle.libraries.slice();
  state.itemStates = bundle.itemStates.slice();
  state.typeScores = bundle.typeScores.slice();
  state.graduatedWords = bundle.graduatedWords.slice();
  state.phonemeStates = bundle.phonemeStates.slice();
  state.dayScores = bundle.dayScores.slice();
  state.days = bundle.days.slice();
  state.consolidation = bundle.consolidation.slice();
  state.roundLogs = bundle.roundLogs.slice();
  state.cursors = bundle.cursors.slice();
}

export function applySettings(state: AppState, bundle: SettingsBundle): void {
  state.settings = copySettings(bundle.settings);
  state.messages = bundle.messages.slice();
  state.milestones = bundle.milestones.slice();
  // 老备份没有这一项，缺省时保留本地的当前用户
  if (bundle.activeUserId !== undefined && bundle.activeUserId.length > 0) {
    state.activeUserId = bundle.activeUserId;
  }
  // 密码不进备份（导出时置空），还原时只在备份里确实带了密码时才覆盖本地
  if (bundle.parentPin !== undefined && bundle.parentPin.length > 0) {
    state.parentPin = bundle.parentPin;
  }
}

function copyUser(user: UserProfile, id: string): UserProfile {
  const copy: UserProfile = {
    id: id,
    name: user.name,
    color: user.color,
    createdAt: user.createdAt
  };
  if (user.wordsPerSession !== undefined) {
    copy.wordsPerSession = user.wordsPerSession;
  }
  if (user.maxSessionsPerDay !== undefined) {
    copy.maxSessionsPerDay = user.maxSessionsPerDay;
  }
  if (user.newWordsPerDay !== undefined) {
    copy.newWordsPerDay = user.newWordsPerDay;
  }
  if (user.phonemeEnabled !== undefined) {
    copy.phonemeEnabled = user.phonemeEnabled;
  }
  if (user.phonemesPerDay !== undefined) {
    copy.phonemesPerDay = user.phonemesPerDay;
  }
  if (user.recallSeconds !== undefined) {
    copy.recallSeconds = user.recallSeconds;
  }
  if (user.ttsRate !== undefined) {
    copy.ttsRate = user.ttsRate;
  }
  if (user.ttsPerson !== undefined) {
    copy.ttsPerson = user.ttsPerson;
  }
  if (user.pinnedWords !== undefined) {
    copy.pinnedWords = user.pinnedWords.slice();
  }
  return copy;
}

// 备份里带来的 id 可能和本地别的用户撞车，撞了就换个没被占用的
function freeUserId(state: AppState, wanted: string): string {
  const base = wanted === undefined || wanted.length === 0 ? 'user' : wanted;
  if (!state.users.some((user: UserProfile) => user.id === base)) {
    return base;
  }
  let n = 2;
  while (state.users.some((user: UserProfile) => user.id === `${base}-${n}`)) {
    n += 1;
  }
  return `${base}-${n}`;
}

// 清掉某个用户在各表里的行（用户档案由调用方处理）
function removeUserData(state: AppState, id: string): void {
  state.libraries = state.libraries.filter((row: Library) => row.userId !== id);
  state.itemStates = state.itemStates.filter((row: ItemState) => row.userId !== id);
  state.typeScores = state.typeScores.filter((row: TypeScore) => row.userId !== id);
  state.graduatedWords = state.graduatedWords.filter((row: GraduatedWord) => row.userId !== id);
  state.phonemeStates = state.phonemeStates.filter((row: PhonemeState) => row.userId !== id);
  state.dayScores = state.dayScores.filter((row: DayScore) => row.userId !== id);
  state.days = state.days.filter((row: DayState) => row.userId !== id);
  state.consolidation = state.consolidation.filter((row: ConsolidationChain) => row.userId !== id);
  state.roundLogs = state.roundLogs.filter((row: RoundLog) => row.userId !== id);
  state.cursors = state.cursors.filter((row: Cursor) => row.userId !== id);
}

// 合并：把用户词库的编辑固化到系统词条上，并记进 mergedWords（内容已确认，校准页不必再比对）。
// 修改副本必须留在 dictionaryEdits 里：内置词条以随包 JSON 为准且不入库，
// 副本是它唯一的持久化载体，清掉的话下次启动就被随包数据覆盖回去了。
// 用户自建词条本来就入库，合并时只需要打标记。
export function mergeUserWordsIntoSystem(state: AppState): void {
  if (state.mergedWords === undefined) {
    state.mergedWords = [];
  }
  const byOrigin = new Map<string, DictEntry>();
  for (const edit of state.dictionaryEdits) {
    const key = normWord(edit.origin === undefined ? edit.word : edit.origin);
    if (key.length > 0) {
      byOrigin.set(key, edit);
    }
  }
  const next: DictEntry[] = [];
  for (const entry of state.dictionary) {
    const key = normWord(entry.word);
    const override = entry.builtin ? byOrigin.get(key) : undefined;
    if (override === undefined) {
      next.push(entry);
      // 用户自建词条也属于用户词库：合并后同样不必校准
      if (!entry.builtin) {
        markMerged(state, key);
      }
      continue;
    }
    next.push({
      word: entry.word,
      ipa: override.ipa,
      ipaUs: override.ipaUs,
      pos: override.pos,
      meaning: override.meaning,
      meaningCn: override.meaningCn,
      example: override.example,
      builtin: true,
      level: entry.level
    });
    markMerged(state, key);
    byOrigin.delete(key);
  }
  state.dictionary = next;
}

function markMerged(state: AppState, key: string): void {
  if (key.length === 0) {
    return;
  }
  if (!state.mergedWords.some((w: string) => normWord(w) === key)) {
    state.mergedWords.push(key);
  }
}
