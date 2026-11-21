import { AppStore } from '../data/AppStore';
import { AppButton, Palette } from '../common/Ui';

@Component
export struct PinView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onSuccess: () => void = () => {};
  onBack: () => void = () => {};
  @State pin: string = '';
  @State error: string = '';

  private zh(): boolean {
    return this.store.settings().uiLanguage === 'zh';
  }

  private t(en: string, zhText: string): string {
    return this.zh() ? zhText : en;
  }

  private unlock(): void {
    if (this.store.verifyPin(this.pin)) {
      this.pin = '';
      this.error = '';
      this.onSuccess();
    } else {
      this.error = this.t('Wrong PIN. Try again.', '密码错误，请重试。');
    }
  }

  build() {
    Column({ space: 14 }) {
      Blank()
      Text(this.t('Settings locked', '设置已锁定'))
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(this.t('Enter the parent PIN to change settings.', '请输入家长密码后再修改设置。'))
        .fontSize(13)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
      TextInput({ placeholder: this.t('4-digit PIN', '4 位数字密码'), text: this.pin })
        .type(InputType.NUMBER_PASSWORD)
        .maxLength(4)
        .constraintSize({ minHeight: 50 })
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .margin({ top: 4 })
        .onChange((value: string) => {
          this.pin = value;
          this.error = '';
        })
        .onSubmit(() => {
          this.unlock();
        })
      if (this.error.length > 0) {
        Text(this.error)
          .fontSize(12)
          .fontColor(Palette.danger)
      }
      AppButton({ label: this.t('Unlock', '解锁'), onTap: () => this.unlock() })
      AppButton({
        label: this.t('Cancel', '取消'),
        bg: Palette.primarySoft,
        fg: Palette.primary,
        onTap: () => this.onBack()
      })
      if (this.store.state.parentPin === '1234') {
        Text(this.t('First-time PIN: 1234', '首次使用默认密码：1234'))
          .fontSize(11)
          .fontColor(Palette.sub)
      }
      Blank()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 28, right: 28 })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Palette.bg)
  }
}
