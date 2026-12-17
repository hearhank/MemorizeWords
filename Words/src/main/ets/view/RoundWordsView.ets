import { AppStore } from '../data/AppStore';
import { accentTagOf, ipaAccentOf, normWord } from '../model/Models';
import { findEntry } from '../logic/Scheduler';
import { CardWord, cardRoundWords } from '../logic/CardData';
import { EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 单词服务卡片点开后的本轮词表：与服务卡片轮播的是同一组单词
@Component
export struct RoundWordsView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  onBack: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  @State words: CardWord[] = [];

  aboutToAppear(): void {
    this.sync();
  }

  private onRevisionChanged(): void {
    this.sync();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  // 音标后补 UK / US 注脚：卡片快照里的 ipa 是构建时按设置口音取的
  private ipaText(item: CardWord): string {
    const entry = findEntry(this.store.state, normWord(item.w));
    if (entry === undefined) {
      return item.i;
    }
    const accent = ipaAccentOf(entry, this.store.settings().ipaAccent);
    return `${item.i} ${accentTagOf(accent)}`;
  }

  private sync(): void {
    const user = this.store.activeUser();
    this.words = user ? cardRoundWords(this.store.state, user.id) : [];
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Round words', '本轮单词'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text(`${this.words.length}`)
          .fontSize(13)
          .fontColor(Palette.sub)
          .width(40)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 12 }) {
          if (this.words.length === 0) {
            EmptyState({
              title: this.t('No words yet', '暂无单词'),
              body: this.t('Add words to your library to see them here.',
                '往词库添加单词后，这里会显示本轮要学的单词。')
            })
          } else {
            Text(this.t('These are the words on your widget, up to the per-round setting.',
              '这些就是服务卡片里轮播的单词，数量取“每轮学习单词个数”。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')

            ForEach(this.words, (item: CardWord) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(item.w)
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (item.i.length > 0) {
                    Text(this.ipaText(item))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(item.m)
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: '42%' })
              }
              .width('100%')
              .padding(12)
              .backgroundColor(Palette.surface)
              .borderRadius(12)
              .onClick(() => this.onOpenWord(item.w))
            }, (item: CardWord) => item.w)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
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
