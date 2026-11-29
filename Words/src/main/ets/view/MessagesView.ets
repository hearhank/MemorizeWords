import { AppStore } from '../data/AppStore';
import { AppMessage } from '../model/Models';
import { EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 24 小时消息中心：到期复习、备份、学习进度和操作结果
@Component
export struct MessagesView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  onBack: () => void = () => {};
  onReview: () => void = () => {};
  onExportBackup: () => void = () => {};
  onOpenReport: () => void = () => {};
  // 错过窗口的巩固可以从消息里补练，不计当日轮次
  onConsolidation: () => void = () => {};
  // 到点的短时巩固提示：点开就是正式完成一次，会计入轮次
  onStartConsolidation: () => void = () => {};

  aboutToAppear(): void {
    this.store.syncNotices();
    this.store.markMessagesRead();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private messages(): AppMessage[] {
    return this.store.messagesIn24h();
  }

  private timeText(createdAt: number): string {
    const date = new Date(createdAt);
    const hh = date.getHours() < 10 ? `0${date.getHours()}` : `${date.getHours()}`;
    const mm = date.getMinutes() < 10 ? `0${date.getMinutes()}` : `${date.getMinutes()}`;
    return `${hh}:${mm}`;
  }

  private kindLabel(kind: string): string {
    if (kind === 'review') {
      return this.t('Review', '复习');
    }
    if (kind === 'backup') {
      return this.t('Backup', '备份');
    }
    if (kind === 'progress') {
      return this.t('Progress', '进度');
    }
    if (kind === 'consolidation') {
      return this.t('Consolidation', '巩固');
    }
    if (kind === 'consolidation-missed') {
      return this.t('Consolidation', '巩固');
    }
    if (kind === 'error') {
      return this.t('Error', '错误');
    }
    return this.t('Result', '结果');
  }

  private kindColor(kind: string): string {
    if (kind === 'backup') {
      return Palette.warning;
    }
    if (kind === 'progress') {
      return Palette.success;
    }
    if (kind === 'error') {
      return Palette.danger;
    }
    return Palette.primary;
  }

  private kindBg(kind: string): string {
    if (kind === 'backup') {
      return Palette.warningSoft;
    }
    if (kind === 'progress') {
      return Palette.successSoft;
    }
    if (kind === 'error') {
      return Palette.dangerSoft;
    }
    return Palette.primarySoft;
  }

  // 只有这些消息带可执行动作，其余仅作记录。
  // 巩固补练的链接按天失效：链跨日作废后，这条消息不再可点。
  private hasAction(kind: string): boolean {
    if (kind === 'consolidation-missed' || kind === 'consolidation') {
      return this.store.canResumeConsolidation();
    }
    return kind === 'review' || kind === 'backup' || kind === 'progress';
  }

  private openMessage(kind: string): void {
    if (kind === 'review') {
      this.onReview();
      return;
    }
    if (kind === 'backup') {
      this.onExportBackup();
      return;
    }
    if (kind === 'progress') {
      this.onOpenReport();
      return;
    }
    if (kind === 'consolidation-missed') {
      this.onConsolidation();
      return;
    }
    if (kind === 'consolidation') {
      this.onStartConsolidation();
    }
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Messages', '消息'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('')
          .width(40)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 4 }) {
            Text(this.t('Messages in the last 24 hours', '24 小时内的消息'))
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Text(this.t('Messages older than 24 hours are cleared automatically.',
              '超过 24 小时的消息会自动清除。'))
              .fontSize(12)
              .fontColor(Palette.sub)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          if (this.messages().length === 0) {
            EmptyState({
              title: this.t('No messages', '暂无消息'),
              body: this.t('Review reminders, backups and progress show up here.',
                '复习提醒、备份提醒和学习进度会显示在这里。')
            })
          } else {
            Column({ space: 8 }) {
              ForEach(this.messages(), (message: AppMessage) => {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    Text(this.kindLabel(message.kind))
                      .fontSize(10)
                      .fontColor(this.kindColor(message.kind))
                      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                      .backgroundColor(this.kindBg(message.kind))
                      .borderRadius(6)
                    Blank()
                    Text(this.timeText(message.createdAt))
                      .fontSize(11)
                      .fontColor(Palette.sub)
                    if (this.hasAction(message.kind)) {
                      Text('›')
                        .fontSize(16)
                        .fontColor(Palette.primary)
                    }
                  }
                  .width('100%')
                  Text(message.title)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.ink)
                    .width('100%')
                  Text(message.body)
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .width('100%')
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%')
                .padding(14)
                .backgroundColor(Palette.surface)
                .borderRadius(14)
                .onClick(() => {
                  if (this.hasAction(message.kind)) {
                    this.openMessage(message.kind);
                  }
                })
              }, (message: AppMessage) => message.id)
            }
            .width('100%')
          }

          Column().height(24)
        }
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Start)
        .padding({ left: 20, right: 20 })
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
