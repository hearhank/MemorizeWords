export class Palette {
  static readonly bg: string = '#F6F7FB';
  static readonly surface: string = '#FFFFFF';
  static readonly ink: string = '#17203A';
  static readonly sub: string = '#6B7590';
  static readonly primary: string = '#4F7CFF';
  static readonly primarySoft: string = '#E8EEFF';
  static readonly success: string = '#2FB380';
  static readonly successSoft: string = '#E6F6EF';
  static readonly danger: string = '#E5484D';
  static readonly dangerSoft: string = '#FDECEC';
  static readonly warning: string = '#C98A00';
  static readonly warningSoft: string = '#FFF4D6';
  static readonly line: string = '#E6E9F2';
}

@Component
export struct AppButton {
  label: string = '';
  bg: string = Palette.primary;
  fg: string = '#FFFFFF';
  isEnabled: boolean = true;
  buttonHeight: number = 48;
  onTap: () => void = () => {};

  build() {
    Button(this.label)
      .width('100%')
      .height(this.buttonHeight)
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.fg)
      .backgroundColor(this.bg)
      .borderRadius(14)
      .enabled(this.isEnabled)
      .opacity(this.isEnabled ? 1 : 0.45)
      .onClick(() => this.onTap())
  }
}

@Component
export struct Chip {
  label: string = '';
  active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.label)
      .fontSize(14)
      .fontColor(this.active ? '#FFFFFF' : Palette.ink)
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .backgroundColor(this.active ? Palette.primary : '#EEF1F8')
      .borderRadius(20)
      .onClick(() => this.onTap())
  }
}

@Component
export struct Tag {
  label: string = '';
  bg: string = Palette.primarySoft;
  fg: string = Palette.primary;

  build() {
    Text(this.label)
      .fontSize(11)
      .fontColor(this.fg)
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .backgroundColor(this.bg)
      .borderRadius(8)
  }
}

@Component
export struct EmptyState {
  title: string = '';
  body: string = '';

  build() {
    Column({ space: 8 }) {
      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
        .textAlign(TextAlign.Center)
      Text(this.body)
        .fontSize(13)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
        .lineHeight(20)
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 36, bottom: 36 })
    .backgroundColor(Palette.surface)
    .borderRadius(18)
  }
}

@Component
export struct SectionTitle {
  title: string = '';
  action: string = '';
  onAction: () => void = () => {};

  build() {
    Row() {
      Text(this.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
      Blank()
      if (this.action.length > 0) {
        Text(this.action)
          .fontSize(13)
          .fontColor(Palette.primary)
          .onClick(() => this.onAction())
      }
    }
    .width('100%')
  }
}
