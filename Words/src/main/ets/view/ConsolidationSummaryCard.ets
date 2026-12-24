import { AppStore } from '../data/AppStore';
import { ConsolidationRef, ConsolidationStats } from '../logic/Consolidation';
import { Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 消息页顶部的短时巩固统计：完成 / 过期 / 待完成，三者互不重叠。
// 只有一条待完成时下方提醒行本身就能点，快捷按钮不抢焦；一条都没有时按钮置灰。
@Component
export struct ConsolidationSummaryCard {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  onStart: (day: string, round: number) => void = () => {};

  private refs(): ConsolidationRef[] {
    return this.store.pendingConsolidationRefs();
  }

  private stats(): ConsolidationStats {
    return this.store.consolidationStats();
  }

  // 有可进入的提醒就点亮按钮：跨天过期的链也还能补做
  private canJump(): boolean {
    return this.refs().length > 0;
  }

  private hint(): string {
    const stats = this.stats();
    if (stats.pending === 0) {
      if (stats.expired > 0) {
        return this.t('Expired reviews can still be done.', '有已过期的巩固，仍可补做。');
      }
      return this.t('Nothing to review right now.', '当前没有待完成的短时巩固。');
    }
    if (stats.pending === 1) {
      return this.t('Tap the reminder below to start.', '点下方提醒即可开始。');
    }
    return this.t('Jump to the most recent one.', '从这里进入最近的一次。');
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private startLatest(): void {
    const list = this.refs();
    if (list.length === 0) {
      return;
    }
    this.onStart(list[0].day, list[0].round);
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.t('Quick review reminders', '短时巩固提醒'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .layoutWeight(1)
        Button(this.t('Go to latest', '进入最近一次'))
          .width(104)
          .height(28)
          .fontSize(11)
          .fontColor(this.canJump() ? Palette.onPrimary : Palette.sub)
          .backgroundColor(this.canJump() ? Palette.primary : Palette.chipBg)
          .borderRadius(9)
          .enabled(this.canJump())
          .onClick(() => this.startLatest())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        MetricCell({
          value: this.stats().done,
          label: this.t('Done', '已完成'),
          color: Palette.success
        })
        Divider()
          .vertical(true)
          .height(26)
          .color(Palette.line)
        MetricCell({
          value: this.stats().expired,
          label: this.t('Expired', '已过期'),
          color: Palette.danger
        })
        Divider()
          .vertical(true)
          .height(26)
          .color(Palette.line)
        MetricCell({
          value: this.stats().pending,
          label: this.t('Pending', '待完成'),
          color: Palette.primary
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.hint())
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(14)
  }
}

// 一个统计格：数值与颜色随状态变化，必须走 @Prop 传参（@Builder 按值传参不参与状态订阅）
@Component
struct MetricCell {
  @Prop value: number = 0;
  @Prop label: string = '';
  @Prop color: string = '';

  build() {
    Column({ space: 2 }) {
      Text(`${this.value}`)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.value > 0 ? this.color : Palette.sub)
      Text(this.label)
        .fontSize(11)
        .fontColor(Palette.sub)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}
