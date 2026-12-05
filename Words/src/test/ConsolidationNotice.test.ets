import { describe, expect, it } from '@ohos/hypium';
import { common } from '@kit.AbilityKit';
import { AppState, ConsolidationItem, ItemKind, QuizSession, Session, UserProfile, createEmptyState }
  from '../main/ets/model/Models';
import { StoreHost } from '../main/ets/data/store/StoreHost';
import { MessageStore } from '../main/ets/data/store/MessageStore';
import { chainsOf, startConsolidation } from '../main/ets/logic/Consolidation';
import { dayKeyOf } from '../main/ets/logic/Scheduler';

class ProbeHost implements StoreHost {
  state: AppState;
  context: common.Context | null = null;
  session: Session | null = null;
  quiz: QuizSession | null = null;
  lastStudyWords: string[] = [];
  lastStudySounds: string[] = [];
  demo: boolean = false;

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

  scheduleReminder(_title: string, _content: string, _at: number): Promise<number> {
    return Promise.resolve(0);
  }

  cancelReminder(_id: number): Promise<void> {
    return Promise.resolve();
  }
}

function stateWithUser(): AppState {
  const state = createEmptyState();
  const user: UserProfile = { id: 'u1', name: 'U', color: '#000', createdAt: 0 };
  state.users.push(user);
  state.activeUserId = 'u1';
  return state;
}

export default function noticeProbeTest() {
  describe('consolidation_notices', () => {
    // 每轮一条链，到点就各留一条消息；上一轮没做完不能把下一轮的提掉
    it('three_rounds_each_keep_a_prompt', 0, () => {
      const state = stateWithUser();
      const now = Date.now();
      const base = now - 30 * 60000;
      const candidates: ConsolidationItem[] = [{ kind: ItemKind.WORD, key: 'cat', type: 'audio' } as ConsolidationItem];
      for (let i = 0; i < 3; i++) {
        const end = base + i * 3 * 60000;
        startConsolidation(state, 'u1', dayKeyOf(end), i + 1, end, candidates, 0, [], false);
      }
      const store = new MessageStore(new ProbeHost(state));
      store.syncNotices();
      let notices = 0;
      for (const message of state.messages) {
        if (message.kind.indexOf('consolidation|') === 0) {
          notices += 1;
        }
      }
      expect(notices).assertEqual(3);
    });
  });
}
