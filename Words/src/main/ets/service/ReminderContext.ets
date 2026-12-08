import { AppState, Settings, UserProfile } from '../model/Models';

// 提醒服务只依赖这几项能力。直接传 AppStore 会让 service 层反向依赖整个业务门面，
// 也让"服务只需要什么"变得不可见；与 StoreHost 的窄接口做法保持一致。
export interface ReminderContext {
  state: AppState;
  settings(): Settings;
  activeUser(): UserProfile | undefined;
  setReminderId(id: number): Promise<void>;
  ungraduatedTotal(userId: string): number;
  // 今天还没碰过的未毕业词
  todoTotal(userId: string): number;
  // 今日待抽查：已到抽查时间的毕业词（2 级及以下不受毕业 7 天限制）
  spotDueTotal(userId: string): number;
  bundleName(): string;
  // 仍被链引用的系统提醒 id（含每日提醒）：配额自愈时只能取消不在这个集合里的
  liveReminderIds(): number[];
  notificationEnabled(): Promise<boolean>;
  // 短时巩固没有明显的「开启提醒」入口，需要在真正要发时主动申请一次
  requestNotificationPermission(): Promise<boolean>;
}
