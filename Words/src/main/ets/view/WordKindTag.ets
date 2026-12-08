import { Palette } from '../common/Ui';

// 学习/练习卡上的词类型小标签：新 / 复 / 抽 / 补（New / Review / Spot / Recheck）。
// kind 取 studyWordKindOf 的返回值；空串或音标卡不显示。
@Component
export struct WordKindTag {
  @Prop kind: string = '';
  @Prop zh: boolean = false;

  private label(): string {
    switch (this.kind) {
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

  private fullLabel(): string {
    switch (this.kind) {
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

  private color(): string {
    switch (this.kind) {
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

  private bg(): string {
    switch (this.kind) {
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

  build() {
    if (this.kind.length > 0) {
      Text(this.label())
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.color())
        .backgroundColor(this.bg())
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .borderRadius(6)
        .accessibilityText(this.fullLabel())
    }
  }
}
