import { Palette, AppButton } from '../common/Ui';
import { tr } from '../common/I18n';
import { AppStore } from '../data/AppStore';

// 校准页「保存并编辑」的弹窗：用户在双栏选择基础上手改字段，保存即走 persist + 下一条。
// 取消回到刚才的双栏界面（不改任何已选状态）。

@CustomDialog
export struct CalibrateEditDialog {
  controller?: CustomDialogController;
  word: string = '';
  // 进入时各字段的初始值：来自 CalibrateView 按用户选择合成的结果
  @Prop ipa: string;
  @Prop ipaUs: string;
  @Prop pos: string;
  @Prop meaning: string;
  @Prop meaningCn: string;
  @Prop example: string;
  onSave: (ipa: string, ipaUs: string, pos: string, meaning: string, meaningCn: string,
    example: string) => void = () => {};
  onCancel: () => void = () => {};

  store: AppStore = AppStore.get();
  @State formIpa: string = '';
  @State formIpaUs: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formMeaningCn: string = '';
  @State formExample: string = '';

  aboutToAppear(): void {
    this.formIpa = this.ipa;
    this.formIpaUs = this.ipaUs;
    this.formPos = this.pos;
    this.formMeaning = this.meaning;
    this.formMeaningCn = this.meaningCn;
    this.formExample = this.example;
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  build() {
    Column({ space: 12 }) {
      Text(this.word)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
        .width('100%')

      Scroll() {
        Column({ space: 10 }) {
          TextInput({ placeholder: this.t('IPA (UK)', '英式音标'), text: this.formIpa })
            .constraintSize({ minHeight: 40 })
            .borderRadius(10)
            .backgroundColor(Palette.bg)
            .padding({ left: 12, right: 12 })
            .onChange((v: string) => {
              this.formIpa = v;
            })
          TextInput({ placeholder: this.t('IPA (US)', '美式音标'), text: this.formIpaUs })
            .constraintSize({ minHeight: 40 })
            .borderRadius(10)
            .backgroundColor(Palette.bg)
            .padding({ left: 12, right: 12 })
            .onChange((v: string) => {
              this.formIpaUs = v;
            })
          TextInput({ placeholder: this.t('Part of speech', '词性'), text: this.formPos })
            .constraintSize({ minHeight: 40 })
            .borderRadius(10)
            .backgroundColor(Palette.bg)
            .padding({ left: 12, right: 12 })
            .onChange((v: string) => {
              this.formPos = v;
            })
          TextArea({ placeholder: this.t('Chinese meaning', '中文释义'), text: this.formMeaningCn })
            .constraintSize({ minHeight: 64 })
            .borderRadius(10)
            .backgroundColor(Palette.bg)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .onChange((v: string) => {
              this.formMeaningCn = v;
            })
          TextArea({ placeholder: this.t('English meaning', '英文释义'), text: this.formMeaning })
            .constraintSize({ minHeight: 64 })
            .borderRadius(10)
            .backgroundColor(Palette.bg)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .onChange((v: string) => {
              this.formMeaning = v;
            })
          TextArea({ placeholder: this.t('Example', '例句'), text: this.formExample })
            .constraintSize({ minHeight: 64 })
            .borderRadius(10)
            .backgroundColor(Palette.bg)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .onChange((v: string) => {
              this.formExample = v;
            })
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: 360 })
      .scrollBar(BarState.Off)

      Row({ space: 12 }) {
        Column() {
          AppButton({
            label: this.t('Cancel', '取消'),
            bg: Palette.chipBg,
            fg: Palette.ink,
            onTap: () => {
              this.onCancel();
              this.controller?.close();
            }
          })
        }
        .layoutWeight(1)
        Column() {
          AppButton({
            label: this.t('Save & next', '保存并下一条'),
            onTap: () => {
              this.onSave(this.formIpa.trim(), this.formIpaUs.trim(), this.formPos.trim(),
                this.formMeaning.trim(), this.formMeaningCn.trim(), this.formExample.trim());
              this.controller?.close();
            }
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
    }
    .padding(20)
    .width('88%')
    .borderRadius(24)
    .backgroundColor(Palette.surface)
  }
}
