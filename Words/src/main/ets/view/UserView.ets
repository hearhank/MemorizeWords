import { AppStore } from '../data/AppStore';
import { UserProfile, Library, recallSecondsOf } from '../model/Models';
import { Chip, Palette } from '../common/Ui';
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
  onOpenSettings: () => void = () => {};
  onChange: () => void = () => {};
  @State recallValue: number = 30;
  // 切换用户后强制重建本页内容（收藏夹、词库、设置值都依赖当前用户）
  @State userTick: number = 0;

  aboutToAppear(): void {
    this.recallValue = recallSecondsOf(this.user());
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
              Text(this.t('Reading speed and voice live in Settings › Display & voice.',
                '朗读速度与朗读声音在设置 › 显示与发音。'))
                .fontSize(11)
                .fontColor(Palette.primary)
                .layoutWeight(1)
              Text('›')
                .fontSize(16)
                .fontColor(Palette.primary)
            }
            .width('100%')
            .onClick(() => this.onOpenSettings())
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
