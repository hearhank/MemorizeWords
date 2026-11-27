import { AppButton, Palette } from '../common/Ui';

// 通用二次确认：标题 + 说明 + 取消/确认
@CustomDialog
export struct ConfirmDialog {
  controller?: CustomDialogController;
  title: string = '';
  body: string = '';
  confirmLabel: string = '';
  cancelLabel: string = '';
  onConfirm: () => void = () => {};
  onClosed: () => void = () => {};

  build() {
    Column({ space: 14 }) {
      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
        .width('100%')
      Text(this.body)
        .fontSize(13)
        .fontColor(Palette.sub)
        .lineHeight(21)
        .width('100%')
      Row({ space: 10 }) {
        Column() {
          AppButton({
            label: this.cancelLabel,
            bg: Palette.chipBg,
            fg: Palette.ink,
            buttonHeight: 44,
            onTap: () => this.onClosed()
          })
        }
        .layoutWeight(1)

        Column() {
          AppButton({
            label: this.confirmLabel,
            buttonHeight: 44,
            onTap: () => this.onConfirm()
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: 2 })
    }
    .width('86%')
    .padding(20)
    .backgroundColor(Palette.surface)
    .borderRadius(20)
  }
}
