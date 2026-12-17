import { Palette } from '../common/Ui';
import { PRIVACY_UPDATED, PRIVACY_VERSION } from '../logic/PrivacyPolicy';
import { PrivacyPolicyContent } from './PrivacyPolicyContent';

// 设置里进入的隐私政策全文页
@Component
export struct PrivacyPolicyView {
  zh: boolean = true;
  onBack: () => void = () => {};

  private t(en: string, text: string): string {
    return this.zh ? text : en;
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Privacy policy', '隐私政策'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('')
          .width(40)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Text(`v${PRIVACY_VERSION} · ${this.t('Updated', '更新日期')} ${PRIVACY_UPDATED}`)
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 8 })

      Scroll() {
        Column() {
          PrivacyPolicyContent()
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
