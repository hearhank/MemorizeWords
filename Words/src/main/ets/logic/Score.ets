import { AppState, DayScore, GraduatedWord, ItemState, QuizItem, Settings, TypeScore,
  disabledQuizTypesOf } from '../model/Models';

// 七个词题型及其固定顺序，分数并列时按此顺序取舍。
// 音标辨词（sound）与音标跟读（sound-shadow）只用于音标卡，不进单词的题型与毕业判定
export const WORD_SHADOW_TYPE: string = 'shadow';
// 音标辨音卡沿用历史题型 id 'phoneme'；单词里的 'sound' 是另一张演示题，两者不能合并
export const PHONEME_SOUND_TYPE: string = 'phoneme';
export const PHONEME_SHADOW_TYPE: string = 'sound-shadow';
export const WORD_QUIZ_TYPES: string[] = ['audio', 'meaning', 'spelling', 'listen-spell', 'listen-word',
  'form', WORD_SHADOW_TYPE];
export const PHONEME_QUIZ_TYPES: string[] = [PHONEME_SOUND_TYPE, PHONEME_SHADOW_TYPE];
export const ALL_QUIZ_TYPES: string[] = WORD_QUIZ_TYPES.concat(PHONEME_QUIZ_TYPES);

export function isShadowType(type: string): boolean {
  return type === WORD_SHADOW_TYPE || type === PHONEME_SHADOW_TYPE;
}

// 占位卡：本轮所有已启用题型都凑不出素材时，给用户一张说明卡，而不是静默少一道题
// 它不是题型，不计分、不计练习次数、不参与毕业判定
export const UNAVAILABLE_TYPE: string = 'unavailable';

// ── 毕业分数 ────────────────────────────────────────────────
// 答对加分、答错扣分，夹在 [SCORE_MIN, SCORE_MAX]。
// 达到 SCORE_MAX 毕业；跌到 SCORE_MIN 降一级并把分数归零（防止连续降级）。
export const SCORE_MAX: number = 100;
export const SCORE_MIN: number = -100;
// 选择题（听音选义 / 看义选词 / 听音选词）与按音标填词的分值不同
const CHOICE_POINTS: number = 20;
const FILL_POINTS: number = 30;

// 用户可调的分值范围：单次作答最多 99 分，所以满分 100 至少要答对两次
export const QUIZ_POINTS_MIN: number = 1;
export const QUIZ_POINTS_MAX: number = 99;

// 未配置时的默认分值，也是新装库的初始值
export function defaultQuizPoints(type: string): number {
  if (type === 'spelling' || type === 'listen-spell' || type === WORD_SHADOW_TYPE ||
    type === PHONEME_SHADOW_TYPE) {
    return FILL_POINTS;
  }
  return CHOICE_POINTS;
}

// 用户设置的分值，越界或未设置时回退到默认值
export function clampQuizPoints(value: number): number {
  if (!(value >= QUIZ_POINTS_MIN)) {
    return QUIZ_POINTS_MIN;
  }
  if (value > QUIZ_POINTS_MAX) {
    return QUIZ_POINTS_MAX;
  }
  return Math.floor(value);
}

export function quizPointsOf(state: AppState, type: string): number {
  const table = state.quizPoints;
  if (table === undefined) {
    return defaultQuizPoints(type);
  }
  const value = table[type];
  if (value === undefined) {
    return defaultQuizPoints(type);
  }
  return clampQuizPoints(value);
}

// 单次作答后的分数：答对加分、答错扣分，两端夹住
// cur 缺省（旧数据）按 0 起算；points 为该题型的分值
// 毕业进度以 100 为分母，所以分值越大，一次答对推进越多
export function nextGraduationScore(cur: number | undefined, type: string, correct: boolean,
  points: number = defaultQuizPoints(type)): number {
  const base = cur === undefined ? 0 : cur;
  const delta = points;
  const next = correct ? base + delta : base - delta;
  if (next > SCORE_MAX) {
    return SCORE_MAX;
  }
  if (next < SCORE_MIN) {
    return SCORE_MIN;
  }
  return next;
}

// 逐次作答后分数是否刚跨过毕业线：只有「从 <100 变成 >=100」才算。
// 已经在满分的词再答一次不会重复触发（否则抽查词每答对一题都会弹一次）。
export function crossedScoreMax(prev: number | undefined, next: number | undefined): boolean {
  const before = prev === undefined ? 0 : prev;
  const after = next === undefined ? 0 : next;
  return before < SCORE_MAX && after >= SCORE_MAX;
}

export function graduationScoreOf(row: ItemState | GraduatedWord | undefined): number {
  if (row === undefined || row.graduationScore === undefined) {
    return 0;
  }
  return row.graduationScore;
}

// 跟读自评：优/良/中/差 对应 100/80/60/0%，差不到扣
export const SHADOW_EXCELLENT: string = 'excellent';
export const SHADOW_GOOD: string = 'good';
export const SHADOW_FAIR: string = 'fair';
export const SHADOW_POOR: string = 'poor';

export function shadowRatio(grade: string): number {
  if (grade === SHADOW_EXCELLENT) {
    return 1;
  }
  if (grade === SHADOW_GOOD) {
    return 0.8;
  }
  if (grade === SHADOW_FAIR) {
    return 0.6;
  }
  return 0;
}

// 跟读题的得分增量：比例 × 题型分值；差为 0，不产生负分
export function shadowDelta(points: number, grade: string): number {
  const value = Math.round(points * shadowRatio(grade));
  return value < 0 ? 0 : value;
}

// 跟读自评的「对错」口径：优/良/中算答对，差算答错
export function shadowCorrect(grade: string): boolean {
  return grade !== SHADOW_POOR;
}

// 即将毕业：毕业分达到阈值的词，再对一次就到手，组卡时优先回收。
// 用 > 会漏掉阈值本身：默认每次 ±40，分数只落在 0/40/80/100，
// 所以判断一律用 >=。阈值可调，范围 50–99。
export const NEARING_PROGRESS_MIN: number = 50;
export const NEARING_PROGRESS_MAX: number = 99;
export const NEARING_PROGRESS_DEFAULT: number = 80;

export function clampNearingProgress(value: number): number {
  if (!(value >= NEARING_PROGRESS_MIN)) {
    return NEARING_PROGRESS_MIN;
  }
  if (value > NEARING_PROGRESS_MAX) {
    return NEARING_PROGRESS_MAX;
  }
  return Math.floor(value);
}

// 读取用户阈值：旧存档没有这个字段（或值越界）时用默认值
export function nearingProgressOf(settings: Settings): number {
  const value = settings.nearingProgress;
  if (value === undefined || !(value >= NEARING_PROGRESS_MIN) || value > NEARING_PROGRESS_MAX) {
    return NEARING_PROGRESS_DEFAULT;
  }
  return Math.floor(value);
}

// 将毕业：距满分只差一题的分值。分数台阶是题分值的倍数，
// 用百分比阈值会卡在永远触发不了的值上
// ⚠️ 无引用（pre-dead）：目前没有任何界面读它，保留备查，接入前不要当现行口径
// 引用。首页没有「将毕业」提示，文档与 ADR 0010 的描述以本条为准。
export const NEARING_SCORE: number = 60;

// 毕业进度：分数映射到 0–1，负分统一显示 0
export function scoreProgressOf(score: number): number {
  if (score >= SCORE_MAX) {
    return 1;
  }
  if (!(score > 0)) {
    return 0;
  }
  return Math.floor((score / SCORE_MAX) * 100) / 100;
}

// 单词状态：首页、记录页、卡片徽标共用一个真值来源。
// 优先级：已毕业 > 薄弱（分数为负） > 今日已答（待复习） > 待学习
export const WORD_STATUS_GRADUATED: string = 'graduated';
export const WORD_STATUS_WEAK: string = 'weak';
export const WORD_STATUS_REVIEW: string = 'review';
export const WORD_STATUS_TODO: string = 'todo';

export function wordStatusOf(row: ItemState | undefined, practicedToday: boolean): string {
  if (row === undefined) {
    return WORD_STATUS_TODO;
  }
  if (graduationScoreOf(row) < 0) {
    return WORD_STATUS_WEAK;
  }
  return practicedToday ? WORD_STATUS_REVIEW : WORD_STATUS_TODO;
}

// 六种词题型的显示名：设置页与报表页共用，避免两处英文文案各自漂移
export function quizTypeLabelEn(type: string): string {
  if (type === 'audio') {
    return 'Listen and choose the meaning';
  }
  if (type === 'form') {
    return 'See the form and choose the meaning';
  }
  if (type === 'meaning') {
    return 'Choose the word for a meaning';
  }
  if (type === 'spelling') {
    return 'Spell from the meaning';
  }
  if (type === 'sound' || type === PHONEME_SOUND_TYPE) {
    return 'Choose the word with a sound';
  }
  if (type === 'listen-word') {
    return 'Listen and choose the word';
  }
  if (type === WORD_SHADOW_TYPE) {
    return 'Shadow the word';
  }
  if (type === PHONEME_SHADOW_TYPE) {
    return 'Shadow the sound';
  }
  return 'Spell from the sound';
}

export function quizTypeLabelZh(type: string): string {
  if (type === 'audio') {
    return '听音选义';
  }
  if (type === 'form') {
    return '看形选义';
  }
  if (type === 'meaning') {
    return '看义选词';
  }
  if (type === 'spelling') {
    return '看义拼词';
  }
  if (type === 'sound' || type === PHONEME_SOUND_TYPE) {
    return '音标辩词';
  }
  if (type === 'listen-word') {
    return '听音选词';
  }
  if (type === WORD_SHADOW_TYPE) {
    return '单词跟读';
  }
  if (type === PHONEME_SHADOW_TYPE) {
    return '音标跟读';
  }
  return '听音拼词';
}

// 同一轮同一（词，题型）最多作答次数
export const MAX_ATTEMPTS_PER_ROUND: number = 3;

// 素材不足连续降级达到该次数后记为 N/A
export const NA_FALLBACK_LIMIT: number = 3;

// 分数排序用的哨兵，避免依赖 Number.MAX_SAFE_INTEGER
const SCORE_SENTINEL: number = 1e9;

export function typeOrder(type: string): number {
  const index = WORD_QUIZ_TYPES.indexOf(type);
  return index < 0 ? WORD_QUIZ_TYPES.length : index;
}

// 管理模式里关闭的题型不参与出题、进度与毕业判定
export function enabledTypes(disabled: string[]): string[] {
  const result: string[] = [];
  for (const type of WORD_QUIZ_TYPES) {
    if (!disabled.includes(type)) {
      result.push(type);
    }
  }
  return result;
}

export function enabledPhonemeTypes(disabled: string[]): string[] {
  const result: string[] = [];
  for (const type of PHONEME_QUIZ_TYPES) {
    if (!disabled.includes(type)) {
      result.push(type);
    }
  }
  return result;
}

// 跟读总开关关闭时，两个跟读题型等价于被关闭；原始配置保留，重新打开即恢复
export function withShadowDisabled(disabled: string[], shadowEnabled: boolean | undefined): string[] {
  if (shadowEnabled !== false) {
    return disabled;
  }
  const result = disabled.slice();
  for (const type of [WORD_SHADOW_TYPE, PHONEME_SHADOW_TYPE]) {
    if (!result.includes(type)) {
      result.push(type);
    }
  }
  return result;
}

// 当前生效的隐藏题型：先按用户解析（未设置时回退设备级默认），再叠加跟读总开关。
// 不传 userId 时用当前学习者，保证「看不见的题型」与界面上的开关同一个人。
export function effectiveDisabledTypes(state: AppState, userId?: string): string[] {
  const id = userId === undefined ? state.activeUserId : userId;
  return withShadowDisabled(disabledQuizTypesOf(state, id), state.settings.shadowEnabled);
}

// ⚠️ 无引用（pre-dead）：现有调用方都用 enabledTypes() + includes()，此函数暂未使用
export function isTypeEnabled(type: string, disabled: string[]): boolean {
  return WORD_QUIZ_TYPES.includes(type) && !disabled.includes(type);
}

// 连续 3 次素材不足记 N/A，此后不再参与出题与毕业判定
export function isNA(score: TypeScore): boolean {
  return score.fallbackCount >= NA_FALLBACK_LIMIT;
}

export function itemStateOf(state: AppState, userId: string, wordKey: string): ItemState | undefined {
  return state.itemStates.find((item: ItemState) => item.userId === userId && item.wordKey === wordKey);
}

export function typeScoresOf(state: AppState, userId: string, wordKey: string): TypeScore[] {
  return state.typeScores.filter((score: TypeScore) => score.userId === userId && score.wordKey === wordKey);
}

export function typeScoreOf(state: AppState, userId: string, wordKey: string, type: string): TypeScore | undefined {
  return state.typeScores.find(
    (score: TypeScore) => score.userId === userId && score.wordKey === wordKey && score.type === type
  );
}

export function graduatedOf(state: AppState, userId: string, wordKey: string): GraduatedWord | undefined {
  return state.graduatedWords.find(
    (word: GraduatedWord) => word.userId === userId && word.wordKey === wordKey
  );
}

export function ensureItemState(state: AppState, userId: string, wordKey: string, createdDay: string = ''): ItemState {
  const existing = itemStateOf(state, userId, wordKey);
  if (existing) {
    return existing;
  }
  const created: ItemState = {
    userId: userId,
    wordKey: wordKey,
    passDays: 0,
    lastPassDay: '',
    showCount: 0,
    lastAt: 0,
    createdDay: createdDay,
    errorCount: 0,
    correctStreak: 0,
    correctCount: 0,
    wrongStreak: 0,
    graduationScore: 0,
    isNew: 1
  };
  state.itemStates.push(created);
  return created;
}

export function ensureTypeScore(state: AppState, userId: string, wordKey: string, type: string): TypeScore {
  const existing = typeScoreOf(state, userId, wordKey, type);
  if (existing) {
    return existing;
  }
  const created: TypeScore = {
    userId: userId,
    wordKey: wordKey,
    type: type,
    score: 0,
    passDay: '',
    passCount: 0,
    fallbackCount: 0,
    lastPassDay: '',
    practiceCount: 0
  };
  state.typeScores.push(created);
  return created;
}

// 词首次被排进学习：写 item_state 与全部 5 个题型的 type_score（隐藏题型也写行）
export function materializeWord(state: AppState, userId: string, wordKey: string, day: string): ItemState {
  const existing = itemStateOf(state, userId, wordKey);
  if (existing) {
    for (const type of WORD_QUIZ_TYPES) {
      ensureTypeScore(state, userId, wordKey, type);
    }
    return existing;
  }
  const item: ItemState = {
    userId: userId,
    wordKey: wordKey,
    passDays: 0,
    lastPassDay: '',
    showCount: 0,
    lastAt: 0,
    createdDay: day,
    errorCount: 0,
    correctStreak: 0,
    correctCount: 0,
    wrongStreak: 0,
    learnStartDay: day,
    graduationScore: 0,
    isNew: 1
  };
  state.itemStates.push(item);
  for (const type of WORD_QUIZ_TYPES) {
    ensureTypeScore(state, userId, wordKey, type);
  }
  return item;
}

// 毕业判定只看已启用且非 N/A 的题型；缺行按"未通过"处理
export function requiredTypes(scores: TypeScore[], disabled: string[]): string[] {
  const required: string[] = [];
  for (const type of enabledTypes(disabled)) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || !isNA(score)) {
      required.push(type);
    }
  }
  return required;
}

export function allRequiredPassed(scores: TypeScore[], disabled: string[]): boolean {
  const required = requiredTypes(scores, disabled);
  if (required.length === 0) {
    return false;
  }
  for (const type of required) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || score.passDay === '') {
      return false;
    }
  }
  return true;
}

// 全部已启用题型都 N/A 时视为已通过，避免数据质量导致死锁
export function allTypesNA(scores: TypeScore[], disabled: string[]): boolean {
  const enabled = enabledTypes(disabled);
  if (enabled.length === 0) {
    return false;
  }
  for (const type of enabled) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || !isNA(score)) {
      return false;
    }
  }
  return true;
}

// 出题题型：在已启用且非 N/A 的题型里取「通过次数」最少的那个，并列时先比分数、再按固定顺序。
// 与 pickRoundType 同口径：已通过（passDay 非空）的题型仍留在候选里，
// 否则当天靠前的题型一旦通过就被永久排除，题型分布会一路后移到靠后的题型上。
// 传 random 时并列不再固定落到排在第一的题型，交给调用方随机挑；
// 全部 N/A 时返回空串
export function pickType(scores: TypeScore[], disabled: string[], random?: () => number): string {
  const enabled = enabledTypes(disabled);
  const candidates: TypeScore[] = [];
  for (const type of enabled) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || isNA(score)) {
      continue;
    }
    candidates.push(score);
  }
  if (candidates.length === 0) {
    return '';
  }
  let least = Number.MAX_SAFE_INTEGER;
  for (const item of candidates) {
    const count = Number.isFinite(item.passCount) ? item.passCount : 0;
    if (count < least) {
      least = count;
    }
  }
  let bestScore = SCORE_SENTINEL;
  for (const item of candidates) {
    const count = Number.isFinite(item.passCount) ? item.passCount : 0;
    if (count === least && item.score < bestScore) {
      bestScore = item.score;
    }
  }
  const tied: string[] = [];
  for (const item of candidates) {
    const count = Number.isFinite(item.passCount) ? item.passCount : 0;
    if (count === least && item.score === bestScore) {
      tied.push(item.type);
    }
  }
  if (tied.length === 0) {
    return '';
  }
  if (tied.length === 1) {
    return tied[0];
  }
  if (random === undefined) {
    let best = tied[0];
    let bestOrder = typeOrder(best);
    for (const type of tied) {
      const order = typeOrder(type);
      if (order < bestOrder) {
        best = type;
        bestOrder = order;
      }
    }
    return best;
  }
  const index = Math.floor(random() * tied.length);
  return tied[index >= 0 && index < tied.length ? index : 0];
}

// 新一轮的题型分配（单卡）：先取本词 passCount 最少的题型，再在其中取分数最低的；
// 仍并列时只留本轮已抽卡里出现次数最少的那几种，最后随机。
export function pickRoundType(scores: TypeScore[], disabled: string[], usedCounts: Map<string, number>,
  random: () => number = Math.random): string {
  const enabled = enabledTypes(disabled);
  const candidates: TypeScore[] = [];
  for (const type of enabled) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || isNA(score)) {
      continue;
    }
    candidates.push(score);
  }
  if (candidates.length === 0) {
    return '';
  }
  let least = Number.MAX_SAFE_INTEGER;
  for (const item of candidates) {
    const count = Number.isFinite(item.passCount) ? item.passCount : 0;
    if (count < least) {
      least = count;
    }
  }
  let bestScore = SCORE_SENTINEL;
  for (const item of candidates) {
    const count = Number.isFinite(item.passCount) ? item.passCount : 0;
    if (count === least && item.score < bestScore) {
      bestScore = item.score;
    }
  }
  const tied: TypeScore[] = [];
  for (const item of candidates) {
    const count = Number.isFinite(item.passCount) ? item.passCount : 0;
    if (count === least && item.score === bestScore) {
      tied.push(item);
    }
  }
  if (tied.length === 0) {
    return '';
  }
  if (tied.length === 1) {
    return tied[0].type;
  }
  // 本轮已抽卡里出现最少的题型；全部未出现时整组都可抽
  let minUsed = Number.MAX_SAFE_INTEGER;
  for (const item of tied) {
    const count = usedCounts.get(item.type) || 0;
    if (count < minUsed) {
      minUsed = count;
    }
  }
  const pool: string[] = [];
  for (const item of tied) {
    if ((usedCounts.get(item.type) || 0) === minUsed) {
      pool.push(item.type);
    }
  }
  if (pool.length === 1) {
    return pool[0];
  }
  const index = Math.floor(random() * pool.length);
  return pool[index >= 0 && index < pool.length ? index : 0];
}

export function recordFallback(score: TypeScore): boolean {
  score.fallbackCount += 1;
  return true;
}

// 成功按目标题型出题后，连续降级计数归零；返回是否真的发生了变化
export function resetFallback(score: TypeScore): boolean {
  if (score.fallbackCount === 0) {
    return false;
  }
  score.fallbackCount = 0;
  return true;
}

// 净分：答对 +1、答错 −1。题型累计 > 0 即「成功次数多于失败次数」
export function netOf(row: DayScore): number {
  return row.correct - row.wrong;
}

// 逐次作答暂记；跨轮与巩固继续累计到同一行。
// roundIndex 用于轮末聚合「成功/失败轮次」，同一词在不同轮次分开记行。
export function tallyAttempt(
  state: AppState,
  userId: string,
  day: string,
  kind: string,
  itemKey: string,
  type: string,
  correct: boolean,
  roundIndex: number = 0
): DayScore {
  let row = state.dayScores.find(
    (item: DayScore) => item.userId === userId && item.day === day && item.kind === kind &&
      item.itemKey === itemKey && item.type === type &&
      (item.roundIndex === undefined ? 0 : item.roundIndex) === roundIndex
  );
  if (!row) {
    row = {
      userId: userId,
      day: day,
      kind: kind,
      itemKey: itemKey,
      type: type,
      correct: 0,
      wrong: 0,
      settled: 0,
      roundIndex: roundIndex
    };
    state.dayScores.push(row);
  }
  if (correct) {
    row.correct += 1;
  } else {
    row.wrong += 1;
  }
  // 已结算行再次作答时重新打开，下一次结算只统计本轮新增的作答
  row.settled = 0;
  return row;
}

export interface TypeDayTally {
  count: number;
  net: number;
}

// 某词当日各题型的练习次数与净分。出题时优先未覆盖或净负的题型
export function typeDayTallies(state: AppState, userId: string, day: string, itemKey: string,
  kind: string): Map<string, TypeDayTally> {
  const out: Map<string, TypeDayTally> = new Map<string, TypeDayTally>();
  for (const row of state.dayScores) {
    if (row.userId !== userId || row.day !== day || row.itemKey !== itemKey || row.kind !== kind) {
      continue;
    }
    const existing = out.get(row.type);
    if (existing === undefined) {
      out.set(row.type, { count: row.correct + row.wrong, net: row.correct - row.wrong });
    } else {
      existing.count += row.correct + row.wrong;
      existing.net += row.correct - row.wrong;
    }
  }
  return out;
}

// 结算页的「今日题型完成量」：只看做了多少次，不看对错。
// 同一道题答错重答算两次，所以每次作答累加 1，不做去重。
// 不能从 dayScores 统计：轮末结算会把 correct / wrong 清零，结算页读出来全是 0，
// 因此累计量单独存在 DayState.typeVolumes（"audio:5;spelling:2"），结算不碰它。
export interface DayTypeVolume {
  type: string;
  count: number;
}

export function parseTypeVolumes(value: string | undefined): DayTypeVolume[] {
  const out: DayTypeVolume[] = [];
  if (value === undefined || value.length === 0) {
    return out;
  }
  for (const part of value.split(';')) {
    const pair = part.split(':');
    if (pair.length !== 2) {
      continue;
    }
    const type = pair[0].trim();
    const count = Number(pair[1]);
    if (type.length === 0 || !Number.isFinite(count) || count <= 0) {
      continue;
    }
    out.push({ type: type, count: Math.floor(count) });
  }
  return out;
}

export function serializeTypeVolumes(list: DayTypeVolume[]): string {
  const parts: string[] = [];
  for (const item of list) {
    if (item.count <= 0) {
      continue;
    }
    parts.push(`${item.type}:${item.count}`);
  }
  return parts.join(';');
}

// 当日某题型多做一次；传回新的序列化文本供 DayState.typeVolumes 落库
export function bumpTypeVolume(value: string | undefined, type: string): string {
  const list = parseTypeVolumes(value);
  let found = false;
  for (const item of list) {
    if (item.type === type) {
      item.count += 1;
      found = true;
      break;
    }
  }
  if (!found) {
    list.push({ type: type, count: 1 });
  }
  return serializeTypeVolumes(list);
}

export function dayTypeVolumes(state: AppState, userId: string, day: string): DayTypeVolume[] {
  let raw = '';
  for (const item of state.days) {
    if (item.userId === userId && item.date === day) {
      raw = item.typeVolumes === undefined ? '' : item.typeVolumes;
      break;
    }
  }
  const out = parseTypeVolumes(raw);
  // 多的在前，同量按题型固定顺序，保证同一份数据每次画出来一样
  out.sort((a: DayTypeVolume, b: DayTypeVolume) => {
    if (b.count !== a.count) {
      return b.count - a.count;
    }
    return typeOrder(a.type) - typeOrder(b.type);
  });
  return out;
}

// 结算页的「题型练习次数」：直接统计学习池里的词——每个词每个题型练过几次就加几次。
// 它与「当天独立记账」无关：跨轮次一直累积，只在词进入学习池的那一刻归零。
export function poolTypeVolumes(state: AppState, userId: string, day: string): DayTypeVolume[] {
  const inPool: Set<string> = new Set<string>();
  for (const item of state.days) {
    if (item.userId !== userId || item.date !== day) {
      continue;
    }
    if (item.poolWords !== undefined) {
      for (const key of item.poolWords) {
        inPool.add(key);
      }
    }
    break;
  }
  if (inPool.size === 0) {
    return [];
  }
  const counts: Map<string, number> = new Map<string, number>();
  for (const score of state.typeScores) {
    if (score.userId !== userId || !inPool.has(score.wordKey)) {
      continue;
    }
    const count = score.practiceCount === undefined ? 0 : score.practiceCount;
    if (count <= 0) {
      continue;
    }
    const prev = counts.get(score.type);
    counts.set(score.type, (prev === undefined ? 0 : prev) + count);
  }
  const out: DayTypeVolume[] = [];
  counts.forEach((count: number, type: string) => {
    out.push({ type: type, count: count });
  });
  // 多的在前，同量按题型固定顺序，保证同一份数据每次画出来一样
  out.sort((a: DayTypeVolume, b: DayTypeVolume) => {
    if (b.count !== a.count) {
      return b.count - a.count;
    }
    return typeOrder(a.type) - typeOrder(b.type);
  });
  return out;
}

// 小结点「本轮题型统计」：只数刚结束这一轮的题目。
// 同一考察项（单词/短语、音标）同一题型在一轮里只算一次：
// 跟读重复被换成该词已用过的题型时，同一个词同型会出现两道题，不能重复计数。
// 与 poolTypeVolumes 的池内跨轮累计区分开；说明卡不是题，不计数
export function quizTypeVolumes(items: QuizItem[]): DayTypeVolume[] {
  const counts: Map<string, number> = new Map<string, number>();
  const seen: Set<string> = new Set<string>();
  for (const item of items) {
    const type = item.question.type;
    if (type.length === 0 || type === UNAVAILABLE_TYPE) {
      continue;
    }
    const id = `${item.question.kind}|${item.question.key}|${type}`;
    if (seen.has(id)) {
      continue;
    }
    seen.add(id);
    counts.set(type, (counts.get(type) || 0) + 1);
  }
  const out: DayTypeVolume[] = [];
  counts.forEach((count: number, type: string) => {
    out.push({ type: type, count: count });
  });
  // 多的在前，同量按题型固定顺序，保证同一份数据每次画出来一样
  out.sort((a: DayTypeVolume, b: DayTypeVolume) => {
    if (b.count !== a.count) {
      return b.count - a.count;
    }
    return typeOrder(a.type) - typeOrder(b.type);
  });
  return out;
}

// 词的题型练次归零：只在「进入学习池」这一刻调用。
// passCount 是选题型的均衡基准（毕业前不再按天清），practiceCount 是结算页的统计量，
// 两者一起从 0 重新累计，跨天留在池中的词不受影响。
export function resetPoolTypeProgress(state: AppState, userId: string, wordKeys: string[]): void {
  if (wordKeys.length === 0) {
    return;
  }
  const targets: Set<string> = new Set<string>();
  for (const key of wordKeys) {
    targets.add(key);
  }
  for (const score of state.typeScores) {
    if (score.userId !== userId || !targets.has(score.wordKey)) {
      continue;
    }
    score.passCount = 0;
    score.practiceCount = 0;
  }
}

// 音标的今日练习量：与词的练次同一口径，只统计当天记过次数的音标
export function dayPhonemePracticeCount(state: AppState, userId: string, day: string): number {  let total = 0;
  for (const item of state.phonemeStates) {
    if (item.userId !== userId || item.dayPracticeDay !== day) {
      continue;
    }
    total += item.dayPracticeCount === undefined ? 0 : item.dayPracticeCount;
  }
  return total;
}

// 一轮 = 一次考查：每词每天常态两轮，用完不再进新轮（只做兑底回填）
// ⚠️ 无引用（pre-dead）：当前没有代码读它，两轮的实际约束写在组卡与练次上限里。
export const ROUNDS_PER_WORD_PER_DAY: number = 2;

export interface DayRounds {
  count: number;
  won: number;
  lost: number;
  lastFailed: boolean;
}

// 当日轮计数；跨天视为零
export function dayRoundsOf(item: ItemState, day: string): DayRounds {
  if (item.dayRoundDay !== day) {
    return { count: 0, won: 0, lost: 0, lastFailed: false };
  }
  return {
    count: item.dayRoundCount === undefined ? 0 : item.dayRoundCount,
    won: item.dayRoundsWon === undefined ? 0 : item.dayRoundsWon,
    lost: item.dayRoundsLost === undefined ? 0 : item.dayRoundsLost,
    lastFailed: item.dayLastRoundFailed === 1
  };
}

// 当天是否已经净胜：成功轮多于失败轮
export function dayWonOf(item: ItemState, day: string): boolean {
  const info = dayRoundsOf(item, day);
  return info.count > 0 && info.won > info.lost;
}

// 学习/练习卡上的词类型标记：'new' 新卡 / 'review' 复习 / 'spot' 抽查 / 'recheck' 补考。
// 判定优先级：抽查 > 新卡 > 复习；未毕业词上一轮答错、本轮再次出现时算补考。
// - 抽查：已毕业的词（毕业后按分数循环，满 100 重新毕业）；
// - 新卡：今天首次引入、且当天还没完成过一轮（当天第一次学习）；
// - 复习：其余，包括之前学过、以及今天第一次之后再次出现的卡。
// createdDay 与当日轮次都不随单次作答改变，因此学习卡与练习卡上读到的类型一致。
export function studyWordKindOf(state: AppState, userId: string, wordKey: string, day: string): string {
  const graduated = graduatedOf(state, userId, wordKey);
  if (graduated !== undefined && graduated.graduated === 1) {
    return 'spot';
  }
  const item = itemStateOf(state, userId, wordKey);
  if (item === undefined) {
    return 'new';
  }
  const rounds = dayRoundsOf(item, day);
  if (rounds.lastFailed) {
    return 'recheck';
  }
  return item.createdDay === day && rounds.count === 0 ? 'new' : 'review';
}

// 练习卡要显示的标签集合。默认一个词只有一个类型；
// 抽查词当天已经练过不止一次时，它既是抽查也是复习，两个标签同时显示，
// 这样短时巩固里再练到已毕业的词，能看出「今天已经练过」。
export function studyWordKindsOf(state: AppState, userId: string, wordKey: string, day: string,
  practiceCount: number): string[] {
  const kind = studyWordKindOf(state, userId, wordKey, day);
  if (kind.length === 0) {
    return [];
  }
  if (kind === 'spot' && practiceCount > 1) {
    return ['spot', 'review'];
  }
  return [kind];
}

// 记一轮考查结果；轮末调用，同一自然日累加
export function recordDayRound(item: ItemState, day: string, success: boolean): void {
  if (item.dayRoundDay !== day) {
    item.dayRoundDay = day;
    item.dayRoundCount = 0;
    item.dayRoundsWon = 0;
    item.dayRoundsLost = 0;
    item.dayLastRoundFailed = 0;
  }
  item.dayRoundCount = (item.dayRoundCount === undefined ? 0 : item.dayRoundCount) + 1;
  if (success) {
    item.dayRoundsWon = (item.dayRoundsWon === undefined ? 0 : item.dayRoundsWon) + 1;
    item.dayLastRoundFailed = 0;
  } else {
    item.dayRoundsLost = (item.dayRoundsLost === undefined ? 0 : item.dayRoundsLost) + 1;
    item.dayLastRoundFailed = 1;
  }
}

// 日终结算：以 day_score.settled 为唯一依据，重复调用不会重复计分
export interface DaySettleResult {
  rows: number;
  // 当天练成功的词：当天成功轮多于失败轮
  passedWords: string[];
  // 当天有任何作答的词
  answeredWords: string[];
}

export function settleDay(state: AppState, userId: string, day: string): DaySettleResult {
  const rows = state.dayScores.filter(
    (row: DayScore) => row.userId === userId && row.day === day && row.settled === 0
  );
  if (rows.length === 0) {
    return { rows: 0, passedWords: [], answeredWords: [] };
  }
  const answeredWords: string[] = [];
  const answered: string[] = [];
  for (const row of rows) {
    if (row.kind === 'word') {
      const score = ensureTypeScore(state, userId, row.itemKey, row.type);
      // 题型通过 = 累计答对多于答错；一旦拿到就保留（只由退化清零）
      score.score += netOf(row);
      if (score.score > 0) {
        if (score.passDay === '') {
          score.passDay = day;
        }
        score.passCount += 1;
        score.lastPassDay = day;
      }
      if (!answeredWords.includes(row.itemKey)) {
        answeredWords.push(row.itemKey);
      }
      if (!answered.includes(row.itemKey)) {
        answered.push(row.itemKey);
      }
    }
    row.settled = 1;
    // 结算后清零计数：同一天下一轮再次作答时重新累计，避免重复计分
    row.correct = 0;
    row.wrong = 0;
  }
  // 学习天数按轮口径：当天成功轮多于失败轮才算练成功一天，一天只记一次
  const passedWords: string[] = [];
  for (const wordKey of answered) {
    const item = ensureItemState(state, userId, wordKey);
    if (!dayWonOf(item, day)) {
      continue;
    }
    if (item.lastPassDay !== day) {
      item.passDays += 1;
      item.lastPassDay = day;
    }
    item.noPassStreak = 0;
    passedWords.push(wordKey);
  }
  return { rows: rows.length, passedWords: passedWords, answeredWords: answeredWords };
}

// 同一自然日内一个词最多练几次（含不计轮次的练习）
export const DAILY_PRACTICE_LIMIT: number = 3;
// 尾局放宽后的上限：剩下的未毕业词一轮就能装下时，允许再练几次把当天收尾
// （否则 40 分与 80 分的词会因为当天次数用完而永远进不了轮次）
export const DAILY_PRACTICE_LIMIT_TAIL: number = 5;

// 当天已经练过的次数；跨天视为 0
export function practiceCountToday(item: ItemState, day: string): number {
  if (item.dayPracticeDay !== day) {
    return 0;
  }
  return item.dayPracticeCount === undefined ? 0 : item.dayPracticeCount;
}

// 记一次练习：同一天里同一次练习（同一轮或同一个不计轮次的会话）反复作答只算一次，
// 跨天从零开始
export function countDailyPractice(item: ItemState, day: string, mark: number): void {
  if (item.dayPracticeDay !== day) {
    item.dayPracticeDay = day;
    item.dayPracticeCount = 0;
    item.dayPracticeMark = -1;
  }
  const last = item.dayPracticeMark === undefined ? -1 : item.dayPracticeMark;
  if (mark === last) {
    return;
  }
  // 学习起点在退化后被清空：新周期的 15 天从第一次练习重新起算
  if (item.learnStartDay === undefined || item.learnStartDay.length === 0) {
    item.learnStartDay = day;
  }
  item.dayPracticeMark = mark;
  item.dayPracticeCount = (item.dayPracticeCount === undefined ? 0 : item.dayPracticeCount) + 1;
}

// 毕业词也按会话计当日练次：毕业后 ItemState 已删除，只能记在毕业表上
export function graduatedPracticeCountToday(word: GraduatedWord, day: string): number {
  if (word.dayPracticeDay !== day) {
    return 0;
  }
  return word.dayPracticeCount === undefined ? 0 : word.dayPracticeCount;
}

export function countGraduatedPractice(word: GraduatedWord, day: string, mark: number): void {
  if (word.dayPracticeDay !== day) {
    word.dayPracticeDay = day;
    word.dayPracticeCount = 0;
    word.dayPracticeMark = -1;
  }
  const last = word.dayPracticeMark === undefined ? -1 : word.dayPracticeMark;
  if (mark === last) {
    return;
  }
  word.dayPracticeMark = mark;
  word.dayPracticeCount = (word.dayPracticeCount === undefined ? 0 : word.dayPracticeCount) + 1;
}

// 普通轮的成功/失败轮次：旧数据缺字段时按 0
export function roundScoreOf(item: ItemState): RoundScore {
  return {
    success: item.roundSuccess === undefined ? 0 : item.roundSuccess,
    fail: item.roundFail === undefined ? 0 : item.roundFail
  };
}

export interface RoundScore {
  success: number;
  fail: number;
}

export function emptyRoundScore(): RoundScore {
  return { success: 0, fail: 0 };
}

// 轮末结算：按词聚合本轮净分，> 0 记一次成功，<= 0 记一次失败。
// 只在普通轮调用；巩固、抽查、补考不计入。
export function recordRoundOutcome(
  state: AppState,
  userId: string,
  day: string,
  roundIndex: number
): void {
  const netByWord = new Map<string, number>();
  for (const row of state.dayScores) {
    if (row.userId !== userId || row.day !== day || row.kind !== 'word') {
      continue;
    }
    if ((row.roundIndex === undefined ? 0 : row.roundIndex) !== roundIndex) {
      continue;
    }
    const current = netByWord.get(row.itemKey);
    netByWord.set(row.itemKey, (current === undefined ? 0 : current) + netOf(row));
  }
  netByWord.forEach((net: number, wordKey: string) => {
    const item = itemStateOf(state, userId, wordKey);
    if (item === undefined) {
      return;
    }
    if (net > 0) {
      item.roundSuccess = (item.roundSuccess === undefined ? 0 : item.roundSuccess) + 1;
    } else {
      item.roundFail = (item.roundFail === undefined ? 0 : item.roundFail) + 1;
    }
    // 当日轮计数：失败轮决定下一轮是否补考，胜负决定当天算不算成功一天
    recordDayRound(item, day, net > 0);
  });
}

// 同一轮同一（词，题型）最多 3 次作答；新建实例即新的一轮
export class RoundAttempts {
  private counts: Map<string, number> = new Map<string, number>();

  canAttempt(wordKey: string, type: string): boolean {
    const used = this.counts.get(`${wordKey}|${type}`);
    return used === undefined || used < MAX_ATTEMPTS_PER_ROUND;
  }

  record(wordKey: string, type: string): boolean {
    if (!this.canAttempt(wordKey, type)) {
      return false;
    }
    const key = `${wordKey}|${type}`;
    const used = this.counts.get(key);
    this.counts.set(key, used === undefined ? 1 : used + 1);
    return true;
  }
}
