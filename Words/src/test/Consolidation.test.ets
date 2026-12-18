import { describe, expect, it } from '@ohos/hypium';
import { AppMessage, AppState, ConsolidationChain, ConsolidationItem, ItemKind, createEmptyState } from '../main/ets/model/Models';
import { itemStateOf, settleDay, tallyAttempt, typeScoreOf } from '../main/ets/logic/Score';
import {
  STAGE_DONE,
  STAGE_WAITING30,
  STAGE_WAITING5,
  chainActionable,
  chainForRound,
  chainRoundOf,
  chainsOf,
  completeFirst,
  completeSecond,
  consolidationKindOf,
  consolidationDoneCount,
  CONSOLIDATION_DONE_KIND,
  consolidationPack,
  consolidationStatsOf,
  firstPromptDue,
  markFirstStarted,
  markSecondStarted,
  parseConsolidationKind,
  promptStateOf,
  PROMPT_FIRST,
  PROMPT_NONE,
  PROMPT_SECOND,
  secondPromptAt,
  secondPromptDue,
  startConsolidation,
  stepOf
} from '../main/ets/logic/Consolidation';

const USER = 'u1';
const DAY = '2026-01-01';
const MIN = 60 * 1000;

function wordItem(key: string, type: string): ConsolidationItem {
  return { kind: ItemKind.WORD, key: key, type: type };
}

function phonemeItem(key: string): ConsolidationItem {
  return { kind: ItemKind.PHONEME, key: key, type: 'sound' };
}

function candidates(): ConsolidationItem[] {
  return [wordItem('cat', 'meaning'), phonemeItem('æ'), wordItem('dog', 'spelling')];
}

function start(state: AppState, roundIndex: number = 1, roundEndAt: number = 0, size: number = 0,
  day: string = DAY): ConsolidationChain | null {
  return startConsolidation(state, USER, day, roundIndex, roundEndAt, candidates(), size, [], false, () => 0.5);
}

function mustChain(chain: ConsolidationChain | null): ConsolidationChain {
  if (!chain) {
    throw new Error('missing consolidation chain');
  }
  return chain;
}

// 消息中心的一行：提醒 kind 或完成记录 kind
function addMessage(state: AppState, kind: string, createdAt: number): void {
  const message: AppMessage = {
    id: `m${state.messages.length}`,
    kind: kind,
    userId: USER,
    title: 't',
    body: 'b',
    createdAt: createdAt,
    read: false
  };
  state.messages.push(message);
}

export default function consolidationTest() {
  describe('Consolidation', () => {
    it('first_round_creates_waiting5_chain', 0, () => {
      const state = createEmptyState();
      const chain = mustChain(start(state));
      expect(chain.stage).assertEqual(STAGE_WAITING5);
      // 整轮全量：三个候选全部进包
      expect(chain.pack.length).assertEqual(3);
      expect(chain.firstDoneAt).assertEqual(0);
      expect(chainsOf(state, USER).length).assertEqual(1);
    });

    // 每轮一条链：新一轮不会把上一轮还没发完的提醒挤掉
    it('every_round_keeps_its_own_chain', 0, () => {
      const state = createEmptyState();
      const first = mustChain(start(state, 1));
      expect(first.roundIndex).assertEqual(1);
      const second = mustChain(start(state, 2));
      expect(second.roundIndex).assertEqual(2);
      expect(chainsOf(state, USER).length).assertEqual(2);
      // 降序：最近的轮次排最前
      expect(chainRoundOf(chainsOf(state, USER)[0])).assertEqual(2);
      expect(chainForRound(state, USER, DAY, 1) === first).assertTrue();
      expect(chainForRound(state, USER, DAY, 2) === second).assertTrue();
    });

    // 消息页顶部三数互斥，且全部按消息中心现存的记录来数：
    // 完成 = 24 小时内的 completion 消息（过期即不计）；今天到点未做算待完成；跨天未做算过期
    it('stats_split_done_expired_pending', 0, () => {
      const state = createEmptyState();
      const now = 10 * MIN;
      start(state, 1, 0, 0, DAY);            // 今天、已到点
      start(state, 2, now, 0, DAY);          // 今天、还没到点（再过 5 分钟才提示）
      start(state, 1, 0, 0, '2025-12-31');   // 跨天未完成，仍可补做
      // 到点的链在消息中心留一行提醒；完成的留一行 completion 记录
      addMessage(state, consolidationKindOf(DAY, 1), now);
      addMessage(state, consolidationKindOf('2025-12-31', 1), now);
      addMessage(state, CONSOLIDATION_DONE_KIND, now - MIN);
      // 超过 24 小时的完成记录不再计数（消息本身也会被 pruneMessages 清掉）
      addMessage(state, CONSOLIDATION_DONE_KIND, now - 25 * 60 * MIN);
      const stats = consolidationStatsOf(state, USER, DAY, now);
      expect(stats.done).assertEqual(1);
      expect(stats.pending).assertEqual(1);
      expect(stats.expired).assertEqual(1);
    });

    it('same_round_reuses_existing_chain', 0, () => {
      const state = createEmptyState();
      const first = mustChain(start(state, 1));
      const again = mustChain(start(state, 1));
      expect(again === first).assertTrue();
      expect(chainsOf(state, USER).length).assertEqual(1);
    });

    // 已完成的链不再需要：计数看 countedRounds，下一轮开始时顺手清掉
    it('finished_chains_are_pruned_on_next_round', 0, () => {
      const state = createEmptyState();
      const first = mustChain(start(state, 1));
      completeFirst(first, 10 * MIN);
      completeSecond(first);
      expect(first.stage).assertEqual(STAGE_DONE);
      start(state, 2);
      expect(chainForRound(state, USER, DAY, 1) === undefined).assertTrue();
      expect(chainForRound(state, USER, DAY, 2) === undefined).assertFalse();
    });

    // 轮次号每天从 1 重来：只按轮次取链会让昨天第 N 轮被今天第 N 轮撞掉
    it('cross_day_rounds_do_not_collide', 0, () => {
      const state = createEmptyState();
      const day1 = mustChain(start(state, 2, 0, 0, '2026-01-01'));
      const day2 = mustChain(start(state, 2, 0, 0, '2026-01-02'));
      expect(day1 === day2).assertFalse();
      expect(chainForRound(state, USER, '2026-01-01', 2) === day1).assertTrue();
      expect(chainForRound(state, USER, '2026-01-02', 2) === day2).assertTrue();
      expect(chainsOf(state, USER).length).assertEqual(2);
    });

    // 提醒行 kind 带日期 + 轮次：一轮一行，多轮提醒可以同时存在（归属人走消息的 userId 列）
    it('consolidation_kind_roundtrips', 0, () => {
      const kind = consolidationKindOf(DAY, 3);
      const ref = parseConsolidationKind(kind);
      expect(ref === undefined).assertFalse();
      if (ref) {
        expect(ref.day).assertEqual(DAY);
        expect(ref.round).assertEqual(3);
      }
      // 完成记录、旧版单数 kind、旧版带用户的 kind 都解析不出完整身份
      expect(parseConsolidationKind('consolidation-done') === undefined).assertTrue();
      expect(parseConsolidationKind('consolidation') === undefined).assertTrue();
      expect(parseConsolidationKind('review') === undefined).assertTrue();
      expect(parseConsolidationKind(`consolidation|${USER}|${DAY}|3`) === undefined).assertTrue();
      expect(parseConsolidationKind(`consolidation|${DAY}|x`) === undefined).assertTrue();
      expect(parseConsolidationKind(`consolidation|${DAY}|`) === undefined).assertTrue();
      // 同一天不同轮次、同轮次不同天都必须区分开
      expect(consolidationKindOf(DAY, 3) === consolidationKindOf(DAY, 4)).assertFalse();
      expect(consolidationKindOf('2026-01-02', 3) === kind).assertFalse();
    });

    it('actionable_covers_both_waiting_stages_only', 0, () => {
      const chain = mustChain(start(createEmptyState(), 1));
      expect(chainActionable(chain)).assertTrue();
      expect(stepOf(chain)).assertEqual(1);
      completeFirst(chain, 10 * MIN);
      expect(chainActionable(chain)).assertTrue();
      expect(stepOf(chain)).assertEqual(2);
      completeSecond(chain);
      expect(chainActionable(chain)).assertFalse();
    });

    // 两轮各自的两次提醒互不影响：上一轮的第二条到点时，下一轮已经在等着
    it('two_rounds_keep_two_independent_prompts', 0, () => {
      const state = createEmptyState();
      const first = mustChain(start(state, 1, 0));
      const second = mustChain(start(state, 2, 20 * MIN));
      completeFirst(first, 10 * MIN);
      // 第 1 轮第二次到点（10 + 30），第 2 轮第一次也到点（20 + 5）
      expect(promptStateOf(chainForRound(state, USER, DAY, 1), 41 * MIN)).assertEqual(PROMPT_SECOND);
      expect(promptStateOf(chainForRound(state, USER, DAY, 2), 41 * MIN)).assertEqual(PROMPT_FIRST);
      expect(second.stage).assertEqual(STAGE_WAITING5);
    });

    // 提示不过期：到点就一直留着，直到开始/完成/换轮/跨天
    it('first_prompt_never_expires', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      expect(firstPromptDue(chain, 6 * MIN)).assertTrue();
      expect(firstPromptDue(chain, 9 * MIN)).assertTrue();
      expect(firstPromptDue(chain, 10 * 60 * MIN)).assertTrue();
      expect(chain.stage).assertEqual(STAGE_WAITING5);
    });

    it('started_first_consolidation_does_not_expire', 0, () => {
      // 点过开始：阶段保持 waiting5，之后多晚完成都算完成
      const chain = mustChain(start(createEmptyState()));
      markFirstStarted(chain, 6 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING5);
      completeFirst(chain, 20 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING30);
    });

    // 第二段依然依赖第一段：首段没完成就不会有第二次提示
    it('second_prompt_never_expires_and_waits_for_first', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      // 首段未完成：再久也不提示第二段
      expect(secondPromptDue(chain, 200 * MIN)).assertFalse();
      completeFirst(chain, 10 * MIN);
      // 首次重练完成后 30 分钟
      expect(secondPromptAt(chain)).assertEqual(40 * MIN);
      expect(secondPromptDue(chain, 39 * MIN)).assertFalse();
      expect(secondPromptDue(chain, 40 * MIN)).assertTrue();
      // 超过提示点依然提示（不过期）
      expect(secondPromptDue(chain, 200 * MIN)).assertTrue();
      expect(chain.stage).assertEqual(STAGE_WAITING30);
    });

    it('started_second_consolidation_does_not_expire', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      completeFirst(chain, 10 * MIN);
      markSecondStarted(chain, 36 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING30);
    });

    it('late_first_completion_still_gets_second_prompt', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      completeFirst(chain, 40 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING30);
      // 首次完成晚也不影响：第二次提示固定在其后 30 分钟
      expect(secondPromptAt(chain)).assertEqual(70 * MIN);
      expect(secondPromptDue(chain, 70 * MIN)).assertTrue();
    });

    it('second_completion_finishes_chain', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      completeFirst(chain, 10 * MIN);
      completeSecond(chain);
      expect(chain.stage).assertEqual(STAGE_DONE);
    });

    it('consolidation_does_not_touch_show_count', 0, () => {
      const state = createEmptyState();
      state.itemStates.push({
        userId: USER,
        wordKey: 'cat',
        passDays: 1,
        lastPassDay: DAY,
        showCount: 3,
        lastAt: 50,
        createdDay: DAY,
        errorCount: 0,
        correctStreak: 0, correctCount: 0, wrongStreak: 0
      });
      mustChain(start(state));
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.showCount).assertEqual(3);
      }
    });

    // 巩固的作答进日结算、影响题型，但不算轮、不推天数
    it('consolidation_answers_join_daily_settlement', 0, () => {
      const state = createEmptyState();
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      settleDay(state, USER, DAY);
      const row = typeScoreOf(state, USER, 'cat', 'meaning');
      expect(row === undefined).assertFalse();
      if (row) {
        expect(row.score).assertEqual(1);
        expect(row.passDay).assertEqual(DAY);
      }
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.passDays).assertEqual(0);
      }
    });

    it('single_round_day_puts_new_words_in_pack_first', 0, () => {
      const list = [wordItem('old', 'spelling'), wordItem('n1', 'audio'), wordItem('n2', 'meaning')];
      const pack = consolidationPack(list, ['n1', 'n2'], true, 0, () => 0.5);
      expect(pack.length).assertEqual(3);
      expect(pack[0].key).assertEqual('n1');
      expect(pack[1].key).assertEqual('n2');
      expect(pack[2].key).assertEqual('old');
    });

    it('pack_keeps_every_candidate_and_drops_duplicates', 0, () => {
      const list = [wordItem('a', 'audio'), wordItem('a', 'audio'), phonemeItem('æ'), wordItem('b', 'meaning')];
      const pack = consolidationPack(list, [], false, 0, () => 0.5);
      // 同词同题型只留一份，其余全部保留
      expect(pack.length).assertEqual(3);
      let sameWord = 0;
      let phoneme = 0;
      for (const item of pack) {
        if (item.kind === ItemKind.WORD && item.key === 'a') {
          sameWord += 1;
        }
        if (item.kind === ItemKind.PHONEME && item.key === 'æ') {
          phoneme += 1;
        }
      }
      expect(sameWord).assertEqual(1);
      expect(phoneme).assertEqual(1);
    });

    it('sample_size_truncates_pack', 0, () => {
      const list = [wordItem('a', 'audio'), wordItem('b', 'audio'), wordItem('c', 'audio')];
      // 抽查模式只取前 size 个，去重后仍然截断
      expect(consolidationPack(list, [], false, 2, () => 0.5).length).assertEqual(2);
      expect(consolidationPack(list, [], false, 9, () => 0.5).length).assertEqual(3);
      expect(consolidationPack(list, [], false, 0, () => 0.5).length).assertEqual(3);
    });

    it('chain_uses_sample_size', 0, () => {
      const chain = mustChain(start(createEmptyState(), 1, 0, 2));
      expect(chain.pack.length).assertEqual(2);
    });

    // 首页状态区显示的当天短时复习次数只看计数键，不受链被替换影响。
    // 键里的序号是「学习轮次 × 10 + 第几次」，所以同一天每轮的两步各自算一次。
    it('done_count_reads_todays_counted_keys', 0, () => {
      const state = createEmptyState();
      state.countedRounds = [
        `${USER}|${DAY}#11#consolidation#done`,
        `${USER}|${DAY}#12#consolidation#done`,
        `${USER}|${DAY}#21#consolidation#done`,
        `${USER}|${DAY}#1#normal#done`,
        `${USER}|2026-01-02#11#consolidation#done`,
        `u2|${DAY}#11#consolidation#done`
      ];
      expect(consolidationDoneCount(state, USER, DAY)).assertEqual(3);
      expect(consolidationDoneCount(state, USER, '2026-01-02')).assertEqual(1);
      expect(consolidationDoneCount(state, 'u2', DAY)).assertEqual(1);
      expect(consolidationDoneCount(state, 'u3', DAY)).assertEqual(0);
    });

    // 提醒的整条时间线：轮次结束 +5 分钟 → 第一次；首次完成 +30 分钟 → 第二次；全程不过期
    it('prompt_timeline_first_then_thirty_minutes', 0, () => {
      const chain = mustChain(start(createEmptyState(), 1, 10 * MIN));
      // 未到 5 分钟：不提示
      expect(promptStateOf(chain, 10 * MIN)).assertEqual(PROMPT_NONE);
      expect(promptStateOf(chain, 14 * MIN + 59 * 1000)).assertEqual(PROMPT_NONE);
      // 满 5 分钟：第一次提醒；放置一天也还在
      expect(promptStateOf(chain, 15 * MIN)).assertEqual(PROMPT_FIRST);
      expect(promptStateOf(chain, 20 * 60 * MIN)).assertEqual(PROMPT_FIRST);
      // 首次练完：进入等待期，不到 30 分钟不提示
      completeFirst(chain, 16 * MIN);
      expect(promptStateOf(chain, 45 * MIN + 59 * 1000)).assertEqual(PROMPT_NONE);
      expect(promptStateOf(chain, 46 * MIN)).assertEqual(PROMPT_SECOND);
      expect(promptStateOf(chain, 30 * 60 * MIN)).assertEqual(PROMPT_SECOND);
      // 两次都完成：不再提示
      completeSecond(chain);
      expect(promptStateOf(chain, 40 * 60 * MIN)).assertEqual(PROMPT_NONE);
      // 没有链时也不提示
      expect(promptStateOf(undefined, 100 * MIN)).assertEqual(PROMPT_NONE);
    });
  });
}
