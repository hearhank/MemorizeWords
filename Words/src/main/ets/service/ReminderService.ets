import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { AppStore } from '../data/AppStore';
import { reminderDaysOfWeek, roundsFinishedToday } from '../logic/Scheduler';
import { todayKey } from '../model/Models';

const NOTIFICATION_ID = 4201;
const BUNDLE_NAME = 'com.chenhan.Memorize';
const ABILITY_NAME = 'WordsAbility';

export class ReminderService {
  // 取消旧提醒后按当前设置重新发布；当天任务已完成时跳过今天
  static async reschedule(store: AppStore): Promise<void> {
    const settings = store.settings();
    await ReminderService.cancel(settings.reminderId);
    if (!settings.reminderEnabled) {
      await store.setReminderId(0);
      return;
    }
    const child = store.activeChild();
    const skipToday = child !== undefined && roundsFinishedToday(store.state, child.id, todayKey());
    const days = reminderDaysOfWeek(new Date().getDay(), skipToday);
    if (days.length === 0) {
      await store.setReminderId(0);
      return;
    }
    const request: reminderAgentManager.ReminderRequestAlarm = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
      hour: settings.reminderHour,
      minute: settings.reminderMinute,
      daysOfWeek: days,
      title: settings.uiLanguage === 'zh' ? '该复习单词啦' : 'Time to review your words',
      content: settings.uiLanguage === 'zh'
        ? '完成今天的学习轮次，坚持一点就会记住。'
        : 'Finish today\'s rounds to keep your words.',
      notificationId: NOTIFICATION_ID,
      wantAgent: {
        pkgName: BUNDLE_NAME,
        abilityName: ABILITY_NAME
      }
    };
    try {
      const id = await reminderAgentManager.publishReminder(request);
      await store.setReminderId(id);
    } catch (error) {
      await store.setReminderId(0);
    }
  }

  private static async cancel(reminderId: number): Promise<void> {
    if (reminderId <= 0) {
      return;
    }
    try {
      await reminderAgentManager.cancelReminder(reminderId);
    } catch (error) {
    }
  }
}
