// 需要增量同步的数据域；只有被标记的域才会在 flush 时比对并写库
// 纯数据结构（不依赖 ArkData），便于在无设备的本地单测中验证脏标记语义
export interface DirtyFlags {
  dictionary: boolean;
  dictionaryEdits: boolean;
  libraries: boolean;
  users: boolean;
  itemStates: boolean;
  typeScores: boolean;
  graduatedWords: boolean;
  phonemeStates: boolean;
  dayScores: boolean;
  days: boolean;
  rounds: boolean;
  cursors: boolean;
  messages: boolean;
  meta: boolean;
  cleanup: boolean;
  milestones: boolean;
}

export function emptyDirty(): DirtyFlags {
  return {
    dictionary: false,
    dictionaryEdits: false,
    libraries: false,
    users: false,
    itemStates: false,
    typeScores: false,
    graduatedWords: false,
    phonemeStates: false,
    dayScores: false,
    days: false,
    rounds: false,
    cursors: false,
    messages: false,
    meta: false,
    cleanup: false,
    milestones: false
  };
}

export function allDirty(): DirtyFlags {
  return {
    dictionary: true,
    dictionaryEdits: true,
    libraries: true,
    users: true,
    itemStates: true,
    typeScores: true,
    graduatedWords: true,
    phonemeStates: true,
    dayScores: true,
    days: true,
    rounds: true,
    cursors: true,
    messages: true,
    meta: true,
    cleanup: true,
    milestones: true
  };
}

// 逐域复制：flush 开始时取副本，写库期间的新修改留在原对象里，互不覆盖
export function copyDirty(source: DirtyFlags): DirtyFlags {
  return {
    dictionary: source.dictionary,
    dictionaryEdits: source.dictionaryEdits,
    libraries: source.libraries,
    users: source.users,
    itemStates: source.itemStates,
    typeScores: source.typeScores,
    graduatedWords: source.graduatedWords,
    phonemeStates: source.phonemeStates,
    dayScores: source.dayScores,
    days: source.days,
    rounds: source.rounds,
    cursors: source.cursors,
    messages: source.messages,
    meta: source.meta,
    cleanup: source.cleanup,
    milestones: source.milestones
  };
}

// 把 source 中为 true 的域并入 target，用于写库失败后回填脏标记
export function mergeDirty(target: DirtyFlags, source: DirtyFlags): void {
  target.dictionary = target.dictionary || source.dictionary;
  target.dictionaryEdits = target.dictionaryEdits || source.dictionaryEdits;
  target.libraries = target.libraries || source.libraries;
  target.users = target.users || source.users;
  target.itemStates = target.itemStates || source.itemStates;
  target.typeScores = target.typeScores || source.typeScores;
  target.graduatedWords = target.graduatedWords || source.graduatedWords;
  target.phonemeStates = target.phonemeStates || source.phonemeStates;
  target.dayScores = target.dayScores || source.dayScores;
  target.days = target.days || source.days;
  target.rounds = target.rounds || source.rounds;
  target.cursors = target.cursors || source.cursors;
  target.messages = target.messages || source.messages;
  target.meta = target.meta || source.meta;
  target.cleanup = target.cleanup || source.cleanup;
  target.milestones = target.milestones || source.milestones;
}
