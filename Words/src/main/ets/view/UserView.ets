import { AppStore } from '../data/AppStore';
import { MAX_TTS_RATE, MIN_TTS_RATE, UserProfile, Library, recallSecondsOf, ttsPersonOf, ttsRateOf } from '../model/Models';
import { TtsService, TtsVoice } from '../service/TtsService';
import { Chip, Palette, SpeakerButton } from '../common/Ui';
import { tr } from '../common/I18n';

const RECALL_OPTIONS: number[] = [0, 10, 20, 30, 45, 60];

@Component
export struct UserView {
  store: AppStore = AppStore.get();
  @Prop @Watch('onRevisionChanged') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onSwitch: (userId: string) => void = () => {};
  onOpenFavorites: () => void = () => {};
  onOpenLibraries: () => void = () => {};
  onChange: () => void = () => {};
  @State ttsVoices: TtsVoice[] = [];
  // 本地镜像，点击后立即刷新选中样式，不依赖重新进入页面
  @State recallValue: number = 30;
  @State ttsRateValue: number = 0.9;
  @State ttsPersonValue: number = 0;
  // 切换用户后强制重建本页内容（收藏夹、词库、设置值都依赖当前用户）
  @State userTick: number = 0;

  aboutToAppear(): void {
    this.recallValue = recallSecondsOf(this.user());
    this.ttsRateValue = ttsRateOf(this.user());
    this.ttsPersonValue = ttsPersonOf(this.user());
    TtsService.englishVoices().then((voices: TtsVoice[]) => {
      this.ttsVoices = voices;
    });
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
    this.ttsRateValue = ttsRateOf(this.user());
    this.ttsPersonValue = ttsPersonOf(this.user());
    this.userTick = this.userTick + 1;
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

  private ttsRate(): number {
    return this.ttsRateValue;
  }

  private ttsPerson(): number {
    return this.ttsPersonValue;
  }

  private setTtsRate(rate: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.ttsRateValue = rate;
    const person = this.ttsPersonValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  // 拖动时只更新本地显示，松手或点击轨道后再写入设置
  private onSpeedChange(value: number, mode: SliderChangeMode): void {
    const rate = Math.round(value * 10) / 10;
    if (rate !== this.ttsRateValue) {
      this.ttsRateValue = rate;
    }
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      this.setTtsRate(rate);
    }
  }

  private setTtsVoice(person: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.ttsPersonValue = person;
    const rate = this.ttsRateValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  private previewVoice(): void {
    TtsService.get().configure(this.ttsRate(), this.ttsPerson());
    TtsService.get().speak('Hello, this is your reading voice.');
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

          Column({ space: 10 }) {
            Row() {
              Text(this.t('Reading speed', '朗读速度'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(`${this.ttsRate().toFixed(1)}x`)
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Slider({
              value: this.ttsRate(),
              min: MIN_TTS_RATE,
              max: MAX_TTS_RATE,
              step: 0.1,
              style: SliderStyle.OutSet
            })
              .width('100%')
              .selectedColor(Palette.primary)
              .onChange((value: number, mode: SliderChangeMode) => {
                this.onSpeedChange(value, mode);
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
            Text(this.t('Reading voice', '朗读声音'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .width('100%')

            Text(this.t('Applies to word and example speech. Phoneme recordings keep their original speed.',
              '作用于单词和例句朗读，音标录音保持原始速度。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              Column() {
                Chip({
                  label: this.t('Auto', '自动'),
                  active: this.ttsPerson() === 0,
                  onTap: () => this.setTtsVoice(0)
                })
              }
              .margin({ right: 8, bottom: 6 })

              ForEach(this.ttsVoices, (voice: TtsVoice) => {
                Column() {
                  Chip({
                    label: voice.label,
                    active: this.ttsPerson() === voice.person,
                    onTap: () => this.setTtsVoice(voice.person)
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (voice: TtsVoice) => `tts_voice_${this.ttsPerson()}_${voice.person}`)
            }
            .width('100%')

            Row() {
              SpeakerButton({
                canPlay: !this.audioBusy,
                diameter: 38,
                onTap: () => this.previewVoice()
              })
            }
            .width('100%')
          }
          .width('100%')
        }
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
