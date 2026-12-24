import { AppStore } from '../data/AppStore';
import { AppMessage, Library, Unit } from '../model/Models';
import { AppButton, EmptyState, Palette } from '../common/Ui';
import { ProgressSpread, RealProgress, WordStatusCounts, emptyProgressSpread,
  emptyRealProgress } from '../logic/TodayPool';
import { tr } from '../common/I18n';

// 进度分布的横轴刻度：左闭右开，最后一档右端闭合
const SPREAD_LABELS: string[] = ['0-25', '25-50', '50-75', '75-100'];
// 短时巩固到点后只写一条消息，靠这个轮询把消息推出来（不写盘就不会有 revision）
const NOTICE_POLL_MS: number = 30000;
// 首页三个指标：作为 @Builder 的标识传入，显示值在 builder 内读状态
const METRIC_TODO: string = 'todo';
const METRIC_REVIEW: string = 'review';
const METRIC_WEAK: string = 'weak';
// 首页真实进度三圈：由外到内为当日练过至少 1 次 / 2 次 / 3 次
const RING_COLORS: string[] = ['#4F7CFF', '#7A5CFF', '#19B5A5'];

@Component
export struct TodayView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  onStudy: () => void = () => {};
  onOpenReport: () => void = () => {};
  onOpenChart: () => void = () => {};
  onExportBackup: () => void = () => {};
  // 首页薄弱项入口：点开直接开一轮弱项学习
  onStartWeakStudy: () => void = () => {};
  onReviewDue: () => void = () => {};
  onOpenMessages: () => void = () => {};
  // 首页初始化会改当天日状态与音标集合，其它视图（尤其记录页）靠 revision 重算
  onChange: () => void = () => {};
  @State tickerVisible: boolean = false;
  @State tickerIndex: number = 0;
  // 状态栏待毕业进度分布与「将毕业」数：一次扫描算出，随 revision 刷新
  @State spread: ProgressSpread = emptyProgressSpread();
  // 真实进度：今天练过的词 / 今天排进轮次的词
  @State realProgress: RealProgress = emptyRealProgress();
  // 消息入口与红点：store 直读不是状态依赖，落 @State 才能在轮询写库后自己刷新
  @State hasMessages: boolean = false;
  @State hasUnread: boolean = false;
  private noticeTimer: number = -1;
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
    this.refreshSpread();
    this.syncMessageFlags();
    this.lastMessageCount = this.feedItems(true).length;
    if (this.lastMessageCount > 0) {
      this.startTicker();
    }
    // 短时巩固起只有消息没有页面提示，没人触发 syncNotices 时它会一直不出来；
    // 30 秒轮一次，内容无变化不写盘
    this.noticeTimer = setInterval(() => {
      this.store.syncNotices();
    }, NOTICE_POLL_MS);
    // beginDay 与 syncNotices 已改日状态、音标集合与消息，通知其它视图重算。
    // 延迟到下一个 tick：避免在 aboutToAppear 期间改父组件状态。
    setTimeout(() => this.onChange(), 0);
  }

  aboutToDisappear(): void {
    this.stopTicker();
    if (this.noticeTimer >= 0) {
      clearInterval(this.noticeTimer);
      this.noticeTimer = -1;
    }
  }

  // 有新消息或提醒被消掉时重新开滚：新增要立刻出现，完成要让位
  private onRevisionChanged(): void {
    const count = this.feedItems(true).length;
    if (count !== this.lastMessageCount) {
      this.startTicker();
    }
    this.lastMessageCount = count;
    this.refreshSpread();
    this.syncMessageFlags();
  }

  // 消息入口与红点：noticeTimer 每 30 秒 syncNotices() 自己写库，靠这个副本才会刷新
  private syncMessageFlags(): void {
    this.hasMessages = this.store.todayMessages().length > 0;
    this.hasUnread = this.store.unreadMessageCount() > 0;
  }

  // 还没完成的短时巩固提醒：不受「未读 1 分钟」限制，也不因已读而消失
  private pendingConsolidation(): string[] {
    return this.store.pendingConsolidationTexts();
  }

  private startTicker(): void {
    this.stopTicker();
    if (this.feedItems(true).length === 0) {
      this.tickerVisible = false;
      return;
    }
    this.tickerIndex = 0;
    this.tickerVisible = true;
    this.tickerStartedAt = Date.now();
    this.tickerTimer = setInterval(() => {
      const total = this.feedItems(this.tickerVisible).length;
      if (total === 0) {
        this.stopTicker();
        this.tickerVisible = false;
        return;
      }
      // 未读消息/备份提醒按 1 分钟期限收尾；未完成的短时巩固一直滚，直到做完
      if (this.pendingConsolidation().length === 0 &&
        Date.now() - this.tickerStartedAt >= this.tickerDuration) {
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
    return this.store.todayMessages().filter((m: AppMessage) => !m.read);
  }

  private backupText(): string {
    return this.t('No recent backup. Export one to keep your data safe.',
      '很久没有备份了，导出一次以防数据丢失。');
  }

  // 顶部消息框的内容。includeUnread=false 只算常驻项：
  // 未读消息过了 1 分钟就不再出现，未完成的巩固与备份提醒一直留
  private feedItems(includeUnread: boolean): string[] {
    const items: string[] = [];
    // 未完成的短时巩固放在最前：它是唯一「不做就不消失」的提醒
    for (const text of this.pendingConsolidation()) {
      items.push(text);
    }
    if (includeUnread) {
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
    const items = this.feedItems(this.tickerVisible);
    if (items.length === 0) {
      return '';
    }
    return items[this.tickerIndex % items.length];
  }

  private feedCount(): number {
    return this.feedItems(this.tickerVisible).length;
  }

  private feedIsBackup(): boolean {
    if (!this.backupDue()) {
      return false;
    }
    const items = this.feedItems(this.tickerVisible);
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

  // 状态区展示：今天已完成的短时巩固次数
  private consolidationsToday(): number {
    const user = this.store.activeUser();
    return user ? this.store.consolidationDoneToday(user.id) : 0;
  }

  // 指标：未毕业 / 将毕业 / 待抽查
  private refreshSpread(): void {
    const user = this.store.activeUser();
    this.spread = user ? this.store.progressSpread(user.id) : emptyProgressSpread();
    this.realProgress = user ? this.store.realProgress(user.id) : emptyRealProgress();
  }

  private realProgressPercent(): number {
    return this.realProgress.percent;
  }

  private ringPercent(index: number): number {
    if (this.realProgress.total <= 0) {
      return 0;
    }
    const rings = this.realProgress.rings;
    const covered = index < rings.length ? rings[index] : 0;
    return Math.round((covered / this.realProgress.total) * 100);
  }

  private spreadShare(index: number): number {
    if (this.spread.total <= 0) {
      return 0;
    }
    return this.spread.buckets[index] / this.spread.total;
  }

  private spreadPercent(index: number): string {
    return `${this.spreadSharePercent(index)}%`;
  }

  private spreadSharePercent(index: number): number {
    return Math.round(this.spreadShare(index) * 100);
  }

  // 池内未满分项三档（词 + 音标）：当天未答=待学习，已答且分数不为负=待复习，分数为负=薄弱项
  private statusCounts(): WordStatusCounts {
    const user = this.store.activeUser();
    return user
      ? this.store.wordStatusCounts(user.id)
      : { todo: 0, review: 0, weak: 0 };
  }

  private reviewPending(): number {
    return this.statusCounts().review;
  }

  private todoCount(): number {
    return this.statusCounts().todo;
  }

  private weakCount(): number {
    return this.statusCounts().weak;
  }

  // 三档已排除满分项；三档都为 0 表示当天池内没有可学项。
  // 建池前退回「已引入词」口径；这里只看池内容，不看轮次额度。
  private poolEmptyToday(): boolean {
    const counts = this.statusCounts();
    return counts.todo === 0 && counts.review === 0 && counts.weak === 0;
  }

  private backupDue(): boolean {
    return this.store.needsBackupReminder(Date.now());
  }

  private metricValue(kind: string): number {
    if (kind === METRIC_REVIEW) {
      return this.reviewPending();
    }
    if (kind === METRIC_WEAK) {
      return this.weakCount();
    }
    return this.todoCount();
  }

  private metricLabel(kind: string): string {
    if (kind === METRIC_REVIEW) {
      return this.t('To review', '待复习');
    }
    if (kind === METRIC_WEAK) {
      return this.t('Weak items', '薄弱项');
    }
    return this.t('To learn', '待学习');
  }

  private metricColor(kind: string): string {
    if (kind === METRIC_REVIEW) {
      return this.reviewPending() > 0 ? Palette.primary : Palette.ink;
    }
    if (kind === METRIC_WEAK) {
      return this.weakCount() > 0 ? Palette.primary : Palette.ink;
    }
    return this.todoCount() > 0 ? Palette.primary : Palette.ink;
  }

  private openMetric(kind: string): void {
    if (kind === METRIC_REVIEW) {
      // 待复习直接看学习报告：这里要的是「今天复习了什么」，不是再开一轮
      this.onOpenReport();
      return;
    }
    if (kind === METRIC_WEAK) {
      if (this.weakCount() > 0) {
        this.onStartWeakStudy();
      } else {
        this.onOpenChart();
      }
      return;
    }
    this.onStudy();
  }

  // 数值、颜色、点击去向都在 builder 内读组件状态：
  // @Builder 的按值参数不参与状态订阅，传进来的数字会永远停在首次构建时
  @Builder
  metric(kind: string) {
    Column({ space: 4 }) {
      Text(`${this.metricValue(kind)}`)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.metricColor(kind))
      Text(this.metricLabel(kind))
        .fontSize(11)
        .fontColor(Palette.sub)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => this.openMetric(kind))
  }

  // 进度分布：四档各占一个等宽底槽（槽间留缝），槽内填充统一用 spreadFill 绿色
  @Builder
  spreadChart() {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        ForEach(SPREAD_LABELS, (label: string, index: number) => {
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width(`${this.spreadSharePercent(index)}%`)
              .height('100%')
              .backgroundColor(Palette.spreadFill)
          }
          .layoutWeight(1)
          .height(12)
          .backgroundColor(Palette.spreadTrack[index])
          .borderRadius(6)
          .clip(true)
        }, (label: string, index: number) =>
          `spread_${this.spread.total}_${index}_${this.spread.buckets[index]}`)
      }
      .width('100%')

      Row({ space: 6 }) {
        ForEach(SPREAD_LABELS, (label: string, index: number) => {
          Text(`${label} ${this.spreadPercent(index)}`)
            .fontSize(9)
            .fontColor(Palette.sub)
            .maxLines(1)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
        }, (label: string) => `spread_label_${label}`)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12 })
  }

  build() {
    Column({ space: 16 }) {
      // 顶部消息框：未读消息、未完成的短时巩固与备份提醒，高度固定为 36
      if (this.feedCount() > 0) {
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
          // 有消息时才显示气泡入口
          if (this.hasMessages) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image($r('app.media.ic_message'))
                .width(20)
                .height(20)
                .fillColor(Palette.primary)
              if (this.hasUnread) {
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
        // 学习报告入口在下方「待复习」数字上，副标题不再单独放链接
        Row({ space: 8 }) {
          Text(this.t('Learn a little every day, and the words will stay.',
            '每天学一点，单词就会留下来。'))
            .fontSize(13)
            .fontColor(Palette.sub)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ top: 8 })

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

        // 基础统计 + 今日状态框：统计卡按内容高度，剩余高度全给今日状态框
        Column({ space: 12 }) {
          Column({ space: 8 }) {
            this.spreadChart()

            Row() {
              this.metric(METRIC_TODO)
              Divider().vertical(true).height(30).color(Palette.line)
              this.metric(METRIC_REVIEW)
              Divider().vertical(true).height(30).color(Palette.line)
              this.metric(METRIC_WEAK)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ left: 10, right: 10, bottom: 12 })
          }
          .width('100%')
          .backgroundColor(Palette.surface)
          .borderRadius(20)

          // 今日状态：带边框，轮次显示在右下角
          Column() {
            Column() {
              if (!this.poolEmptyToday() && this.realProgress.total > 0) {
                Stack({ alignContent: Alignment.Center }) {
                  // Ring 不支持起始角度：整组旋转 180° 让进度从 6 点方向开始，
                  // 中间百分比放在旋转层外面，否则数字会倒过来
                  Stack({ alignContent: Alignment.Center }) {
                    Progress({ value: this.ringPercent(0), total: 100, type: ProgressType.Ring })
                      .width(150)
                      .height(150)
                      .color(RING_COLORS[0])
                      .backgroundColor(Palette.line)
                      .style({ strokeWidth: 10 })
                    Progress({ value: this.ringPercent(1), total: 100, type: ProgressType.Ring })
                      .width(130)
                      .height(130)
                      .color(RING_COLORS[1])
                      .backgroundColor(Palette.line)
                      .style({ strokeWidth: 10 })
                    Progress({ value: this.ringPercent(2), total: 100, type: ProgressType.Ring })
                      .width(110)
                      .height(110)
                      .color(RING_COLORS[2])
                      .backgroundColor(Palette.line)
                      .style({ strokeWidth: 10 })
                  }
                  .width(150)
                  .height(150)
                  .rotate({ angle: 180 })
                  Text(`${this.realProgressPercent()}%`)
                    .fontSize(22)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(Palette.ink)
                }
                .width('100%')
                .height(160)
              } else if (this.poolEmptyToday()) {
                // 池空态：今天排不出任何可练的项（与开轮时的「今天的词练完了」同一口径）
                Text(this.t('All done for today', '今天的词都练完了'))
                  .fontSize(15)
                  .fontColor(Palette.sub)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding({ left: 16, right: 16 })
              } else {
                Text(this.statusTitle())
                  .fontSize(60)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.rounds() > 0 ? Palette.success : Palette.ink)
                  .textAlign(TextAlign.Center)
                  .width('100%')
              }
            }
            .layoutWeight(1)
            .width('100%')
            // 给下面那行文字留出一行高度，环形进度在这个区域内垂直居中
            .padding({ bottom: 22 })
            .justifyContent(FlexAlign.Center)

            // 左下角短时复习次数，右下角显示轮次（薄弱项入口只保留上方三档那一处）
            Row() {
              Text(this.t(`Quick review · ${this.consolidationsToday()}`,
                `短时复习 · ${this.consolidationsToday()}`))
                .fontSize(11)
                .fontColor(this.consolidationsToday() > 0 ? Palette.success : Palette.sub)
              Blank()
              Text(this.roundText())
                .fontSize(13)
                .fontColor(Palette.sub)
            }
            .width('100%')
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 20, right: 20, top: 12, bottom: 14 })
          .border({ width: 2, color: this.rounds() > 0 ? Palette.success : Palette.line })
          .borderRadius(20)
          .backgroundColor(Palette.surface)
        }
        .width('100%')
        .layoutWeight(1)

        // 短时巩固到点后只走消息中心，首页不再占一块提示条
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
