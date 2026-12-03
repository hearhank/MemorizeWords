import { IpaSegment, ipaSegments, phonemeTypeBgFor, phonemeTypeColorFor } from '../data/PhonemeData';
import { Palette } from '../common/Ui';

// 音标行：默认整段纯文本，点击后拆成独立音标块，点块进入音标信息卡；点空白处收回
@Component
export struct IpaLine {
  @Prop ipa: string = '';
  @Prop expanded: boolean = false;
  onToggle: (expanded: boolean) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};

  private segments(): IpaSegment[] {
    return ipaSegments(this.ipa);
  }

  private plainText(): string {
    let text = '';
    for (const segment of this.segments()) {
      text += segment.text;
    }
    return text;
  }

  // 固定高度 + 双向居中：不靠基线对齐，长短音标块才能齐平
  // 字号与高度向字母块（WordLine 展开态 34）对齐
  @Builder
  chip(text: string, symbol: string) {
    Column() {
      Text(text)
        .fontSize(34)
        .fontWeight(FontWeight.Medium)
        .fontColor(phonemeTypeColorFor(symbol))
        .textAlign(TextAlign.Center)
    }
    .height(48)
    .constraintSize({ minWidth: 48 })
    .padding({ left: 8, right: 8 })
    .margin({ left: 2, right: 2, top: 2, bottom: 2 })
    .borderRadius(12)
    .backgroundColor(phonemeTypeBgFor(symbol))
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.onOpenPhoneme(symbol))
  }

  // 重音符号、斜杠等非音标字符：同样固定高度，和音标块排在同一行
  @Builder
  mark(text: string) {
    Column() {
      Text(text)
        .fontSize(34)
        .fontColor(Palette.sub)
    }
    .height(48)
    .justifyContent(FlexAlign.Center)
    .margin({ left: 1, right: 1 })
  }

  build() {
    Column() {
      if (this.expanded) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
          ForEach(this.segments(), (segment: IpaSegment, index: number) => {
            if (segment.symbol.length > 0) {
              this.chip(segment.text, segment.symbol)
            } else {
              this.mark(segment.text)
            }
          }, (segment: IpaSegment, index: number) => `${index}_${segment.text}`)
        }
        .width('100%')
        .onClick(() => this.onToggle(false))
      } else {
        Text(this.plainText())
          .fontSize(20)
          .fontColor(Palette.sub)
          .textAlign(TextAlign.Center)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .onClick(() => this.onToggle(true))
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 28 })
  }
}
