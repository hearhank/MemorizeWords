import { AppStore } from '../data/AppStore';
import { AppButton, Palette } from '../common/Ui';
import { KeyboardAvoidMode } from '@kit.ArkUI';
import { DEFAULT_PARENT_PIN } from '../model/Models';

@Component
export struct PinView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  onSuccess: () => void = () => {};
  onBack: () => void = () => {};
  @State pin: string = '';
  @State error: string = '';
  private previousAvoidMode: KeyboardAvoidMode = KeyboardAvoidMode.OFFSET;

  aboutToAppear(): void {
    const ui = this.getUIContext();
    this.previousAvoidMode = ui.getKeyboardAvoidMode();
    // 键盘弹出时缩放页面而不是整体上移，按钮不会被键盘遮挡
    ui.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
  }

  aboutToDisappear(): void {
    this.getUIContext().setKeyboardAvoidMode(this.previousAvoidMode);
  }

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
    Scroll() {
      Column({ space: 14 }) {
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
        if (this.store.state.parentPin === DEFAULT_PARENT_PIN) {
          Text(this.t(`First-time PIN: ${DEFAULT_PARENT_PIN}`, `首次使用默认密码：${DEFAULT_PARENT_PIN}`))
            .fontSize(11)
            .fontColor(Palette.sub)
        }
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(FlexAlign.Center)
      .padding({ left: 28, right: 28, top: 24, bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    // 内容不足一屏也要有回弹反馈：UX 检测要求滑到边界有动效
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .backgroundColor(Palette.bg)
  }
}
