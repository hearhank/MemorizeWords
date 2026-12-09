import { describe, expect, it } from '@ohos/hypium';
import { ItemKind, QuizItem, SessionCard } from '../main/ets/model/Models';
import {
  PracticeSeed,
  QuizContent,
  StudyContent,
  allQuizItemsResolved,
  canResumeSnapshot,
  parsePracticeSnapshot,
  parseQuizSnapshot,
  parseStudySnapshot,
  practiceSnapshotText,
  quizSnapshotText,
  sessionFromContent,
  studySnapshotText
} from '../main/ets/logic/SessionResume';

function cards(): SessionCard[] {
  return [
    { kind: ItemKind.WORD, key: 'cat', word: 'cat', ipa: '/kæt/', pos: 'n.', meaning: 'a small animal' },
    { kind: ItemKind.PHONEME, key: 'æ', word: 'æ', ipa: 'æ', pos: '', meaning: 'cat' }
  ];
}

function studyContent(): StudyContent {
  return {
    userId: 'c1',
    mode: 'study',
    cards: cards(),
    words: ['cat'],
    sounds: ['æ']
  };
}

function quizItems(resolved: boolean[]): QuizItem[] {
  const items: QuizItem[] = [];
  for (const flag of resolved) {
    items.push({
      question: {
        kind: ItemKind.WORD, type: 'meaning', key: 'cat', prompt: 'p', hint: '', options: [], correctIndex: 0
      },
      attempts: 1,
      firstTry: 1,
      resolved: flag
    });
  }
  return items;
}

export default function sessionResumeTest() {
  describe('SessionResume', () => {
    it('study_snapshot_keeps_content_only', 0, () => {
      const text = studySnapshotText(studyContent(), 5000);
      const parsed = parseStudySnapshot(text);
      expect(parsed === null).assertFalse();
      if (parsed) {
        expect(parsed.savedAt).assertEqual(5000);
        expect(parsed.content.userId).assertEqual('c1');
        expect(parsed.content.mode).assertEqual('study');
        expect(parsed.content.cards.length).assertEqual(2);
        expect(parsed.content.cards[0].key).assertEqual('cat');
        expect(parsed.content.cards[1].key).assertEqual('æ');
        expect(parsed.content.words[0]).assertEqual('cat');
        expect(parsed.content.sounds[0]).assertEqual('æ');
      }
    });

    it('keeps_unfinished_content_until_the_next_day', 0, () => {
      // 用本地时间的当天 10:00 作基准：当天任何时刻都能续上，第二天零点起重新生成
      const savedAt = new Date(2026, 0, 5, 10, 0, 0).getTime();
      expect(canResumeSnapshot(savedAt, savedAt + 60 * 1000)).assertTrue();
      expect(canResumeSnapshot(savedAt, new Date(2026, 0, 5, 22, 0, 0).getTime())).assertTrue();
      expect(canResumeSnapshot(savedAt, new Date(2026, 0, 5, 23, 59, 0).getTime())).assertTrue();
      expect(canResumeSnapshot(savedAt, new Date(2026, 0, 6, 0, 1, 0).getTime())).assertFalse();
      // 时间戳缺失或明显在未来（时钟回拨过多）时丢弃
      expect(canResumeSnapshot(0, savedAt)).assertFalse();
      expect(canResumeSnapshot(savedAt + 2 * 60 * 60 * 1000, savedAt)).assertFalse();
    });

    it('broken_study_snapshot_is_rejected', 0, () => {
      expect(parseStudySnapshot('') === null).assertTrue();
      expect(parseStudySnapshot('not json') === null).assertTrue();
      expect(parseStudySnapshot('{}') === null).assertTrue();
      const empty = studyContent();
      empty.cards = [];
      expect(parseStudySnapshot(studySnapshotText(empty, 1)) === null).assertTrue();
      // kind 非法或卡片字段缺失时丢弃，避免恢复出空卡片
      const badKind = '{"savedAt":1,"content":{"userId":"c1","mode":"study","cards":' +
        '[{"kind":"video","key":"x","word":"x","ipa":"","pos":"","meaning":""}],"words":[],"sounds":[]}}';
      expect(parseStudySnapshot(badKind) === null).assertTrue();
      const missingWord = '{"savedAt":1,"content":{"userId":"c1","mode":"study","cards":' +
        '[{"kind":"word","key":"cat","ipa":"","pos":"","meaning":""}],"words":[],"sounds":[]}}';
      expect(parseStudySnapshot(missingWord) === null).assertTrue();
    });

    it('quiz_snapshot_keeps_item_seeds', 0, () => {
      const content: QuizContent = {
        userId: 'c1',
        noRound: false,
        items: [{ kind: ItemKind.WORD, key: 'cat' }, { kind: ItemKind.PHONEME, key: 'æ' }]
      };
      const parsed = parseQuizSnapshot(quizSnapshotText(content, 7000));
      expect(parsed === null).assertFalse();
      if (parsed) {
        expect(parsed.savedAt).assertEqual(7000);
        expect(parsed.content.noRound).assertFalse();
        expect(parsed.content.items.length).assertEqual(2);
        expect(parsed.content.items[0].key).assertEqual('cat');
        expect(parsed.content.items[1].kind).assertEqual(ItemKind.PHONEME);
      }
      const empty: QuizContent = { userId: 'c1', noRound: false, items: [] };
      expect(parseQuizSnapshot(quizSnapshotText(empty, 1)) === null).assertTrue();
      expect(parseQuizSnapshot('{"savedAt":1}') === null).assertTrue();
      const badKind = '{"savedAt":1,"content":{"userId":"c1","noRound":false,"items":' +
        '[{"kind":"video","key":"cat"}]}}';
      expect(parseQuizSnapshot(badKind) === null).assertTrue();
    });

    it('quiz_snapshot_keeps_chain_day', 0, () => {
      const content: QuizContent = {
        userId: 'c1',
        noRound: false,
        items: [{ kind: ItemKind.WORD, key: 'cat' }],
        roundIndex: 19,
        roundKind: 'consolidation',
        chainDay: '2026-11-30'
      };
      const parsed = parseQuizSnapshot(quizSnapshotText(content, 7000));
      expect(parsed === null).assertFalse();
      if (parsed) {
        // 跨零点恢复时靠它回链，丢了就只能靠开始时刻猜
        expect(parsed.content.chainDay).assertEqual('2026-11-30');
        expect(parsed.content.roundIndex).assertEqual(19);
      }
      // 空串的 chainDay 视为脏数据，整份快照丢弃
      const badChain = '{"savedAt":1,"content":{"userId":"c1","noRound":false,"items":' +
        '[{"kind":"word","key":"cat"}],"chainDay":""}}';
      expect(parseQuizSnapshot(badChain) === null).assertTrue();
    });

    it('quiz_snapshot_keeps_scored_flag', 0, () => {
      // 弱项练习这类轮次外练习：恢复后仍必须保持不计分
      const content: QuizContent = {
        userId: 'c1',
        noRound: false,
        items: [{ kind: ItemKind.WORD, key: 'cat' }],
        roundIndex: 4,
        scored: false
      };
      const parsed = parseQuizSnapshot(quizSnapshotText(content, 100));
      expect(parsed === null).assertFalse();
      if (parsed) {
        expect(parsed.content.scored).assertFalse();
      }
      const bad = '{"savedAt":1,"content":{"userId":"c1","noRound":false,"scored":"yes",' +
        '"items":[{"kind":"word","key":"cat"}]}}';
      expect(parseQuizSnapshot(bad) === null).assertTrue();
    });

    it('restored_session_starts_from_zero', 0, () => {
      const session = sessionFromContent(studyContent(), 1234);
      expect(session.userId).assertEqual('c1');
      expect(session.mode).assertEqual('study');
      expect(session.cards.length).assertEqual(2);
      expect(session.cards[0].key).assertEqual('cat');
      expect(session.index).assertEqual(0);
      expect(session.revealed).assertFalse();
      expect(session.results.length).assertEqual(0);
      expect(session.startedAt).assertEqual(1234);
    });

    it('round_completes_only_when_every_item_resolved', 0, () => {
      expect(allQuizItemsResolved([])).assertFalse();
      expect(allQuizItemsResolved(quizItems([true, false]))).assertFalse();
      expect(allQuizItemsResolved(quizItems([false, false]))).assertFalse();
      expect(allQuizItemsResolved(quizItems([true, true]))).assertTrue();
    });

    it('practice_seed_round_trips', 0, () => {
      const seed: PracticeSeed = { userId: 'c1', words: ['cat', 'dog'], sounds: ['æ'] };
      const parsed = parsePracticeSnapshot(practiceSnapshotText(seed, 9000));
      expect(parsed === null).assertFalse();
      if (parsed) {
        expect(parsed.savedAt).assertEqual(9000);
        expect(parsed.seed.words.length).assertEqual(2);
        expect(parsed.seed.sounds[0]).assertEqual('æ');
      }
      expect(parsePracticeSnapshot('{"savedAt":1}') === null).assertTrue();
      // 元素类型损坏的快照直接丢弃，避免后续出题抛错
      expect(parsePracticeSnapshot('{"savedAt":1,"seed":{"userId":"c1","words":[1],"sounds":[]}}') === null)
        .assertTrue();
      expect(parsePracticeSnapshot('{"savedAt":1,"seed":{"userId":"","words":[],"sounds":[]}}') === null)
        .assertTrue();
    });
  });
}
