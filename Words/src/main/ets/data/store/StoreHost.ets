import { common } from '@kit.AbilityKit';
import { AppState, QuizSession, Session } from '../../model/Models';

// AppStore 各领域子模块共享的宿主接口：只暴露子模块需要的状态与副作用
export interface StoreHost {
  state: AppState;
  context: common.Context | null;
  session: Session | null;
  quiz: QuizSession | null;
  lastStudyWords: string[];
  lastStudySounds: string[];
  // 卡片示例模式：置位时任何地方都不得写 state 或落盘
  demo: boolean;
  save(): Promise<void>;
  persist(): Promise<boolean>;
  publishCard(): void;
  syncNotices(): void;
  logMessage(kind: string, title: string, body: string): void;
  reportError(scope: string, code: string, detail: string): void;
  createStarterLibrary(userId: string): string;
  createBuiltinLibrary(userId: string, packId: string): boolean;
  dropSnapshotsOf(userId: string): void;
  cardConfigChanged(): boolean;
  rebuildDatabase(): Promise<void>;
  markCardDirty(): void;
  markDictionaryDirty(): void;
  markDictionaryEditsDirty(): void;
  markRoundsDirty(): void;
  markDayScoresDirty(): void;
  markPhonemeStatesDirty(): void;
  markTypeScoresDirty(): void;
  markGraduatedWordsDirty(): void;
  markItemStatesDirty(): void;
  markLibrariesDirty(): void;
  // 提醒重排：任务完成或设置/用户变更后由 store 自行发起，视图不再各自调用
  refreshReminder(): void;
  // 一次性系统提醒（短时巩固）：绝对时间触发，锁屏也能收到；返回 id，0 为未发
  scheduleReminder(title: string, content: string, at: number): Promise<number>;
  cancelReminder(id: number): Promise<void>;
}
