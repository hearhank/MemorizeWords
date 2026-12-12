import { describe, expect, it } from '@ohos/hypium';
import { common } from '@kit.AbilityKit';
import {
  AppState,
  DictEntry,
  ItemKind,
  QuizSession,
  REASON_NO_LEARNED,
  REASON_NONE,
  REASON_ROUNDS_DONE,
  Session,
  UserProfile,
  createEmptyState,
  todayKey
} from '../main/ets/model/Models';
import { LearningStore } from '../main/ets/data/store/LearningStore';
import { StoreHost } from '../main/ets/data/store/StoreHost';
import { getDayState } from '../main/ets/logic/Scheduler';
import { chainsOf, firstPromptDue } from '../main/ets/logic/Consolidation';
import { dayTypeVolumes, isShadowType } from '../main/ets/logic/Score';
import { PracticeSeed, practiceSnapshotText } from '../main/ets/logic/SessionResume';

const USER = 'u1';
const WORD_COUNT = 12;

interface HostStore {
  host: MockHost;
  store: LearningStore;
}

class MockHost implements StoreHost {
  state: AppState;
  context: common.Context | null = null;
  session: Session | null = null;
  quiz: QuizSession | null = null;
  lastStudyWords: string[] = [];
  lastStudySounds: string[] = [];
  demo: boolean = false;
  learningStore: LearningStore | null = null;

  constructor(state: AppState) {
    this.state = state;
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

  dropSnapshotsOf(userId: string): void {
    if (this.learningStore) {
      this.learningStore.dropSnapshotsOf(userId);
    }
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
  }

  markDictionaryEditsDirty(): void {
  }

  markRoundsDirty(): void {
  }

  markDayScoresDirty(): void {
  }

  markPhonemeStatesDirty(): void {
  }

  markTypeScoresDirty(): void {
  }

  markGraduatedWordsDirty(): void {
  }

  markItemStatesDirty(): void {
  }

  markLibrariesDirty(): void {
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

function makeHost(state: AppState): HostStore {
  const host = new MockHost(state);
  const store = new LearningStore(host);
  host.learningStore = store;
  const result: HostStore = { host: host, store: store };
  return result;
}

function addUser(state: AppState): UserProfile {
  const user: UserProfile = { id: USER, name: 'U', color: '#000', createdAt: 0 };
  user.phonemeEnabled = false;
  user.phonemesPerDay = 0;
  user.wordsPerSession = WORD_COUNT;
  state.users.push(user);
  state.activeUserId = USER;
  return user;
}

function addEntry(state: AppState, word: string): void {
  const entry: DictEntry = {
    word: word,
    ipa: '',
    ipaUs: '',
    pos: '',
    meaning: 'm',
    meaningCn: '',
    example: '',
    builtin: true
  };
  state.dictionary.push(entry);
}

// 构造一个有 12 个未毕业词的用户，buildRound 会把这 12 个词填满本轮
function makeState(): AppState {
  const state = createEmptyState();
  addUser(state);
  for (let i = 0; i < WORD_COUNT; i++) {
    const key = `w${i}`;
    addEntry(state, key);
    state.itemStates.push({
      userId: USER,
      wordKey: key,
      passDays: 0,
      lastPassDay: '',
      showCount: 0,
      lastAt: 0,
      createdDay: '2026-01-01',
      errorCount: 0,
      correctStreak: 0, correctCount: 0, wrongStreak: 0
    });
  }
  return state;
}

function cardKeys(host: MockHost): string[] {
  const keys: string[] = [];
  const session = host.session;
  if (session === null) {
    return keys;
  }
  for (const card of session.cards) {
    keys.push(card.key);
  }
  return keys;
}

function quizWordKeys(host: MockHost): string[] {
  const keys: string[] = [];
  const q = host.quiz;
  if (q === null) {
    return keys;
  }
  for (const item of q.items) {
    if (item.question.kind === ItemKind.WORD) {
      keys.push(item.question.key);
    }
  }
  return keys;
}

function sameSet(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (const key of b) {
    if (a.indexOf(key) < 0) {
      return false;
    }
  }
  return true;
}

function allSame(orders: string[]): boolean {
  for (const order of orders) {
    if (order !== orders[0]) {
      return false;
    }
  }
  return true;
}

// 逐张推进直到本轮学完；advanceCard 写入快照是同步的，await 的持久化在 mock 里即时完成
function finishStudy(store: LearningStore, host: MockHost): void {
  for (let i = 0; i < WORD_COUNT + 2; i++) {
    const session = host.session;
    if (session === null || session.index >= session.cards.length) {
      break;
    }
    store.advanceCard();
  }
}

export default function roundContentTest() {
  describe('RoundContent', () => {
    it('completing_a_round_creates_consolidation_chain', 0, async () => {
      const state = makeState();
      const hs = makeHost(state);
      const host = hs.host;
      const store = hs.store;
      expect(store.startStudy(USER, false).reason).assertEqual(REASON_NONE);
      for (let i = 0; i < WORD_COUNT + 2; i++) {
        const session = host.session;
        if (session === null || session.index >= session.cards.length) {
          break;
        }
        await store.advanceCard();
      }
      expect(store.startPractice(USER)).assertEqual(REASON_NONE);
      // 全部答对并推进到最后一题，触发结算
      for (let i = 0; i < 200; i++) {
        const quiz = host.quiz;
        if (quiz === null || quiz.roundDone) {
          break;
        }
        if (quiz.index >= quiz.items.length) {
          await store.ensureRoundCompleted();
          break;
        }
        const item = quiz.items[quiz.index];
        await store.answerChoice(item.question.correctIndex);
        await store.nextQuestion();
      }
      expect(host.quiz === null || host.quiz.roundDone).assertTrue();
      const chains = chainsOf(state, USER);
      expect(chains.length > 0).assertTrue();
      for (const chain of chains) {
        expect(chain.roundIndex !== undefined && chain.roundIndex > 0).assertTrue();
        // 轮次结束后 5 分钟应到点
        expect(firstPromptDue(chain, chain.roundEndAt + 6 * 60 * 1000)).assertTrue();
      }
    });

    it('answering_a_round_adds_today_type_volumes', 0, async () => {
      const state = makeState();
      const hs = makeHost(state);
      const host = hs.host;
      const store = hs.store;
      store.startStudy(USER, false);
      finishStudy(store, host);
      expect(store.startPractice(USER)).assertEqual(REASON_NONE);
      const types: string[] = [];
      for (let i = 0; i < 200; i++) {
        const quiz = host.quiz;
        if (quiz === null || quiz.roundDone) {
          break;
        }
        if (quiz.index >= quiz.items.length) {
          await store.ensureRoundCompleted();
          break;
        }
        const item = quiz.items[quiz.index];
        types.push(item.question.type);
        await store.answerChoice(item.question.correctIndex);
        await store.nextQuestion();
      }
      // 结算页读的就是这份数据：每次作答都要在当日题型量里 +1，题型 key 与题目一致
      const volumes = dayTypeVolumes(state, USER, todayKey());
      let total = 0;
      for (const volume of volumes) {
        total += volume.count;
      }
      expect(types.length > 0).assertTrue();
      expect(total).assertEqual(types.length);
      for (const type of types) {
        let hit = 0;
        for (const volume of volumes) {
          if (volume.type === type) {
            hit = volume.count;
          }
        }
        expect(hit > 0).assertTrue();
      }
      // 结算页现在按「池内词的每题型练习次数」统计：每个词每次作答都要累加一次
      let practices = 0;
      for (const score of state.typeScores) {
        if (score.userId === USER) {
          practices += score.practiceCount === undefined ? 0 : score.practiceCount;
        }
      }
      expect(practices).assertEqual(types.length);
    });

    it('fresh_practice_uses_only_words_just_learned', 0, () => {
      const state = makeState();
      const hs = makeHost(state);
      const host = hs.host;
      const store = hs.store;
      const study = store.startStudy(USER, true);
      expect(study.reason).assertEqual(REASON_NONE);
      const roundWords = host.lastStudyWords.slice();
      expect(roundWords.length).assertEqual(WORD_COUNT);
      finishStudy(store, host);
      const reason = store.startPractice(USER);
      expect(reason).assertEqual(REASON_NONE);
      for (const key of quizWordKeys(host)) {
        expect(roundWords.indexOf(key) >= 0).assertTrue();
      }
    });

    it('resume_study_keeps_same_words_but_varies_order', 0, () => {
      const state = makeState();
      const first = makeHost(state);
      first.store.startStudy(USER, true);
      const original = cardKeys(first.host);
      expect(original.length).assertEqual(WORD_COUNT);

      // 模拟中途退出后重新进入：复用同一份已落盘状态，内存里的 lastStudyWords 重新为空
      const orders: string[] = [];
      for (let i = 0; i < 8; i++) {
        const resumed = makeHost(state);
        resumed.store.startStudy(USER, true);
        const keys = cardKeys(resumed.host);
        // 内容集必须与本轮一致：不能换词
        expect(sameSet(keys, original)).assertTrue();
        orders.push(keys.join(','));
      }
      // 顺序应当可以不同：8 次恢复不应全部一模一样
      expect(allSame(orders)).assertFalse();
    });

    it('resume_quiz_keeps_same_keys_but_varies_order', 0, () => {
      const state = makeState();
      const first = makeHost(state);
      first.store.startStudy(USER, true);
      const roundWords = first.host.lastStudyWords.slice();
      finishStudy(first.store, first.host);
      first.store.startPractice(USER);
      const original = quizWordKeys(first.host);
      expect(original.length > 0).assertTrue();

      const orders: string[] = [];
      for (let i = 0; i < 8; i++) {
        const resumed = makeHost(state);
        const reason = resumed.store.startPractice(USER);
        expect(reason).assertEqual(REASON_NONE);
        const keys = quizWordKeys(resumed.host);
        // 练习对象必须仍是刚学的那一批词
        for (const key of keys) {
          expect(roundWords.indexOf(key) >= 0).assertTrue();
        }
        expect(sameSet(keys, original)).assertTrue();
        orders.push(keys.join(','));
      }
      expect(allSame(orders)).assertFalse();
    });

    it('practice_without_round_seed_does_not_pull_other_rounds_words', 0, () => {
      const state = makeState();
      // 模拟“其它轮学过、但本轮没学”的词：有 show_count，最近出现过
      const now = Date.now();
      for (let i = 0; i < 3; i++) {
        const key = `old${i}`;
        addEntry(state, key);
        state.itemStates.push({
          userId: USER,
          wordKey: key,
          passDays: 0,
          lastPassDay: '',
          showCount: 1,
          lastAt: now,
          createdDay: '2026-01-01',
          errorCount: 0,
          correctStreak: 0, correctCount: 0, wrongStreak: 0
        });
      }
      // 没有本轮快照、内存里也没有刚学的词
      state.sessionSnapshot = '';
      state.quizSnapshot = '';
      state.practiceSnapshot = '';
      const hs = makeHost(state);
      const host = hs.host;
      const store = hs.store;
      host.lastStudyWords = [];
      host.lastStudySounds = [];

      const reason = store.startPractice(USER);
      // 没有“刚学完的那一轮”时，不应回退去练习其它轮的词
      expect(reason).assertEqual(REASON_NO_LEARNED);
      expect(host.quiz === null).assertTrue();
    });

    // 组卡池子小于卡位时同一个词会占多个卡位，题型冻结后可能每个卡位都是跟读；
    // 同一轮里同一个词最多只能有一道跟读题，否则用户会连着录同一个词好几遍
    it('repeated_word_keeps_only_one_shadow_question', 0, () => {
      const state = createEmptyState();
      addUser(state);
      addEntry(state, 'w0');
      addEntry(state, 'w1');
      const seed: PracticeSeed = {
        userId: USER,
        words: ['w0', 'w0', 'w0', 'w1', 'w1'],
        sounds: [],
        roundIndex: 1,
        roundKind: 'normal',
        wordTypes: ['shadow', 'shadow', 'shadow', 'shadow', 'shadow']
      };
      state.practiceSnapshot = practiceSnapshotText(seed, Date.now());
      const hs = makeHost(state);
      expect(hs.store.startPractice(USER)).assertEqual(REASON_NONE);
      const quiz = hs.host.quiz;
      expect(quiz === null).assertFalse();
      if (quiz === null) {
        return;
      }
      // 换题型不能丢题：卡位数保持不变
      expect(quiz.items.length).assertEqual(5);
      const shadowPerWord: Map<string, number> = new Map<string, number>();
      for (const item of quiz.items) {
        if (!isShadowType(item.question.type)) {
          continue;
        }
        const key = `${item.question.kind}|${item.question.key}`;
        const used = shadowPerWord.get(key);
        shadowPerWord.set(key, used === undefined ? 1 : used + 1);
      }
      expect(shadowPerWord.size).assertEqual(2);
      shadowPerWord.forEach((count: number) => {
        expect(count).assertEqual(1);
      });
    });

    // 当日轮次用完就不再开新轮；巩固、弱项、列表练习不落 store 的轮次，不受影响
    it('rounds_are_capped_by_daily_setting', 0, () => {
      const state = createEmptyState();
      const user = addUser(state);
      user.maxSessionsPerDay = 1;
      const hs = makeHost(state);
      const day = getDayState(state, USER, todayKey());
      day.studyRounds = 1;
      const plan = hs.store.startStudy(USER, false);
      expect(plan.reason).assertEqual(REASON_ROUNDS_DONE);
      expect(plan.cards.length).assertEqual(0);
    });
  });
}
