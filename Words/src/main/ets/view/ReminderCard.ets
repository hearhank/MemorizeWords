import { AppStore } from '../data/AppStore';
import { Settings } from '../model/Models';
import { Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 「我的」页的每日提醒卡：开关、时间微调与通知权限提示。
// 提醒是设备级设置，和朗读速度一样跟着这台设备走。
@Component
export struct ReminderCard {
  store: AppStore = AppStore.get();
  onToast: (message: string) => void = () => {};
  onChange: () => void = () => {};
  @State reminderOn: boolean = false;
  @State hour: number = 19;
  @State minute: number = 0;
  @State notificationsAllowed: boolean = true;

  aboutToAppear(): void {
    const settings = this.store.settings();
    this.reminderOn = settings.reminderEnabled;
    this.hour = settings.reminderHour;
    this.minute = settings.reminderMinute;
    this.store.notificationEnabled().then((allowed: boolean) => {
      this.notificationsAllowed = allowed;
    }).catch((): void => {});
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private timeText(): string {
    const hh = this.hour < 10 ? `0${this.hour}` : `${this.hour}`;
    const mm = this.minute < 10 ? `0${this.minute}` : `${this.minute}`;
    return `${hh}:${mm}`;
  }

  private async save(next: Settings): Promise<void> {
    await this.store.updateSettings(next);
    this.onChange();
  }

  private setEnabled(on: boolean): void {
    this.reminderOn = on;
    const next = this.store.settings();
    next.reminderEnabled = on;
    next.reminderHour = this.hour;
    next.reminderMinute = this.minute;
    if (on) {
      // 打开提醒会先向系统申请授权；被拒时系统不再弹框，只能引导去通知设置页
      this.enableWithPermission(next);
      return;
    }
    this.save(next);
    this.onToast(this.t('Phone notifications are off; in-app prompts stay', '手机通知已关闭，应用内提示保留'));
  }

  private async enableWithPermission(next: Settings): Promise<void> {
    await this.save(next);
    this.notificationsAllowed = await this.store.notificationEnabled();
    this.onToast(this.notificationsAllowed
      ? this.t('Phone notifications are on', '手机通知已开启')
      : this.t('System notifications are blocked; allow them below', '系统通知未放行，请在下方「去开启」中允许'));
  }

  private shift(delta: number): void {
    const total = (this.hour * 60 + this.minute + delta + 1440) % 1440;
    this.hour = Math.floor(total / 60);
    this.minute = total % 60;
    const next = this.store.settings();
    next.reminderHour = this.hour;
    next.reminderMinute = this.minute;
    this.save(next);
  }

  private async openSystemSettings(): Promise<void> {
    const allowed = await this.store.openNotificationSettings();
    this.notificationsAllowed = allowed;
    if (allowed) {
      this.store.refreshReminder();
      this.onToast(this.t('Notifications enabled', '通知已开启'));
    }
  }

  @Builder
  timeButton(label: string, delta: number) {
    Button(label)
      .height(30)
      .fontSize(12)
      .fontColor(Palette.primary)
      .backgroundColor(Palette.primarySoft)
      .borderRadius(9)
      .layoutWeight(1)
      .onClick(() => {
        this.shift(delta);
      })
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.t('Daily reminder', '每日提醒'))
          .fontSize(15)
          .fontColor(Palette.ink)
          .layoutWeight(1)
        if (this.reminderOn) {
          Text(this.timeText())
            .fontSize(13)
            .fontColor(Palette.primary)
            .margin({ right: 10 })
        }
        Toggle({ type: ToggleType.Switch, isOn: this.reminderOn })
          .onChange((isOn: boolean) => {
            this.setEnabled(isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.reminderOn) {
        Row({ space: 8 }) {
          this.timeButton('-1h', -60)
          this.timeButton('-5m', -5)
          this.timeButton('+5m', 5)
          this.timeButton('+1h', 60)
        }
        .width('100%')
      }

      if (this.reminderOn && !this.notificationsAllowed) {
        Row({ space: 10 }) {
          Text(this.t('System notifications are blocked, so reminders cannot reach you.',
            '系统通知被关闭了，提醒发不出去。'))
            .fontSize(11)
            .fontColor(Palette.warning)
            .layoutWeight(1)
          Text(this.t('Allow', '去开启'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(8)
            .onClick(() => {
              this.openSystemSettings().catch((): void => {});
            })
        }
        .width('100%')
        .padding(10)
        .backgroundColor(Palette.warningSoft)
        .borderRadius(10)
        .alignItems(VerticalAlign.Center)
      }

      Text(this.t('If today\'s rounds are already finished, the reminder skips today. This switch only controls phone notifications: with it off, no daily or consolidation notifications appear, while in-app banners and the message center still remind you.',
        '如果今天的轮次已经完成，提醒会跳过当天。这个开关只管手机通知：关闭后每日提醒与短时巩固都不再弹出系统通知，应用内的消息条与消息中心仍会照常提示。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .lineHeight(16)
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(14)
  }
}
