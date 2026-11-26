let todayWideCardStorage = new LocalStorage();

@Entry(todayWideCardStorage)
@Component
struct TodayWideCard {
  @LocalStorageProp('status') status: string = 'missing';
  @LocalStorageProp('userName') userName: string = '';
  @LocalStorageProp('due') due: number = 0;
  @LocalStorageProp('newCount') newCount: number = 0;
  @LocalStorageProp('rounds') rounds: number = 0;
  @LocalStorageProp('maxRounds') maxRounds: number = 0;
  @LocalStorageProp('progress') progress: number = 0;
  @LocalStorageProp('streak') streak: number = 0;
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

  @Builder
  actionButton() {
    Text(this.buttonText())
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .textAlign(TextAlign.Center)
      .padding({ left: 16, right: 16, top: 6, bottom: 6 })
      .fontColor(this.isReady() ? $r('app.color.card_on_primary') : $r('app.color.card_primary'))
      .backgroundColor(this.isReady() ? $r('app.color.card_primary') : $r('app.color.card_primary_soft'))
      .borderRadius(15)
  }

  build() {
    Column() {
      Row() {
        Text(this.tr('TODAY', '今日'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_sub'))
        Blank()
        Text(this.userName)
          .fontSize(11)
          .fontColor($r('app.color.card_sub'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 120 })
      }
      .width('100%')

      Blank()

      Row() {
        Column({ space: 6 }) {
          if (this.isReady()) {
            Row({ space: 16 }) {
              this.metric(this.due, this.tr('to learn', '待学'))
              this.metric(this.newCount, this.tr('new', '新词'))
            }
            .alignItems(VerticalAlign.Bottom)
          } else {
            Text(this.titleText())
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.card_ink'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.bodyText())
              .fontSize(11)
              .fontColor($r('app.color.card_sub'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Text(this.tr(`Round ${this.rounds} / ${this.maxRounds} · Streak ${this.streak}`,
            `第 ${this.rounds} / ${this.maxRounds} 轮 · 连续 ${this.streak} 天`))
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        this.actionButton()
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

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
      .margin({ top: 10 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor($r('app.color.card_surface'))
    .borderRadius(16)
    .onClick(() => this.openStudy())
  }
}
