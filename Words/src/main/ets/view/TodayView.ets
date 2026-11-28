import { AppStore } from '../data/AppStore';
import { AppMessage, Library, Unit } from '../model/Models';
import { AppButton, EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

@Component
export struct TodayView {
  store: AppStore = AppStore.get();
  @Prop @Watch('onRevisionChanged') revision: number = 0;
  onStudy: () => void = () => {};
  onOpenReport: () => void = () => {};
  onOpenChart: () => void = () => {};
  onExportBackup: () => void = () => {};
  onReviewPinned: () => void = () => {};
  onReviewDue: () => void = () => {};
  onPractice: () => void = () => {};
  onConsolidation: () => void = () => {};
  onOpenMessages: () => void = () => {};
  // 首页初始化会改当天日状态与音标集合，其它视图（尤其记录页）靠 revision 重算
  onChange: () => void = () => {};
  @State tickerVisible: boolean = false;
  @State tickerIndex: number = 0;
  // 收藏词本地镜像：其他页面 pin/取消后立即刷新错词本
  @State pinnedList: string[] = [];
  // 30 分钟待练入口会过期，定时同步可见性，避免过期后仍显示
  @State practiceVisible: boolean = false;
  // 短时巩固提示：第 1 轮后 +5 分钟出现，+30 分钟过期
  @State consolidationDue: boolean = false;
  private practiceTimer: number = -1;
  private tickerTimer: number = -1;
  private tickerStartedAt: number = 0;
  private lastMessageCount: number = 0;
  private tickerInterval: number = 3000;
  private tickerDuration: number = 60000;

  aboutToAppear(): void {
    // 打开首页即做一次日初始化：结算音标学习天数并定下当天集合
    const user = this.store.activeUser();
    if (user) {
      this.store.beginDay(user.id);
    }
    this.store.syncNotices();
    this.pinnedList = this.pinned();
    this.lastMessageCount = this.tickerList().length;
    if (this.lastMessageCount > 0) {
      this.startTicker();
    }
    this.practiceVisible = this.pendingPractice();
    this.consolidationDue = this.consolidationPrompt();
    this.practiceTimer = setInterval(() => {
      const visible = this.pendingPractice();
      if (visible !== this.practiceVisible) {
        this.practiceVisible = visible;
      }
      const due = this.consolidationPrompt();
      if (due !== this.consolidationDue) {
        this.consolidationDue = due;
      }
    }, 60000);
    // beginDay 与 syncNotices 已改日状态、音标集合与消息，通知其它视图重算。
    // 延迟到下一个 tick：避免在 aboutToAppear 期间改父组件状态。
    setTimeout(() => this.onChange(), 0);
  }

  aboutToDisappear(): void {
    this.stopTicker();
    if (this.practiceTimer >= 0) {
      clearInterval(this.practiceTimer);
      this.practiceTimer = -1;
    }
  }

  // 有新消息时重新开始滚动，已有消息不打断当前显示
  private onRevisionChanged(): void {
    const count = this.tickerList().length;
    if (count > this.lastMessageCount) {
      this.startTicker();
    }
    this.lastMessageCount = count;
    this.pinnedList = this.pinned();
    this.practiceVisible = this.pendingPractice();
    this.consolidationDue = this.consolidationPrompt();
  }

  private startTicker(): void {
    this.stopTicker();
    if (this.tickerList().length === 0) {
      this.tickerVisible = false;
      return;
    }
    this.tickerIndex = 0;
    this.tickerVisible = true;
    this.tickerStartedAt = Date.now();
    this.tickerTimer = setInterval(() => {
      if (Date.now() - this.tickerStartedAt >= this.tickerDuration) {
        this.stopTicker();
        this.tickerVisible = false;
        return;
      }
      const total = this.tickerList().length;
      if (total === 0) {
        this.stopTicker();
        this.tickerVisible = false;
        return;
      }
      this.tickerIndex = (this.tickerIndex + 1) % total;
    }, this.tickerInterval);
  }

  private stopTicker(): void {
    if (this.tickerTimer !== -1) {
      clearInterval(this.tickerTimer);
      this.tickerTimer = -1;
    }
  }

  // 消息条只滚动未读消息，读过的提醒不再重复出现
  private tickerList(): AppMessage[] {
    return this.store.messagesIn24h().filter((m: AppMessage) => !m.read);
  }

  private backupText(): string {
    return this.t('No recent backup. Export one to keep your data safe.',
      '很久没有备份了，导出一次以防数据丢失。');
  }

  // 顶部消息框统一展示：未读消息按 1 分钟期限滚动，备份提醒常驻
  private feedItems(): string[] {
    const items: string[] = [];
    if (this.tickerVisible) {
      for (const message of this.tickerList()) {
        items.push(`${message.title} · ${message.body}`);
      }
    }
    if (this.backupDue()) {
      items.push(this.backupText());
    }
    return items;
  }

  private feedText(): string {
    const items = this.feedItems();
    if (items.length === 0) {
      return '';
    }
    return items[this.tickerIndex % items.length];
  }

  private feedCount(): number {
    return this.feedItems().length;
  }

  private feedIsBackup(): boolean {
    if (!this.backupDue()) {
      return false;
    }
    const items = this.feedItems();
    if (items.length === 0) {
      return false;
    }
    return (this.tickerIndex % items.length) === items.length - 1;
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private userName(): string {
    const user = this.store.activeUser();
    return user ? user.name : 'User';
  }

  private libraryName(): string {
    const user = this.store.activeUser();
    if (!user) {
      return '';
    }
    const library = this.store.currentLibraryFor(user.id);
    return library ? library.name : '';
  }

  private unit(): Unit | undefined {
    const user = this.store.activeUser();
    if (!user) {
      return undefined;
    }
    return this.store.currentUnitFor(user.id);
  }

  private unitTitle(): string {
    const unit = this.unit();
    return unit ? unit.title : '';
  }

  private rounds(): number {
    const user = this.store.activeUser();
    return user ? this.store.todayStudyRounds(user.id) : 0;
  }

  private maxRounds(): number {
    const user = this.store.activeUser();
    if (!user) {
      return this.store.settings().maxSessionsPerDay;
    }
    return this.store.settingsFor(user.id).maxSessionsPerDay;
  }

  private hasLibrary(): boolean {
    const user = this.store.activeUser();
    if (!user) {
      return false;
    }
    return this.store.state.libraries.some((l: Library) => l.userId === user.id);
  }

  private statusTitle(): string {
    if (this.rounds() === 0) {
      return this.t('Not started', '未开始');
    }
    return this.t('Done', '已完成');
  }

  private roundText(): string {
    return this.t(`Round ${this.rounds()}/${this.maxRounds()}`,
      `第 ${this.rounds()}/${this.maxRounds()} 轮`);
  }

  private buttonLabel(): string {
    const rounds = this.rounds();
    if (rounds >= this.maxRounds()) {
      return this.t('Rounds finished for today', '今日轮次已用完');
    }
    if (rounds === 0) {
      return this.t('Round one', '开始学习');
    }
    return this.t('Round more', '再学一轮');
  }

  private canStart(): boolean {
    return this.rounds() < this.maxRounds();
  }

  // 刚学完但还没练：30 分钟内提供继续练习入口，避免退出后练到另一批词
  private pendingPractice(): boolean {
    const user = this.store.activeUser();
    return user ? this.store.hasPracticeSeed(user.id) : false;
  }

  // 短时巩固提示：先用当前时间刷新链，再判断是否到点。
  // 只改 meta 域的巩固链，不通知其它视图：定时器每分钟一次，bump 会让记录页全量重算。
  private consolidationPrompt(): boolean {
    const user = this.store.activeUser();
    if (!user) {
      return false;
    }
    this.store.refreshConsolidation(user.id);
    return this.store.consolidationPromptDue(user.id);
  }

  // 指标：未毕业 / 待满日 / 待抽查
  private ungraduated(): number {
    const user = this.store.activeUser();
    return user ? this.store.ungraduatedTotal(user.id) : 0;
  }

  private waitingFullDay(): number {
    const user = this.store.activeUser();
    return user ? this.store.waitingFullDayTotal(user.id) : 0;
  }

  private spotDue(): number {
    const user = this.store.activeUser();
    return user ? this.store.spotDueTotal(user.id) : 0;
  }

  // 复习数字颜色：绿 → 黄 → 红，随到期数量和逾期时间渐变
  private reviewColor(): string {
    const user = this.store.activeUser();
    if (!user) {
      return Palette.ink;
    }
    const urgency = this.store.reviewUrgency(user.id);
    if (urgency <= 0) {
      return Palette.ink;
    }
    if (urgency <= 0.5) {
      return this.mixColor('#2FB380', '#F2B705', urgency * 2);
    }
    return this.mixColor('#F2B705', '#E5484D', (urgency - 0.5) * 2);
  }

  private mixColor(from: string, to: string, ratio: number): string {
    const a = this.hexRgb(from);
    const b = this.hexRgb(to);
    const r = Math.round(a[0] + (b[0] - a[0]) * ratio);
    const g = Math.round(a[1] + (b[1] - a[1]) * ratio);
    const bl = Math.round(a[2] + (b[2] - a[2]) * ratio);
    return `#${this.hex2(r)}${this.hex2(g)}${this.hex2(bl)}`;
  }

  private hexRgb(value: string): number[] {
    return [
      parseInt(value.substring(1, 3), 16),
      parseInt(value.substring(3, 5), 16),
      parseInt(value.substring(5, 7), 16)
    ];
  }

  private hex2(value: number): string {
    const text = value.toString(16);
    return text.length === 1 ? `0${text}` : text;
  }

  private backupDue(): boolean {
    return this.store.needsBackupReminder(Date.now());
  }

  private pinned(): string[] {
    const user = this.store.activeUser();
    return user ? this.store.pinnedWords(user.id) : [];
  }

  @Builder
  metric(value: string, label: string, color: string, onTap: () => void) {
    Column({ space: 4 }) {
      Text(value)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
      Text(label)
        .fontSize(11)
        .fontColor(Palette.sub)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .onClick(onTap)
  }

  build() {
    Column({ space: 16 }) {
      // 顶部消息框：统一显示未读消息与备份提醒，高度固定为 36
      if (this.feedItems().length > 0) {
        Row({ space: 8 }) {
          Image($r('app.media.ic_message'))
            .width(16)
            .height(16)
            .fillColor(Palette.primary)
          Text(this.feedText())
            .fontSize(12)
            .fontColor(Palette.primary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.feedCount() > 1) {
            Text(`${this.tickerIndex % this.feedCount() + 1}/${this.feedCount()}`)
              .fontSize(10)
              .fontColor(Palette.sub)
          }
        }
        .width('100%')
        .height(36)
        .padding({ left: 12, right: 12 })
        .alignItems(VerticalAlign.Center)
        .backgroundColor(Palette.primarySoft)
        .borderRadius(10)
        .onClick(() => {
          if (this.feedIsBackup()) {
            this.onExportBackup();
          } else {
            this.onOpenMessages();
          }
        })
      }

      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Text(this.t(`Hi, ${this.userName()}`, `你好，${this.userName()}`))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
            .layoutWeight(1)
          // 24 小时内有消息时才显示气泡入口
          if (this.store.messagesIn24h().length > 0) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image($r('app.media.ic_message'))
                .width(20)
                .height(20)
                .fillColor(Palette.primary)
              if (this.store.unreadMessageCount() > 0) {
                Row()
                  .width(7)
                  .height(7)
                  .backgroundColor(Palette.danger)
                  .borderRadius(4)
              }
            }
            .padding(8)
            .backgroundColor(Palette.primarySoft)
            .borderRadius(16)
            .onClick(() => this.onOpenMessages())
          }
        }
        .width('100%')
        Text(this.t('Learn a little every day, and the words will stay.',
          '每天学一点，单词就会留下来。'))
          .fontSize(13)
          .fontColor(Palette.sub)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ top: 8 })

      // 刚学完的待练提示放在顶部，避免被底部按钮挤到看不见的位置
      if (this.practiceVisible) {
        Row({ space: 10 }) {
          Text(this.t('Just finished learning. Practice the same words within 30 minutes.',
            '刚学完，30 分钟内可以练同一批单词。'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .layoutWeight(1)
          Text(this.t('Practice', '去练习'))
            .fontSize(13)
            .fontColor(Palette.primary)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => this.onPractice())
        }
        .width('100%')
        .padding(14)
        .backgroundColor(Palette.surface)
        .borderRadius(14)
      }

      // 短时巩固：第 1 轮后 5 分钟提醒，30 分钟内有效
      if (this.consolidationDue) {
        Row({ space: 10 }) {
          Text(this.t('Quick review: go over a few cards from the last round.',
            '短时巩固：把上一轮的几张卡再练一遍。'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .layoutWeight(1)
          Text(this.t('Start', '开始巩固'))
            .fontSize(13)
            .fontColor(Palette.onPrimary)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(Palette.primary)
            .borderRadius(10)
            .onClick(() => this.onConsolidation())
        }
        .width('100%')
        .padding(14)
        .backgroundColor(Palette.primarySoft)
        .borderRadius(14)
      }

      if (!this.hasLibrary()) {
        EmptyState({
          title: this.t('No word library yet', '还没有词库'),
          body: this.t('A parent can add a library in Settings: Settings > Word libraries.',
            '家长可以在设置 > 词库中添加词库。')
        })
      } else {
        Column({ space: 6 }) {
          Text(this.libraryName())
            .fontSize(12)
            .fontColor(Palette.sub)
          Text(this.unitTitle())
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(20)
        .backgroundColor(Palette.surface)
        .borderRadius(20)

        // 基础统计 + 今日状态框：状态框占剩余空间的 2/3，统计占 1/3
        Column({ space: 12 }) {
          Column({ space: 2 }) {
            Row() {
              this.metric(`${this.ungraduated()}`, this.t('Learning', '未毕业'), Palette.ink,
                () => this.onOpenReport())
              Divider().vertical(true).height(30).color(Palette.line)
              this.metric(`${this.waitingFullDay()}`, this.t('Waiting days', '待满日'),
                Palette.ink, () => this.onOpenReport())
              Divider().vertical(true).height(30).color(Palette.line)
              this.metric(`${this.spotDue()}`, this.t('Spot check', '待抽查'),
                this.reviewColor(), () => {
                  if (this.spotDue() > 0) {
                    this.onReviewDue();
                  } else {
                    this.onOpenChart();
                  }
                })
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .padding({ left: 10, right: 10 })
          }
          .width('100%')
          .layoutWeight(1)
          .backgroundColor(Palette.surface)
          .borderRadius(20)

          // 今日状态：带边框，轮次显示在右下角
          Column() {
            Column() {
              Text(this.statusTitle())
                .fontSize(60)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.rounds() > 0 ? Palette.success : Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
            }
            .layoutWeight(1)
            .width('100%')
            .justifyContent(FlexAlign.Center)

            // 左下角错词本入口，右下角显示轮次
            Row() {
              if (this.pinnedList.length > 0) {
                Text(this.t(`Pinned words · ${this.pinnedList.length}`, `错词本 · ${this.pinnedList.length}`))
                  .fontSize(11)
                  .fontColor(Palette.primary)
                  .onClick(() => this.onReviewPinned())
              }
              Blank()
              Text(this.roundText())
                .fontSize(13)
                .fontColor(Palette.sub)
            }
            .width('100%')
          }
          .layoutWeight(2)
          .width('100%')
          .padding({ left: 20, right: 20, top: 24, bottom: 14 })
          .border({ width: 2, color: this.rounds() > 0 ? Palette.success : Palette.line })
          .borderRadius(20)
          .backgroundColor(Palette.surface)
        }
        .width('100%')
        .layoutWeight(1)

        AppButton({
          label: this.buttonLabel(),
          isEnabled: this.canStart(),
          onTap: () => this.onStudy()
        })
      }
    }
    .padding({ left: 20, right: 20, top: 8, bottom: 24 })
    .width('100%')
    .height('100%')
  }
}
