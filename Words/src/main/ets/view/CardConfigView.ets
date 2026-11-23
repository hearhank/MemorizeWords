import { AppStore } from '../data/AppStore';
import { ChildProfile } from '../model/Models';
import { Palette } from '../common/Ui';
import { tr } from '../common/I18n';

@Component
export struct CardConfigView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  formId: string = '';
  @State bound: string = '';

  onBack: () => void = () => {};
  onChange: () => void = () => {};

  aboutToAppear(): void {
    this.bound = this.store.cardChildFor(this.formId);
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private children(): ChildProfile[] {
    return this.store.state.children;
  }

  private choose(childId: string): void {
    this.store.bindCardChild(this.formId, childId).then(() => {
      this.bound = childId;
      this.onChange();
    });
  }

  @Builder
  option(title: string, body: string, selected: boolean) {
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

      if (selected) {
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
      width: selected ? 2 : 1,
      color: selected ? Palette.primary : Palette.line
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
        Text(this.t('Choose which child this card shows.', '选择这张卡片显示哪个孩子的数据。'))
          .fontSize(13)
          .fontColor(Palette.sub)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      Column({ space: 10 }) {
        Column() {
          this.option(this.t('Follow current child', '跟随当前孩子'),
            this.t('Matches whoever is active in the app.', '与 App 内当前选中的孩子一致。'), this.bound.length === 0)
        }
        .onClick(() => this.choose(''))
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      if (this.children().length > 0) {
        Column({ space: 10 }) {
          Text(this.t('Children', '孩子'))
            .fontSize(12)
            .fontColor(Palette.sub)
          ForEach(this.children(), (child: ChildProfile) => {
            Column() {
              this.option(child.name, this.t('Show this child on the card.', '卡片显示这个孩子的数据。'), this.bound === child.id)
            }
            .onClick(() => this.choose(child.id))
          }, (child: ChildProfile) => child.id)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
      } else {
        Column({ space: 4 }) {
          Text(this.t('No child yet', '还没有孩子档案'))
            .fontSize(15)
            .fontColor(Palette.ink)
          Text(this.t('Add a child first, then bind it to this card.', '请先添加孩子档案，再把卡片绑定到孩子。'))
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
