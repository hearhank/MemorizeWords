import { AppStore } from '../data/AppStore';
import { AppMessage, ItemKind, Library, SessionCard, Unit } from '../model/Models';import { masteredCount } from '../logic/Scheduler';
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
  onOpenMessages: () => void = () => {};
  onChange: () => void = () => {};
  @State tickerVisible: boolean = false;
  @State tickerIndex: number = 0;
  // 30 分钟待练入口会过期，定时同步可见性，避免过期后仍显示
  @State practiceVisible: boolean = false;
  private practiceTimer: number = -1;
  private tickerTimer: number = -1;
  private tickerStartedAt: number = 0;
  private lastMessageCount: number = 0;
  private tickerInterval: number = 3000;
  private tickerDuration: number = 60000;

  aboutToAppear(): void {
    this.store.syncNotices();
    this.lastMessageCount = this.tickerList().length;
    if (this.lastMessageCount > 0) {
      this.startTicker();
    }
    this.practiceVisible = this.pendingPractice();
    this.practiceTimer = setInterval(() => {
      const visible = this.pendingPractice();
      if (visible !== this.practiceVisible) {
        this.practiceVisible = visible;
      }
    }, 60000);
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
    this.practiceVisible = this.pendingPractice();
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

  private tickerMessage(): AppMessage | undefined {
    const list = this.tickerList();
    if (list.length === 0) {
      return undefined;
    }
    return list[this.tickerIndex % list.length];
  }

  private tickerText(): string {
    const message = this.tickerMessage();
    return message ? `${message.title} · ${message.body}` : '';
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private childName(): string {
    const child = this.store.activeChild();
    return child ? child.name : 'User';
  }

  private libraryName(): string {
    const child = this.store.activeChild();
    if (!child) {
      return '';
    }
    const library = this.store.currentLibraryFor(child.id);
    return library ? library.name : '';
  }

  private unit(): Unit | undefined {
    const child = this.store.activeChild();
    if (!child) {
      return undefined;
    }
    return this.store.currentUnitFor(child.id);
  }

  private unitTitle(): string {
    const unit = this.unit();
    return unit ? unit.title : '';
  }

  private rounds(): number {
    const child = this.store.activeChild();
    return child ? this.store.todayRounds(child.id) : 0;
  }

  private maxRounds(): number {
    const child = this.store.activeChild();
    if (!child) {
      return this.store.settings().maxSessionsPerDay;
    }
    return this.store.settingsFor(child.id).maxSessionsPerDay;
  }

  private hasLibrary(): boolean {
    const child = this.store.activeChild();
    if (!child) {
      return false;
    }
    return this.store.state.libraries.some((l: Library) => l.childId === child.id);
  }

  private statusTitle(): string {
    if (this.rounds() === 0) {
      return this.t('Today is not finished yet', '任务未完成');
    }
    return this.t('Today is done', '任务完成');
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
    const child = this.store.activeChild();
    return child ? this.store.hasPracticeSeed(child.id) : false;
  }

  private masteredTotal(): number {
    const child = this.store.activeChild();
    if (!child) {
      return 0;
    }
    let count = 0;
    for (const library of this.store.state.libraries) {
      if (library.childId !== child.id) {
        continue;
      }
      for (const unit of library.units) {
        count += masteredCount(this.store.state, child.id, unit);
      }
    }
    return count;
  }

  // 复习词数：到期单词 + 待巩固的弱项词
  private reviewWords(): number {
    const child = this.store.activeChild();
    return child ? this.store.reviewWordCount(child.id) : 0;
  }

  private dueSounds(): number {
    const child = this.store.activeChild();
    return child ? this.store.duePhonemeCount(child.id) : 0;
  }

  // 复习数字颜色：绿 → 黄 → 红，随到期数量和逾期时间渐变
  private reviewColor(): string {
    const child = this.store.activeChild();
    if (!child) {
      return Palette.ink;
    }
    const urgency = this.store.reviewUrgency(child.id);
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

  private daysDone(): number {
    const child = this.store.activeChild();
    return child ? this.store.completedDays(child.id) : 0;
  }

  private backupDue(): boolean {
    return this.store.needsBackupReminder(Date.now());
  }

  private pinned(): string[] {
    const child = this.store.activeChild();
    return child ? this.store.pinnedWords(child.id) : [];
  }

  private pinCard(key: string): SessionCard | undefined {
    return this.store.cardFor(ItemKind.WORD, key);
  }

  private pinWord(key: string): string {
    const card = this.pinCard(key);
    return card ? card.word : key;
  }

  private pinIpa(key: string): string {
    const card = this.pinCard(key);
    return card ? card.ipa : '';
  }

  private pinMeaning(key: string): string {
    const card = this.pinCard(key);
    return card ? card.meaning : '';
  }

  private removePinned(key: string): void {
    const child = this.store.activeChild();
    if (!child) {
      return;
    }
    this.store.togglePinned(child.id, key);
    this.onChange();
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
      // 顶部消息条：有新消息时滚动显示，最多 1 分钟后自动隐藏
      if (this.tickerVisible && this.tickerMessage() !== undefined) {
        Row({ space: 8 }) {
          Image($r('app.media.ic_message'))
            .width(16)
            .height(16)
            .fillColor(Palette.primary)
          Text(this.tickerText())
            .fontSize(12)
            .fontColor(Palette.primary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(`${this.tickerIndex + 1}/${this.tickerList().length}`)
            .fontSize(10)
            .fontColor(Palette.sub)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(Palette.primarySoft)
        .borderRadius(10)
        .onClick(() => this.onOpenMessages())
      }

      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Text(this.t(`Hi, ${this.childName()}`, `你好，${this.childName()}`))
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
          Row() {
            this.metric(`${this.masteredTotal()}`, this.t('Mastered', '已掌握'), Palette.ink,
              () => this.onOpenReport())
            Divider().vertical(true).height(30).color(Palette.line)
            this.metric(`${this.reviewWords() + this.dueSounds()}`, this.t('To review', '待复学'),
              this.reviewColor(), () => {
                if (this.reviewWords() + this.dueSounds() > 0) {
                  this.onReviewDue();
                } else {
                  this.onOpenChart();
                }
              })
            Divider().vertical(true).height(30).color(Palette.line)
            this.metric(`${this.daysDone()}`, this.t('Days done', '完成天数'), Palette.ink, () => {})
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 10, right: 10 })
          .backgroundColor(Palette.surface)
          .borderRadius(20)

          // 今日状态：带边框，轮次显示在右下角
          Column() {
            Column() {
              Text(this.statusTitle())
                .fontSize(30)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.rounds() > 0 ? Palette.success : Palette.ink)
                .textAlign(TextAlign.Center)
                .width('100%')
            }
            .layoutWeight(1)
            .width('100%')
            .justifyContent(FlexAlign.Center)

            Row() {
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

        if (this.pinned().length > 0) {
          Column({ space: 8 }) {
            Row({ space: 10 }) {
              Text(this.t('Pinned words', '错词本'))
                .fontSize(13)
                .fontColor(Palette.sub)
                .layoutWeight(1)
              Text(this.t('Review', '重练'))
                .fontSize(13)
                .fontColor(Palette.primary)
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(10)
                .onClick(() => this.onReviewPinned())
            }
            .width('100%')
            ForEach(this.pinned(), (key: string) => {
              Row({ space: 8 }) {
                Column({ space: 2 }) {
                  Text(this.pinWord(key))
                    .fontSize(15)
                    .fontColor(Palette.ink)
                  if (this.pinIpa(key).length > 0) {
                    Text(this.pinIpa(key))
                      .fontSize(11)
                      .fontColor(Palette.sub)
                  }
                }
                .alignItems(HorizontalAlign.Start)
                Blank()
                Text(this.pinMeaning(key))
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 140 })
                Text('×')
                  .fontSize(18)
                  .fontColor(Palette.sub)
                  .padding({ left: 6, right: 4 })
                  .onClick(() => this.removePinned(key))
              }
              .width('100%')
              .padding(10)
              .backgroundColor(Palette.bg)
              .borderRadius(10)
            }, (key: string) => key)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(Palette.surface)
          .borderRadius(16)
        }

        AppButton({
          label: this.buttonLabel(),
          isEnabled: this.canStart(),
          onTap: () => this.onStudy()
        })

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

        if (this.backupDue()) {
          Row({ space: 10 }) {
            Text(this.t('No recent backup. Export one to keep your data safe.',
              '很久没有备份了，导出一次以防数据丢失。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .layoutWeight(1)
            Text(this.t('Export', '导出'))
              .fontSize(13)
              .fontColor(Palette.primary)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(Palette.primarySoft)
              .borderRadius(10)
              .onClick(() => this.onExportBackup())
          }
          .width('100%')
          .padding(14)
          .backgroundColor(Palette.surface)
          .borderRadius(14)
        }
      }
    }
    .padding({ left: 20, right: 20, top: 8, bottom: 24 })
    .width('100%')
    .height('100%')
  }
}
