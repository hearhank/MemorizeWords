import { AppStore } from '../data/AppStore';
import { CardTarget, ItemKind, SessionCard, UserProfile, accentTagOf, ipaAccentOf, ipaFor, normWord } from '../model/Models';
import { PHONEMES, PhonemeInfo, displayIpaByAccent, displayPhoneme } from '../data/PhonemeData';
import { findEntry } from '../logic/Scheduler';
import { EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 收藏夹：展示用户收藏的单词与音标，点任意项从它开始学习单词
@Component
export struct FavoritesView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  onBack: () => void = () => {};
  onStartPinnedStudy: (keys: string[]) => void = () => {};
  onChange: () => void = () => {};
  // 与记录页的收藏 tab 同源：都用 pinnedItems（含音标），不再只读 pinnedWords
  @State pins: CardTarget[] = [];

  aboutToAppear(): void {
    this.pins = this.snapshot();
  }

  private onRevisionChanged(): void {
    this.pins = this.snapshot();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private snapshot(): CardTarget[] {
    const user = this.store.activeUser();
    return user ? this.store.pinnedItems(user.id) : [];
  }

  private card(key: string): SessionCard | undefined {
    return this.store.cardFor(ItemKind.WORD, key);
  }

  private wordText(key: string): string {
    const card = this.card(key);
    return card ? card.word : key;
  }

  // 音标跟当前口音走：卡片自带的 ipa 是构建时的快照；带 UK / US 注脚
  private ipaText(key: string): string {
    const entry = findEntry(this.store.state, normWord(key));
    if (entry !== undefined) {
      const accent = this.store.settings().ipaAccent;
      const shown = ipaAccentOf(entry, accent);
      const ipa = displayIpaByAccent(ipaFor(entry, accent), shown);
      if (ipa.length === 0) {
        return '';
      }
      return `${ipa} ${accentTagOf(shown)}`;
    }
    const card = this.card(key);
    return card ? card.ipa : '';
  }

  private meaningText(key: string): string {
    const card = this.card(key);
    return card ? card.meaning : '';
  }

  private togglePin(item: CardTarget): void {
    const user: UserProfile | undefined = this.store.activeUser();
    if (!user) {
      return;
    }
    this.store.togglePinnedItem(user.id, item.kind, item.key);
    this.pins = this.snapshot();
    this.onChange();
  }

  // 音标行没有释义，第二行给两个例词
  private itemTitle(item: CardTarget): string {
    return item.kind === ItemKind.PHONEME ? displayPhoneme(item.key) : this.wordText(item.key);
  }

  private itemNote(item: CardTarget): string {
    if (item.kind === ItemKind.PHONEME) {
      const info: PhonemeInfo | undefined = PHONEMES.find((p: PhonemeInfo) => p.symbol === item.key);
      return info ? info.fallback.slice(0, 2).join(' \u00b7 ') : '';
    }
    return this.ipaText(item.key);
  }

  // 从第 index 项往后取“每轮学习个数”个单词；音标项跳过（学习会话只吃单词）
  private startFrom(index: number): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    const perRound = this.store.settingsFor(user.id).wordsPerSession;
    const limit = perRound > 0 ? perRound : this.pins.length;
    const keys: string[] = [];
    for (let i = index; i < this.pins.length && keys.length < limit; i++) {
      if (this.pins[i].kind === ItemKind.WORD) {
        keys.push(this.pins[i].key);
      }
    }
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
          if (this.pins.length === 0) {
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

            ForEach(this.pins, (item: CardTarget, index: number) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(this.itemTitle(item))
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(item.kind === ItemKind.PHONEME ? Palette.primary : Palette.ink)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (this.itemNote(item).length > 0) {
                    Text(this.itemNote(item))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .onClick(() => this.startFrom(index))
                if (item.kind === ItemKind.WORD) {
                  Text(this.meaningText(item.key))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: '40%' })
                    .onClick(() => this.startFrom(index))
                }
                Text('\u2605')
                  .fontSize(18)
                  .fontColor(Palette.star)
                  .padding({ left: 6, right: 6 })
                  .onClick(() => this.togglePin(item))
              }
              .width('100%')
              .padding(12)
              .backgroundColor(Palette.surface)
              .borderRadius(12)
            }, (item: CardTarget) => `${item.kind}|${item.key}`)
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
