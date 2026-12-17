import { Palette } from '../common/Ui';
import { PRIVACY_UPDATED, PRIVACY_VERSION } from '../logic/PrivacyPolicy';
import { PrivacyPolicyContent } from './PrivacyPolicyContent';

// 启动同意门：未选择前整屏覆盖。同意 → 完整功能；不同意 → 仅本地基本功能（关闭在线查词与在线发音）
@Component
export struct PrivacyGateView {
  zh: boolean = true;
  onAccept: () => void = () => {};
  onUseBasic: () => void = () => {};

  private t(en: string, text: string): string {
    return this.zh ? text : en;
  }

  build() {
    Column() {
      Column({ space: 6 }) {
        Text(this.t('About Memorize and privacy', '关于 Memorize 与隐私的声明'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
          .width('100%')
        Text(`v${PRIVACY_VERSION} · ${this.t('Updated', '更新日期')} ${PRIVACY_UPDATED}`)
          .fontSize(11)
          .fontColor(Palette.sub)
          .width('100%')
        Text(this.t('Please read the full statement below. Agree to use all features, or continue with local features only.',
          '请完整阅读以下声明。同意可使用完整功能；不同意则只保留本地基本功能。'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .lineHeight(17)
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 20, top: 18, bottom: 12 })

      Scroll() {
        Column() {
          PrivacyPolicyContent()
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .align(Alignment.TopStart)

      Column({ space: 10 }) {
        Button(this.t('Agree and continue', '同意并继续'))
          .width('100%')
          .height(46)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.onPrimary)
          .backgroundColor(Palette.primary)
          .borderRadius(12)
          .onClick(() => {
            this.onAccept();
          })
        Button(this.t('Disagree, local features only', '不同意，仅用本地功能'))
          .width('100%')
          .height(44)
          .fontSize(14)
          .fontColor(Palette.sub)
          .backgroundColor(Palette.chipBg)
          .borderRadius(12)
          .onClick(() => {
            this.onUseBasic();
          })
        Text(this.t('Local-only mode keeps learning and records on this device, and turns off online lookup and audio download. You can agree later in Settings → Privacy.',
          '仅本地模式：学习与记录仍保存在本机，在线查词与发音下载关闭。之后可在“设置 → 隐私设置”中重新同意。'))
          .fontSize(10)
          .fontColor(Palette.sub)
          .width('100%')
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 18 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
