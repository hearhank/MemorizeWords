let todayCardStorage = new LocalStorage();

@Entry(todayCardStorage)
@Component
struct TodayCard {
  @LocalStorageProp('status') status: string = 'missing';
  @LocalStorageProp('due') due: number = 0;
  @LocalStorageProp('newCount') newCount: number = 0;
  @LocalStorageProp('rounds') rounds: number = 0;
  @LocalStorageProp('maxRounds') maxRounds: number = 0;
  @LocalStorageProp('progress') progress: number = 0;
  @LocalStorageProp('uiLanguage') uiLanguage: string = 'en';

  private tr(en: string, zh: string): string {
    return this.uiLanguage === 'zh' ? zh : en;
  }

  private isReady(): boolean {
    return this.status === 'ready';
  }

  private titleText(): string {
    if (this.status === 'done') {
      return this.tr('All done today', '今日已完成');
    }
    if (this.status === 'empty') {
      return this.tr('Add a library', '添加词库');
    }
    if (this.status === 'ready') {
      return '';
    }
    return this.tr('Open to start', '打开开始');
  }

  private bodyText(): string {
    if (this.status === 'done') {
      return this.tr('Come back tomorrow.', '明天再来。');
    }
    if (this.status === 'empty') {
      return this.tr('Create or import words to begin.', '创建或导入单词即可开始。');
    }
    return this.tr('Your progress will show here.', '学习进度会显示在这里。');
  }

  private buttonText(): string {
    if (this.status === 'done') {
      return this.tr('Review', '复习');
    }
    if (this.status === 'ready') {
      return this.tr('Start', '开始');
    }
    return this.tr('Open', '打开');
  }

  private openStudy(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'WordsAbility',
      params: { memorize_route: 'study' }
    });
  }

  @Builder
  metric(value: number, label: string) {
    Row({ space: 4 }) {
      Text(`${value}`)
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.card_ink'))
      Text(label)
        .fontSize(11)
        .fontColor($r('app.color.card_sub'))
    }
    .alignItems(VerticalAlign.Bottom)
  }

  build() {
    Column() {
      Row() {
        Text(this.tr('TODAY', '今日'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_sub'))
        Blank()
        if (this.maxRounds > 0) {
          Text(`${this.rounds} / ${this.maxRounds}`)
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
        }
      }
      .width('100%')

      if (this.isReady()) {
        Row({ space: 16 }) {
          this.metric(this.due, this.tr('to learn', '待学'))
          this.metric(this.newCount, this.tr('new', '新词'))
        }
        .width('100%')
        .margin({ top: 8 })
      } else {
        Column({ space: 2 }) {
          Text(this.titleText())
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.card_ink'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.bodyText())
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .margin({ top: 6 })
      }

      Column({ space: 8 }) {
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(4)
            .backgroundColor($r('app.color.card_chip'))
            .borderRadius(2)
          Row()
            .width(`${this.progress}%`)
            .height(4)
            .backgroundColor($r('app.color.card_primary'))
            .borderRadius(2)
        }
        .width('100%')
        .height(4)

        Text(this.buttonText())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 5, bottom: 5 })
          .fontColor(this.isReady() ? $r('app.color.card_on_primary') : $r('app.color.card_primary'))
          .backgroundColor(this.isReady() ? $r('app.color.card_primary') : $r('app.color.card_primary_soft'))
          .borderRadius(14)
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor($r('app.color.card_surface'))
    .borderRadius(16)
    .onClick(() => this.openStudy())
  }
}
