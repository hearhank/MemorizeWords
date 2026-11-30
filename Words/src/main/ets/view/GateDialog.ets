import { AppStore } from '../data/AppStore';
import { AppButton, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 统一的密码门禁弹窗。needPin 为 false 时退化成「操作确认」，确认按钮语义一样，
// 只是不需要输入。
// 注意：`new CustomDialogController` 必须在组件方法里 new（拿得到 `this`，也就拿得到
// UI context）。包成模块级工厂函数会静默不弹窗——表现就是“点了没反应”。
@CustomDialog
export struct GateDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  title: string = '';
  message: string = '';
  needPin: boolean = false;
  // 只有确认（含密码正确）才会回调；取消不回调
  onDone: () => void = () => {};
  onClosed: () => void = () => {};
  @State pin: string = '';
  @State error: string = '';

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private confirm(): void {
    if (this.needPin && !this.store.verifyPin(this.pin)) {
      this.error = this.t('Wrong PIN. Try again.', '密码错误，请重试。');
      return;
    }
    // 先关窗再执行动作：动作可能重建整页或跳转，留着弹窗会卡在旧页面上
    this.onClosed();
    this.onDone();
  }

  build() {
    Column({ space: 12 }) {
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
        .width('100%')
      Text(this.message)
        .fontSize(12)
        .fontColor(Palette.sub)
        .lineHeight(17)
        .width('100%')
      if (this.needPin) {
        TextInput({ placeholder: this.t('4-digit PIN', '4 位数字密码'), text: this.pin })
          .type(InputType.NUMBER_PASSWORD)
          .maxLength(4)
          .constraintSize({ minHeight: 46 })
          .borderRadius(10)
          .backgroundColor(Palette.surface)
          .padding({ left: 12, right: 12 })
          .onChange((value: string) => {
            this.pin = value;
            this.error = '';
          })
          .onSubmit(() => this.confirm())
        if (this.error.length > 0) {
          Text(this.error)
            .fontSize(12)
            .fontColor(Palette.danger)
            .width('100%')
        }
      }
      AppButton({ label: this.t('Confirm', '确认'), onTap: () => this.confirm() })
      AppButton({
        label: this.t('Cancel', '取消'),
        bg: Palette.chipBg,
        fg: Palette.sub,
        onTap: () => this.onClosed()
      })
    }
    .width('92%')
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(16)
  }
}
