import { Palette } from '../common/Ui';

// 拼读分数条：中间为 0，向左红色表示负分、向右绿色表示正分，幅度按 ±100 归一
@Component
export struct PhonicsScoreBar {
  @Prop score: number = 0;

  build() {
    Row() {
      Stack({ alignContent: Alignment.End }) {
        Row()
          .width('100%')
          .height(6)
          .backgroundColor(Palette.line)
        if (this.score < 0) {
          Row()
            .width(`${Math.min(100, -this.score)}%`)
            .height(6)
            .backgroundColor(Palette.danger)
        }
      }
      .layoutWeight(1)
      .height(6)

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(6)
          .backgroundColor(Palette.line)
        if (this.score > 0) {
          Row()
            .width(`${Math.min(100, this.score)}%`)
            .height(6)
            .backgroundColor(Palette.success)
        }
      }
      .layoutWeight(1)
      .height(6)
    }
    .width('100%')
    .height(6)
    .borderRadius(3)
  }
}
