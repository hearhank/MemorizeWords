import { Palette } from '../common/Ui';
import { PRIVACY_SECTIONS, PrivacySection } from '../logic/PrivacyPolicy';

// 隐私政策正文：启动门与「设置 → 隐私政策」页共用同一份渲染
@Preview
@Component
export struct PrivacyPolicyContent {
  build() {
    Column({ space: 16 }) {
      ForEach(PRIVACY_SECTIONS, (section: PrivacySection) => {
        Column({ space: 6 }) {
          Text(section.title)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
            .width('100%')
          Text(section.body)
            .fontSize(12)
            .fontColor(Palette.sub)
            .lineHeight(19)
            .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
      }, (section: PrivacySection) => section.title)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
