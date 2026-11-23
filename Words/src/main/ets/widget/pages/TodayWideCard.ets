let todayWideCardStorage = new LocalStorage();

@Entry(todayWideCardStorage)
@Component
struct TodayWideCard {
  @LocalStorageProp('status') status: string = 'missing';
  @LocalStorageProp('childName') childName: string = '';
  @LocalStorageProp('due') due: number = 0;
  @LocalStorageProp('newCount') newCount: number = 0;
  @LocalStorageProp('rounds') rounds: number = 0;
  @LocalStorageProp('maxRounds') maxRounds: number = 0;
  @LocalStorageProp('progress') progress: number = 0;
  @LocalStorageProp('streak') streak: number = 0;

  private isReady(): boolean {
    return this.status === 'ready';
  }

  private titleText(): string {
    if (this.status === 'done') {
      return 'All done today';
    }
    if (this.status === 'empty') {
      return 'Add a library';
    }
    if (this.status === 'ready') {
      return '';
    }
    return 'Open to start';
  }

  private bodyText(): string {
    if (this.status === 'done') {
      return 'Come back tomorrow.';
    }
    if (this.status === 'empty') {
      return 'Create or import words to begin.';
    }
    return 'Your progress will show here.';
  }

  private buttonText(): string {
    if (this.status === 'done') {
      return 'Review';
    }
    if (this.status === 'ready') {
      return 'Start';
    }
    return 'Open';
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
        Text('TODAY')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_sub'))
        Blank()
        Text(this.childName)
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
              this.metric(this.due, 'due')
              this.metric(this.newCount, 'new')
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
          Text(`Round ${this.rounds} / ${this.maxRounds} · Streak ${this.streak}`)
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
