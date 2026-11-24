import { common } from '@kit.AbilityKit';
import { AppState } from '../../model/Models';

// AppStore 各领域子模块共享的宿主接口：只暴露子模块需要的状态与副作用
export interface StoreHost {
  state: AppState;
  context: common.Context | null;
  persist(): Promise<boolean>;
  publishCard(): void;
  markCardDirty(): void;
  markDictionaryDirty(): void;
  markDictionaryEditsDirty(): void;
  markReviewsDirty(): void;
}
