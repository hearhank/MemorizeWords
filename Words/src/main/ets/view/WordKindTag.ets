import { Palette } from '../common/Ui';

// 学习/练习卡上的词类型小标签：新 / 复 / 抽 / 补（New / Review / Spot / Recheck）。
// kinds 取 studyWordKindsOf 的返回值；一般只有一个，抽查词当天练过不止一次时为「抽 + 复」两个。
@Preview
@Component
export struct WordKindTag {
  @Prop kinds: string[] = [];
  @Prop zh: boolean = false;

  private label(kind: string): string {
    switch (kind) {
      case 'new':
        return this.zh ? '新' : 'New';
      case 'review':
        return this.zh ? '复' : 'Rev';
      case 'spot':
        return this.zh ? '抽' : 'Spot';
      case 'recheck':
        return this.zh ? '补' : 'Re';
      default:
        return '';
    }
  }

  private fullLabel(kind: string): string {
    switch (kind) {
      case 'new':
        return this.zh ? '新词' : 'New word';
      case 'review':
        return this.zh ? '复习' : 'Review';
      case 'spot':
        return this.zh ? '抽查' : 'Spot check';
      case 'recheck':
        return this.zh ? '补考' : 'Recheck';
      default:
        return '';
    }
  }

  private color(kind: string): string {
    switch (kind) {
      case 'new':
        return Palette.success;
      case 'review':
        return Palette.primary;
      case 'spot':
        return Palette.warning;
      case 'recheck':
        return Palette.danger;
      default:
        return Palette.sub;
    }
  }

  private bg(kind: string): string {
    switch (kind) {
      case 'new':
        return Palette.successSoft;
      case 'review':
        return Palette.primarySoft;
      case 'spot':
        return Palette.warningSoft;
      case 'recheck':
        return Palette.dangerSoft;
      default:
        return Palette.chipBg;
    }
  }

  @Builder
  chip(kind: string) {
    Text(this.label(kind))
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.color(kind))
      .backgroundColor(this.bg(kind))
      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      .borderRadius(6)
      .accessibilityText(this.fullLabel(kind))
  }

  build() {
    Row({ space: 4 }) {
      ForEach(this.kinds, (kind: string) => {
        this.chip(kind)
      }, (kind: string) => kind)
    }
  }
}
