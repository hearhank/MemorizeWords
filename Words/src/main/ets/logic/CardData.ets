import {
  AppState,
  ChildProfile,
  DayState,
  DictEntry,
  ItemKind,
  Library,
  Unit,
  ipaFor,
  normWord,
  todayKey
} from '../model/Models';
import {
  duePhonemeSymbols,
  dueWordBuckets,
  dueWordCount,
  currentLibrary,
  effectiveSettings,
  findEntry,
  findReview,
  findUnit,
  getCursor,
  streakDays
} from './Scheduler';

export const CARD_STATUS_MISSING: string = 'missing';
export const CARD_STATUS_EMPTY: string = 'empty';
export const CARD_STATUS_DONE: string = 'done';
export const CARD_STATUS_READY: string = 'ready';

// 服务卡片只读这份快照，不解析完整存档
export interface CardSnapshot {
  status: string;
  childName: string;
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
  // 图表卡：16 段到期数量，逗号分隔，依次为已逾期、今天、+1..+14 天
  buckets: string;
  // 图表卡统计范围，与图表页默认的当前词库保持一致
  libraryName: string;
  // 卡片进程没有 AppStore，界面语言随快照一起带过去
  uiLanguage: string;
}

export function emptyCardSnapshot(language: string = 'en'): CardSnapshot {
  return {
    status: CARD_STATUS_MISSING,
    childName: '',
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
    buckets: '',
    libraryName: '',
    uiLanguage: language
  };
}

export function buildCardSnapshot(state: AppState, now: number = Date.now()): CardSnapshot {
  return buildCardSnapshotFor(state, state.activeChildId, now);
}

// 卡片可以绑定到指定孩子；未绑定时传当前孩子
export function buildCardSnapshotFor(state: AppState, childId: string, now: number = Date.now()): CardSnapshot {
  const child: ChildProfile | undefined =
    state.children.find((c: ChildProfile) => c.id === childId);
  if (!child) {
    return emptyCardSnapshot(state.settings.uiLanguage);
  }
  const config = effectiveSettings(state, child.id);
  const date = todayKey();
  const day: DayState | undefined =
    state.days.find((d: DayState) => d.key === `${child.id}|${date}`);
  const rounds = day ? day.rounds : 0;
  const maxRounds = config.maxSessionsPerDay;
  const hasLibrary = state.libraries.some((l: Library) => l.childId === child.id);
  const due = dueWordCount(state, child.id, now) + duePhonemeSymbols(state, child.id, now).length;

  // 当前单元里还没学过、且词库中有释义的词，作为卡片上的 new
  let newCount = 0;
  const cursor = getCursor(state, child.id);
  const unit: Unit | undefined =
    cursor ? findUnit(state, child.id, cursor.libraryId, cursor.unitId) : undefined;
  if (unit) {
    for (const spelling of unit.words) {
      const key = normWord(spelling);
      if (!findReview(state, child.id, ItemKind.WORD, key) && findEntry(state, spelling)) {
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
  const daily = pickDailyWord(state, child.id, date);
  const library = currentLibrary(state, child.id);
  const libraryIds: string[] = library ? [library.id] : [];
  const buckets = dueWordBuckets(state, child.id, libraryIds, now);
  const counts: number[] = [];
  for (const bucket of buckets) {
    counts.push(bucket.length);
  }

  return {
    status: status,
    childName: child.name,
    due: due,
    newCount: newCount,
    rounds: rounds,
    maxRounds: maxRounds,
    progress: progress,
    streak: streakDays(state, child.id),
    wordKey: daily ? normWord(daily.word) : '',
    word: daily ? daily.word : '',
    ipa: daily ? ipaFor(daily, config.ipaAccent) : '',
    pos: daily ? daily.pos : '',
    meaning: daily ? clip(daily.meaning, 72) : '',
    buckets: counts.join(','),
    libraryName: library ? library.name : '',
    uiLanguage: config.uiLanguage
  };
}

// 每日一词：优先当前单元，取不到时退回该孩子其他单元；按日期哈希固定当天结果
function pickDailyWord(state: AppState, childId: string, date: string): DictEntry | undefined {
  const cursor = getCursor(state, childId);
  const unit: Unit | undefined =
    cursor ? findUnit(state, childId, cursor.libraryId, cursor.unitId) : undefined;
  const spellings: string[] = [];
  if (unit) {
    for (const spelling of unit.words) {
      spellings.push(spelling);
    }
  }
  if (spellings.length === 0) {
    for (const library of state.libraries) {
      if (library.childId !== childId) {
        continue;
      }
      for (const item of library.units) {
        for (const spelling of item.words) {
          spellings.push(spelling);
        }
      }
    }
  }
  const entries: DictEntry[] = [];
  for (const spelling of spellings) {
    const entry = findEntry(state, spelling);
    if (entry) {
      entries.push(entry);
    }
  }
  if (entries.length === 0) {
    return undefined;
  }
  const seed = `${childId}|${date}`;
  let hash = 0;
  for (let i = 0; i < seed.length; i++) {
    hash = (hash * 31 + seed.charCodeAt(i)) % 100000007;
  }
  return entries[hash % entries.length];
}

function clip(text: string, max: number): string {
  if (text.length <= max) {
    return text;
  }
  return `${text.substring(0, max - 3)}...`;
}
