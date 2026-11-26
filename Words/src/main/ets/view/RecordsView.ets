import { common } from '@kit.AbilityKit';
import { AppStore } from '../data/AppStore';
import { CardTarget, DictEntry, ItemKind, RoundLog, ipaFor } from '../model/Models';
import { canPlayPhoneme, displayPhoneme, PHONEMES, PhonemeInfo } from '../data/PhonemeData';
import { findEntry } from '../logic/Scheduler';
import { favoriteItems, flattenRounds, orderRounds, RoundRecord, weakItems } from '../logic/Records';
import { canPin } from '../logic/Pins';
import { Palette, PinButton, SpeakerButton } from '../common/Ui';
import { tr } from '../common/I18n';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';

const TAB_HISTORY = 'history';
const TAB_WEAK = 'weak';
const TAB_FAVORITE = 'favorite';
// 学习记录一页的条目数；超出后分页
const PAGE_SIZE: number = 20;

@Component
export struct RecordsView {
  store: AppStore = AppStore.get();
  @Prop @Watch('onRevisionChanged') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onOpenCards: (items: CardTarget[], index: number) => void = () => {};
  onPracticeFrom: (items: CardTarget[], index: number) => void = () => {};

  @State tab: string = TAB_HISTORY;
  @State page: number = 0;
  // 收藏开关后的重绘计数器：拼进行 key，避免整页刷新把页码打回第一页
  @State pinTick: number = 0;

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  // 列表每次重绘从 store 现算，revision 只负责触发重绘
  private onRevisionChanged(): void {
    this.page = 0;
    if (this.userId().length === 0) {
      this.tab = TAB_HISTORY;
    }
  }

  private userId(): string {
    const user = this.store.activeUser();
    return user ? user.id : '';
  }

  private canPinItem(item: CardTarget): boolean {
    return canPin(item.kind);
  }

  private isPinned(item: CardTarget): boolean {
    const id = this.userId();
    return id.length > 0 && this.store.isPinnedItem(id, item.kind, item.key);
  }

  private togglePin(item: CardTarget): void {
    const id = this.userId();
    if (id.length === 0) {
      return;
    }
    this.store.togglePinnedItem(id, item.kind, item.key);
    this.pinTick += 1;
  }

  private accent(): string {
    const user = this.store.activeUser();
    return user ? this.store.settingsFor(user.id).ipaAccent : this.store.settings().ipaAccent;
  }

  private rounds(): RoundRecord[] {
    const id = this.userId();
    if (id.length === 0) {
      return [];
    }
    return orderRounds(this.store.state.roundLogs.filter((r: RoundLog) => r.userId === id));
  }

  private historyItems(): CardTarget[] {
    return flattenRounds(this.rounds());
  }

  private historyPages(): number {
    const total = this.historyItems().length;
    return total === 0 ? 1 : Math.ceil(total / PAGE_SIZE);
  }

  private historyPageItems(): CardTarget[] {
    const items = this.historyItems();
    const start = this.page * PAGE_SIZE;
    const page: CardTarget[] = [];
    for (let i = start; i < items.length && i < start + PAGE_SIZE; i++) {
      page.push(items[i]);
    }
    return page;
  }

  private weakList(): CardTarget[] {
    return weakItems(this.store.state.typeScores, this.userId());
  }

  private favoriteList(): CardTarget[] {
    return favoriteItems(this.store.pinnedItems(this.userId()));
  }

  private entryOf(key: string): DictEntry | undefined {
    return findEntry(this.store.state, key);
  }

  private itemTitle(item: CardTarget): string {
    return item.kind === ItemKind.PHONEME ? displayPhoneme(item.key) : item.key;
  }

  // 单词后面紧跟音标；音标卡没有音标字段
  private itemIpa(item: CardTarget): string {
    if (item.kind !== ItemKind.WORD) {
      return '';
    }
    const entry = this.entryOf(item.key);
    return entry ? ipaFor(entry, this.accent()) : '';
  }

  // 音标卡给两个例词，帮助区分相近音
  private phonemeExamples(key: string): string {
    const info: PhonemeInfo | undefined = PHONEMES.find((p: PhonemeInfo) => p.symbol === key);
    if (!info) {
      return '';
    }
    return info.fallback.slice(0, 2).join(' · ');
  }

  private canSpeak(item: CardTarget): boolean {
    if (this.audioBusy) {
      return false;
    }
    return item.kind !== ItemKind.PHONEME || canPlayPhoneme(item.key);
  }

  private speak(item: CardTarget): void {
    if (!this.canSpeak(item)) {
      return;
    }
    if (item.kind === ItemKind.PHONEME) {
      PhonemeAudio.get().play(this.getUIContext().getHostContext() as common.Context, item.key);
      return;
    }
    TtsService.get().speak(item.key);
  }

  private emptyText(): string {
    if (this.tab === TAB_WEAK) {
      return this.t('No weak items yet', '还没有弱项');
    }
    if (this.tab === TAB_FAVORITE) {
      return this.t('No favorites yet', '还没有收藏');
    }
    return this.t('No study records yet', '还没有学习记录');
  }

  build() {
    Column() {
      Column({ space: 6 }) {
        Text(this.t('Records', '记录'))
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
        Text(this.t('Tap an item to browse its cards and swipe left or right.',
          '点击任意条目进入学习卡，可左右滑动切换。'))
          .fontSize(13)
          .fontColor(Palette.sub)
          .lineHeight(19)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 8 })

      this.tabsRow()

      Scroll() {
        Column({ space: 10 }) {
          if (this.tab === TAB_HISTORY) {
            this.historyList()
          } else if (this.tab === TAB_WEAK) {
            this.weakOrFavoriteList(this.weakList(), true)
          } else {
            this.weakOrFavoriteList(this.favoriteList(), false)
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 28 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  tabsRow() {
    Row({ space: 8 }) {
      this.tabChip(TAB_HISTORY, this.t('Study records', '学习记录'))
      this.tabChip(TAB_WEAK, this.t('Weak', '弱项'))
      this.tabChip(TAB_FAVORITE, this.t('Favorites', '收藏'))
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 12 })
  }

  @Builder
  tabChip(key: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontColor(this.tab === key ? Palette.onPrimary : Palette.ink)
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .backgroundColor(this.tab === key ? Palette.primary : Palette.surface)
      .borderRadius(10)
      .onClick(() => {
        this.tab = key;
        this.page = 0;
      })
  }

  @Builder
  historyList() {
    if (this.historyItems().length === 0) {
      this.emptyState()
    } else {
      ForEach(this.historyPageItems(), (item: CardTarget, index: number) => {
        this.historyRow(item, this.page * PAGE_SIZE + index)
      }, (item: CardTarget) => `${this.pinTick}|${item.kind}|${item.key}`)
      this.pager()
    }
  }

  @Builder
  historyRow(item: CardTarget, index: number) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Text(this.itemTitle(item))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.itemIpa(item).length > 0) {
            Text(this.itemIpa(item))
              .fontSize(12)
              .fontColor(Palette.sub)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')

        if (item.kind === ItemKind.PHONEME && this.phonemeExamples(item.key).length > 0) {
          Text(this.phonemeExamples(item.key))
            .fontSize(12)
            .fontColor(Palette.sub)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        this.onOpenCards(this.historyItems(), index);
      })

      if (this.canPinItem(item)) {
        PinButton({
          pinned: this.isPinned(item),
          diameter: 30,
          onTap: () => this.togglePin(item)
        })
      }
      SpeakerButton({
        canPlay: this.canSpeak(item),
        diameter: 30,
        onTap: () => this.speak(item)
      })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
  }

  @Builder
  pager() {
    if (this.historyPages() > 1) {
      Row({ space: 12 }) {
        Text('‹')
          .fontSize(20)
          .fontColor(this.page > 0 ? Palette.primary : Palette.sub)
          .padding({ left: 12, right: 12, top: 4, bottom: 4 })
          .onClick(() => {
            if (this.page > 0) {
              this.page -= 1;
            }
          })
        Text(`${this.page + 1} / ${this.historyPages()}`)
          .fontSize(12)
          .fontColor(Palette.sub)
        Text('›')
          .fontSize(20)
          .fontColor(this.page < this.historyPages() - 1 ? Palette.primary : Palette.sub)
          .padding({ left: 12, right: 12, top: 4, bottom: 4 })
          .onClick(() => {
            if (this.page < this.historyPages() - 1) {
              this.page += 1;
            }
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 8, bottom: 8 })
    }
  }

  @Builder
  weakOrFavoriteList(items: CardTarget[], canPractice: boolean) {
    if (items.length === 0) {
      this.emptyState()
    } else {
      ForEach(items, (item: CardTarget, index: number) => {
        this.itemRow(items, item, index, canPractice)
      }, (item: CardTarget) => `${this.pinTick}|${item.kind}|${item.key}`)
    }
  }

  @Builder
  itemRow(items: CardTarget[], item: CardTarget, index: number, canPractice: boolean) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Text(this.itemTitle(item))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.itemIpa(item).length > 0) {
            Text(this.itemIpa(item))
              .fontSize(12)
              .fontColor(Palette.sub)
          }
        }
        Text(item.kind === ItemKind.PHONEME ? this.t('Sound card', '音标卡') : this.t('Word card', '单词卡'))
          .fontSize(11)
          .fontColor(Palette.sub)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        this.onOpenCards(items, index);
      })

      if (this.canPinItem(item)) {
        PinButton({
          pinned: this.isPinned(item),
          diameter: 30,
          onTap: () => this.togglePin(item)
        })
      }

      SpeakerButton({
        canPlay: this.canSpeak(item),
        diameter: 30,
        onTap: () => this.speak(item)
      })

      if (canPractice) {
        Text(this.t('Practice', '练习'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(9)
          .onClick(() => {
            this.onPracticeFrom(items, index);
          })
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.emptyText())
        .fontSize(13)
        .fontColor(Palette.sub)
    }
    .width('100%')
    .padding({ top: 24, bottom: 24 })
  }
}
