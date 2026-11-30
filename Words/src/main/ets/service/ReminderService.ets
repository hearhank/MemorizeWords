import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { ReminderContext } from './ReminderContext';
import { reminderDaysOfWeek, roundsFinishedToday } from '../logic/Scheduler';
import { todayKey } from '../model/Models';
import { reportError } from '../common/ErrorReporter';

const NOTIFICATION_ID = 4201;
const ABILITY_NAME = 'WordsAbility';
// 一次性提醒的提前量：比这更近就不发了，发布那一刻可能已经过点
const MIN_LEAD_MS: number = 60 * 1000;

export class ReminderService {
  // 取消旧提醒后按当前设置重新发布；当天任务已完成时跳过今天
  static async reschedule(store: ReminderContext): Promise<void> {
    const settings = store.settings();
    // 旧提醒只在明确关闭或当天无需提醒时取消；其余情况等新提醒发布成功后再替换
    if (!settings.reminderEnabled) {
      await ReminderService.cancel(settings.reminderId);
      await store.setReminderId(0);
      return;
    }
    // 通知开关没开时发不出去：记一条错误就返回，授权框由用户开启提醒时主动请求
    const allowed = await store.notificationEnabled();
    if (!allowed) {
      reportError('reminder', 'permission', 'Notification permission is off');
      return;
    }
    const user = store.activeUser();
    const skipToday = user !== undefined && roundsFinishedToday(store.state, user.id, todayKey());
    const days = reminderDaysOfWeek(new Date().getDay(), skipToday);
    if (days.length === 0) {
      await ReminderService.cancel(settings.reminderId);
      await store.setReminderId(0);
      return;
    }
    // 消息条内容带上未毕业与待抽查数量，不再使用“到期”语义
    const learning = user ? store.ungraduatedTotal(user.id) : 0;
    const spotDue = user ? store.spotDueTotal(user.id) : 0;
    const pending = learning + spotDue;
    const zh = settings.uiLanguage === 'zh';
    const request: reminderAgentManager.ReminderRequestAlarm = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
      hour: settings.reminderHour,
      minute: settings.reminderMinute,
      daysOfWeek: days,
      title: zh ? '该学单词啦' : 'Time to learn your words',
      content: pending > 0
        ? (zh ? `还有 ${learning} 个词在学、${spotDue} 个待抽查，点开继续吧。`
          : `${learning} words still learning and ${spotDue} due for a spot check. Tap to continue.`)
        : (zh ? '完成今天的学习轮次，坚持一点就会记住。'
          : 'Finish today\'s rounds to keep your words.'),
      notificationId: NOTIFICATION_ID,
      // 服务提醒槽位：是否横幅/声音由系统通知设置决定，应用不强制
      slotType: notificationManager.SlotType.SERVICE_INFORMATION,
      wantAgent: {
        pkgName: store.bundleName(),
        abilityName: ABILITY_NAME
      }
    };
    try {
      const id = await reminderAgentManager.publishReminder(request);
      // 新提醒发布成功后再取消旧提醒：发布失败时旧提醒仍然有效，当天不会没有提醒
      if (settings.reminderId > 0 && settings.reminderId !== id) {
        await ReminderService.cancel(settings.reminderId);
      }
      await store.setReminderId(id);
    } catch (error) {
      // 保留旧提醒与旧 id，下次成功发布时再替换
      reportError('reminder', 'publish', `${error}`);
    }
  }

  // 一次性提醒（短时巩固）：绝对时间触发，应用不在前台、锁屏上也能收到。
  // 返回提醒 id；0 表示没发（时间太近 / 通知未开启 / 发布失败）
  static async scheduleOnce(store: ReminderContext, title: string, content: string,
    at: number): Promise<number> {
    if (at <= Date.now() + MIN_LEAD_MS) {
      return 0;
    }
    // 权限未开时不在这里报错：每日提醒已经承担那次上报，这里只是机会性补一条
    const allowed = await store.notificationEnabled();
    if (!allowed) {
      return 0;
    }
    const when = new Date(at);
    const request: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: when.getFullYear(),
        month: when.getMonth() + 1,
        day: when.getDate(),
        hour: when.getHours(),
        minute: when.getMinutes(),
        second: when.getSeconds()
      },
      title: title,
      content: content,
      // 点过就收回去，避免同一条提醒在通知栏里越积越多
      tapDismissed: true,
      slotType: notificationManager.SlotType.SERVICE_INFORMATION,
      wantAgent: {
        pkgName: store.bundleName(),
        abilityName: ABILITY_NAME
      }
    };
    try {
      return await reminderAgentManager.publishReminder(request);
    } catch (error) {
      reportError('reminder', 'publish-consolidation', `${error}`);
      return 0;
    }
  }

  static async cancel(reminderId: number): Promise<void> {
    if (reminderId <= 0) {
      return;
    }
    try {
      await reminderAgentManager.cancelReminder(reminderId);
    } catch (error) {
    }
  }
}
