let wordCardStorage = new LocalStorage();

@Entry(wordCardStorage)
@Component
struct WordCard {
  @LocalStorageProp('wordKey') wordKey: string = '';
  @LocalStorageProp('word') word: string = '';
  @LocalStorageProp('ipa') ipa: string = '';
  @LocalStorageProp('pos') pos: string = '';
  @LocalStorageProp('meaning') meaning: string = '';
  @LocalStorageProp('uiLanguage') uiLanguage: string = 'en';

  private tr(en: string, zh: string): string {
    return this.uiLanguage === 'zh' ? zh : en;
  }

  private hasWord(): boolean {
    return this.word.length > 0;
  }

  private openWord(): void {
    if (this.hasWord()) {
      postCardAction(this, {
        action: 'router',
        abilityName: 'WordsAbility',
        params: { memorize_route: 'word', memorize_word: this.wordKey }
      });
      return;
    }
    postCardAction(this, {
      action: 'router',
      abilityName: 'WordsAbility',
      params: { memorize_route: 'study' }
    });
  }

  // 点击单词区域切换到本轮的下一个单词
  private nextWord(): void {
    postCardAction(this, {
      action: 'message',
      params: { event: 'next' }
    });
  }

  build() {
    Column() {
      Row() {
        Text(this.tr('WORD', '单词'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_sub'))
        Blank()
        if (this.pos.length > 0) {
          Text(this.pos)
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
        }
      }
      .width('100%')

      if (this.hasWord()) {
        Column() {
          Column({ space: 2 }) {
            Text(this.word)
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.card_ink'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.ipa.length > 0) {
              Text(this.ipa)
                .fontSize(12)
                .fontColor($r('app.color.card_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .margin({ top: 10 })

          Divider()
            .color($r('app.color.card_chip'))
            .margin({ top: 8, bottom: 8 })

          Text(this.meaning)
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .width('100%')
        .onClick(() => this.nextWord())
      } else {
        Column({ space: 2 }) {
          Text(this.tr('Open to start', '打开开始'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.card_ink'))
          Text(this.tr('Your daily word will show here.', '每日一词会显示在这里。'))
            .fontSize(11)
            .fontColor($r('app.color.card_sub'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .margin({ top: 10 })
      }

      Blank()

      Text(this.hasWord() ? this.tr('Open card', '打开卡片') : this.tr('Open', '打开'))
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding({ top: 5, bottom: 5 })
        .fontColor($r('app.color.card_primary'))
        .backgroundColor($r('app.color.card_primary_soft'))
        .borderRadius(14)
        .onClick(() => this.openWord())
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor($r('app.color.card_surface'))
    .borderRadius(16)
  }
}
