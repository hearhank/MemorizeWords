import { AppState, ConsolidationChain, ConsolidationItem, ItemKind } from '../model/Models';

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

// 每轮一条链：按本轮结束时间降序，最近学的轮次排在最前
export function chainsOf(state: AppState, userId: string): ConsolidationChain[] {
  const list: ConsolidationChain[] = [];
  for (const chain of state.consolidation) {
    if (chain.userId === userId) {
      list.push(chain);
    }
  }
  // 先按本轮结束时间，再按轮次：同一时刻创建的用例（roundEndAt 都是 0）也要有稳定顺序
  list.sort((a: ConsolidationChain, b: ConsolidationChain) => {
    const byEnd = b.roundEndAt - a.roundEndAt;
    return byEnd !== 0 ? byEnd : roundIndexOf(b) - roundIndexOf(a);
  });
  return list;
}

// 按「用户 + 日期 + 轮次」精确取链。轮次号每天从 1 重来，
// 只按轮次取会让昨天第 N 轮的链被今天的第 N 轮撞掉。
export function chainForRound(state: AppState, userId: string, day: string,
  roundIndex: number): ConsolidationChain | undefined {
  return state.consolidation.find((chain: ConsolidationChain) =>
    chain.userId === userId && chain.day === day && roundIndexOf(chain) === roundIndex);
}

// 还能练：waiting5 / waiting30；done / expired 都不算
export function chainActionable(chain: ConsolidationChain): boolean {
  return chain.stage === STAGE_WAITING5 || chain.stage === STAGE_WAITING30;
}

// 这一次巩固是第几次：进入 waiting30 说明第一次已经做完
export function stepOf(chain: ConsolidationChain): number {
  return chain.stage === STAGE_WAITING30 ? 2 : 1;
}

// 提醒行按「日期 + 轮次」分 kind：一轮一行，多轮提醒可以同时存在。
// 学习者不进 kind——消息表已有 user_id 列，去重与清理按它分（旧版靠 kind 编用户，已废弃）。
export const CONSOLIDATION_KIND: string = 'consolidation';
const KIND_SEP: string = '|';

export interface ConsolidationRef {
  day: string;
  round: number;
}

export function consolidationKindOf(day: string, round: number): string {
  return `${CONSOLIDATION_KIND}${KIND_SEP}${day}${KIND_SEP}${round}`;
}

// 解析失败返回 undefined。旧版本的单数 'consolidation'、带用户的旧格式、
// 以及完成记录 'consolidation-done' 都解析不出来——调用方据此判断「这条提醒已经无处可去」。
export function parseConsolidationKind(kind: string): ConsolidationRef | undefined {
  const parts = kind.split(KIND_SEP);
  if (parts.length !== 3 || parts[0] !== CONSOLIDATION_KIND) {
    return undefined;
  }
  if (parts[1].length === 0) {
    return undefined;
  }
  const round = digitValue(parts[2]);
  if (round < 0) {
    return undefined;
  }
  return { day: parts[1], round: round };
}

// 只有能解析出完整身份的行才是「某一轮的巩固提醒」
export function isConsolidationKind(kind: string): boolean {
  return parseConsolidationKind(kind) !== undefined;
}

// 手写逐字符校验：Number('') 返 0、Number(' 3') 返 3，脏 kind 会被当成合法轮次
function digitValue(text: string): number {
  if (text.length === 0) {
    return -1;
  }
  let parsed = 0;
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code < 48 || code > 57) {
      return -1;
    }
    parsed = parsed * 10 + (code - 48);
  }
  return parsed;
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
  const existing = chainForRound(state, userId, day, roundIndex);
  if (existing && existing.stage !== STAGE_EXPIRED) {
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
    // 同一天同一轮但已是 expired：原地换掉，不另起一条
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

// 提醒标题：消息中心与系统通知共用一份，避免两处文案跑偏
export function consolidationTitle(round: number, step: number, zh: boolean): string {
  if (step === 2) {
    return zh ? `第${round}轮 · 第 2 次短时巩固` : `Round ${round} · second quick review`;
  }
  return zh ? `第${round}轮 · 该做短时巩固了` : `Round ${round} · quick review ready`;
}

export function consolidationBody(zh: boolean): string {
  return zh ? '把上一轮的卡片再练一遍，记忆会更牢。'
    : 'Go over the last round once more; it makes the words stick.';
}

// 到点时该显示哪一条；未到点返回空串
export function promptTitleOf(chain: ConsolidationChain, now: number, zh: boolean): string {
  const promptState = promptStateOf(chain, now);
  if (promptState === PROMPT_NONE) {
    return '';
  }
  return consolidationTitle(chainRoundOf(chain), promptState === PROMPT_SECOND ? 2 : 1, zh);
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

// 消息页顶部三数，互不重叠，全部按「消息中心里还留着的记录」来数：
//   完成 = 24 小时内写下的 completion 消息（consolidation-done），消息过期次数就过期
//   待完成 = 今天的巩固提醒行（到点未做）
//   过期 = 日期早于今天、仍留着的巩固提醒行（跨天错过窗口，仍可补做）
export interface ConsolidationStats {
  done: number;
  expired: number;
  pending: number;
}

// 完成记录在消息中心最多留 24 小时：统计与列表用同一个窗口，避免两边对不上
export const CONSOLIDATION_DONE_KIND: string = 'consolidation-done';
export const CONSOLIDATION_DONE_KEEP_MS: number = 24 * 60 * 60 * 1000;

export function consolidationStatsOf(state: AppState, userId: string, day: string,
  now: number): ConsolidationStats {
  const stats: ConsolidationStats = {
    done: 0,
    expired: 0,
    pending: 0
  };
  for (const message of state.messages) {
    if (message.userId !== userId) {
      continue;
    }
    if (message.kind === CONSOLIDATION_DONE_KIND) {
      // 过期消息会被 pruneMessages 清掉，这里再兜一层窗口判断
      if (now - message.createdAt <= CONSOLIDATION_DONE_KEEP_MS) {
        stats.done += 1;
      }
      continue;
    }
    const ref = parseConsolidationKind(message.kind);
    if (ref === undefined) {
      continue;
    }
    if (ref.day === day) {
      stats.pending += 1;
    } else {
      stats.expired += 1;
    }
  }
  return stats;
}
