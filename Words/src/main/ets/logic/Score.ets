import { AppState, DayScore, GraduatedWord, ItemState, TypeScore } from '../model/Models';

// 五个词题型及其固定顺序，分数并列时按此顺序取舍
export const WORD_QUIZ_TYPES: string[] = ['audio', 'meaning', 'spelling', 'sound', 'listen-spell', 'listen-word'];

// 六种词题型的显示名：设置页与报表页共用，避免两处英文文案各自漂移
export function quizTypeLabelEn(type: string): string {
  if (type === 'audio') {
    return 'Listen and choose the meaning';
  }
  if (type === 'meaning') {
    return 'Choose the word for a meaning';
  }
  if (type === 'spelling') {
    return 'Spell from the meaning';
  }
  if (type === 'sound') {
    return 'Choose the word with a sound';
  }
  if (type === 'listen-word') {
    return 'Listen and choose the word';
  }
  return 'Spell from the sound';
}

export function quizTypeLabelZh(type: string): string {
  if (type === 'audio') {
    return '听音选义';
  }
  if (type === 'meaning') {
    return '看义选词';
  }
  if (type === 'spelling') {
    return '看义拼词';
  }
  if (type === 'sound') {
    return '音标辩词';
  }
  if (type === 'listen-word') {
    return '听音选词';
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
    wrongStreak: 0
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
    lastPassDay: ''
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
    wrongStreak: 0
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

// 出题题型：优先最低分的未通过题型；全部通过时取最低分；全部 N/A 时返回空串
export function pickType(scores: TypeScore[], disabled: string[]): string {
  const enabled = enabledTypes(disabled);
  let best = '';
  let bestScore = SCORE_SENTINEL;
  let bestOrder = WORD_QUIZ_TYPES.length;
  let foundUnpassed = false;
  for (const type of enabled) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || isNA(score) || score.passDay !== '') {
      continue;
    }
    const order = typeOrder(type);
    if (!foundUnpassed || score.score < bestScore || (score.score === bestScore && order < bestOrder)) {
      foundUnpassed = true;
      best = type;
      bestScore = score.score;
      bestOrder = order;
    }
  }
  if (foundUnpassed) {
    return best;
  }
  for (const type of enabled) {
    const score = scores.find((item: TypeScore) => item.type === type);
    if (!score || isNA(score)) {
      continue;
    }
    const order = typeOrder(type);
    if (best === '' || score.score < bestScore || (score.score === bestScore && order < bestOrder)) {
      best = type;
      bestScore = score.score;
      bestOrder = order;
    }
  }
  return best;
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

export function netOf(row: DayScore): number {
  return 2 * row.correct - row.wrong;
}

export function isPassRow(row: DayScore): boolean {
  return netOf(row) >= 1;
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

// 日终结算：以 day_score.settled 为唯一依据，重复调用不会重复计分
export interface DaySettleResult {
  rows: number;
  // 当天答对（有题型净分 >= 1）的词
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
  const passedWords: string[] = [];
  for (const row of rows) {
    if (row.kind === 'word') {
      const score = ensureTypeScore(state, userId, row.itemKey, row.type);
      score.score += netOf(row);
      if (!answeredWords.includes(row.itemKey)) {
        answeredWords.push(row.itemKey);
      }
      if (isPassRow(row)) {
        if (score.passDay === '') {
          score.passDay = day;
        }
        score.passCount += 1;
        // 题型级最近答对日：组卡据此判断「今天所有题型是否都答对」，跨轮累计
        score.lastPassDay = day;
        if (!passedWords.includes(row.itemKey)) {
          passedWords.push(row.itemKey);
        }
      }
    }
    row.settled = 1;
    // 结算后清零计数：同一天下一轮再次作答时重新累计，避免重复计分
    row.correct = 0;
    row.wrong = 0;
  }
  // 学习天数只认「答对」：当天有任何题型净分 >= 1 才算过了一天
  for (const wordKey of passedWords) {
    const item = ensureItemState(state, userId, wordKey);
    if (item.lastPassDay !== day) {
      item.passDays += 1;
      item.lastPassDay = day;
    }
    item.noPassStreak = 0;
  }
  return { rows: rows.length, passedWords: passedWords, answeredWords: answeredWords };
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
