import { AppStore } from '../data/AppStore';
import { AppMessage } from '../model/Models';
import { CONSOLIDATION_KIND, parseConsolidationKind } from '../logic/Consolidation';
import { ERROR_NOTIFY_KIND } from '../data/store/MessageStore';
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
  // 到点的短时巩固提醒：点开直接开始那个日期 + 轮次还没完成的那一次，会计入轮次
  onStartConsolidation: (day: string, round: number) => void = () => {};
  // 错误消息可点：跳到系统设置（权限/通知）
  onOpenSystemSettings: () => void = () => {};

  aboutToAppear(): void {
    this.store.syncNotices();
    this.store.markMessagesRead();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private messages(): AppMessage[] {
    return this.store.todayMessages();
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
    if (kind === CONSOLIDATION_KIND || kind === 'consolidation-done') {
      return this.t('Consolidation', '巩固');
    }
    const ref = parseConsolidationKind(kind);
    if (ref !== undefined) {
      return this.t(`Consolidation · Round ${ref.round}`, `巩固 · 第 ${ref.round} 轮`);
    }
    if (kind.indexOf('error') === 0) {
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
    if (kind.indexOf('error') === 0) {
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
    if (kind.indexOf('error') === 0) {
      return Palette.dangerSoft;
    }
    return Palette.primarySoft;
  }

  // 只有这些消息带可执行动作，其余仅作记录。
  // 巩固提醒不再过期：链还在就一直可点；每轮一条链，所以按提醒行携带的日期 + 轮次判。
  // error 里只有「通知相关」的才可点：数据库/音频错误点开去通知设置毫无意义。
  private hasAction(kind: string): boolean {
    const ref = parseConsolidationKind(kind);
    if (ref !== undefined) {
      return this.store.canResumeConsolidation(ref.day, ref.round);
    }
    // 旧版本的单数 kind 没有日期/轮次信息，只能问「还有没有可练的链」
    if (kind === CONSOLIDATION_KIND) {
      return this.store.canResumeConsolidation();
    }
    return kind === 'review' || kind === 'backup' || kind === 'progress' || kind === ERROR_NOTIFY_KIND;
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
    const ref = parseConsolidationKind(kind);
    if (ref !== undefined) {
      this.onStartConsolidation(ref.day, ref.round);
      return;
    }
    if (kind === CONSOLIDATION_KIND) {
      this.onStartConsolidation('', -1);
      return;
    }
    if (kind === ERROR_NOTIFY_KIND) {
      this.onOpenSystemSettings();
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
