import {
  AppState,
  UserProfile,
  DayState,
  Library,
  Settings,
  Unit,
  GraduatedWord,
  ipaFor,
  normWord,
  todayKey
} from '../model/Models';
import {
  currentLibrary,
  effectiveSettings,
  findEntry,
  findUnit,
  getCursor,
  spotDueCount,
  streakDays,
  ungraduatedCount
} from './Scheduler';
import { graduatedOf, itemStateOf } from './Score';
import { pendingProgressSpread } from './TodayPool';
import { displayIpa } from '../data/PhonemeData';

export const CARD_STATUS_MISSING: string = 'missing';
export const CARD_STATUS_EMPTY: string = 'empty';
export const CARD_STATUS_DONE: string = 'done';
export const CARD_STATUS_READY: string = 'ready';

// 单词卡轮播用的精简词条，随快照写入文件，卡片进程直接读取展示
export interface CardWord {
  w: string;
  i: string;
  p: string;
  m: string;
}

// 服务卡片只读这份快照，不解析完整存档
export interface CardSnapshot {
  status: string;
  userName: string;
  due: number;
  newCount: number;
  rounds: number;
  maxRounds: number;
  progress: number;
  streak: number;
  // 每日一词卡：显示用单词、音标、词性与一行释义
  wordKey: string;
  word: string;
  ipa: string;
  pos: string;
  meaning: string;
  // 单词卡轮播：本轮单词列表与轮播标识（单元或每轮词数变化时从头开始）
  wordsJson: string;
  rotationKey: string;
  // 图表卡：三段进度，依次为未毕业、将毕业、已毕业
  buckets: string;
  // 图表卡统计范围，与图表页默认的当前词库保持一致
  libraryName: string;
  // 卡片进程没有 AppStore，界面语言随快照一起带过去
  uiLanguage: string;
}

export function emptyCardSnapshot(language: string = 'en'): CardSnapshot {
  return {
    status: CARD_STATUS_MISSING,
    userName: '',
    due: 0,
    newCount: 0,
    rounds: 0,
    maxRounds: 0,
    progress: 0,
    streak: 0,
    wordKey: '',
    word: '',
    ipa: '',
    pos: '',
    meaning: '',
    wordsJson: '',
    rotationKey: '',
    buckets: '',
    libraryName: '',
    uiLanguage: language
  };
}

export function buildCardSnapshot(state: AppState, now: number = Date.now()): CardSnapshot {
  return buildCardSnapshotFor(state, state.activeUserId, now);
}

// 卡片可以绑定到指定用户；未绑定时传当前用户
export function buildCardSnapshotFor(state: AppState, userId: string, now: number = Date.now()): CardSnapshot {
  const user: UserProfile | undefined =
    state.users.find((c: UserProfile) => c.id === userId);
  if (!user) {
    return emptyCardSnapshot(state.settings.uiLanguage);
  }
  const config = effectiveSettings(state, user.id);
  const date = todayKey();
  const day: DayState | undefined =
    state.days.find((d: DayState) => d.key === `${user.id}|${date}`);
  // 每日上限只约束普通轮；rounds 还包含巩固轮，进度按 studyRounds 计算
  const rounds = day ? day.studyRounds : 0;
  const maxRounds = config.maxSessionsPerDay;
  const hasLibrary = state.libraries.some((l: Library) => l.userId === user.id);
  const due = ungraduatedCount(state, user.id) + spotDueCount(state, user.id, now);

  // 当前单元里还没学过、且词库中有释义的词，作为卡片上的 new
  let newCount = 0;
  const cursor = getCursor(state, user.id);
  const unit: Unit | undefined =
    cursor ? findUnit(state, user.id, cursor.libraryId, cursor.unitId) : undefined;
  if (unit) {
    for (const spelling of unit.words) {
      const key = normWord(spelling);
      if (!itemStateOf(state, user.id, key) && !graduatedOf(state, user.id, key) &&
        findEntry(state, spelling)) {
        newCount += 1;
      }
    }
  }

  let status = CARD_STATUS_READY;
  if (!hasLibrary) {
    status = CARD_STATUS_EMPTY;
  } else if (rounds >= maxRounds) {
    status = CARD_STATUS_DONE;
  }
  const progress = maxRounds > 0 ? Math.min(100, Math.round((rounds / maxRounds) * 100)) : 0;
  // 单词卡展示本轮词表（数量取“每轮学习单词个数”），由卡片进程按小时轮播
  const words = roundWordEntries(state, user.id, config);
  const first: CardWord | undefined = words.length > 0 ? words[0] : undefined;
  const library = currentLibrary(state, user.id);
  let graduated = 0;
  for (const word of state.graduatedWords) {
    if (word.userId === user.id && word.graduated === 1) {
      graduated += 1;
    }
  }
  const counts: number[] = [
    ungraduatedCount(state, user.id),
    // 与首页同一口径：题型全过且只剩最后一个自然日，不再用旧的「待满日」
    pendingProgressSpread(state, user.id, state.disabledQuizTypes, todayKey()).nearing,
    graduated
  ];

  return {
    status: status,
    userName: user.name,
    due: due,
    newCount: newCount,
    rounds: rounds,
    maxRounds: maxRounds,
    progress: progress,
    streak: streakDays(state, user.id),
    wordKey: first ? normWord(first.w) : '',
    word: first ? first.w : '',
    ipa: first ? first.i : '',
    pos: first ? first.p : '',
    meaning: first ? clip(first.m, 72) : '',
    wordsJson: JSON.stringify(words),
    rotationKey: `${user.id}|${cursor ? cursor.libraryId : ''}|${cursor ? cursor.unitId : ''}|` +
      `${Math.max(1, config.wordsPerSession)}`,
    buckets: counts.join(','),
    libraryName: library ? library.name : '',
    uiLanguage: config.uiLanguage
  };
}

// 服务卡片点开时展示的本轮词表，与服务卡片轮播的是同一组单词
export function cardRoundWords(state: AppState, userId: string): CardWord[] {
  return roundWordEntries(state, userId, effectiveSettings(state, userId));
}

// 本轮词表：当前单元按顺序取词，从第一个未掌握的词开始循环，数量为每轮学习个数
function roundWordEntries(state: AppState, userId: string, config: Settings): CardWord[] {
  const limit = Math.max(1, config.wordsPerSession);
  const spellings: string[] = [];
  const cursor = getCursor(state, userId);
  const unit: Unit | undefined =
    cursor ? findUnit(state, userId, cursor.libraryId, cursor.unitId) : undefined;
  if (unit) {
    for (const spelling of unit.words) {
      spellings.push(spelling);
    }
  } else {
    for (const library of state.libraries) {
      if (library.userId !== userId) {
        continue;
      }
      for (const item of library.units) {
        for (const spelling of item.words) {
          spellings.push(spelling);
        }
      }
    }
  }
  const entries: CardWord[] = [];
  const keys: string[] = [];
  for (const spelling of spellings) {
    const entry = findEntry(state, spelling);
    if (!entry) {
      continue;
    }
    const key = normWord(entry.word);
    if (keys.includes(key)) {
      continue;
    }
    keys.push(key);
    entries.push({ w: entry.word, i: displayIpa(ipaFor(entry, config.ipaAccent)), p: entry.pos, m: entry.meaning });
  }
  if (entries.length === 0) {
    return [];
  }
  let start = 0;
  for (let i = 0; i < entries.length; i++) {
    const word: GraduatedWord | undefined = graduatedOf(state, userId, normWord(entries[i].w));
    if (!word || word.graduated !== 1) {
      start = i;
      break;
    }
  }
  const out: CardWord[] = [];
  const count = Math.min(limit, entries.length);
  for (let i = 0; i < count; i++) {
    out.push(entries[(start + i) % entries.length]);
  }
  return out;
}

function clip(text: string, max: number): string {
  if (text.length <= max) {
    return text;
  }
  return `${text.substring(0, max - 3)}...`;
}
