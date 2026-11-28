import { AppState, ConsolidationChain, ConsolidationItem, DayState, ItemKind } from '../model/Models';

// 巩固链状态
export const STAGE_WAITING5: string = 'waiting5';
export const STAGE_WAITING30: string = 'waiting30';
export const STAGE_DONE: string = 'done';
export const STAGE_EXPIRED: string = 'expired';

// 第 1 轮结束后 5 分钟发第一条提示，8 分钟内未开始则作废
// （实际窗口比5分钟宽 3 分钟，给用户留出打开 App、点到按钮的时间）
export const FIRST_PROMPT_DELAY_MS: number = 5 * 60 * 1000;
export const FIRST_PROMPT_EXPIRE_MS: number = 8 * 60 * 1000;

// 第二次提示：首次巩固完成后 25 分钟出现，30 分钟内未开始则作废
export const SECOND_PROMPT_DELAY_MS: number = 25 * 60 * 1000;
export const SECOND_PROMPT_EXPIRE_MS: number = 30 * 60 * 1000;

function defaultRandom(): number {
  return Math.random();
}

function shuffle(items: ConsolidationItem[], random: () => number): ConsolidationItem[] {
  const copy = items.slice();
  for (let i = copy.length - 1; i > 0; i--) {
    const bound = Math.floor(random() * (i + 1));
    const j = Math.max(0, Math.min(i, bound));
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}

export function chainOf(state: AppState, userId: string): ConsolidationChain | undefined {
  return state.consolidation.find((chain: ConsolidationChain) => chain.userId === userId);
}

function itemKeyOf(item: ConsolidationItem): string {
  return `${item.kind}|${item.key}`;
}

// 从本轮全部单词与音标中抽取巩固包；当天只有 1 轮时优先包含当天新词
export function sampleConsolidation(
  candidates: ConsolidationItem[],
  newWordKeys: string[],
  size: number,
  singleRoundDay: boolean,
  random?: () => number
): ConsolidationItem[] {
  const rnd = random ? random : defaultRandom;
  if (size <= 0 || candidates.length === 0) {
    return [];
  }
  const seen: string[] = [];
  const unique: ConsolidationItem[] = [];
  for (const item of candidates) {
    const key = itemKeyOf(item);
    if (seen.includes(key)) {
      continue;
    }
    seen.push(key);
    unique.push(item);
  }
  let ordered: ConsolidationItem[];
  if (singleRoundDay) {
    const newItems: ConsolidationItem[] = [];
    const others: ConsolidationItem[] = [];
    for (const item of unique) {
      if (item.kind === ItemKind.WORD && newWordKeys.includes(item.key)) {
        newItems.push(item);
      } else {
        others.push(item);
      }
    }
    ordered = shuffle(newItems, rnd).concat(shuffle(others, rnd));
  } else {
    ordered = shuffle(unique, rnd);
  }
  const limit = Math.min(size, ordered.length);
  const result: ConsolidationItem[] = [];
  for (let i = 0; i < limit; i++) {
    result.push(ordered[i]);
  }
  return result;
}

function roundIndexOf(chain: ConsolidationChain): number {
  const value = chain.roundIndex;
  return value === undefined || value < 0 ? 0 : value;
}

// 每一轮结束后都会拥有（或替换）自己的巩固链；同一轮重复调用直接复用
export function startConsolidation(
  state: AppState,
  userId: string,
  day: string,
  roundIndex: number,
  roundEndAt: number,
  candidates: ConsolidationItem[],
  size: number,
  newWordKeys: string[],
  singleRoundDay: boolean,
  random?: () => number
): ConsolidationChain | null {
  const existing = chainOf(state, userId);
  if (existing && existing.day === day && existing.stage !== STAGE_EXPIRED &&
    roundIndexOf(existing) === roundIndex) {
    return existing;
  }
  const chain: ConsolidationChain = {
    userId: userId,
    day: day,
    roundEndAt: roundEndAt,
    roundIndex: roundIndex,
    stage: STAGE_WAITING5,
    pack: sampleConsolidation(candidates, newWordKeys, size, singleRoundDay, random),
    firstDoneAt: 0
  };
  if (existing) {
    const index = state.consolidation.indexOf(existing);
    state.consolidation[index] = chain;
  } else {
    state.consolidation.push(chain);
  }
  return chain;
}

function startedAtOf(value: number | undefined): number {
  return value === undefined || value < 0 ? 0 : value;
}

// 超过窗口且未开始才作废：已开始的巩固不再被计时器判超时
export function refreshStage(chain: ConsolidationChain, now: number): string {
  if (chain.stage === STAGE_WAITING5 && startedAtOf(chain.firstStartedAt) === 0 &&
    now >= chain.roundEndAt + FIRST_PROMPT_EXPIRE_MS) {
    chain.stage = STAGE_EXPIRED;
  }
  if (chain.stage === STAGE_WAITING30 && startedAtOf(chain.secondStartedAt) === 0 &&
    chain.firstDoneAt > 0 && now >= chain.firstDoneAt + SECOND_PROMPT_EXPIRE_MS) {
    chain.stage = STAGE_EXPIRED;
  }
  return chain.stage;
}

// 窗口内点开始即锁定本次巩固：之后多晚完成都算完成
export function markFirstStarted(chain: ConsolidationChain, now: number): void {
  if (chain.stage !== STAGE_WAITING5 || startedAtOf(chain.firstStartedAt) > 0) {
    return;
  }
  chain.firstStartedAt = now;
}

export function markSecondStarted(chain: ConsolidationChain, now: number): void {
  if (chain.stage !== STAGE_WAITING30 || startedAtOf(chain.secondStartedAt) > 0) {
    return;
  }
  chain.secondStartedAt = now;
}

export function firstPromptDue(chain: ConsolidationChain, now: number): boolean {
  const stage = refreshStage(chain, now);
  return stage === STAGE_WAITING5 && now >= chain.roundEndAt + FIRST_PROMPT_DELAY_MS;
}

// 第二次提示时间：首次完成后 25 分钟
export function secondPromptAt(chain: ConsolidationChain): number {
  return chain.firstDoneAt + SECOND_PROMPT_DELAY_MS;
}

export function secondPromptDue(chain: ConsolidationChain, now: number): boolean {
  if (refreshStage(chain, now) !== STAGE_WAITING30) {
    return false;
  }
  return now >= secondPromptAt(chain);
}

// 第一次巩固完成。即使晚于 +30 分钟也进入 waiting30，第二次提示照常发出
export function completeFirst(chain: ConsolidationChain, now: number): void {
  if (chain.stage !== STAGE_WAITING5) {
    return;
  }
  chain.firstDoneAt = now;
  chain.stage = STAGE_WAITING30;
}

export function completeSecond(chain: ConsolidationChain): void {
  if (chain.stage !== STAGE_WAITING30) {
    return;
  }
  chain.stage = STAGE_DONE;
}

// 跨日作废：链只对生成当天有效
export function expireIfStaleDay(chain: ConsolidationChain, day: string): boolean {
  if (chain.day !== day) {
    chain.stage = STAGE_EXPIRED;
    return true;
  }
  return false;
}

// 巩固轮计数键：day#consolidation#1|2
export function consolidationRoundKey(day: string, index: number): string {
  return `${day}#consolidation#${index}`;
}

export function shouldCountRound(countedKeys: string[], key: string): boolean {
  return !countedKeys.includes(key);
}

// 巩固完成计入总轮次 rounds，不影响受每日上限约束的 study_rounds
export function countConsolidationRound(day: DayState, key: string, countedKeys: string[]): boolean {
  if (!shouldCountRound(countedKeys, key)) {
    return false;
  }
  day.rounds += 1;
  countedKeys.push(key);
  return true;
}
