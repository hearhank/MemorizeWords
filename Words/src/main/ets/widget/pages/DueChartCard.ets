let dueChartStorage = new LocalStorage();

@Entry(dueChartStorage)
@Component
struct DueChartCard {
  @LocalStorageProp('childName') childName: string = '';
  @LocalStorageProp('buckets') buckets: string = '';
  @LocalStorageProp('libraryName') libraryName: string = '';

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
      params: { memorize_route: 'chart' }
    });
  }

  build() {
    Column() {
      Row() {
        Text('DUE WORDS')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_sub'))
        Blank()
        Text(`${this.total()} due`)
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
          Text('Overdue')
            .fontSize(10)
            .fontColor($r('app.color.card_sub'))
          Blank()
          Text('Today')
            .fontSize(10)
            .fontColor($r('app.color.card_sub'))
          Blank()
          Text('+14')
            .fontSize(10)
            .fontColor($r('app.color.card_sub'))
        }
        .width('100%')
        .margin({ top: 4 })
      } else {
        Column({ space: 2 }) {
          Text('Open to start')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.card_ink'))
          Text('Due dates will show here.')
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      }

      Blank()

      Text('View chart')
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
