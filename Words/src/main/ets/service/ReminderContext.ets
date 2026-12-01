import { AppState, Settings, UserProfile } from '../model/Models';

// 提醒服务只依赖这几项能力。直接传 AppStore 会让 service 层反向依赖整个业务门面，
// 也让"服务只需要什么"变得不可见；与 StoreHost 的窄接口做法保持一致。
export interface ReminderContext {
  state: AppState;
  settings(): Settings;
  activeUser(): UserProfile | undefined;
  setReminderId(id: number): Promise<void>;
  ungraduatedTotal(userId: string): number;
  // 今日待复习：旧词里今天还没碰过的数量
  reviewPendingTotal(userId: string): number;
  // 今日待抽查：毕业满 7 天的词
  spotDueTotal(userId: string): number;
  bundleName(): string;
  notificationEnabled(): Promise<boolean>;
  // 短时巩固没有明显的「开启提醒」入口，需要在真正要发时主动申请一次
  requestNotificationPermission(): Promise<boolean>;
}
