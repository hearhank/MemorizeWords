import { AppState, ConsolidationChain, ConsolidationItem, DayState, ItemKind } from '../model/Models';

// 巩固链状态
export const STAGE_WAITING5: string = 'waiting5';
export const STAGE_WAITING30: string = 'waiting30';
export const STAGE_DONE: string = 'done';
export const STAGE_EXPIRED: string = 'expired';

// 巩固范围：full 为整轮全量回归，sample 为抽取固定数量
export const CONSOLIDATION_FULL: string = 'full';
export const CONSOLIDATION_SAMPLE: string = 'sample';
// 传给 consolidationPack 的 0 表示不截断
const SIZE_FULL: number = 0;

// 第 1 轮结束后 5 分钟发第一条提示。提示不过期：没开始就一直留着，
// 只在开始后完成、换成新一轮的链、或跨天时才消失。
export const FIRST_PROMPT_DELAY_MS: number = 5 * 60 * 1000;

// 第二次提示：首次短时重练完成后 30 分钟出现，同样不过期
export const SECOND_PROMPT_DELAY_MS: number = 30 * 60 * 1000;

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

// 巩固包：去重后按 size 取前 N 个，size <= 0 时整轮全量；
// 当天只有 1 轮时把当天新词排在前面
export function consolidationPack(
  candidates: ConsolidationItem[],
  newWordKeys: string[],
  singleRoundDay: boolean,
  size: number = SIZE_FULL,
  random?: () => number
): ConsolidationItem[] {
  const rnd = random ? random : defaultRandom;
  if (candidates.length === 0 || size < 0) {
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
  if (!singleRoundDay) {
    ordered = shuffle(unique, rnd);
  } else {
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
  }
  if (size <= 0) {
    return ordered;
  }
  return ordered.slice(0, Math.min(size, ordered.length));
}

function roundIndexOf(chain: ConsolidationChain): number {
  const value = chain.roundIndex;
  return value === undefined || value < 0 ? 0 : value;
}

// 轮次是对外的身份：提醒 kind、计数键、练习会话都靠它对齐
export function chainRoundOf(chain: ConsolidationChain): number {
  return roundIndexOf(chain);
}

// 每轮一条链：按轮次降序，最近学的轮次排在最前
export function chainsOf(state: AppState, userId: string): ConsolidationChain[] {
  const list: ConsolidationChain[] = [];
  for (const chain of state.consolidation) {
    if (chain.userId === userId) {
      list.push(chain);
    }
  }
  list.sort((a: ConsolidationChain, b: ConsolidationChain) => roundIndexOf(b) - roundIndexOf(a));
  return list;
}

// 按轮次精确取链：完成结算与提醒点击都必须走这里，不能取「最近一条」
export function chainForRound(state: AppState, userId: string,
  roundIndex: number): ConsolidationChain | undefined {
  return state.consolidation.find((chain: ConsolidationChain) =>
    chain.userId === userId && roundIndexOf(chain) === roundIndex);
}

// 还能练：waiting5 / waiting30；done / expired 都不算
export function chainActionable(chain: ConsolidationChain): boolean {
  return chain.stage === STAGE_WAITING5 || chain.stage === STAGE_WAITING30;
}

// 提醒行按轮次分 kind：一轮一行，多轮提醒可以同时存在。
// 旧的单数 kind 仍被 isConsolidationKind 识别，老数据不会变成点不动的孤儿行。
export const CONSOLIDATION_KIND: string = 'consolidation';

export function consolidationKindOf(round: number): string {
  return `${CONSOLIDATION_KIND}-${round}`;
}

export function isConsolidationKind(kind: string): boolean {
  // 不能只看前缀：完成记录用的是 'consolidation-done'，误判成提醒会被清理逻辑删掉
  return kind === CONSOLIDATION_KIND || roundOfConsolidationKind(kind) >= 0;
}

// 从 kind 反解轮次；不是巩固提醒或解析失败返回 -1（调用方回退到「最近一条可练的链」）
export function roundOfConsolidationKind(kind: string): number {
  const prefix = `${CONSOLIDATION_KIND}-`;
  if (!kind.startsWith(prefix)) {
    return -1;
  }
  const rest = kind.substring(prefix.length);
  let parsed = 0;
  for (let i = 0; i < rest.length; i++) {
    const code = rest.charCodeAt(i);
    if (code < 48 || code > 57) {
      return -1;
    }
    parsed = parsed * 10 + (code - 48);
  }
  return rest.length === 0 ? -1 : parsed;
}

// 已完成的链不再需要：计数走 countedRounds，完成消息已单独入消息中心
function pruneFinishedChains(state: AppState, userId: string): void {
  const kept: ConsolidationChain[] = [];
  for (const chain of state.consolidation) {
    if (chain.userId === userId && (chain.stage === STAGE_DONE || chain.stage === STAGE_EXPIRED)) {
      continue;
    }
    kept.push(chain);
  }
  state.consolidation = kept;
}

// 每一轮结束后都会拥有自己的巩固链；同一轮重复调用直接复用。
// 不再替换别的轮次：上一轮的第二次提醒还没到点也会照常发生。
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
  const existing = chainForRound(state, userId, roundIndex);
  if (existing && existing.day === day && existing.stage !== STAGE_EXPIRED) {
    return existing;
  }
  const chain: ConsolidationChain = {
    userId: userId,
    day: day,
    roundEndAt: roundEndAt,
    roundIndex: roundIndex,
    stage: STAGE_WAITING5,
    pack: consolidationPack(candidates, newWordKeys, singleRoundDay, size, random),
    firstDoneAt: 0
  };
  pruneFinishedChains(state, userId);
  if (existing) {
    // 同轮次但跨天重学：原地换掉，不另起一条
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

// 到点即提示，不看开始时间也不设过期：只有完成、换链、跨天才会让它消失
export function firstPromptDue(chain: ConsolidationChain, now: number): boolean {
  return chain.stage === STAGE_WAITING5 && now >= chain.roundEndAt + FIRST_PROMPT_DELAY_MS;
}

// 第二次提示时间：首次完成后 30 分钟
export function secondPromptAt(chain: ConsolidationChain): number {
  return chain.firstDoneAt + SECOND_PROMPT_DELAY_MS;
}

// 第二段依赖第一段：只有首次巩固已经完成（firstDoneAt 已写、阶段转到 waiting30）才会提示
export function secondPromptDue(chain: ConsolidationChain, now: number): boolean {
  return chain.stage === STAGE_WAITING30 && chain.firstDoneAt > 0 && now >= secondPromptAt(chain);
}

// 当前该弹哪一次提醒：none / first / second。
// 消息中心只靠这一个函数决定文案与是否可点，时间线可以直接单测。
export const PROMPT_NONE: string = 'none';
export const PROMPT_FIRST: string = 'first';
export const PROMPT_SECOND: string = 'second';

export function promptStateOf(chain: ConsolidationChain | undefined, now: number): string {
  if (chain === undefined) {
    return PROMPT_NONE;
  }
  if (secondPromptDue(chain, now)) {
    return PROMPT_SECOND;
  }
  if (firstPromptDue(chain, now)) {
    return PROMPT_FIRST;
  }
  return PROMPT_NONE;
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

// 今天已完成的短时巩固次数：计数据键形如 用户|日期#序号#consolidation#done
// 链每轮会被替换，直接数计数键才是当天累计值
export function consolidationDoneCount(state: AppState, userId: string, day: string): number {
  const prefix = `${userId}|${day}#`;
  let count = 0;
  for (const key of state.countedRounds) {
    if (key.startsWith(prefix) && key.endsWith('#consolidation#done')) {
      count += 1;
    }
  }
  return count;
}
