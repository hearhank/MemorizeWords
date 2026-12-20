import { Settings, copySettings } from '../model/Models';
import { AppStore } from '../data/AppStore';
import { Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 学习卡打开时的默认状态：释义、释义语言、音标打散、自动朗读。
// 从设置页搬到用户信息页；单独成分量与 ReminderCard 同理，避免用户页继续变长
@Component
export struct StudyDefaultsCard {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  onChange: () => void = () => {};
  @State meaningExpanded: boolean = false;
  @State meaningCn: boolean = false;
  @State ipaExpanded: boolean = false;
  @State autoSpeak: boolean = true;

  aboutToAppear(): void {
    this.sync();
  }

  private onRevisionChanged(): void {
    this.sync();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private sync(): void {
    const settings = this.store.settings();
    this.meaningExpanded = settings.studyMeaningExpanded === true;
    this.meaningCn = settings.showMeaningCn;
    this.ipaExpanded = settings.studyIpaExpanded === true;
    this.autoSpeak = settings.autoSpeakOnCard !== false;
  }

  private save(next: Settings): void {
    this.store.updateSettings(copySettings(next)).then(() => this.onChange());
  }

  build() {
    Column({ space: 8 }) {
      Text(this.t('Study card', '学习卡'))
        .fontSize(13)
        .fontColor(Palette.sub)
        .width('100%')

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(this.t('Show the meaning when a card opens', '学习卡打开时默认显示释义'))
            .fontSize(14)
            .fontColor(Palette.ink)
          Text(this.t('Off: the meaning area shows a hint until tapped.', '关闭时释义区只显示「点击显示释义」，点一下才展开。'))
            .fontSize(11)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.meaningExpanded })
          .onChange((isOn: boolean) => {
            this.meaningExpanded = isOn;
            const next: Settings = copySettings(this.store.settings());
            next.studyMeaningExpanded = isOn;
            this.save(next);
          })
      }
      .width('100%')
      .padding(14)
      .backgroundColor(Palette.surface)
      .borderRadius(14)

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(this.t('Show meanings in Chinese', '学习卡打开时释义显示中文'))
            .fontSize(14)
            .fontColor(Palette.ink)
          Text(this.t('Takes effect when the app language is Chinese; off keeps every meaning in English.',
            '仅在界面语言为中文时生效；关闭时释义全部显示英文。'))
            .fontSize(11)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.meaningCn })
          .onChange((isOn: boolean) => {
            this.meaningCn = isOn;
            const next: Settings = copySettings(this.store.settings());
            next.showMeaningCn = isOn;
            this.save(next);
          })
      }
      .width('100%')
      .padding(14)
      .backgroundColor(Palette.surface)
      .borderRadius(14)

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(this.t('Split IPA into blocks when a card opens', '学习卡打开时默认打散音标'))
            .fontSize(14)
            .fontColor(Palette.ink)
          Text(this.t('Off: the word and IPA stay whole until tapped.', '关闭时单词与音标保持整行，点击才打散。'))
            .fontSize(11)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.ipaExpanded })
          .onChange((isOn: boolean) => {
            this.ipaExpanded = isOn;
            const next: Settings = copySettings(this.store.settings());
            next.studyIpaExpanded = isOn;
            this.save(next);
          })
      }
      .width('100%')
      .padding(14)
      .backgroundColor(Palette.surface)
      .borderRadius(14)

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(this.t('Read the word aloud when a card opens', '学习卡打开时默认朗读'))
            .fontSize(14)
            .fontColor(Palette.ink)
          Text(this.t('Swiping to the next card reads it too.', '左右滑动到下一张也会朗读。'))
            .fontSize(11)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.autoSpeak })
          .onChange((isOn: boolean) => {
            this.autoSpeak = isOn;
            const next: Settings = copySettings(this.store.settings());
            next.autoSpeakOnCard = isOn;
            this.save(next);
          })
      }
      .width('100%')
      .padding(14)
      .backgroundColor(Palette.surface)
      .borderRadius(14)
    }
    .width('100%')
  }
}
