import { describe, expect, it } from '@ohos/hypium';
import { AppState, ConsolidationChain, ConsolidationItem, DayState, ItemKind, createEmptyState } from '../main/ets/model/Models';
import { itemStateOf, settleDay, tallyAttempt, typeScoreOf } from '../main/ets/logic/Score';
import {
  STAGE_DONE,
  STAGE_EXPIRED,
  STAGE_WAITING30,
  STAGE_WAITING5,
  chainOf,
  completeFirst,
  completeSecond,
  consolidationRoundKey,
  consolidationPack,
  countConsolidationRound,
  firstPromptDue,
  expireIfStaleDay,
  markFirstStarted,
  markSecondStarted,
  refreshStage,
  secondPromptAt,
  secondPromptDue,
  startConsolidation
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

function start(state: AppState, roundIndex: number = 1, roundEndAt: number = 0, size: number = 0): ConsolidationChain | null {
  return startConsolidation(state, USER, DAY, roundIndex, roundEndAt, candidates(), size, [], false, () => 0.5);
}

function mustChain(chain: ConsolidationChain | null): ConsolidationChain {
  if (!chain) {
    throw new Error('missing consolidation chain');
  }
  return chain;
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
      expect(chainOf(state, USER) === undefined).assertFalse();
    });

    it('every_round_creates_its_own_chain', 0, () => {
      const state = createEmptyState();
      const first = mustChain(start(state, 1));
      expect(first.roundIndex).assertEqual(1);
      const second = mustChain(start(state, 2));
      expect(second.roundIndex).assertEqual(2);
      // 同一用户只保留一条链：新轮次替换旧轮次
      expect(chainOf(state, USER) === second).assertTrue();
    });

    it('same_round_reuses_existing_chain', 0, () => {
      const state = createEmptyState();
      const first = mustChain(start(state, 1));
      const again = mustChain(start(state, 1));
      expect(again === first).assertTrue();
    });

    it('first_prompt_expires_after_eight_minutes', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      expect(firstPromptDue(chain, 6 * MIN)).assertTrue();
      expect(firstPromptDue(chain, 9 * MIN)).assertFalse();
      expect(chain.stage).assertEqual(STAGE_EXPIRED);
    });

    it('started_first_consolidation_does_not_expire', 0, () => {
      // 8 分钟内点了开始：之后多晚完成都算完成
      const chain = mustChain(start(createEmptyState()));
      markFirstStarted(chain, 6 * MIN);
      refreshStage(chain, 20 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING5);
      completeFirst(chain, 20 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING30);
    });

    it('second_prompt_waits_twenty_five_minutes_after_first_done', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      completeFirst(chain, 10 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING30);
      expect(secondPromptAt(chain)).assertEqual(35 * MIN);
      expect(secondPromptDue(chain, 34 * MIN)).assertFalse();
      expect(secondPromptDue(chain, 35 * MIN)).assertTrue();
    });

    it('second_prompt_expires_thirty_minutes_after_first_done', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      completeFirst(chain, 10 * MIN);
      // 首次完成 + 30 分钟未开始 → 作废（此时还没到 25 分钟的提示点也会先作废）
      expect(secondPromptDue(chain, 41 * MIN)).assertFalse();
      expect(chain.stage).assertEqual(STAGE_EXPIRED);
    });

    it('started_second_consolidation_does_not_expire', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      completeFirst(chain, 10 * MIN);
      markSecondStarted(chain, 36 * MIN);
      refreshStage(chain, 90 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING30);
    });

    it('late_first_completion_still_gets_second_prompt', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      completeFirst(chain, 40 * MIN);
      expect(chain.stage).assertEqual(STAGE_WAITING30);
      expect(secondPromptAt(chain)).assertEqual(65 * MIN);
      expect(secondPromptDue(chain, 65 * MIN)).assertTrue();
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

    it('consolidation_round_counts_once_and_keeps_study_rounds', 0, () => {
      const day: DayState = {
        key: `${USER}|${DAY}`,
        userId: USER,
        date: DAY,
        sessions: 1,
        rounds: 1,
        studyRounds: 1,
        newIntroduced: 0,
        phonemes: [],
        phonemesShown: [],
        phonemesSettled: 0
      };
      const counted: string[] = [];
      const key = consolidationRoundKey(DAY, 1);
      expect(countConsolidationRound(day, key, counted)).assertTrue();
      expect(day.rounds).assertEqual(2);
      expect(day.studyRounds).assertEqual(1);
      expect(day.sessions).assertEqual(1);
      expect(countConsolidationRound(day, key, counted)).assertFalse();
      expect(day.rounds).assertEqual(2);
    });

    it('consolidation_answers_join_daily_settlement', 0, () => {
      const state = createEmptyState();
      tallyAttempt(state, USER, DAY, 'word', 'cat', 'meaning', true);
      settleDay(state, USER, DAY);
      const row = typeScoreOf(state, USER, 'cat', 'meaning');
      expect(row === undefined).assertFalse();
      if (row) {
        expect(row.score).assertEqual(2);
        expect(row.passDay).assertEqual(DAY);
      }
      const item = itemStateOf(state, USER, 'cat');
      if (item) {
        expect(item.passDays).assertEqual(1);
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

    it('expires_across_days', 0, () => {
      const chain = mustChain(start(createEmptyState()));
      expect(expireIfStaleDay(chain, '2026-01-02')).assertTrue();
      expect(chain.stage).assertEqual(STAGE_EXPIRED);
      expect(expireIfStaleDay(chain, DAY)).assertFalse();
    });
  });
}
