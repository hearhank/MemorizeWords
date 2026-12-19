import { IpaSegment, ipaSegments, phonemeTypeBgFor, phonemeTypeColorFor } from '../data/PhonemeData';
import { Palette } from '../common/Ui';

// 一个音标段：slot 是它在音标行里的下标，重音与斜杠这类记号是 -1
interface SlotSegment {
  text: string;
  symbol: string;
  slot: number;
}

// 音标行：默认整行按音标着色，点击后拆成独立音标块，点块进入音标信息卡；点空白处收回
@Preview
@Component
export struct IpaLine {
  @Prop ipa: string = '';
  // 已按词素边界分好的音素（phonemesForWord）。非空时按它切块，
  // 避免 footstep 的 t|s 被最长匹配合并成破擦音 /ts/
  @Prop symbols: string[] = [];
  // 「英 / 美」注脚：空串不显示。口径由调用方用 ipaAccentOf 算好再传
  @Prop accentLabel: string = '';
  // 字形体系：true 套 KK 美式写法，false 保留英式符号。必须与 accentLabel 同源
  @Prop usStyle: boolean = true;
  // 同一口音下有多个读音时显示「1/2」，点注脚切换
  @Prop readingIndex: number = 0;
  @Prop readingTotal: number = 1;
  @Prop expanded: boolean = false;
  // 由前一个字母块顺带覆盖的音标，形如 "j|6"（左：承担它的音标，右：该音标在音标行里的下标）。
  // 这些格子用虚线描出来，并染成承担者同色，提示「不是漏了对应字母」。
  // 必须按下标定位：同一个音标在词里出现多次时，只有一个真的没有字母
  @Prop covered: string[] = [];
  onToggle: (expanded: boolean) => void = () => {};
  onOpenPhoneme: (symbol: string) => void = () => {};
  onCycleReading: () => void = () => {};

  // 注脚与读音序号放在一起，点击即切换下一个读音
  @Builder
  accentTag() {
    Row({ space: 2 }) {
      Text(this.accentLabel)
        .fontSize(10)
        .fontColor(Palette.sub)
      if (this.readingTotal > 1) {
        Text(`${this.readingIndex + 1}/${this.readingTotal}`)
          .fontSize(10)
          .fontColor(Palette.primary)
      }
    }
    .padding({ left: 4, right: 4 })
    .onClick(() => {
      if (this.readingTotal > 1) {
        this.onCycleReading();
      }
    })
  }

  private segments(): IpaSegment[] {
    return ipaSegments(this.ipa, this.usStyle, this.symbols);
  }

  // 音标段 + 它在音标行里的下标：重音、斜杠这些记号不占下标
  private slots(): SlotSegment[] {
    const out: SlotSegment[] = [];
    let slot: number = 0;
    for (const segment of this.segments()) {
      if (segment.symbol.length > 0) {
        out.push({ text: segment.text, symbol: segment.symbol, slot: slot });
        slot += 1;
      } else {
        out.push({ text: segment.text, symbol: '', slot: -1 });
      }
    }
    return out;
  }

  // 虚线音标归属的主音标（形如 "j|6" 取 "j"）；没有归属返回空串
  private ownerAt(slot: number): string {
    if (slot < 0) {
      return '';
    }
    const wanted: string = `${slot}`;
    for (const entry of this.covered) {
      const parts: string[] = entry.split('|');
      if (parts.length === 2 && parts[1] === wanted) {
        return parts[0];
      }
    }
    return '';
  }

  private isCoveredAt(slot: number): boolean {
    return this.ownerAt(slot).length > 0;
  }

  // 虚线格与承担它的字母块同色，看起来是同一个音被一个字母发出来
  private colorAt(slot: number, symbol: string): string {
    const owner: string = this.ownerAt(slot);
    return owner.length > 0 ? phonemeTypeColorFor(owner) : phonemeTypeColorFor(symbol);
  }

  private bgAt(slot: number, symbol: string): string {
    const owner: string = this.ownerAt(slot);
    return owner.length > 0 ? phonemeTypeBgFor(owner) : phonemeTypeBgFor(symbol);
  }

  // 固定高度 + 双向居中：不靠基线对齐，长短音标块才能齐平
  @Builder
  chip(text: string, symbol: string, slot: number) {
    Column() {
      Text(text)
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colorAt(slot, symbol))
        .textAlign(TextAlign.Center)
    }
    .height(40)
    .constraintSize({ minWidth: 40 })
    .padding({ left: 6, right: 6 })
    .margin({ left: 2, right: 2, top: 2, bottom: 2 })
    .borderRadius(10)
    .backgroundColor(this.bgAt(slot, symbol))
    .borderWidth(this.isCoveredAt(slot) ? 1 : 0)
    .borderStyle(BorderStyle.Dashed)
    .borderColor(this.colorAt(slot, symbol))
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.onOpenPhoneme(symbol))
  }

  // 重音符号、斜杠等非音标字符：同样固定高度，和音标块排在同一行
  @Builder
  mark(text: string) {
    Column() {
      Text(text)
        .fontSize(20)
        .fontColor(Palette.sub)
    }
    .height(40)
    .justifyContent(FlexAlign.Center)
    .margin({ left: 1, right: 1 })
  }

  build() {
    Column() {
      if (this.expanded) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
          ForEach(this.slots(), (segment: SlotSegment, index: number) => {
            if (segment.symbol.length > 0) {
              this.chip(segment.text, segment.symbol, segment.slot)
            } else {
              this.mark(segment.text)
            }
          }, (segment: SlotSegment, index: number) => `${index}_${segment.text}`)
          if (this.accentLabel.length > 0) {
            this.accentTag()
          }
        }
        .width('100%')
        .onClick(() => this.onToggle(false))
      } else {
        Row({ space: 4 }) {
          Text() {
            ForEach(this.slots(), (segment: SlotSegment, index: number) => {
              Span(segment.text)
                .fontColor(segment.symbol.length > 0
                  ? this.colorAt(segment.slot, segment.symbol)
                  : Palette.sub)
                // 被前一个字母顺带覆盖的音标：点线标一下，颜色跟随承担它的字母块
                .decoration(this.isCoveredAt(segment.slot)
                  ? {
                    type: TextDecorationType.Underline,
                    color: this.colorAt(segment.slot, segment.symbol),
                    style: TextDecorationStyle.DOTTED
                  }
                  : { type: TextDecorationType.None, color: Palette.sub, style: TextDecorationStyle.SOLID })
            }, (segment: SlotSegment, index: number) => `${index}_${segment.text}`)
          }
          .fontSize(20)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.accentLabel.length > 0) {
            this.accentTag()
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .onClick(() => this.onToggle(true))
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 28 })
  }
}
