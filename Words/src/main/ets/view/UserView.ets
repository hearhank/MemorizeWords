import { AppStore } from '../data/AppStore';
import { Library, MAX_TTS_RATE, MIN_TTS_RATE, UserProfile, recallSecondsOf, ttsPersonOf, ttsRateOf } from '../model/Models';
import { TtsVoice, sortVoices } from '../logic/VoiceOrder';
import { AudioFacade } from '../service/AudioFacade';
import { Chip, Palette, SpeakerButton } from '../common/Ui';
import { tr } from '../common/I18n';

const RECALL_OPTIONS: number[] = [0, 10, 20, 30, 45, 60];

@Component
export struct UserView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  onBack: () => void = () => {};
  onSwitch: (userId: string) => void = () => {};
  onOpenFavorites: () => void = () => {};
  onOpenLibraries: () => void = () => {};
  // 备份在设置 › 数据与工具 里，这里只做跳转
  onOpenBackup: () => void = () => {};
  onChange: () => void = () => {};
  @State recallValue: number = 30;
  // 朗读：速度 + 音色（只在本机已装的音色里选，不提供安装/下载）
  @State ttsRateValue: number = 1;
  @State ttsPersonValue: number = 0;
  @State ttsVoices: TtsVoice[] = [];
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 切换用户后强制重建本页内容（收藏夹、词库、设置值都依赖当前用户）
  @State userTick: number = 0;

  aboutToAppear(): void {
    this.recallValue = recallSecondsOf(this.user());
    this.syncVoiceValues();
    // listVoices 是 IPC，只在本页出现时拉一次
    AudioFacade.englishVoices().then((voices: TtsVoice[]) => {
      this.ttsVoices = sortVoices(voices);
    }).catch((): void => {});
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private users(): UserProfile[] {
    return this.store.state.users;
  }

  private user(): UserProfile | undefined {
    return this.store.activeUser();
  }

  private activeUserName(): string {
    const user = this.user();
    return user ? user.name : '';
  }

  private onRevisionChanged(): void {
    this.recallValue = recallSecondsOf(this.user());
    this.syncVoiceValues();
    this.userTick = this.userTick + 1;
  }

  private syncVoiceValues(): void {
    const user = this.user();
    this.ttsRateValue = ttsRateOf(user);
    this.ttsPersonValue = ttsPersonOf(user);
  }

  // 只列已安装的音色：本页不负责下载，列出没装的只会点出失败
  private installedVoices(): TtsVoice[] {
    return this.ttsVoices.filter((voice: TtsVoice) => voice.installed);
  }

  private voiceLabel(voice: TtsVoice): string {
    const n = `${voice.person}`;
    const gender = voice.gender.toLowerCase();
    if (gender === 'female') {
      return this.t(`Female · ${n}`, `女声 · ${n}`);
    }
    if (gender === 'male') {
      return this.t(`Male · ${n}`, `男声 · ${n}`);
    }
    return this.t(`Voice · ${n}`, `音色 · ${n}`);
  }

  private setTtsVoice(person: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.ttsPersonValue = person;
    const rate = this.ttsRateValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      AudioFacade.configure(rate, person, this.ttsLanguage());
      this.onChange();
    });
  }

  private setTtsRate(rate: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.ttsRateValue = rate;
    const person = this.ttsPersonValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      AudioFacade.configure(rate, person, this.ttsLanguage());
      this.onChange();
    });
  }

  // 口音决定 TTS 语言；音标体系是英式，默认也读英式
  private ttsLanguage(): string {
    const user = this.user();
    if (!user) {
      return 'en-GB';
    }
    return this.store.settingsFor(user.id).ipaAccent === 'us' ? 'en-US' : 'en-GB';
  }

  // 拖动只改本地显示，松手或点轨道后才写入
  private onSpeedChange(value: number, mode: SliderChangeMode): void {
    const rate = Math.round(value * 10) / 10;
    if (rate !== this.ttsRateValue) {
      this.ttsRateValue = rate;
    }
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      this.setTtsRate(rate);
    }
  }

  private previewVoice(): void {
    AudioFacade.configure(this.ttsRateValue, this.ttsPersonValue, this.ttsLanguage());
    AudioFacade.speak('Hello, this is your reading voice.');
  }

  private userOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    for (const user of this.users()) {
      const option: SelectOption = { value: user.name };
      options.push(option);
    }
    return options;
  }

  private currentUserIndex(): number {
    const active = this.user();
    if (active === undefined) {
      return 0;
    }
    const users = this.users();
    for (let i = 0; i < users.length; i++) {
      if (users[i].id === active.id) {
        return i;
      }
    }
    return 0;
  }

  private libraries(): Library[] {
    const user = this.user();
    if (!user) {
      return [];
    }
    return this.store.state.libraries.filter((l: Library) => l.userId === user.id);
  }

  private pinCount(): number {
    const user = this.user();
    return user ? this.store.pinnedWords(user.id).length : 0;
  }

  private two(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  // 右侧提示用日期而不是「已备份/未备份」：多久没备份才是真正要看的信息
  private backupHint(): string {
    const at = this.store.state.lastBackupAt;
    if (at <= 0) {
      return this.t('Never backed up', '未备份');
    }
    const date = new Date(at);
    return `${date.getFullYear()}-${this.two(date.getMonth() + 1)}-${this.two(date.getDate())}`;
  }

  private recallSeconds(): number {
    return this.recallValue;
  }

  private setRecall(seconds: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.recallValue = seconds;
    this.store.updateRecallSeconds(user.id, seconds).then(() => this.onChange());
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Users', '用户'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('')
          .width(40)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 8 }) {
            Text(this.t('Switch user', '切换用户'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .width('100%')
            Select(this.userOptions())
              .selected(this.currentUserIndex())
              .value(this.activeUserName())
              .font({ size: 15, weight: FontWeight.Medium })
              .fontColor(Palette.ink)
              .optionFont({ size: 15 })
              .selectedOptionFont({ size: 15 })
              .backgroundColor(Palette.surface)
              .borderRadius(12)
              .width('100%')
              .height(40)
              .onSelect((index: number) => {
                const users = this.users();
                if (index >= 0 && index < users.length) {
                  this.onSwitch(users[index].id);
                }
              })
          }
          .width('100%')

          Column({ space: 8 }) {
            Row() {
              Text(this.t('Favorites', '收藏夹'))
                .fontSize(15)
                .fontColor(Palette.ink)
              Blank()
              Text(`${this.pinCount()}`)
                .fontSize(12)
                .fontColor(Palette.sub)
              Text('›')
                .fontSize(18)
                .fontColor(Palette.sub)
                .padding({ left: 6 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .backgroundColor(Palette.surface)
            .borderRadius(14)
            .onClick(() => this.onOpenFavorites())

            Row() {
              Text(this.t('Word libraries', '词库'))
                .fontSize(15)
                .fontColor(Palette.ink)
              Blank()
              Text(`${this.libraries().length}`)
                .fontSize(12)
                .fontColor(Palette.sub)
              Text('›')
                .fontSize(18)
                .fontColor(Palette.sub)
                .padding({ left: 6 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .backgroundColor(Palette.surface)
            .borderRadius(14)
            .onClick(() => this.onOpenLibraries())

            Row() {
              Text(this.t('Data & backup', '数据与备份'))
                .fontSize(15)
                .fontColor(Palette.ink)
              Blank()
              Text(this.backupHint())
                .fontSize(12)
                .fontColor(Palette.sub)
              Text('›')
                .fontSize(18)
                .fontColor(Palette.sub)
                .padding({ left: 6 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .backgroundColor(Palette.surface)
            .borderRadius(14)
            .onClick(() => this.onOpenBackup())
          }
          .width('100%')

          Column({ space: 10 }) {
            Row() {
              Text(this.t('Recall break', '闭眼回想'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(`${this.recallSeconds()}s`)
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Text(this.t('After learning, a countdown asks the user to close eyes and recall before practice. Set 0s to skip the countdown.',
              '学完后倒计时提示闭眼回想，结束后再进入练习。设为 0s 时无倒计时，直接进入练习。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(RECALL_OPTIONS, (seconds: number) => {
                Column() {
                  Chip({
                    label: `${seconds}s`,
                    active: this.recallSeconds() === seconds,
                    onTap: () => this.setRecall(seconds)
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (seconds: number) => `recall_${this.recallSeconds()}_${seconds}`)
            }
            .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            Row() {
              Text(this.t('Reading speed', '朗读速度'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(`${this.ttsRateValue.toFixed(1)}×`)
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Slider({
              value: this.ttsRateValue,
              min: MIN_TTS_RATE,
              max: MAX_TTS_RATE,
              step: 0.1,
              style: SliderStyle.OutSet
            })
              .width('100%')
              .onChange((value: number, mode: SliderChangeMode) => {
                this.onSpeedChange(value, mode);
              })

            Text(this.t('Applies to word and example speech. Phoneme recordings keep their original speed.',
              '作用于单词和例句朗读，音标录音保持原始速度。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            Row() {
              Text(this.t('Reading voice', '朗读声音'))
                .fontSize(13)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              Column() {
                Chip({
                  label: this.t('Auto', '自动'),
                  active: this.ttsPersonValue === 0,
                  onTap: () => this.setTtsVoice(0)
                })
              }
              .margin({ right: 8, bottom: 6 })

              ForEach(this.installedVoices(), (voice: TtsVoice) => {
                Column() {
                  Chip({
                    label: this.voiceLabel(voice),
                    note: voice.description.length > 0 ? voice.description : this.t('Installed', '已安装'),
                    active: this.ttsPersonValue === voice.person,
                    onTap: () => this.setTtsVoice(voice.person)
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (voice: TtsVoice) => `uvoice_${this.ttsPersonValue}_${voice.person}`)
            }
            .width('100%')

            Text(this.t('Only voices already installed in the system are listed. To add more English voices, open system Settings › Accessibility › Text to speech.',
              '这里只列出系统已安装的音色。如需更多英文音色，请在系统设置 › 无障碍 › 文字转语音中添加。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')

            Row({ space: 12 }) {
              SpeakerButton({
                canPlay: !this.audioBusy,
                diameter: 38,
                onTap: () => this.previewVoice()
              })
              Text(this.t('Preview', '试听'))
                .fontSize(12)
                .fontColor(Palette.sub)
            }
            .width('100%')
          }
          .width('100%')
        }
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
      }
      .layoutWeight(1)
      // Scroll 的内容对齐默认是居中：内容不足一屏时会被推成垂直居中，这里强制顶端对齐
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
