import { Palette } from '../common/Ui';

// 毕业分圆环：分数达到「即将毕业」阈值后挂在学习卡 / 练习卡右上角，
// 中间数字就是离毕业还差多少。分数来自 graduationScoreOf（音标不毕业，不使用）。
@Preview
@Component
export struct ScoreRing {
  // 必须是 @Prop：普通字段只在首次构建取值，答完题加分后圆环不会更新
  @Prop score: number = 0;
  // 不能叫 size：会和 CustomComponent 内置的 .size() 属性冲突
  @Prop diameter: number = 28;

  private percent(): number {
    const value = Math.round(this.score);
    if (!(value > 0)) {
      return 0;
    }
    return value > 100 ? 100 : value;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Progress({ value: this.percent(), total: 100, type: ProgressType.Ring })
        .width(this.diameter)
        .height(this.diameter)
        .color(Palette.success)
        .backgroundColor(Palette.line)
        .style({ strokeWidth: 3 })
      // 只留数字：圆环本身已经说明是百分比
      Text(`${this.percent()}`)
        .fontSize(10)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.success)
    }
    .width(this.diameter)
    .height(this.diameter)
  }
}
