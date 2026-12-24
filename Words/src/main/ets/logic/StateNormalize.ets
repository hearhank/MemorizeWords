import { AppState, DEFAULT_PARENT_PIN, RoundLog, accentOf, defaultSettings, normWord } from '../model/Models';
import { ALL_QUIZ_TYPES, PHONEME_SHADOW_TYPE, WORD_SHADOW_TYPE } from './Score';

export const STATE_VERSION: number = 5;

// 兼容旧版本存档：补齐缺失字段与默认值，保证后续逻辑不必到处判空
export function normalizeState(raw: AppState): AppState {
  const state = raw;
  const oldVersion = state.version === undefined || state.version <= 0 ? 1 : state.version;
  if (!state.version) {
    state.version = 1;
  }
  state.version = STATE_VERSION;
  if (!state.users) {
    state.users = [];
  }
  if (!state.dictionary) {
    state.dictionary = [];
  }
  // 旧存档没有题型分值表：按空表处理，取值时回退默认分
  if (state.quizPoints === undefined || state.quizPoints === null) {
    state.quizPoints = {};
  }
  if (!state.dictionaryEdits) {
    state.dictionaryEdits = [];
  }
  if (!state.cleanupDone) {
    state.cleanupDone = [];
  }
  if (!state.ipaReviewed) {
    state.ipaReviewed = [];
  }
  if (!state.calibrateSkipped) {
    state.calibrateSkipped = [];
  }
  if (!state.frozenWords) {
    state.frozenWords = [];
  }
  if (!state.specQueue) {
    state.specQueue = [];
  }
  if (typeof state.specSeed !== 'string') {
    state.specSeed = '';
  }
  if (!state.libraries) {
    state.libraries = [];
  }
  if (!state.itemStates) {
    state.itemStates = [];
  }
  if (!state.typeScores) {
    state.typeScores = [];
  }
  if (!state.graduatedWords) {
    state.graduatedWords = [];
  }
  if (!state.phonemeStates) {
    state.phonemeStates = [];
  }
  if (!state.dayScores) {
    state.dayScores = [];
  }
  if (!state.days) {
    state.days = [];
  }
  if (!state.consolidation) {
    state.consolidation = [];
  }
  if (!state.roundLogs) {
    state.roundLogs = [];
  }
  // 只保留仍存在用户的历史轮次，避免删档后残留
  const knownUsers: Set<string> = new Set<string>();
  for (const user of state.users) {
    knownUsers.add(user.id);
  }
  state.roundLogs = state.roundLogs.filter((round: RoundLog) => knownUsers.has(round.userId));
  if (!state.cursors) {
    state.cursors = [];
  }
  if (!state.settings) {
    state.settings = defaultSettings();
  } else {
    if (!state.settings.wordsPerSession) {
      state.settings.wordsPerSession = 12;
    }
    if (!state.settings.maxSessionsPerDay) {
      state.settings.maxSessionsPerDay = 24;
    }
    // 旧存档没有这两个字段：默认整轮全量，抽查数量沿用旧默认 6
    if (!state.settings.consolidationMode) {
      state.settings.consolidationMode = 'full';
    }
    if (!state.settings.consolidationSize) {
      state.settings.consolidationSize = 6;
    }
    if (!state.settings.uiLanguage) {
      state.settings.uiLanguage = 'en';
    }
    if (!state.settings.studyMode) {
      state.settings.studyMode = 'mixed';
    }
    // 口音只认英式 / 美式，旧数据缺失或非法值按美式
    state.settings.ipaAccent = accentOf(state.settings.ipaAccent);
    if (state.settings.reminderEnabled === undefined) {
      state.settings.reminderEnabled = false;
    }
    if (state.settings.showMeaningCn === undefined) {
      state.settings.showMeaningCn = false;
    }
    // 旧数据没有这个字段：卡片文案默认跟随界面语言
    if (state.settings.cardFollowUiLanguage === undefined) {
      state.settings.cardFollowUiLanguage = true;
    }
    if (state.settings.poolMultiplier === undefined) {
      state.settings.poolMultiplier = 10;
    }
    if (state.settings.refillSpotPercent === undefined) {
      // 旧开关年代：开=抽查优先（70%），关=新词优先（抽查 30%）
      state.settings.refillSpotPercent = state.settings.refillPreference === 'new' ? 30 : 70;
    }
    // 滑块只有 10–90 九档，越界或非整数一律吸附到最近的整数档
    state.settings.refillSpotPercent = Math.min(90, Math.max(10,
      Math.round(state.settings.refillSpotPercent / 10) * 10));
    if (state.settings.autoSpeakOnCard === undefined) {
      state.settings.autoSpeakOnCard = true;
    }
    // 旧数据没有这个字段：释义默认收起，与加入开关之前的学习流程一致
    if (state.settings.studyMeaningExpanded === undefined) {
      state.settings.studyMeaningExpanded = false;
    }
    if (state.settings.shadowEnabled === undefined) {
      state.settings.shadowEnabled = true;
    }
    if (state.settings.reminderHour === undefined) {
      state.settings.reminderHour = 19;
    }
    if (state.settings.reminderMinute === undefined) {
      state.settings.reminderMinute = 0;
    }
    if (state.settings.reminderId === undefined) {
      state.settings.reminderId = 0;
    }
    if (state.settings.pinSettings === undefined) {
      state.settings.pinSettings = true;
    }
    if (state.settings.pinDelete === undefined) {
      state.settings.pinDelete = true;
    }
    if (state.settings.pinReset === undefined) {
      state.settings.pinReset = true;
    }
    if (state.settings.pinDisabled === undefined) {
      state.settings.pinDisabled = false;
    }
    if (!state.settings.lookupSource) {
      state.settings.lookupSource = 'youdao';
    }
    if (!state.settings.lookupUrl) {
      state.settings.lookupUrl = 'https://dict.youdao.com/jsonapi?q={word}';
    }
    if (state.settings.lookupHosts === undefined) {
      state.settings.lookupHosts = '';
    }
  }
  if (!state.parentPin) {
    state.parentPin = DEFAULT_PARENT_PIN;
  }
  if (!state.lastBackupAt) {
    state.lastBackupAt = 0;
  }
  if (!state.dirtySinceBackup) {
    state.dirtySinceBackup = false;
  }
  if (!state.lastSavedAt) {
    state.lastSavedAt = 0;
  }
  if (!state.milestones) {
    state.milestones = [];
  }
  if (!state.messages) {
    state.messages = [];
  }
  // 旧备份里的消息没有归属人：补空串，否则提醒去重/清理会漏掉它们
  for (const message of state.messages) {
    if (message.userId === undefined) {
      message.userId = '';
    }
  }
  if (!state.sessionSnapshot) {
    state.sessionSnapshot = '';
  }
  if (!state.quizSnapshot) {
    state.quizSnapshot = '';
  }
  if (!state.practiceSnapshot) {
    state.practiceSnapshot = '';
  }
  if (!state.disabledQuizTypes) {
    state.disabledQuizTypes = [];
  }
  // 隐藏题型另外按用户存：旧存档没有这个字段时保持 undefined（回退设备级默认），
  // 有值时只保留合法题型，防止旧数据或手改存档里的未知题型让出题逻辑判空
  for (const user of state.users) {
    const userTypes = user.disabledQuizTypes;
    if (userTypes !== undefined) {
      const cleanTypes: string[] = [];
      for (const type of ALL_QUIZ_TYPES) {
        if (userTypes.includes(type)) {
          cleanTypes.push(type);
        }
      }
      user.disabledQuizTypes = cleanTypes;
    }
  }
  // v3 新增两个跟读题型：默认关闭，避免旧用户的毕业条件被突然加题
  if (oldVersion < 4) {
    for (const type of [WORD_SHADOW_TYPE, PHONEME_SHADOW_TYPE]) {
      if (!state.disabledQuizTypes.includes(type)) {
        state.disabledQuizTypes.push(type);
      }
    }
  }
  if (!state.countedRounds) {
    state.countedRounds = [];
  }
  // 旧存档没有拼读分数表：补空数组，避免页面读取 undefined
  if (!state.phonicsScores) {
    state.phonicsScores = [];
  }
  if (!state.activeUserId && state.users.length > 0) {
    state.activeUserId = state.users[0].id;
  }
  for (const entry of state.dictionary) {
    if (!entry.example) {
      entry.example = '';
    }
    if (!entry.meaningCn) {
      entry.meaningCn = '';
    }
    if (!entry.ipaUs) {
      entry.ipaUs = '';
    }
  }
  for (const entry of state.dictionaryEdits) {
    if (!entry.example) {
      entry.example = '';
    }
    if (!entry.meaningCn) {
      entry.meaningCn = '';
    }
    if (!entry.ipaUs) {
      entry.ipaUs = '';
    }
    // 旧数据里的修改记录没有 origin，按原拼写补齐；副本本身不是内置词条
    if (!entry.origin) {
      entry.origin = normWord(entry.word);
    }
    entry.builtin = false;
  }
  for (const entry of state.dictionary) {
    if (entry.origin) {
      entry.builtin = false;
    }
  }
  // 旧数据只在日状态里记 sessions（学完 + 练完各加一次），按两倍折算成完整轮次
  for (const day of state.days) {
    if (day.rounds === undefined) {
      day.rounds = Math.floor(day.sessions / 2);
    }
    // 旧存档没有 studyRounds，按普通轮数补齐
    if (day.studyRounds === undefined) {
      day.studyRounds = day.rounds;
    }
    // 记录页重构新增：当天音标集合、实际展示集合、结算标记
    if (!Array.isArray(day.phonemes)) {
      day.phonemes = [];
    }
    if (!Array.isArray(day.phonemesShown)) {
      day.phonemesShown = [];
    }
    if (day.phonemesSettled === undefined) {
      day.phonemesSettled = 0;
    }
    // 当天固定学习池：旧存档当天重建，由 beginDay 在首次进入时生成
    if (!Array.isArray(day.poolWords)) {
      day.poolWords = [];
    }
    if (!Array.isArray(day.poolPhonemes)) {
      day.poolPhonemes = [];
    }
    if (day.poolReady === undefined) {
      day.poolReady = 0;
    }
  }
  // 旧存档与旧备份没有出错计数与学习天数，一律按 0 补
  for (const item of state.itemStates) {
    if (item.errorCount === undefined) {
      item.errorCount = 0;
    }
    if (item.correctStreak === undefined) {
      item.correctStreak = 0;
    }
    if (item.correctCount === undefined) {
      item.correctCount = 0;
    }
    if (item.wrongStreak === undefined) {
      item.wrongStreak = 0;
    }
    if (item.dayPracticeDay === undefined) {
      item.dayPracticeDay = '';
    }
    if (item.dayPracticeCount === undefined) {
      item.dayPracticeCount = 0;
    }
    if (item.dayPracticeMark === undefined) {
      item.dayPracticeMark = -1;
    }
    if (item.learnStartDay === undefined) {
      item.learnStartDay = '';
    }
    if (item.dayRoundDay === undefined) {
      item.dayRoundDay = '';
    }
    if (item.dayRoundCount === undefined) {
      item.dayRoundCount = 0;
    }
    if (item.dayRoundsWon === undefined) {
      item.dayRoundsWon = 0;
    }
    if (item.dayRoundsLost === undefined) {
      item.dayRoundsLost = 0;
    }
    if (item.dayLastRoundFailed === undefined) {
      item.dayLastRoundFailed = 0;
    }
  }
  // v5：抽查改为「毕业后 0 → 100 的循环」。旧存档毕业时分数是满分，直接沿用会在结算时
  // 立刻判成一次重新毕业；这里把已毕业词的抽查进度统一清零，重新开始一轮。
  if (oldVersion < 5) {
    for (const word of state.graduatedWords) {
      if (word.graduated !== 1) {
        continue;
      }
      word.graduationScore = 0;
      word.checkCount = 0;
      word.lastCheckAt = 0;
      word.lastCheckType = '';
      word.pendingRecheck = 0;
    }
  }
  for (const word of state.graduatedWords) {
    if (word.errorCount === undefined) {
      word.errorCount = 0;
    }
    if (word.correctStreak === undefined) {
      word.correctStreak = 0;
    }
    if (word.correctCount === undefined) {
      word.correctCount = 0;
    }
    if (word.wrongStreak === undefined) {
      word.wrongStreak = 0;
    }
    if (word.graduateCount === undefined) {
      word.graduateCount = word.graduated === 1 ? 2 : 0;
    }
  }
  for (const phoneme of state.phonemeStates) {
    // v2 及以前音标分是 0–5，v3 起改为 -100..100；只在旧版本乘 20 一次
    if (oldVersion < 3) {
      phoneme.score = (phoneme.score === undefined ? 0 : phoneme.score) * 20;
    }
    if (phoneme.errorCount === undefined) {
      phoneme.errorCount = 0;
    }
    if (phoneme.correctStreak === undefined) {
      phoneme.correctStreak = 0;
    }
    if (phoneme.correctCount === undefined) {
      phoneme.correctCount = 0;
    }
    if (phoneme.wrongStreak === undefined) {
      phoneme.wrongStreak = 0;
    }
    if (phoneme.studyDays === undefined) {
      phoneme.studyDays = 0;
    }
    if (phoneme.dayRoundDay === undefined) {
      phoneme.dayRoundDay = '';
    }
    if (phoneme.dayRoundCount === undefined) {
      phoneme.dayRoundCount = 0;
    }
    if (phoneme.dayPracticeDay === undefined) {
      phoneme.dayPracticeDay = '';
    }
    if (phoneme.dayPracticeCount === undefined) {
      phoneme.dayPracticeCount = 0;
    }
    if (phoneme.dayPracticeMark === undefined) {
      phoneme.dayPracticeMark = -1;
    }
  }
  return state;
}
