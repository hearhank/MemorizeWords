import { CARD_LINK_CHART } from '../../logic/Routes';

let dueChartStorage = new LocalStorage();

@Entry(dueChartStorage)
@Component
struct DueChartCard {
  @LocalStorageProp('userName') userName: string = '';
  @LocalStorageProp('buckets') buckets: string = '';
  @LocalStorageProp('libraryName') libraryName: string = '';
  @LocalStorageProp('uiLanguage') uiLanguage: string = 'en';

  private tr(en: string, zh: string): string {
    return this.uiLanguage === 'zh' ? zh : en;
  }

  private counts(): number[] {
    const result: number[] = [];
    if (this.buckets.length === 0) {
      return result;
    }
    for (const part of this.buckets.split(',')) {
      const value = Number(part);
      result.push(Number.isFinite(value) && value > 0 ? value : 0);
    }
    return result;
  }

  private maxCount(): number {
    let max = 0;
    for (const count of this.counts()) {
      if (count > max) {
        max = count;
      }
    }
    return max;
  }

  private total(): number {
    let sum = 0;
    for (const count of this.counts()) {
      sum += count;
    }
    return sum;
  }

  private barHeight(count: number): number {
    const max = this.maxCount();
    if (max <= 0 || count <= 0) {
      return 4;
    }
    return Math.max(4, Math.round((count / max) * 120));
  }

  private openChart(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'WordsAbility',
      params: { memorize_route: CARD_LINK_CHART }
    });
  }

  build() {
    Column() {
      Row() {
        Text(this.tr('WORD PROGRESS', '单词进度'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_sub'))
        Blank()
        Text(this.tr(`${this.total()} words`, `${this.total()} 个词`))
          .fontSize(11)
          .fontColor($r('app.color.card_sub'))
      }
      .width('100%')

      if (this.libraryName.length > 0) {
        Text(this.libraryName)
          .fontSize(10)
          .fontColor($r('app.color.card_sub'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 2 })
      }

      if (this.counts().length > 0) {
        Row({ space: 3 }) {
          ForEach(this.counts(), (count: number, index: number) => {
            Column() {
              Row()
                .width('100%')
                .height(this.barHeight(count))
                .backgroundColor(index <= 1 ? $r('app.color.card_primary') : $r('app.color.card_primary_soft'))
                .borderRadius(2)
            }
            .layoutWeight(1)
            .height(120)
            .justifyContent(FlexAlign.End)
          }, (count: number, index: number) => `${index}`)
        }
        .width('100%')
        .height(120)
        .alignItems(VerticalAlign.Bottom)
        .margin({ top: 12 })

        Row() {
          Text(this.tr('Learning', '学习中'))
            .fontSize(10)
            .fontColor($r('app.color.card_sub'))
          Blank()
          Text(this.tr('Nearly done', '将毕业'))
            .fontSize(10)
            .fontColor($r('app.color.card_sub'))
          Blank()
          Text(this.tr('Graduated', '已毕业'))
            .fontSize(10)
            .fontColor($r('app.color.card_sub'))
        }
        .width('100%')
        .margin({ top: 4 })
      } else {
        Column({ space: 2 }) {
          Text(this.tr('Open to start', '打开开始'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.card_ink'))
          Text(this.tr('Word progress will show here.', '单词进度会显示在这里。'))
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      }

      Blank()

      Text(this.tr('View chart', '查看图表'))
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding({ top: 5, bottom: 5 })
        .fontColor($r('app.color.card_primary'))
        .backgroundColor($r('app.color.card_primary_soft'))
        .borderRadius(14)
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor($r('app.color.card_surface'))
    .borderRadius(16)
    .onClick(() => this.openChart())
  }
}
