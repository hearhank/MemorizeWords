import { Palette } from '../common/Ui';

// 释义弹窗：把同一条词条的所有释义按列表逐条展示
@CustomDialog
export struct MeaningDialog {
  controller?: CustomDialogController;
  word: string = '';
  items: string[] = [];
  tr: (en: string, zh: string) => string = (en: string, zh: string) => zh;

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(this.word.length > 0 ? this.word : this.tr('Meanings', '释义'))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.tr('Close', '关闭'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.controller?.close())
      }
      .width('100%')

      List({ space: 8 }) {
        ForEach(this.items, (item: string, index: number) => {
          ListItem() {
            Row({ space: 10 }) {
              Text(`${index + 1}`)
                .fontSize(11)
                .fontColor(Palette.primary)
                .width(18)
                .textAlign(TextAlign.Center)
              Text(item)
                .fontSize(15)
                .fontColor(Palette.ink)
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 8, bottom: 8, left: 8, right: 8 })
            .backgroundColor(Palette.bg)
            .borderRadius(8)
            .alignItems(VerticalAlign.Top)
          }
        }, (item: string, index: number) => `${index}_${item}`)
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      .constraintSize({ maxHeight: 360 })
      .scrollBar(BarState.Auto)
    }
    .width('88%')
    .padding(18)
    .borderRadius(18)
    .backgroundColor(Palette.surface)
  }
}
