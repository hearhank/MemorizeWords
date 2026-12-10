import { describe, expect, it } from '@ohos/hypium';
import { common } from '@kit.AbilityKit';
import {
  AppState,
  CardTarget,
  DayScore,
  DictEntry,
  GraduatedWord,
  ItemKind,
  ItemState,
  Library,
  PhonemeState,
  QuizSession,
  REASON_NONE,
  RoundLog,
  Session,
  TypeScore,
  UserProfile,
  createEmptyState
} from '../main/ets/model/Models';
import { StoreHost } from '../main/ets/data/store/StoreHost';
import { LearningStore } from '../main/ets/data/store/LearningStore';
import { practiceCountToday, recordDayRound } from '../main/ets/logic/Score';
import { dayKeyOf } from '../main/ets/logic/Scheduler';
import { DictionaryStore } from '../main/ets/data/store/DictionaryStore';
import { LibraryStore } from '../main/ets/data/store/LibraryStore';
import { UserStore } from '../main/ets/data/store/UserStore';
import {
  DAY_SCORE_COLUMNS,
  GRADUATED_WORD_COLUMNS,
  ITEM_STATE_COLUMNS,
  PHONEME_STATE_COLUMNS,
  TYPE_SCORE_COLUMNS,
  dayScoreRow,
  graduatedWordRow,
  itemStateRow,
  phonemeStateRow,
  rowCells,
  typeScoreRow
} from '../main/ets/data/RowShape';
import { dictSignature } from '../main/ets/data/DictRow';

// 显式标脏的域：flushState 只在被标记时才对它们做全表签名比对，
// 所以"状态变了却没标脏"等于这部分数据永远不会落库。
const DOMAINS: string[] = [
  'dictionary', 'dictionaryEdits', 'libraries', 'itemStates',
  'typeScores', 'graduatedWords', 'phonemeStates', 'dayScores', 'rounds'
];

const USER = 'u1';

// 记录 host 收到的标脏调用，用来和"实际发生变化的域"对账
class DomainProbe implements StoreHost {
  state: AppState;
  context: common.Context | null = null;
  session: Session | null = null;
  quiz: QuizSession | null = null;
  lastStudyWords: string[] = [];
  lastStudySounds: string[] = [];
  demo: boolean = false;
  marked: string[] = [];

  constructor(state: AppState) {
    this.state = state;
  }

  private mark(domain: string): void {
    if (this.marked.indexOf(domain) < 0) {
      this.marked.push(domain);
    }
  }

  save(): Promise<void> {
    return Promise.resolve();
  }

  persist(): Promise<boolean> {
    return Promise.resolve(true);
  }

  publishCard(): void {
  }

  syncNotices(): void {
  }

  logMessage(_kind: string, _title: string, _body: string): void {
  }

  reportError(_scope: string, _code: string, _detail: string): void {
  }

  createStarterLibrary(_userId: string): string {
    return '';
  }

  createBuiltinLibrary(_userId: string, _packId: string): boolean {
    return false;
  }

  dropSnapshotsOf(_userId: string): void {
  }

  cardConfigChanged(): boolean {
    return false;
  }

  rebuildDatabase(): Promise<void> {
    return Promise.resolve();
  }

  markCardDirty(): void {
  }

  markDictionaryDirty(): void {
    this.mark('dictionary');
  }

  markDictionaryEditsDirty(): void {
    this.mark('dictionaryEdits');
  }

  markRoundsDirty(): void {
    this.mark('rounds');
  }

  markDayScoresDirty(): void {
    this.mark('dayScores');
  }

  markPhonemeStatesDirty(): void {
    this.mark('phonemeStates');
  }

  markTypeScoresDirty(): void {
    this.mark('typeScores');
  }

  markGraduatedWordsDirty(): void {
    this.mark('graduatedWords');
  }

  markItemStatesDirty(): void {
    this.mark('itemStates');
  }

  markLibrariesDirty(): void {
    this.mark('libraries');
  }

  refreshReminder(): void {
  }

  scheduleReminder(title: string, content: string, at: number): Promise<number> {
    return Promise.resolve(0);
  }

  cancelReminder(id: number): Promise<void> {
    return Promise.resolve();
  }
}

function dictFingerprint(list: DictEntry[]): string {
  const parts: string[] = [];
  for (const entry of list) {
    parts.push(dictSignature(entry));
  }
  return parts.join('\n');
}

function libraryFingerprint(list: Library[]): string {
  const parts: string[] = [];
  for (const lib of list) {
    parts.push(JSON.stringify(lib));
  }
  return parts.join('\n');
}

function itemFingerprint(list: ItemState[]): string {
  const parts: string[] = [];
  for (const item of list) {
    parts.push(rowCells(ITEM_STATE_COLUMNS, itemStateRow(item)).join('\u0001'));
  }
  return parts.join('\n');
}

function typeFingerprint(list: TypeScore[]): string {
  const parts: string[] = [];
  for (const score of list) {
    parts.push(rowCells(TYPE_SCORE_COLUMNS, typeScoreRow(score)).join('\u0001'));
  }
  return parts.join('\n');
}

function graduatedFingerprint(list: GraduatedWord[]): string {
  const parts: string[] = [];
  for (const word of list) {
    parts.push(rowCells(GRADUATED_WORD_COLUMNS, graduatedWordRow(word)).join('\u0001'));
  }
  return parts.join('\n');
}

function phonemeFingerprint(list: PhonemeState[]): string {
  const parts: string[] = [];
  for (const item of list) {
    parts.push(rowCells(PHONEME_STATE_COLUMNS, phonemeStateRow(item)).join('\u0001'));
  }
  return parts.join('\n');
}

function dayScoreFingerprint(list: DayScore[]): string {
  const parts: string[] = [];
  for (const score of list) {
    parts.push(rowCells(DAY_SCORE_COLUMNS, dayScoreRow(score)).join('\u0001'));
  }
  return parts.join('\n');
}

function roundFingerprint(list: RoundLog[]): string {
  const parts: string[] = [];
  for (const round of list) {
    parts.push(`${round.id}|${round.startedAt}|${JSON.stringify(round.items)}`);
  }
  return parts.join('\n');
}

function fingerprints(state: AppState): Map<string, string> {
  const map: Map<string, string> = new Map();
  map.set('dictionary', dictFingerprint(state.dictionary));
  map.set('dictionaryEdits', dictFingerprint(state.dictionaryEdits));
  map.set('libraries', libraryFingerprint(state.libraries));
  map.set('itemStates', itemFingerprint(state.itemStates));
  map.set('typeScores', typeFingerprint(state.typeScores));
  map.set('graduatedWords', graduatedFingerprint(state.graduatedWords));
  map.set('phonemeStates', phonemeFingerprint(state.phonemeStates));
  map.set('dayScores', dayScoreFingerprint(state.dayScores));
  map.set('rounds', roundFingerprint(state.roundLogs));
  return map;
}

function changedDomains(before: Map<string, string>, after: Map<string, string>): string[] {
  const changed: string[] = [];
  for (const domain of DOMAINS) {
    if (before.get(domain) !== after.get(domain)) {
      changed.push(domain);
    }
  }
  return changed;
}

// 核心断言：任何发生变化的数据域都必须被标脏，否则该域数据不会落库
function assertAllChangedAreMarked(probe: DomainProbe, changed: string[]): void {
  for (const domain of changed) {
    expect(probe.marked.indexOf(domain) >= 0).assertTrue();
  }
}

function makeLibraryState(): AppState {
  const state = createEmptyState();
  state.libraries.push({
    id: 'l1',
    userId: USER,
    name: 'Level 1',
    units: [
      { id: 'n1', title: 'Unit 1', words: ['apple', 'banana'] },
      { id: 'n2', title: 'Unit 2', words: [] }
    ]
  });
  return state;
}

function makeProgressState(): AppState {
  const state = makeLibraryState();
  state.itemStates.push({
    userId: USER,
    wordKey: 'apple',
    passDays: 1,
    lastPassDay: '2026-01-01',
    showCount: 2,
    lastAt: 1,
    createdDay: '2026-01-01',
    errorCount: 2,
    correctStreak: 0, correctCount: 1, wrongStreak: 2
  });
  state.typeScores.push({
    userId: USER, wordKey: 'apple', type: 'meaning', score: 3,
    passDay: '', passCount: 0, fallbackCount: 0, lastPassDay: ''
  });
  state.graduatedWords.push({
    userId: USER, wordKey: 'apple', graduated: 1, fiveTypesDoneAt: 1, graduatedAt: 2,
    checkCount: 0, lastCheckAt: 0, lastCheckType: '', pendingRecheck: 0, failCount: 0,
    errorCount: 0, correctStreak: 0, correctCount: 0, wrongStreak: 0
  });
  return state;
}

function makeLearningState(): AppState {
  const state = createEmptyState();
  const user: UserProfile = { id: USER, name: 'U', color: '#000', createdAt: 0 };
  user.phonemeEnabled = false;
  user.phonemesPerDay = 0;
  user.wordsPerSession = 12;
  state.users.push(user);
  state.activeUserId = USER;
  state.libraries.push({
    id: 'l1',
    userId: USER,
    name: 'Level 1',
    units: [{ id: 'n1', title: 'Unit 1', words: learningWords() }]
  });
  for (let i = 0; i < 12; i++) {
    const key = `w${i}`;
    state.dictionary.push({
      word: key, ipa: '', ipaUs: '', pos: '', meaning: 'm', meaningCn: '', example: '', builtin: true
    });
    state.itemStates.push({
      userId: USER,
      wordKey: key,
      passDays: 0,
      lastPassDay: '',
      showCount: 0,
      lastAt: 0,
      // 留空：定长退化从 created_day 算，这些脏标记用例不关心退化判定
      createdDay: '',
      errorCount: 0,
      correctStreak: 0, correctCount: 0, wrongStreak: 0
    });
  }
  return state;
}

function learningWords(): string[] {
  const words: string[] = [];
  for (let i = 0; i < 12; i++) {
    words.push(`w${i}`);
  }
  return words;
}

// 播完本轮学习卡，让 startPractice 能拿到“刚学完的那一轮”
async function finishStudyCards(store: LearningStore, probe: DomainProbe): Promise<void> {
  for (let i = 0; i < 20; i++) {
    const session = probe.session;
    if (session === null || session.index >= session.cards.length) {
      return;
    }
    await store.advanceCard();
  }
}

// 取当前题的正确选项：答题必须真答对，否则结算不会写 pass_days，用例会空转
function correctIndexOf(probe: DomainProbe): number {
  const quiz = probe.quiz;
  if (quiz === null || quiz.index >= quiz.items.length) {
    return 0;
  }
  return quiz.items[quiz.index].question.correctIndex;
}

export default function dirtyMarkingTest() {
  describe('DirtyMarking', () => {
    it('start_study_marks_progress_tables', 0, () => {
      const state = makeLearningState();
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      const before = fingerprints(state);
      const plan = store.startStudy(USER, false);
      expect(plan.reason).assertEqual(REASON_NONE);
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.length > 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('purge_missing_words_drops_rows_without_dictionary_entry', 0, () => {
      const state = makeLearningState();
      // 源词库里已经没有这个词：它出不了学习卡，不该继续占着未毕业词的位置
      state.itemStates.push({
        userId: USER,
        wordKey: 'ghost',
        passDays: 0,
        lastPassDay: '',
        showCount: 1,
        lastAt: 0,
        createdDay: '2026-01-02',
        errorCount: 0,
        correctStreak: 0,
        correctCount: 0,
        wrongStreak: 0
      });
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      const removed = store.purgeMissingWords(USER);
      expect(removed).assertEqual(1);
      expect(state.itemStates.some((row: ItemState) => row.wordKey === 'ghost')).assertFalse();
      expect(probe.marked.includes('itemStates')).assertTrue();
      // 词条正常的行不受影响
      expect(state.itemStates.some((row: ItemState) => row.wordKey === 'w0')).assertTrue();
    });

    it('answer_marks_score_and_progress_tables', 0, async () => {
      const state = makeLearningState();
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      store.startStudy(USER, false);
      await finishStudyCards(store, probe);
      const reason = store.startPractice(USER);
      expect(reason).assertEqual(REASON_NONE);
      probe.marked = [];
      const before = fingerprints(state);
      await store.answerChoice(correctIndexOf(probe));
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.length > 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('out_of_round_quiz_leaves_scores_untouched', 0, async () => {
      const state = makeLearningState();
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      // 记录页/收藏这类轮次外练习：只看题，不改分数也不写日得分
      const reason = store.startQuickReview(USER, ['w0', 'w1']);
      expect(reason).assertEqual(REASON_NONE);
      const before = state.itemStates.map((row) =>
        row.graduationScore === undefined ? 0 : row.graduationScore).join(',');
      const dayScoresBefore = state.dayScores.length;
      await store.answerChoice(correctIndexOf(probe));
      const after = state.itemStates.map((row) =>
        row.graduationScore === undefined ? 0 : row.graduationScore).join(',');
      expect(after).assertEqual(before);
      expect(state.dayScores.length).assertEqual(dayScoresBefore);
    });

    it('settle_today_marks_settlement_tables', 0, async () => {
      const state = makeLearningState();
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      store.startStudy(USER, false);
      await finishStudyCards(store, probe);
      store.startPractice(USER);
      await store.answerChoice(correctIndexOf(probe));
      // 进行中的轮不结算（避免 settleDay 清掉本轮作答），这里模拟轮已收尾
      probe.quiz = null;
      probe.marked = [];
      const before = fingerprints(state);
      store.settleToday(USER, Date.now());
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.length > 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('settle_today_backfills_unsettled_past_day', 0, () => {
      const state = makeLearningState();
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      const yesterday = '2026-03-01';
      state.dayScores.push({
        userId: USER, day: yesterday, kind: 'word', itemKey: 'w0', type: 'meaning',
        correct: 1, wrong: 0, settled: 0, roundIndex: 1
      });
      // 那一轮的胜局已经在轮末记过，补结算只需要把它兑成分数与天数
      const pendingItem = state.itemStates.find((row: ItemState) => row.wordKey === 'w0');
      if (pendingItem !== undefined) {
        recordDayRound(pendingItem, yesterday, true);
      }
      store.settleToday(USER, new Date('2026-03-02T09:00:00').getTime());
      const row = state.dayScores.find((item: DayScore) => item.day === yesterday);
      expect(row === undefined).assertFalse();
      if (row) {
        expect(row.settled).assertEqual(1);
      }
      // 补结算把题型分数与学习天数一并补上，不能只标 settled
      const score = state.typeScores.find((item: TypeScore) =>
        item.wordKey === 'w0' && item.type === 'meaning');
      expect(score === undefined).assertFalse();
      if (score) {
        expect(score.score).assertEqual(1);
        expect(score.passDay).assertEqual(yesterday);
      }
      const item = state.itemStates.find((state_item: ItemState) => state_item.wordKey === 'w0');
      expect(item === undefined).assertFalse();
      if (item) {
        expect(item.passDays).assertEqual(1);
      }
    });

    // 一轮跨零点：整轮作答落开始那天，不按作答时刻拆到两天
    it('quiz_round_stays_on_its_start_day', 0, async () => {
      const state = makeLearningState();
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      store.startStudy(USER, false);
      await finishStudyCards(store, probe);
      store.startPractice(USER);
      const quiz = probe.quiz;
      expect(quiz === null).assertFalse();
      if (quiz === null) {
        return;
      }
      // 23:50 开始，零点之后才作答
      quiz.startedAt = new Date('2026-03-01T23:50:00').getTime();
      await store.answerChoice(correctIndexOf(probe));
      const rows = state.dayScores.filter((row: DayScore) => row.settled === 0);
      expect(rows.length > 0).assertTrue();
      for (const row of rows) {
        expect(row.day).assertEqual('2026-03-01');
      }
    });

    // 不计轮次的练习也占每日上限：每次会话给词记一次
    it('mixed_practice_counts_toward_daily_limit', 0, async () => {
      const state = makeLearningState();
      const probe = new DomainProbe(state);
      const store = new LearningStore(probe);
      const word = state.itemStates.find((row: ItemState) => row.wordKey === 'w0');
      expect(word === undefined).assertFalse();
      if (word === undefined) {
        return;
      }
      const target: CardTarget = { kind: ItemKind.WORD, key: 'w0' };
      store.startMixedPractice(USER, [target]);
      await store.answerChoice(correctIndexOf(probe));
      expect(practiceCountToday(word, dayKeyOf(Date.now()))).assertEqual(1);
      store.startMixedPractice(USER, [target]);
      await store.answerChoice(correctIndexOf(probe));
      expect(practiceCountToday(word, dayKeyOf(Date.now()))).assertEqual(2);
    });

    it('demo_mode_blocks_dictionary_writes', 0, async () => {
      // StoreHost 契约：demo 置位时任何地方都不得写 state
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      probe.demo = true;
      const store = new DictionaryStore(probe);
      const before = fingerprints(state);
      const added = await store.addWord('zebra', '', 'n.', 'a striped animal', '');
      expect(added).assertFalse();
      expect(changedDomains(before, fingerprints(state)).length).assertEqual(0);
    });

    it('add_words_marks_libraries', 0, async () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      await store.addWordsToUnit('l1', 'n1', ['cherry']);
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('remove_word_marks_libraries', 0, async () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      await store.removeWordFromUnit('l1', 'n1', 'apple');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('add_unit_and_rename_marks_libraries', 0, async () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      await store.addUnit('l1', 'Unit 3');
      await store.renameUnit('l1', 'n2', 'Renamed');
      await store.renameLibrary('l1', 'Renamed Library');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('delete_unit_marks_libraries', 0, async () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      await store.deleteUnit('l1', 'n2');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('delete_library_marks_libraries', 0, async () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      await store.deleteLibrary('l1');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('copy_library_marks_libraries', 0, async () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      await store.copyLibrary('l1');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('merge_library_marks_libraries', 0, async () => {
      const state = makeLibraryState();
      state.libraries.push({
        id: 'l2', userId: USER, name: 'Level 2',
        units: [{ id: 'n3', title: 'Unit 1', words: ['zed'] }]
      });
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      await store.mergeLibrary('l2', 'l1');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    // parseImport 是唯一"改完词库却没有 markCardDirty"的写入点，靠它守住最容易漏的一处
    it('parse_import_marks_libraries', 0, () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      store.parseImport('### Imported\nzebra\n', 'look.txt', USER, '');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('parse_import_into_existing_marks_libraries', 0, () => {
      const state = makeLibraryState();
      const probe = new DomainProbe(state);
      const store = new LibraryStore(probe);
      const before = fingerprints(state);
      store.parseImport('### Unit 2\nzebra\n', 'look.txt', USER, 'l1');
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.indexOf('libraries') >= 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('delete_user_marks_every_cleared_table', 0, async () => {
      const state = makeProgressState();
      state.users.push({ id: USER, name: 'U', color: '#000', createdAt: 0 });
      const probe = new DomainProbe(state);
      const store = new UserStore(probe);
      const before = fingerprints(state);
      await store.deleteUser(USER);
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.length > 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('reset_all_data_marks_every_cleared_table', 0, async () => {
      const state = makeProgressState();
      state.users.push({ id: USER, name: 'U', color: '#000', createdAt: 0 });
      const probe = new DomainProbe(state);
      const store = new UserStore(probe);
      const before = fingerprints(state);
      await store.resetAllData();
      const changed = changedDomains(before, fingerprints(state));
      expect(changed.length > 0).assertTrue();
      assertAllChangedAreMarked(probe, changed);
    });

    it('unchanged_state_produces_no_false_change', 0, () => {
      // 指纹本身要稳定：不调用任何修改方法时不应出现"变化"
      const state = makeProgressState();
      const before = fingerprints(state);
      const after = fingerprints(state);
      expect(changedDomains(before, after).length).assertEqual(0);
    });
  });
}
