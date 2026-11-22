import { AppStore } from '../data/AppStore';
import { ItemKind, Library, SessionCard, Unit } from '../model/Models';import { masteredCount } from '../logic/Scheduler';
import { AppButton, EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

@Component
export struct TodayView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onStudy: () => void = () => {};
  onOpenReport: () => void = () => {};
  onOpenChart: () => void = () => {};
  onExportBackup: () => void = () => {};
  onReviewPinned: () => void = () => {};
  onChange: () => void = () => {};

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
      return this.t('Today is not finished yet', '今日任务未完成');
    }
    return this.t('Today is done', '今日任务已完成');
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
      return this.t('Start today\'s learning', '开始今日学习');
    }
    return this.t('Learn another round', '再学一轮');
  }

  private canStart(): boolean {
    return this.rounds() < this.maxRounds();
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

  private dueTotal(): number {
    const child = this.store.activeChild();
    return child ? this.store.dueCount(child.id) : 0;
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
      Column({ space: 6 }) {
        Text(this.t(`Hi, ${this.childName()}`, `你好，${this.childName()}`))
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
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
            this.metric(`${this.dueTotal()}`, this.t('To review', '待复学'),
              this.dueTotal() > 0 ? Palette.warning : Palette.ink, () => this.onOpenChart())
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
