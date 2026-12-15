import { AppStore } from '../data/AppStore';
import { AppButton, EmptyState, Palette, SectionTitle } from '../common/Ui';
import { tr } from '../common/I18n';
import {
  DIAG_MAX_PAGES, DIAG_PAGE_SIZE, DiagRecord, diagAll, diagCopy, diagCount, diagExport, diagPage,
  diagTotalPages
} from '../service/Diagnostics';

// 诊断与反馈：应用内直接看最近的运行记录，分页浏览，复制后发给开发者。
// 记录是内存缓冲，不持久化；本页嵌在设置的 Scroll 里，所以列表用 Column 而不是 List。
@Component
export struct DiagnosticsView {
  store: AppStore = AppStore.get();
  onToast: (message: string) => void = () => {};
  @State page: number = 1;
  // 诊断记录不进 AppState， bump 不到 stateRev；这里用自己的刷新信号
  @State stamp: number = 0;

  aboutToAppear(): void {
    this.refresh();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private refresh(): void {
    this.page = 1;
    this.stamp += 1;
  }

  // stamp 只是刷新信号，但必须在渲染路径上被读到，否则点「刷新」不会重渲染
  private total(): number {
    const tick = this.stamp;
    return tick >= 0 ? diagCount() : 0;
  }

  private pages(): number {
    const tick = this.stamp;
    return tick >= 0 ? diagTotalPages() : 1;
  }

  private rows(): DiagRecord[] {
    const tick = this.stamp;
    return tick >= 0 ? diagPage(this.page) : [];
  }

  private timeText(at: number): string {
    const date = new Date(at);
    const hh = date.getHours() < 10 ? `0${date.getHours()}` : `${date.getHours()}`;
    const mm = date.getMinutes() < 10 ? `0${date.getMinutes()}` : `${date.getMinutes()}`;
    const ss = date.getSeconds() < 10 ? `0${date.getSeconds()}` : `${date.getSeconds()}`;
    return `${hh}:${mm}:${ss}`;
  }

  private async copyRecords(recordsToCopy: DiagRecord[]): Promise<void> {
    if (recordsToCopy.length === 0) {
      this.onToast(this.t('Nothing to copy yet', '还没有可复制的记录'));
      return;
    }
    const ok = await diagCopy(diagExport(recordsToCopy));
    this.onToast(ok
      ? this.t('Copied. Paste it to the developer.', '已复制，粘贴发给开发者即可')
      : this.t('Copy failed on this device', '这台设备上复制失败'));
  }

  private turn(delta: number): void {
    const next = this.page + delta;
    if (next < 1 || next > this.pages()) {
      return;
    }
    this.page = next;
    this.stamp += 1;
  }

  @Builder
  recordRow(record: DiagRecord) {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Text(this.timeText(record.at))
          .fontSize(11)
          .fontColor(Palette.sub)
        Text(record.tag)
          .fontSize(10)
          .fontColor(Palette.primary)
          .padding({ left: 6, right: 6, top: 1, bottom: 1 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(5)
        Blank()
      }
      .width('100%')
      Text(record.text)
        .fontSize(12)
        .fontColor(Palette.ink)
        .lineHeight(17)
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(12)
    .backgroundColor(Palette.surface)
    .borderRadius(12)
  }

  build() {
    Column({ space: 12 }) {
      Text(this.t(
        `Latest ${DIAG_PAGE_SIZE * DIAG_MAX_PAGES} runtime records, newest first. ` +
        'They live in memory and are cleared after a restart. Copy them when something looks wrong.',
        `保留最近 ${DIAG_PAGE_SIZE * DIAG_MAX_PAGES} 条运行记录，最新的一页在最前。` +
        '记录只存在内存里，重启后清空；发现异常时请当场复制反馈。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .lineHeight(16)
        .width('100%')

      SectionTitle({
        title: this.t(`${this.total()} records`, `共 ${this.total()} 条`),
        action: this.t('Refresh', '刷新'),
        onAction: () => this.refresh()
      })

      if (this.rows().length === 0) {
        EmptyState({
          title: this.t('No records yet', '暂无记录'),
          body: this.t('Fallbacks and playback failures will show up here.',
            '题型降级、播放失败等事件会出现在这里')
        })
          .padding({ top: 20, bottom: 20 })
      } else {
        Column({ space: 8 }) {
          ForEach(this.rows(), (record: DiagRecord) => {
            this.recordRow(record)
          }, (record: DiagRecord) => `${record.at}_${record.tag}_${record.text}`)
        }
        .width('100%')
      }

      Row({ space: 10 }) {
        Column() {
          AppButton({
            label: this.t('Previous', '上一页'),
            bg: Palette.chipBg,
            fg: Palette.ink,
            buttonHeight: 40,
            isEnabled: this.page > 1,
            onTap: () => this.turn(-1)
          })
        }
        .layoutWeight(1)
        Text(`${this.page} / ${this.pages()}`)
          .fontSize(13)
          .fontColor(Palette.sub)
        Column() {
          AppButton({
            label: this.t('Next', '下一页'),
            bg: Palette.chipBg,
            fg: Palette.ink,
            buttonHeight: 40,
            isEnabled: this.page < this.pages(),
            onTap: () => this.turn(1)
          })
        }
        .layoutWeight(1)
      }
      .width('100%')

      Row({ space: 10 }) {
        Column() {
          AppButton({
            label: this.t('Copy this page', '复制本页'),
            bg: Palette.chipBg,
            fg: Palette.ink,
            buttonHeight: 40,
            onTap: () => this.copyRecords(this.rows())
          })
        }
        .layoutWeight(1)
        Column() {
          AppButton({
            label: this.t('Copy all', '复制全部'),
            buttonHeight: 40,
            onTap: () => this.copyRecords(diagAll())
          })
        }
        .layoutWeight(1)
      }
      .width('100%')

      Text(this.t(`Up to ${DIAG_MAX_PAGES} pages, ${DIAG_PAGE_SIZE} records per page.`,
        `最多 ${DIAG_MAX_PAGES} 页，每页 ${DIAG_PAGE_SIZE} 条。`))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
    }
    .width('100%')
  }
}
