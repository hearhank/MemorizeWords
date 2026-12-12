import { setPhonemeTheme } from '../data/PhonemeData';

import { AudioFacade } from '../service/AudioFacade';

// 全局静态配色：由 applyTheme() 原地改写，页面通过 Index 的 themeKey 重建读取新值。
// 约束：Dialog/Toast 由系统侧渲染，创建后不参与 themeKey 重建，切换主题时不会重新取色。
export class Palette {  static bg: string = '#F6F7FB';
  static surface: string = '#FFFFFF';
  static ink: string = '#17203A';
  static sub: string = '#6B7590';
  static primary: string = '#4F7CFF';
  static primarySoft: string = '#E8EEFF';
  static success: string = '#2FB380';
  static successSoft: string = '#E6F6EF';
  static danger: string = '#E5484D';
  static dangerSoft: string = '#FDECEC';
  static warning: string = '#C98A00';
  static warningSoft: string = '#FFF4D6';
  // 列表里的收藏星标：比 warning 更黄，避免和「出错次数」的橙色混为一谈
  static star: string = '#F5A623';
  static line: string = '#E6E9F2';
  static chipBg: string = '#EEF1F8';
  static chartTrack: string = '#DCE3F1';
  static chartBar: string = '#9DB8FF';
  // 首页进度分布：四档底槽（下标 0 = 0-25 档，所以色序与“进度大→小”相反）
  // 75-100 蓝 / 50-75 蓝紫 / 25-50 紫 / 0-25 紫红；进度填充统一用 spreadFill 绿。
  // 深浅色共用这一套，applyTheme 里不再重复赋值。
  static spreadTrack: string[] = ['#A21A7A', '#8A1A9A', '#6A2AC2', '#1A4AC2'];
  static spreadFill: string = '#00E676';
  // 录音播放按钮的描边：靗绿，与主色蓝、警告橙都能拉开距离
  static recording: string = '#00A870';
  // 播放按钮的口音配色：UK 金、US 橙
  static ukAccent: string = '#C9A227';
  static usAccent: string = '#F26B1D';
  static onPrimary: string = '#FFFFFF';
  static dark: boolean = false;
}

export function applyTheme(dark: boolean): void {
  Palette.dark = dark;
  setPhonemeTheme(dark);
  if (dark) {
    Palette.bg = '#0F1420';
    Palette.surface = '#1A2233';
    Palette.ink = '#F2F5FF';
    Palette.sub = '#9AA6BF';
    Palette.primary = '#6E93FF';
    Palette.primarySoft = '#233152';
    Palette.success = '#4CD4A0';
    Palette.successSoft = '#14352A';
    Palette.danger = '#FF6B6F';
    Palette.dangerSoft = '#3A1E22';
    Palette.warning = '#E5B45A';
    Palette.warningSoft = '#3A2F14';
    Palette.star = '#FFC24D';
    Palette.line = '#2A3446';
    Palette.chipBg = '#27324A';
    Palette.chartTrack = '#38455F';
    Palette.chartBar = '#5B7DD0';
    Palette.spreadFill = '#00E676';
    Palette.recording = '#2FD39A';
    Palette.onPrimary = '#0F1420';
  } else {
    Palette.bg = '#F6F7FB';
    Palette.surface = '#FFFFFF';
    Palette.ink = '#17203A';
    Palette.sub = '#6B7590';
    Palette.primary = '#4F7CFF';
    Palette.primarySoft = '#E8EEFF';
    Palette.success = '#2FB380';
    Palette.successSoft = '#E6F6EF';
    Palette.danger = '#E5484D';
    Palette.dangerSoft = '#FDECEC';
    Palette.warning = '#C98A00';
    Palette.warningSoft = '#FFF4D6';
    Palette.star = '#F5A623';
    Palette.line = '#E6E9F2';
    Palette.chipBg = '#EEF1F8';
    Palette.chartTrack = '#DCE3F1';
    Palette.chartBar = '#9DB8FF';
    Palette.spreadFill = '#00E676';
    Palette.recording = '#00A870';
    Palette.onPrimary = '#FFFFFF';
  }
}

@Component
export struct AppButton {
  // 必须是 @Prop：普通字段只在首次构建取值，父组件的 qAnswered 变化后「检查」不会变成「下一个」
  @Prop label: string = '';
  bg: string = Palette.primary;
  fg: string = Palette.onPrimary;
  @Prop isEnabled: boolean = true;
  buttonHeight: number = 48;
  // 可选固定宽度；未设置时占满父容器（与历史行为一致）
  buttonWidth: number = 0;
  onTap: () => void = () => {};

  build() {
    Button(this.label)
      .width(this.buttonWidth > 0 ? this.buttonWidth : '100%')
      .constraintSize({ minHeight: this.buttonHeight })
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
export struct SpeakerButton {
  @Prop canPlay: boolean = true;
  @Prop diameter: number = 46;
  // 音源：local / raw 都算「本地音频」（实线环），tts 为虚线环；空串表示不标注
  @Prop source: string = '';
  // 口音：uk 用金色环、us 用橙色环，空串表示不分口音
  @Prop accent: string = '';
  // 播放计数键（AudioFacade.playKeyWord / playKeyPhoneme）：用来判断这张卡播过没有
  @Prop playKey: string = '';
  // 播放计数变化后重绘：计数存在普通 Map 里，没有这个 rev 图标颜色不会跟手
  @StorageProp('audioPlayRev') playRev: number = 0;
  onTap: () => void = () => {};

  // 当前生效的音源：播过一次之后以实际用过的音源为准，没播过才用调用方给的预判值。
  // 预判只是「按清单推测」，而真正发声的是 playWord 当场选的那一支，两者不一致时
  // 必须以实际为准，否则环上的实线/虚线会和耳朵听到的对不上。
  private effectiveSource(): string {
    const actual = this.playKey.length > 0 ? AudioFacade.playedSourceOf(this.playKey) : '';
    return actual.length > 0 ? actual : this.source;
  }

  private playsAudio(): boolean {
    const source = this.effectiveSource();
    return source === 'local' || source === 'raw';
  }

  // 环与图标同色：金色 UK / 橙色 US；不分口音的按钮沿用主色
  private ringColor(): string {
    if (this.accent === 'uk') {
      return Palette.ukAccent;
    }
    return this.accent === 'us' ? Palette.usAccent : Palette.primary;
  }

  private playCount(): number {
    // playRev 只是让 @StorageProp 成为依赖项，计数本身在 AudioFacade 里
    return this.playRev >= 0 ? AudioFacade.playCountOf(this.playKey) : 0;
  }

  build() {
    // 口音只靠环的颜色区分（UK 金 / US 橙），按钮下方不再挂 UK/US 文字
    Row() {
      Image($r('app.media.ic_speaker'))
        .width(this.diameter * 0.48)
        .height(this.diameter * 0.48)
        .fillColor(this.playCount() > 0
          ? this.ringColor()
          : (this.canPlay ? Palette.primary : Palette.sub))
    }
    .width(this.diameter)
    .height(this.diameter)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.canPlay ? Palette.primarySoft : Palette.chipBg)
    .borderRadius(this.diameter / 2)
    .border({
      width: this.effectiveSource().length > 0 ? 2 : 0,
      color: this.ringColor(),
      style: this.playsAudio() ? BorderStyle.Solid : BorderStyle.Dashed
    })
    .opacity(this.canPlay ? 1 : 0.6)
    .onClick(() => {
      if (this.canPlay) {
        this.onTap();
      }
    })
  }
}

@Component
export struct PinButton {
  @Prop pinned: boolean = false;
  @Prop diameter: number = 46;
  onTap: () => void = () => {};

  build() {
    Row() {
      Image($r('app.media.ic_star'))
        .width(this.diameter * 0.48)
        .height(this.diameter * 0.48)
        .fillColor(this.pinned ? Palette.primary : Palette.sub)
    }
    .width(this.diameter)
    .height(this.diameter)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.pinned ? Palette.primarySoft : Palette.chipBg)
    .borderRadius(this.diameter / 2)
    .onClick(() => this.onTap())
  }
}

@Component
export struct Chip {
  @Prop label: string = '';
  // 副标题：音色 chip 用来放「需下载」或设备给的角色描述
  @Prop note: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column({ space: 1 }) {
      Text(this.label)
        .fontSize(14)
        .fontColor(this.active ? Palette.onPrimary : Palette.ink)
      if (this.note.length > 0) {
        Text(this.note)
          .fontSize(10)
          .fontColor(this.active ? Palette.onPrimary : Palette.sub)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 14, right: 14, top: 7, bottom: 7 })
    .backgroundColor(this.active ? Palette.primary : Palette.chipBg)
    .borderRadius(20)
    .onClick(() => this.onTap())
  }
}

@Component
export struct Tag {
  // 必须是 @Prop：卡片左右滑动时组件树被复用，普通字段会留在上一张卡的值
  @Prop label: string = '';
  @Prop bg: string = Palette.primarySoft;
  @Prop fg: string = Palette.primary;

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
