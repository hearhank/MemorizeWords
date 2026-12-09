import {
  AppMessage, AppState, ConsolidationChain, Cursor, DayScore, DayState, DictEntry, GraduatedWord,
  ItemState, Library, PhonemeState, RoundLog, Settings, SpecQueueItem, TypeScore, UserProfile,
  copySettings, normWord
} from '../model/Models';

// 分区备份：一个 zip 里按“系统词库 / 用户词库 / 用户信息 / 通用配置”各存一份，
// 导出选域，导入按压缩包里实际存在的文件决定可选域。
export const BUNDLE_APP: string = 'memorize-bundle';
export const BUNDLE_VERSION: number = 1;

export const DOMAIN_DICTIONARY: string = 'dictionary';
export const DOMAIN_USERWORDS: string = 'userwords';
export const DOMAIN_USERS: string = 'users';
export const DOMAIN_SETTINGS: string = 'settings';

export const FILE_DICTIONARY: string = 'dictionary.json';
export const FILE_USERWORDS: string = 'userwords.json';
export const FILE_USERS: string = 'users.json';
export const FILE_SETTINGS: string = 'settings.json';
export const FILE_MANIFEST: string = 'manifest.json';
// 用户下载的真人发音，与 userwords.json 同属用户词库
export const DIR_AUDIO: string = 'audio';

export interface BundleManifest {
  app: string;
  version: number;
  exportedAt: number;
  domains: string[];
}

export interface DictionaryBundle {
  version: number;
  exportedAt: number;
  // 只含随包词条，用户词在 userwords 里另存
  entries: DictEntry[];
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
  // 音频文件名清单（就是单词或短语的小写形式 + .mp3），文件本体在 audio/ 目录
  audio: string[];
}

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
}

export function fileForDomain(domain: string): string {
  if (domain === DOMAIN_DICTIONARY) {
    return FILE_DICTIONARY;
  }
  if (domain === DOMAIN_USERWORDS) {
    return FILE_USERWORDS;
  }
  if (domain === DOMAIN_USERS) {
    return FILE_USERS;
  }
  return FILE_SETTINGS;
}

export function domainForFile(file: string): string {
  if (file === FILE_DICTIONARY) {
    return DOMAIN_DICTIONARY;
  }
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

// 按压缩包里实际存在的文件名推断可选域，不依赖 manifest 是否完整
export function domainsFromFiles(files: string[]): string[] {
  const found: string[] = [];
  for (const name of files) {
    const domain = domainForFile(name);
    if (domain.length > 0 && !found.includes(domain)) {
      found.push(domain);
    }
  }
  return found;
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

export function sliceDictionary(state: AppState, now: number): DictionaryBundle {
  return {
    version: BUNDLE_VERSION,
    exportedAt: now,
    entries: state.dictionary.filter((entry: DictEntry) => entry.builtin)
  };
}

export function sliceUserWords(state: AppState, now: number, audio: string[]): UserWordsBundle {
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
    specSeed: state.specSeed,
    audio: audio.slice()
  };
}

export function sliceUsers(state: AppState, now: number): UsersBundle {
  return {
    version: BUNDLE_VERSION,
    exportedAt: now,
    users: state.users.slice(),
    activeUserId: state.activeUserId,
    parentPin: state.parentPin,
    libraries: state.libraries.slice(),
    itemStates: state.itemStates.slice(),
    typeScores: state.typeScores.slice(),
    graduatedWords: state.graduatedWords.slice(),
    phonemeStates: state.phonemeStates.slice(),
    dayScores: state.dayScores.slice(),
    days: state.days.slice(),
    consolidation: state.consolidation.slice(),
    roundLogs: state.roundLogs.slice(),
    cursors: state.cursors.slice()
  };
}

export function sliceSettings(state: AppState, now: number): SettingsBundle {
  return {
    version: BUNDLE_VERSION,
    exportedAt: now,
    settings: copySettings(state.settings),
    messages: state.messages.slice(),
    milestones: state.milestones.slice()
  };
}

// 导入系统词库：只替换随包词条，本地用户词原样保留
export function applyDictionary(state: AppState, bundle: DictionaryBundle): void {
  const userEntries = state.dictionary.filter((entry: DictEntry) => !entry.builtin);
  const restored = bundle.entries.filter((entry: DictEntry) => entry.builtin);
  state.dictionary = restored.concat(userEntries);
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
