import { AppStore } from '../data/AppStore';
import { UserProfile } from '../model/Models';
import { Palette } from '../common/Ui';
import { tr } from '../common/I18n';

@Component
export struct CardConfigView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  formId: string = '';
  @State bound: string = '';

  onBack: () => void = () => {};
  onChange: () => void = () => {};

  aboutToAppear(): void {
    this.bound = this.store.cardUserFor(this.formId);
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private users(): UserProfile[] {
    return this.store.state.users;
  }

  private choose(userId: string): void {
    this.store.bindCardUser(this.formId, userId).then(() => {
      this.bound = userId;
      this.onChange();
    });
  }

  // 选中态在 builder 内读组件状态：@Builder 的按值参数不更新，
  // 传 selected 进来会让「已选择」标签和描边永远停在首次构建时
  private optionSelected(userId: string): boolean {
    return userId.length === 0 ? this.bound.length === 0 : this.bound === userId;
  }

  @Builder
  option(userId: string, title: string, body: string) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Text(body)
          .fontSize(11)
          .fontColor(Palette.sub)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.optionSelected(userId)) {
        Text(this.t('Selected', '已选择'))
          .fontSize(11)
          .fontColor(Palette.primary)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(10)
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .border({
      width: this.optionSelected(userId) ? 2 : 1,
      color: this.optionSelected(userId) ? Palette.primary : Palette.line
    })
    .borderRadius(14)
  }

  build() {
    Column({ space: 16 }) {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Done', '完成'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
      }
      .width('100%')

      Column({ space: 4 }) {
        Text(this.t('Card settings', '卡片设置'))
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
        Text(this.t('Choose which user this card shows.', '选择这张卡片显示哪个用户的数据。'))
          .fontSize(13)
          .fontColor(Palette.sub)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      Column({ space: 10 }) {
        Column() {
          this.option('', this.t('Follow current user', '跟随当前用户'),
            this.t('Matches whoever is active in the app.', '与 App 内当前选中的用户一致。'))
        }
        .onClick(() => this.choose(''))
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      if (this.users().length > 0) {
        Column({ space: 10 }) {
          Text(this.t('Users', '用户'))
            .fontSize(12)
            .fontColor(Palette.sub)
          ForEach(this.users(), (user: UserProfile) => {
            Column() {
              this.option(user.id, user.name, this.t('Show this user on the card.', '卡片显示这个用户的数据。'))
            }
            .onClick(() => this.choose(user.id))
          }, (user: UserProfile) => user.id)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
      } else {
        Column({ space: 4 }) {
          Text(this.t('No user yet', '还没有用户'))
            .fontSize(15)
            .fontColor(Palette.ink)
          Text(this.t('Add a user first, then bind it to this card.', '请先添加用户，再把卡片绑定到这张卡。'))
            .fontSize(12)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(14)
        .backgroundColor(Palette.surface)
        .borderRadius(14)
      }

      Blank()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 24 })
  }
}
