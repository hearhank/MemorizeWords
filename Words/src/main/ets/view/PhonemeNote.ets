import { phonemeUsOnly, phonemeUsText } from '../data/PhonemeData';
import { Palette } from '../common/Ui';

// 音标卡上的美式标注：美式写法用接近标题的字号，US 跟在小字位置，两者底部对齐。
// 只属于美式体系的音（ɚ）没有对立的国际写法，只出 US。
@Component
export struct PhonemeNote {
  symbol: string = '';
  ipaSize: number = 24;
  ipaColor: string = Palette.sub;
  label: string = 'US';

  build() {
    Row({ space: 6 }) {
      if (phonemeUsText(this.symbol).length > 0) {
        Text(phonemeUsText(this.symbol))
          .fontSize(this.ipaSize)
          .fontColor(this.ipaColor)
          .maxLines(1)
      }
      if (phonemeUsText(this.symbol).length > 0 || phonemeUsOnly(this.symbol)) {
        Text(this.label)
          .fontSize(10)
          .fontColor(Palette.sub)
      }
    }
    .alignItems(VerticalAlign.Bottom)
  }
}
