import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ReminderContext } from './ReminderContext';
import { reminderDaysOfWeek, roundsFinishedToday } from '../logic/Scheduler';
import { todayKey } from '../model/Models';
import { reportError } from '../common/ErrorReporter';

const NOTIFICATION_ID = 4201;
const ABILITY_NAME = 'WordsAbility';
// 一次性提醒各有各的通知 id：同 id 的提醒会互相覆盖，+5 与 +30 两条会并成一条
let notificationSeq: number = 5000;
// 401 只说「参数不合法」不说是哪个字段，诊断时只能一档档加
const EXTRAS_NONE: number = 0;
const EXTRAS_AGENT: number = 1;
const EXTRAS_FULL: number = 2;
const EXTRA_LABELS: string[] = ['id', 'agent', 'full'];
// 一次性提醒的提前量：比这更近就不发了，发布那一刻可能已经过点
const MIN_LEAD_MS: number = 60 * 1000;
// 通知权限只在每次启动里主动申请一次：系统本来也只弹有限次，重复调用没意义
let permissionAsked: boolean = false;
// 配额满了只能整包清理：系统侧的计数不会因 cancelReminder 而释放
const ERR_LIMIT: number = 1700002;
// 直发诊断用的固定通知 id
const DIRECT_NOTIFICATION_ID: number = 9101;

// 发布一次的结果：成功时 error 为空串
interface PublishOutcome {
  id: number;
  code: number;
  error: string;
}

function nextNotificationId(): number {
  notificationSeq = notificationSeq >= 9100 ? 5000 : notificationSeq + 1;
  return notificationSeq;
}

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
      reportError('reminder', 'publish', ReminderService.describe(error));
    }
  }

  // 一次性提醒（短时巩固）：一律用 Timer（相对秒数）。
  // 原来用 Calendar 传绝对时间，真机上报 `Parameter error.`（401），而我们的
  // 场景本来就是「距现在 N 秒」，Timer 既贴合语义也少一堆日期换算。
  // 返回提醒 id；0 表示没发（时间太近 / 通知未开启 / 发布失败）
  static async scheduleOnce(store: ReminderContext, title: string, content: string,
    at: number, minLeadMs: number = MIN_LEAD_MS): Promise<number> {
    const seconds = ReminderService.secondsUntil(at);
    if (seconds <= 0 || at <= Date.now() + minLeadMs) {
      return 0;
    }
    // 权限未开时主动申请一次：短时巩固没有单独的「开启提醒」开关，
    // 用户不会主动去系统设置里找，不发一个请求就永远收不到
    let allowed = await store.notificationEnabled();
    if (!allowed && !permissionAsked) {
      permissionAsked = true;
      allowed = await store.requestNotificationPermission();
    }
    if (!allowed) {
      return 0;
    }
    // 先带完整字段（点开回到应用、指定提醒槽位）；被拒则退到最小参数再试一次
    let outcome = await ReminderService.publishTimer(store, title, content, seconds, EXTRAS_FULL);
    if (outcome.id === 0 && outcome.code === ERR_LIMIT) {
      // 配额满了：历史提醒在系统侧仍占着位，只能整包清掉再重建每日提醒
      await ReminderService.recoverQuota(store);
      outcome = await ReminderService.publishTimer(store, title, content, seconds, EXTRAS_FULL);
    }
    if (outcome.id === 0) {
      outcome = await ReminderService.publishTimer(store, title, content, seconds, EXTRAS_NONE);
    }
    return outcome.id;
  }

  // 设置页「消息测试」用：返回空串表示已排上，否则是一段可直接显示的诊断信息。
  // 依次试「Timer 全字段 / Timer 最小字段 / Calendar」，把每一步的错误码都报出来——
  // 失败时只得到一个 false 根本没法查。
  static async probe(store: ReminderContext, title: string, content: string,
    seconds: number): Promise<string> {
    if (!await store.notificationEnabled()) {
      const granted = await store.requestNotificationPermission();
      if (!granted) {
        return 'permission denied';
      }
    }
    const attempts: string[] = [];
    attempts.push(`syscap ${canIUse('SystemCapability.Notification.ReminderAgent')}`);
    attempts.push(`direct ${await ReminderService.publishDirect(title, content)}`);
    for (let level = EXTRAS_NONE; level <= EXTRAS_FULL; level++) {
      let tried = await ReminderService.publishTimer(store, title, content, seconds, level);
      if (tried.id > 0) {
        return '';
      }
      attempts.push(`timer-${EXTRA_LABELS[level]} ${tried.error}`);
      if (tried.code === ERR_LIMIT && level === EXTRAS_NONE) {
        attempts.push(`all-before ${await ReminderService.allValidCount()}`);
        await ReminderService.cancelAll();
        attempts.push(`all-after ${await ReminderService.allValidCount()}`);
        tried = await ReminderService.publishTimer(store, title, content, seconds, level);
        if (tried.id > 0) {
          return '';
        }
        attempts.push(`timer-${EXTRA_LABELS[level]} after-clear ${tried.error}`);
      }
    }
    const cal = await ReminderService.publishCalendar(store, title, content, Date.now() + seconds * 1000);
    if (cal.id > 0) {
      return '';
    }
    attempts.push(`calendar ${cal.error}`);
    return `${attempts.join('; ')}; pkg ${store.bundleName()}`;
  }

  // 绕开 reminderAgent 直发一条：用来分清「通知通道坏了」还是「提醒服务坏了」
  private static async publishDirect(title: string, content: string): Promise<string> {
    const request: notificationManager.NotificationRequest = {
      id: DIRECT_NOTIFICATION_ID,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: content
        }
      }
    };
    try {
      await notificationManager.publish(request);
      return 'ok';
    } catch (error) {
      return ReminderService.describe(error);
    }
  }

  private static secondsUntil(at: number): number {
    const diff = Math.round((at - Date.now()) / 1000);
    return diff > 0 ? diff : 0;
  }

  // 秒级倒计时（仅一次，不重复）
  private static async publishTimer(store: ReminderContext, title: string, content: string,
    seconds: number, extras: number): Promise<PublishOutcome> {
    const request: reminderAgentManager.ReminderRequestTimer = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
      triggerTimeInSeconds: seconds,
      notificationId: nextNotificationId(),
      title: title,
      content: content
    };
    if (extras >= EXTRAS_AGENT) {
      request.wantAgent = {
        pkgName: store.bundleName(),
        abilityName: ABILITY_NAME
      };
    }
    if (extras >= EXTRAS_FULL) {
      request.tapDismissed = true;
      request.slotType = notificationManager.SlotType.SERVICE_INFORMATION;
    }
    return ReminderService.publish(request);
  }

  // Calendar 只留给诊断探索用：真机目前报 401，不再作为生产路径
  private static async publishCalendar(store: ReminderContext, title: string, content: string,
    at: number): Promise<PublishOutcome> {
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
      notificationId: nextNotificationId(),
      tapDismissed: true,
      slotType: notificationManager.SlotType.SERVICE_INFORMATION,
      wantAgent: {
        pkgName: store.bundleName(),
        abilityName: ABILITY_NAME
      }
    };
    return ReminderService.publish(request);
  }

  private static async publish(request: reminderAgentManager.ReminderRequest): Promise<PublishOutcome> {
    try {
      const id = await reminderAgentManager.publishReminder(request);
      return { id: id, code: 0, error: '' };
    } catch (error) {
      reportError('reminder', 'publish-consolidation', ReminderService.describe(error));
      return { id: 0, code: ReminderService.codeOf(error), error: ReminderService.describe(error) };
    }
  }

  // BusinessError 直接 ${error} 会变成 [object Object]，把 code 与 message 拆出来
  private static describe(error: BusinessError): string {
    const code = `${error.code}`;
    const message = `${error.message}`;
    if (code === 'undefined' || code.length === 0) {
      return message;
    }
    return `${code} ${message}`;
  }

  private static codeOf(error: BusinessError): number {
    const code = error.code;
    return typeof code === 'number' ? code : 0;
  }

  // getValidReminders 已废弃，真机上对超配额场景返回空数组，只能靠这个接口看真实占用
  private static async allValidCount(): Promise<number> {
    try {
      return (await reminderAgentManager.getAllValidReminders()).length;
    } catch (error) {
      return -1;
    }
  }

  // 配额被历史提醒占住时的自愈：整包清空后按当前设置重建每日提醒
  private static async recoverQuota(store: ReminderContext): Promise<void> {
    await ReminderService.cancelAll();
    await ReminderService.reschedule(store);
  }

  private static async cancelAll(): Promise<void> {
    try {
      await reminderAgentManager.cancelAllReminders();
    } catch (error) {
      reportError('reminder', 'cancel-all', ReminderService.describe(error));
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
