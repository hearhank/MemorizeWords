import { common } from '@kit.AbilityKit';
import { AppStore } from '../data/AppStore';
import { CardTarget, DayState, DictEntry, ItemKind, ipaFor, normWord, todayKey } from '../model/Models';
import { canPlayPhoneme, displayPhoneme, PHONEMES, PhonemeInfo } from '../data/PhonemeData';
import { dayEndOf, dayStartOf, findEntry } from '../logic/Scheduler';
import { favoriteItems } from '../logic/Records';
import { canPin } from '../logic/Pins';
import {
  POOL_ALL,
  POOL_ERROR,
  POOL_GRADUATED,
  POOL_OTHER,
  POOL_SOURCE_GRAD_TODAY,
  POOL_SOURCE_RECHECK,
  POOL_SOURCE_SPOT,
  PoolEntry,
  filterEntries,
  libraryOrderOf,
  poolEntries,
  sortEntries
} from '../logic/TodayPool';
import { Palette, PinButton, SpeakerButton } from '../common/Ui';
import { WordSearchDialog } from './WordSearchDialog';
import { WordLookupDialog } from './WordLookupDialog';
import { tr } from '../common/I18n';
import { TtsService } from '../service/TtsService';
import { PhonemeAudio } from '../service/PhonemeAudio';

const TAB_POOL = 'pool';
const TAB_FAVORITE = 'favorite';
const MODE_ALL = POOL_ALL;
const MODE_ERROR = POOL_ERROR;
const MODE_GRAD = POOL_GRADUATED;
const MODE_OTHER = POOL_OTHER;
// 两个 tab 共用一套分页
const PAGE_SIZE: number = 20;

@Component
export struct RecordsView {
  store: AppStore = AppStore.get();
  @Prop @Watch('onRevisionChanged') revision: number = 0;
  // 常驻 Tabs 下 revision 变化会在后台触发本组件；不可见时推迟到 active 变真再算
  @Prop @Watch('onActiveChanged') active: boolean = true;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onOpenCards: (items: CardTarget[], index: number) => void = () => {};
  onPracticeFrom: (items: CardTarget[], index: number) => void = () => {};
  onToast: (message: string) => void = () => {};

  @State tab: string = TAB_POOL;
  @State mode: string = MODE_ALL;
  @State page: number = 0;
  // 收藏开关后的重绘计数器：拼进行 key，避免整页刷新把页码打回第一页
  @State pinTick: number = 0;
  // 薄弱项 / 毕业两个过滤的总数，只在 refresh() 里算一次
  @State weakTotal: number = 0;
  @State gradTotal: number = 0;
  // 列表在 refresh() 里现算并缓存，避免渲染期反复扫词库
  @State poolCache: PoolEntry[] = [];
  @State favoriteCache: CardTarget[] = [];
  // 卡片组与练习各自的目标数组，refresh() 里一次算好；练习集不含当天毕业的词
  // 只在校点击回调里读，不进渲染路径，因此不用 @State（避免深观察整个数组）
  private poolTargetList: CardTarget[] = [];
  private practiceTargetList: CardTarget[] = [];
  private lastUserId: string = '';
  // 库内顺序缓存：万词库下 libraryOrderOf 是 O(词数)，只在词库版本或用户变化时重算
  private orderUserId: string = '';
  private orderVersion: number = -1;
  private orderCache: string[] = [];
  // 弹层按需创建（本组件会随切用户/切语言整页重建）
  private searchDialog: CustomDialogController | null = null;
  private lookupDialog: CustomDialogController | null = null;

  aboutToAppear(): void {
    this.lastUserId = this.userId();
    this.beginDay();
    this.refresh();
  }

  // 打开记录页就做一次日初始化，首轮开始前也能看到当天音标集合
  private beginDay(): void {
    const id = this.userId();
    if (id.length > 0) {
      this.store.beginDay(id);
    }
  }

  private onRevisionChanged(): void {
    const id = this.userId();
    if (id !== this.lastUserId) {
      // 换人才回到第一页；同一个人操作刷新时保持当前页
      this.lastUserId = id;
      this.page = 0;
      this.tab = TAB_POOL;
      this.mode = MODE_ALL;
      this.beginDay();
    }
    if (!this.active) {
      // 不在记录页时不算池子；切回来由 onActiveChanged 补一次
      return;
    }
    this.refresh();
  }

  private onActiveChanged(): void {
    if (this.active) {
      this.refresh();
    }
  }

  // 库内顺序按（用户，词库版本）缓存：词库变更都走 markLibrariesDirty，版本号不会漏增
  private libraryOrder(): string[] {
    const id = this.userId();
    const version = this.store.librariesVersion();
    if (id === this.orderUserId && version === this.orderVersion) {
      return this.orderCache;
    }
    this.orderUserId = id;
    this.orderVersion = version;
    this.orderCache = libraryOrderOf(this.store.state, id);
    return this.orderCache;
  }

  private refresh(): void {
    const id = this.userId();
    const dayStart = dayStartOf(Date.now());
    const dayEnd = dayEndOf(Date.now());
    if (id.length === 0) {
      this.poolCache = [];
      this.favoriteCache = [];
      this.poolTargetList = [];
      this.practiceTargetList = [];
      this.weakTotal = 0;
      this.gradTotal = 0;
      return;
    }
    const entries = poolEntries(this.store.state, id, this.dayPhonemes(), dayStart, dayEnd,
      this.store.state.disabledQuizTypes);
    // 角标用全量算，不能用 poolCache（它已经是当前过滤后的子集）
    this.weakTotal = filterEntries(entries, MODE_ERROR).length;
    this.gradTotal = filterEntries(entries, MODE_GRAD).length;
    this.poolCache = sortEntries(filterEntries(entries, this.mode), this.mode, this.libraryOrder());
    const targets: CardTarget[] = [];
    const practice: CardTarget[] = [];
    for (const entry of this.poolCache) {
      const target: CardTarget = { kind: entry.kind, key: entry.key };
      targets.push(target);
      if (entry.source !== POOL_SOURCE_GRAD_TODAY) {
        practice.push(target);
      }
    }
    this.poolTargetList = targets;
    this.practiceTargetList = practice;
    this.favoriteCache = favoriteItems(this.store.pinnedItems(id));
  }

  private userId(): string {
    const user = this.store.activeUser();
    return user ? user.id : '';
  }

  // 只读当天 day 行，不在渲染期写状态
  private dayPhonemes(): string[] {
    const id = this.userId();
    if (id.length === 0) {
      return [];
    }
    const key = `${id}|${todayKey()}`;
    const day = this.store.state.days.find((item: DayState) => item.key === key);
    return day && Array.isArray(day.phonemes) ? day.phonemes : [];
  }

  private canPinItem(item: CardTarget): boolean {
    return canPin(item.kind);
  }

  private isPinned(item: CardTarget): boolean {
    const id = this.userId();
    return id.length > 0 && this.store.isPinnedItem(id, item.kind, item.key);
  }

  // 收藏开关只翻转星标，不重算 favoriteCache也不重排列表：
  // 行留到下次 refresh 才出现/消失，用户在同一位置再点一次就能反悔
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

  // 当前 tab 的条目总数
  private total(): number {
    if (this.tab === TAB_FAVORITE) {
      return this.favoriteCache.length;
    }
    return this.poolCache.length;
  }

  private pages(): number {
    const count = this.total();
    return count <= 0 ? 1 : Math.ceil(count / PAGE_SIZE);
  }

  // 派生索引：渲染期夹取页码，不写 @State
  private pageIndex(): number {
    const last = Math.max(0, this.pages() - 1);
    return this.page > last ? last : this.page;
  }

  private poolPage(): PoolEntry[] {
    const start = this.pageIndex() * PAGE_SIZE;
    const slice: PoolEntry[] = [];
    for (let i = start; i < this.poolCache.length && i < start + PAGE_SIZE; i++) {
      slice.push(this.poolCache[i]);
    }
    return slice;
  }

  private targetPage(list: CardTarget[]): CardTarget[] {
    const start = this.pageIndex() * PAGE_SIZE;
    const slice: CardTarget[] = [];
    for (let i = start; i < list.length && i < start + PAGE_SIZE; i++) {
      slice.push(list[i]);
    }
    return slice;
  }

  // 该行在练习集里的下标：毕业行不进练习集，不能直接用列表下标
  private practiceIndexOf(entry: PoolEntry): number {
    let index = 0;
    for (const item of this.poolCache) {
      if (item.kind === entry.kind && item.key === entry.key) {
        return index;
      }
      if (item.source !== POOL_SOURCE_GRAD_TODAY) {
        index += 1;
      }
    }
    return index;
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

  private clockText(ms: number): string {
    if (ms <= 0) {
      return '';
    }
    const d = new Date(ms);
    const h = d.getHours();
    const m = d.getMinutes();
    return `${h < 10 ? '0' : ''}${h}:${m < 10 ? '0' : ''}${m}`;
  }

  private sourceLabel(source: string): string {
    if (source === POOL_SOURCE_SPOT) {
      return this.t('Spot', '抽查');
    }
    if (source === POOL_SOURCE_RECHECK) {
      return this.t('Recheck', '补考');
    }
    return '';
  }

  private emptyText(): string {
    if (this.tab === TAB_FAVORITE) {
      return this.t('No favorites yet', '还没有收藏');
    }
    if (this.mode === MODE_GRAD) {
      return this.t('No words graduated today', '今天还没有毕业的词');
    }
    if (this.mode === MODE_ERROR) {
      return this.t('No weak items in the list', '学习列表里没有薄弱项');
    }
    if (this.mode === MODE_OTHER) {
      return this.t('Nothing here', '这里还没有内容');
    }
    return this.t('Nothing in today\u2019s list yet', '今天的学习列表还是空的');
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  aboutToDisappear(): void {
    // 页面被销毁时不关弹层会留下孤儿弹窗
    try {
      if (this.searchDialog !== null) {
        this.searchDialog.close();
        this.searchDialog = null;
      }
      if (this.lookupDialog !== null) {
        this.lookupDialog.close();
        this.lookupDialog = null;
      }
    } catch (error) {
    }
  }

  private openSearch(): void {
    const dialog = new CustomDialogController({
      builder: WordSearchDialog({
        onPick: (word: string) => this.openPickedWord(word),
        onManualAdd: (word: string) => this.openManualAdd(word),
        onToast: (message: string) => this.onToast(message)
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.searchDialog = dialog;
    dialog.open();
  }

  // 先关弹层再开卡片：打开卡片会切 route，本页当场销毁
  private openPickedWord(word: string): void {
    try {
      if (this.searchDialog !== null) {
        this.searchDialog.close();
        this.searchDialog = null;
      }
    } catch (error) {
    }
    this.onOpenCards([{ kind: ItemKind.WORD, key: normWord(word) }], 0);
  }

  private openManualAdd(word: string): void {
    try {
      if (this.searchDialog !== null) {
        this.searchDialog.close();
        this.searchDialog = null;
      }
    } catch (error) {
    }
    const dialog = new CustomDialogController({
      builder: WordLookupDialog({
        initialWord: word,
        showForm: true,
        onSaved: () => {
          this.refresh();
        },
        onClosed: (): void => {
          if (this.lookupDialog !== null) {
            this.lookupDialog.close();
            this.lookupDialog = null;
          }
        },
        onToast: (message: string) => this.onToast(message)
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.lookupDialog = dialog;
    dialog.open();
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

      Column() {
        Row({ space: 8 }) {
          Text(this.t('Search words or phrases', '搜索单词或短语'))
            .fontSize(14)
            .fontColor(Palette.sub)
            .layoutWeight(1)
          Text('›')
            .fontSize(18)
            .fontColor(Palette.sub)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 11, bottom: 11 })
        .backgroundColor(Palette.surface)
        .borderRadius(12)
        .onClick(() => this.openSearch())
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 8 })

      this.tabsRow()
      if (this.tab === TAB_POOL) {
        this.modeRow()
      }

      Scroll() {
        Column({ space: 10 }) {
          if (this.total() === 0) {
            this.emptyState()
          } else if (this.tab === TAB_POOL) {
            this.poolList()
          } else {
            this.favoriteList()
          }
          this.pager()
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
      this.tabChip(TAB_POOL, this.t('Study list', '学习列表'))
      this.tabChip(TAB_FAVORITE, this.t('Favorites', '收藏'))
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 8 })
  }

  @Builder
  tabChip(key: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontColor(this.tab === key ? Palette.onPrimary : Palette.ink)
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .backgroundColor(this.tab === key ? Palette.primary : Palette.surface)
      .borderRadius(10)
      .onClick(() => {
        this.tab = key;
        this.page = 0;
        this.refresh();
      })
  }

  @Builder
  modeRow() {
    Row({ space: 8 }) {
      this.modeChip(MODE_ALL, this.t('All', '全部'))
      this.modeChip(MODE_ERROR, this.t('Weak items', '薄弱项'))
      this.modeChip(MODE_GRAD, this.t('Graduated', '毕业'))
      this.modeChip(MODE_OTHER, this.t('Other', '其它'))
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 10 })
  }

  // 只给薄弱项与毕业两个过滤加角标，其余返回 0
  private modeCount(kind: string): number {
    if (kind === MODE_ERROR) {
      return this.weakTotal;
    }
    if (kind === MODE_GRAD) {
      return this.gradTotal;
    }
    return 0;
  }

  @Builder
  modeChip(key: string, label: string) {
    Row({ space: 4 }) {
      Text(label)
        .fontSize(12)
        .fontColor(this.mode === key ? Palette.primary : Palette.sub)
      if (this.modeCount(key) > 0) {
        Text(`${this.modeCount(key)}`)
          .fontSize(10)
          .fontColor(this.mode === key ? Palette.primary : Palette.sub)
          .padding({ left: 4, right: 4, top: 1, bottom: 1 })
          .backgroundColor(this.mode === key ? Palette.surface : Palette.chipBg)
          .borderRadius(6)
      }
    }
    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
    .backgroundColor(this.mode === key ? Palette.primarySoft : Palette.surface)
    .borderRadius(8)
    .onClick(() => {
      if (this.mode === key) {
        return;
      }
      this.mode = key;
      this.page = 0;
      this.refresh();
    })
  }

  @Builder
  poolList() {
    ForEach(this.poolPage(), (entry: PoolEntry, index: number) => {
      this.poolRow(entry, index)
    }, (entry: PoolEntry) =>
      `${this.pinTick}|${entry.kind}|${entry.key}|${entry.errorCount}|${entry.correctCount}|` +
        `${entry.source}|${entry.graduatedAt}|${entry.progress}`)
  }

  // 进度条的固定宽度，不随内容变化
  private progressWidth(entry: PoolEntry): string {
    const value = entry.progress > 0 ? Math.min(1, entry.progress) : 0;
    return `${Math.round(value * 100)}%`;
  }

  @Builder
  poolRow(entry: PoolEntry, index: number) {
    Row({ space: 10 }) {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          // 音标行与单词行同一排列：主体在前、附属信息在后，只换主体颜色
          Text(this.itemTitle({ kind: entry.kind, key: entry.key }))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(entry.kind === ItemKind.PHONEME ? Palette.primary : Palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (entry.kind === ItemKind.PHONEME) {
            if (this.phonemeExamples(entry.key).length > 0) {
              Text(this.phonemeExamples(entry.key))
                .fontSize(12)
                .fontColor(Palette.sub)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          } else if (this.itemIpa({ kind: entry.kind, key: entry.key }).length > 0) {
            Text(this.itemIpa({ kind: entry.kind, key: entry.key }))
              .fontSize(12)
              .fontColor(Palette.sub)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (entry.errorCount > 0) {
            Text(`×${entry.errorCount}`)
              .fontSize(11)
              .fontColor(Palette.warning)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(Palette.warningSoft)
              .borderRadius(6)
          }
          if (entry.correctCount > 0) {
            Text(`✓${entry.correctCount}`)
              .fontSize(11)
              .fontColor(Palette.success)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(Palette.successSoft)
              .borderRadius(6)
          }
        }
        .width('100%')

        Row({ space: 8 }) {
          Row() {
            Row()
              .width(this.progressWidth(entry))
              .height(4)
              .backgroundColor(Palette.primary)
              .borderRadius(2)
          }
          .width(120)
          .height(4)
          .backgroundColor(Palette.bg)
          .borderRadius(2)
          .alignItems(VerticalAlign.Center)

          if (entry.source === POOL_SOURCE_GRAD_TODAY) {
            Text(this.clockText(entry.graduatedAt))
              .fontSize(11)
              .fontColor(Palette.sub)
          } else if (this.sourceLabel(entry.source).length > 0) {
            Text(this.sourceLabel(entry.source))
              .fontSize(11)
              .fontColor(Palette.primary)
          }
        }
        .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        this.onOpenCards(this.poolTargetList, this.pageIndex() * PAGE_SIZE + index);
      })

      if (this.canPinItem({ kind: entry.kind, key: entry.key })) {
        PinButton({
          pinned: this.isPinned({ kind: entry.kind, key: entry.key }),
          diameter: 30,
          onTap: () => this.togglePin({ kind: entry.kind, key: entry.key })
        })
      }
      SpeakerButton({
        canPlay: this.canSpeak({ kind: entry.kind, key: entry.key }),
        diameter: 30,
        onTap: () => this.speak({ kind: entry.kind, key: entry.key })
      })
      if (entry.source !== POOL_SOURCE_GRAD_TODAY) {
        Text(this.t('Practice', '练习'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(9)
          .onClick(() => {
            this.onPracticeFrom(this.practiceTargetList, this.practiceIndexOf(entry));
          })
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
  }

  @Builder
  favoriteList() {
    ForEach(this.targetPage(this.favoriteCache), (item: CardTarget, index: number) => {
      this.simpleRow(this.favoriteCache, item, index)
    }, (item: CardTarget) => `${this.pinTick}|${item.kind}|${item.key}`)
  }

  @Builder
  simpleRow(items: CardTarget[], item: CardTarget, index: number) {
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
        if (item.kind === ItemKind.PHONEME) {
          Text(this.phonemeExamples(item.key))
            .fontSize(12)
            .fontColor(Palette.sub)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Text(this.t('Word card', '单词卡'))
            .fontSize(11)
            .fontColor(Palette.sub)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        this.onOpenCards(items, this.pageIndex() * PAGE_SIZE + index);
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
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
  }

  @Builder
  pager() {
    if (this.pages() > 1) {
      Row({ space: 12 }) {
        Text('‹')
          .fontSize(20)
          .fontColor(this.pageIndex() > 0 ? Palette.primary : Palette.sub)
          .padding({ left: 12, right: 12, top: 4, bottom: 4 })
          .onClick(() => {
            if (this.pageIndex() > 0) {
              this.page = this.pageIndex() - 1;
            }
          })
        Text(`${this.pageIndex() + 1} / ${this.pages()}`)
          .fontSize(12)
          .fontColor(Palette.sub)
        Text('›')
          .fontSize(20)
          .fontColor(this.pageIndex() < this.pages() - 1 ? Palette.primary : Palette.sub)
          .padding({ left: 12, right: 12, top: 4, bottom: 4 })
          .onClick(() => {
            if (this.pageIndex() < this.pages() - 1) {
              this.page = this.pageIndex() + 1;
            }
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 8, bottom: 8 })
    }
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
