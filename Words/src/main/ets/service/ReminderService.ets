import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { AppStore } from '../data/AppStore';
import { reminderDaysOfWeek, roundsFinishedToday } from '../logic/Scheduler';
import { todayKey } from '../model/Models';

const NOTIFICATION_ID = 4201;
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
    // 消息条内容带上当前到期数量，让用户知道有多少词和音标需要复习
    const dueWords = child ? store.reviewWordCount(child.id) : 0;
    const dueSounds = child ? store.duePhonemeCount(child.id) : 0;
    const dueTotal = dueWords + dueSounds;
    const zh = settings.uiLanguage === 'zh';
    const request: reminderAgentManager.ReminderRequestAlarm = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
      hour: settings.reminderHour,
      minute: settings.reminderMinute,
      daysOfWeek: days,
      title: zh ? '该复习单词啦' : 'Time to review your words',
      content: dueTotal > 0
        ? (zh ? `${dueWords} 个单词、${dueSounds} 个音标到期，点开复习吧。`
          : `${dueWords} words and ${dueSounds} sounds are due. Tap to review.`)
        : (zh ? '完成今天的学习轮次，坚持一点就会记住。'
          : 'Finish today\'s rounds to keep your words.'),
      notificationId: NOTIFICATION_ID,
      wantAgent: {
        pkgName: store.bundleName(),
        abilityName: ABILITY_NAME
      }
    };
    try {
      const id = await reminderAgentManager.publishReminder(request);
      await store.setReminderId(id);
    } catch (error) {
      await store.setReminderId(0);
      // 发布失败（常见原因是通知权限被关闭）不再静默，写入应用内消息中心
      store.logMessage('error',
        zh ? '提醒发布失败' : 'Reminder failed',
        zh ? '无法创建系统提醒，请在系统设置中检查通知权限。'
          : 'Could not schedule the reminder. Check notification permission in system settings.');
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
