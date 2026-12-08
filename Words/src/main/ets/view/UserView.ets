import { AppStore } from '../data/AppStore';
import { Library, MAX_TTS_RATE, MIN_TTS_RATE, UserProfile, DictEntry, recallSecondsOf, ttsPersonOf, ttsRateOf } from '../model/Models';
import { AudioFacade } from '../service/AudioFacade';
import { Chip, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

const RECALL_OPTIONS: number[] = [0, 10, 20, 30, 45, 60];
// 用户信息页只展示最近几条用户自己加的词条，没有就不显示整块列表
const RECENT_USER_WORDS: number = 5;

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
  // 词条规范在设置 › 数据与工具 › 词条规范里，这里只做跳转
  onOpenSpec: () => void = () => {};
  // 点击某个具体词条：跳到词条规范页并预填该词
  onOpenSpecWord: (word: string) => void = () => {};
  onChange: () => void = () => {};
  @State recallValue: number = 30;
  // 朗读：速度 + 音色（音色选择已移到设置 › 显示与发音）
  @State ttsRateValue: number = 1;
  @State ttsPersonValue: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 切换用户后强制重建本页内容（收藏夹、词库、设置值都依赖当前用户）
  @State userTick: number = 0;

  aboutToAppear(): void {
    this.recallValue = recallSecondsOf(this.user());
    this.syncVoiceValues();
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

  // 音标与发音固定美式；系统 TTS 也只有 en-US
  private ttsLanguage(): string {
    return 'en-US';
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

  // 学习池组成：新词 / 旧词 / 抽查词
  private poolNewCount(): number {
    const user = this.user();
    return user ? this.store.poolComposition(user.id).newWords : 0;
  }

  private poolOldCount(): number {
    const user = this.user();
    return user ? this.store.poolComposition(user.id).oldWords : 0;
  }

  private poolSpotCount(): number {
    const user = this.user();
    return user ? this.store.poolComposition(user.id).spotWords : 0;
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

  // 用户自己加的词条：非内置、也不是修改内置产生的副本
  // DictEntry 没有加入时间字段，按字母序稳序，列表里前 5 条
  private recentUserWords(): DictEntry[] {
    const custom = this.store.state.dictionary.filter((e: DictEntry) =>
      !e.builtin && (e.origin === undefined || e.origin.length === 0));
    custom.sort((a: DictEntry, b: DictEntry) => a.word.localeCompare(b.word));
    return custom.slice(0, RECENT_USER_WORDS);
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

          // 学习池构成：新词 / 旧词 / 抽查词
          Column({ space: 8 }) {
            Text(this.t('Today\'s pool', '学习池构成'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .width('100%')
            Row() {
              Column({ space: 4 }) {
                Text(`${this.poolNewCount()}`)
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                Text(this.t('New words', '新词'))
                  .fontSize(12)
                  .fontColor(Palette.sub)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
              Column({ space: 4 }) {
                Text(`${this.poolOldCount()}`)
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                Text(this.t('Old words', '旧词'))
                  .fontSize(12)
                  .fontColor(Palette.sub)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
              Column({ space: 4 }) {
                Text(`${this.poolSpotCount()}`)
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                Text(this.t('Spot checks', '抽查词'))
                  .fontSize(12)
                  .fontColor(Palette.sub)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
            }
            .width('100%')
            .padding({ top: 14, bottom: 14 })
            .backgroundColor(Palette.surface)
            .borderRadius(14)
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

            Row() {
              Text(this.t('Normalize entries', '词条规范'))
                .fontSize(15)
                .fontColor(Palette.ink)
              Blank()
              Text('›')
                .fontSize(18)
                .fontColor(Palette.sub)
                .padding({ left: 6 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .backgroundColor(Palette.surface)
            .borderRadius(14)
            .onClick(() => this.onOpenSpec())
          }
          .width('100%')

          // 用户自己加的词条：没有就不显示这一块
          if (this.recentUserWords().length > 0) {
            Column({ space: 8 }) {
              Text(this.t('Your recent words', '我最近添加的词条'))
                .fontSize(13)
                .fontColor(Palette.sub)
                .width('100%')
              ForEach(this.recentUserWords(), (entry: DictEntry) => {
                Row() {
                  Text(entry.word)
                    .fontSize(15)
                    .fontColor(Palette.ink)
                    .layoutWeight(1)
                  Text('›')
                    .fontSize(18)
                    .fontColor(Palette.sub)
                    .padding({ left: 6 })
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                .backgroundColor(Palette.surface)
                .borderRadius(12)
                .onClick(() => this.onOpenSpecWord(entry.word))
              }, (entry: DictEntry) => entry.word)
            }
            .width('100%')
          }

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
