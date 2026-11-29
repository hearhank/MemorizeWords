import { AppStore } from '../data/AppStore';
import { ItemKind, SessionCard, UserProfile } from '../model/Models';
import { EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 收藏夹：展示用户固定过的单词，点任意词从它开始学习
@Component
export struct FavoritesView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  onBack: () => void = () => {};
  onStartPinnedStudy: (keys: string[]) => void = () => {};
  onChange: () => void = () => {};
  @State pinnedKeys: string[] = [];

  aboutToAppear(): void {
    this.pinnedKeys = this.snapshot();
  }

  private onRevisionChanged(): void {
    this.pinnedKeys = this.snapshot();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private snapshot(): string[] {
    const user = this.store.activeUser();
    return user ? this.store.pinnedWords(user.id) : [];
  }

  private card(key: string): SessionCard | undefined {
    return this.store.cardFor(ItemKind.WORD, key);
  }

  private wordText(key: string): string {
    const card = this.card(key);
    return card ? card.word : key;
  }

  private ipaText(key: string): string {
    const card = this.card(key);
    return card ? card.ipa : '';
  }

  private meaningText(key: string): string {
    const card = this.card(key);
    return card ? card.meaning : '';
  }

  private togglePin(key: string): void {
    const user: UserProfile | undefined = this.store.activeUser();
    if (!user) {
      return;
    }
    this.store.togglePinnedItem(user.id, ItemKind.WORD, key);
    this.pinnedKeys = this.store.pinnedWords(user.id);
    this.onChange();
  }

  // 从第 index 个收藏词开始，取“每轮学习个数”那么多词进入学习
  private startFrom(index: number): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    const perRound = this.store.settingsFor(user.id).wordsPerSession;
    const limit = perRound > 0 ? perRound : this.pinnedKeys.length;
    const keys = this.pinnedKeys.slice(index, index + limit);
    if (keys.length > 0) {
      this.onStartPinnedStudy(keys);
    }
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Favorites', '收藏夹'))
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
        Column({ space: 12 }) {
          if (this.pinnedKeys.length === 0) {
            EmptyState({
              title: this.t('No favorites yet', '暂无收藏'),
              body: this.t('Tap the star beside a weak word to add it here.',
                '点弱项词旁的星标即可收藏到这里。')
            })
          } else {
            Text(this.t('Tap a word to study it and the next words, up to the per-round setting.',
              '点任意单词，从它开始学习后面的单词，最多到设置的每轮数量。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')

            ForEach(this.pinnedKeys, (key: string, index: number) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(this.wordText(key))
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (this.ipaText(key).length > 0) {
                    Text(this.ipaText(key))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .onClick(() => this.startFrom(index))
                Text(this.meaningText(key))
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: '40%' })
                  .onClick(() => this.startFrom(index))
                Text('★')
                  .fontSize(18)
                  .fontColor(Palette.primary)
                  .padding({ left: 6, right: 6 })
                  .onClick(() => this.togglePin(key))
              }
              .width('100%')
              .padding(12)
              .backgroundColor(Palette.surface)
              .borderRadius(12)
            }, (key: string) => key)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
