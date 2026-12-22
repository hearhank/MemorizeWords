import { AppStore } from '../data/AppStore';
import { CardTarget, DayState, DictEntry, ItemKind, accentOf, accentTagOf, ipaAccentOf, ipaFor, normWord, todayKey } from '../model/Models';
import { displayIpaByAccent, displayPhoneme, canPlayPhoneme, exampleAccentFor, exampleMatchesUk, exampleMatchesUs,
  PHONEMES, PhonemeInfo } from '../data/PhonemeData';
import { needsUsIpaReview } from '../data/IpaUsReview';
import { dayEndOf, dayStartOf, findEntry } from '../logic/Scheduler';
import { favoriteItems } from '../logic/Records';
import { canPin } from '../logic/Pins';
import { effectiveDisabledTypes } from '../logic/Score';
import { SPOT_INTERVAL_MS } from '../logic/Graduation';
import {
  POOL_ALL,
  POOL_ERROR,
  POOL_GRADUATED,
  POOL_OTHER,
  POOL_SOURCE_GRAD_TODAY,
  POOL_SOURCE_SPOT,
  POOL_SOURCE_NEW,
    POOL_SOURCE_UNFINISHED,
  PoolEntry,
  filterByQuery,
  filterEntries,
  filterTargetsByQuery,
  libraryOrderOf,
  poolEntries,
  sortByScoreDesc,
  sortEntries
} from '../logic/TodayPool';
import { Palette, SpeakerButton } from '../common/Ui';
import { common } from '@kit.AbilityKit';
import { WordSearchDialog } from './WordSearchDialog';
import { WordLookupDialog } from './WordLookupDialog';
import { tr } from '../common/I18n';
import { AudioFacade } from '../service/AudioFacade';

const TAB_POOL = 'pool';
const TAB_FAVORITE = 'favorite';
const MODE_ALL = POOL_ALL;
const MODE_ERROR = POOL_ERROR;
const MODE_GRAD = POOL_GRADUATED;
const MODE_OTHER = POOL_OTHER;
// 两个 tab 共用一套分页
const PAGE_SIZE: number = 20;
const DAY_MS: number = 24 * 60 * 60 * 1000;

@Component
export struct RecordsView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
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
  // 排序开关：关＝练习时间倒序，开＝分数倒序
  @State scoreFirst: boolean = false;
  // 未毕业 / 已毕业 / 薄弱项的总数，只在 refresh() 里算一次
  @State otherTotal: number = 0;
  @State weakTotal: number = 0;
  @State gradTotal: number = 0;
  // 列表在 refresh() 里现算并缓存，避免渲染期反复扫词库
  @State poolCache: PoolEntry[] = [];
  // 搜索框输入：只过滤当前列表，不重扫词库
  @State query: string = '';
  // 过滤后的可见列表；poolCache 保持已排序的全量，查词只做一遍子串匹配
  @State visiblePool: PoolEntry[] = [];
  // 当前展开了滑动操作的行（kind|key）；同一时间只允许一行
  @State openRowKey: string = '';
  // 行重建代数：ListItem 的滑动展开状态是组件内部状态，该 @State 改不动它；
  // 切 tab / 换过滤 / 搜索时推进代数，靠 key 变化让旧行按收起态重建
  @State rowGen: number = 0;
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
      this.visiblePool = [];
      this.poolTargetList = [];
      this.practiceTargetList = [];
      this.otherTotal = 0;
      this.weakTotal = 0;
      this.gradTotal = 0;
      return;
    }
    const entries = poolEntries(this.store.state, id, this.dayPhonemes(), dayStart, dayEnd,
      effectiveDisabledTypes(this.store.state, id));
    // 角标用全量算，不能用 poolCache（它已经是当前过滤后的子集）
    this.otherTotal = filterEntries(entries, MODE_OTHER).length;
    this.weakTotal = filterEntries(entries, MODE_ERROR).length;
    this.gradTotal = filterEntries(entries, MODE_GRAD).length;
    this.poolCache = sortEntries(filterEntries(entries, this.mode), this.mode, this.libraryOrder());
    this.refilter();
  }

  // 收藏列表直接读 store，不做缓存：
  // 收藏量级是几十条，而缓存一旦不及时就会出现“点了收藏却看不到”“取消了还在列表里”。
  // 收藏写入不会推 stateRev（pinnedWords 没有细粒度标脏），所以靠 pinTick 自触发重渲染。
  private favoritesNow(): CardTarget[] {
    const id = this.userId();
    if (id.length === 0) {
      return [];
    }
    return filterTargetsByQuery(favoriteItems(this.store.pinnedItems(id)), this.query);
  }

  private favoritesPage(): CardTarget[] {
    return this.targetPage(this.favoritesNow());
  }

  // 只对已排好序的缓存做一遍查询过滤。点卡片与练习用的目标数组必须与可见列表同源，
  // 否则过滤后下标会错位到别的词上
  private refilter(): void {
    const filtered = filterByQuery(this.poolCache, this.query);
    this.visiblePool = this.scoreFirst ? sortByScoreDesc(filtered, this.libraryOrder()) : filtered;
    const targets: CardTarget[] = [];
    const practice: CardTarget[] = [];
    for (const entry of this.visiblePool) {
      const target: CardTarget = { kind: entry.kind, key: entry.key };
      targets.push(target);
      if (entry.source !== POOL_SOURCE_GRAD_TODAY) {
        practice.push(target);
      }
    }
    this.poolTargetList = targets;
    this.practiceTargetList = practice;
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

  // 收藏开关：推进 pinTick 让整页重算。
  // 收藏 tab 的列表是渲染期直接读 store 的，所以取消收藏会当场消失；
  // 学习列表里收藏后切过去也能立即看到——不再需要“等下一次 refresh”。
  private togglePin(item: CardTarget): void {
    const id = this.userId();
    if (id.length === 0) {
      return;
    }
    this.store.togglePinnedItem(id, item.kind, item.key);
    this.pinTick += 1;
  }

  // 搜索框输入：只重算可见列表，不重扫词库
  private onQueryChange(value: string): void {
    this.query = value;
    this.page = 0;
    this.resetRows();
    this.refilter();
  }

  // 切 tab / 换过滤 / 翻页 / 搜索：收起滑动并让行按收起态重建
  private resetRows(): void {
    this.openRowKey = '';
    this.rowGen += 1;
  }

  private rowNodeId(kind: ItemKind, key: string): string {
    return `rec-row-${kind}|${key}`;
  }

  // 只收起当前行，不推进重建代数：点击已展开行的内容区时先收起再说
  private resetSwipe(): void {
    if (this.openRowKey.length === 0) {
      return;
    }
    const key = this.openRowKey;
    this.openRowKey = '';
    this.collapseRow(key);
  }

  // 同一时间只允许一行展开：新行展开时把上一行按节点收起
  private onRowSwipeState(key: string, state: SwipeActionState): void {
    if (state !== SwipeActionState.EXPANDED) {
      if (this.openRowKey === key) {
        this.openRowKey = '';
      }
      return;
    }
    const previous = this.openRowKey;
    this.openRowKey = key;
    if (previous.length > 0 && previous !== key) {
      this.collapseRow(previous);
    }
  }

  // ListItem 的展开态是组件内部状态，@State 改不动它，只能按节点收起。
  // 节点已随切页卸载时收起无意义，失败忽略（不吞任何真实错误：API 只在节点不存在时招错）。
  private collapseRow(key: string): void {
    try {
      const node = this.getUIContext().getFrameNodeById(`rec-row-${key}`);
      if (node !== null) {
        ListItemSwipeActionManager.collapse(node);
      }
    } catch (error) {
    }
  }

  private accent(): string {
    const user = this.store.activeUser();
    return user ? this.store.settingsFor(user.id).ipaAccent : this.store.settings().ipaAccent;
  }

  // 当前 tab 的条目总数
  private total(): number {
    if (this.tab === TAB_FAVORITE) {
      return this.favoritesNow().length;
    }
    return this.visiblePool.length;
  }

  // 收藏总数：不受搜索过滤影响，与三个分类角标同一口径
  private favoriteTotal(): number {
    const id = this.userId();
    return id.length === 0 ? 0 : this.store.pinnedItems(id).length;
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
    for (let i = start; i < this.visiblePool.length && i < start + PAGE_SIZE; i++) {
      slice.push(this.visiblePool[i]);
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
    for (const item of this.visiblePool) {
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

  // 单词后面紧跟音标；音标卡没有音标字段。带 UK / US 注脚，记录页也能看出是哪套
  private itemIpa(item: CardTarget): string {
    if (item.kind !== ItemKind.WORD) {
      return '';
    }
    const entry = this.entryOf(item.key);
    if (entry === undefined) {
      return '';
    }
    const accent = this.accent();
    const shown = ipaAccentOf(entry, accent);
    const ipa = displayIpaByAccent(ipaFor(entry, accent), shown);
    if (ipa.length === 0) {
      return '';
    }
    return `${ipa} ${accentTagOf(shown)}`;
  }

  // 音标卡给两个例词，帮助区分相近音；只取确实含该音标的词
  private phonemeExamples(key: string): string {
    const info: PhonemeInfo | undefined = PHONEMES.find((p: PhonemeInfo) => p.symbol === key);
    if (!info) {
      return '';
    }
    const byUs = exampleAccentFor(key, this.store.settings().ipaAccent) === 'us';
    const shown: string[] = [];
    for (const word of info.fallback) {
      const entry = this.entryOf(normWord(word));
      if (entry === undefined) {
        continue;
      }
      const hit = byUs
        ? !needsUsIpaReview(entry.word, entry.ipaUs) && exampleMatchesUs(entry.ipa, entry.ipaUs, key)
        : exampleMatchesUk(entry.ipa, key);
      if (hit && !shown.includes(entry.word)) {
        shown.push(entry.word);
      }
      if (shown.length >= 2) {
        break;
      }
    }
    return shown.join(' · ');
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
      AudioFacade.playPhoneme(this.getUIContext().getHostContext() as common.Context, item.key);
      return;
    }
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, item.key,
      this.store.settings().ipaAccent);
  }

  // 这行会用哪种音源：local 本机录音 / raw 随包录音 / tts，与 speak 的分流一致
  private sourceOf(item: CardTarget): string {
    if (item.kind === ItemKind.PHONEME) {
      return AudioFacade.phonemePlaysFromFile(item.key) ? 'raw' : 'tts';
    }
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, item.key, this.store.settings().ipaAccent);
  }

  // 播放计数键：与 speak 用同一个对象，按钮才能反映「这一行播过没有」
  private playKeyOf(item: CardTarget): string {
    return item.kind === ItemKind.PHONEME
      ? AudioFacade.playKeyPhoneme(item.key)
      : AudioFacade.playKeyWord(item.key, this.store.settings().ipaAccent);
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
    if (source === POOL_SOURCE_NEW) {
      return this.t('New', '新词');
    }
    if (source === POOL_SOURCE_SPOT) {
      return this.t('Spot', '抽查');
    }
    return '';
  }

  private emptyText(): string {
    if (this.query.trim().length > 0) {
      return this.t('No items match the filter', '没有匹配的条目');
    }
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
        // 把搜索框里已输入的内容带进去，非空时直接出结果
        initialQuery: this.query,
        onPick: (word: string) => this.openPickedWord(word),
        onManualAdd: (word: string) => this.openManualAdd(word),
        onEditWord: (word: string) => this.openEditWord(word),
        onToast: (message: string) => this.onToast(message),
        onClosed: (): void => {
          this.closeSearch();
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.searchDialog = dialog;
    dialog.open();
  }

  // 弹窗由本页持有并关闭：@CustomDialog 注入的 controller 不可用，
  // 让弹层自己调 controller.close() 会静默失败（✕ 与「关闭」按钮都点不动）
  private closeSearch(): void {
    try {
      if (this.searchDialog !== null) {
        this.searchDialog.close();
        this.searchDialog = null;
      }
    } catch (error) {
    }
  }

  // 编辑词条：先关搜索弹层再开表单（两个 customStyle 弹层叠在一起的关闭顺序不可控）
  private openEditWord(word: string): void {
    this.closeSearch();
    const dialog = new CustomDialogController({
      builder: WordLookupDialog({
        initialWord: word,
        showForm: true,
        editOriginal: word,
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

  // 先关弹层再开卡片：打开卡片会切 route，本页当场销毁
  // 命中的词若在当前列表里，就用整份列表当卡组，上下滑可直接翻；否则退化为单卡
  private openPickedWord(word: string): void {
    this.closeSearch();
    const key = normWord(word);
    for (let i = 0; i < this.poolTargetList.length; i++) {
      const target = this.poolTargetList[i];
      if (target.kind === ItemKind.WORD && target.key === key) {
        this.onOpenCards(this.poolTargetList, i);
        return;
      }
    }
    this.onOpenCards([{ kind: ItemKind.WORD, key: key }], 0);
  }

  private openManualAdd(word: string): void {
    this.closeSearch();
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
        Text(this.t('Tap an item to open its cards; swipe left for favorite and practice.',
          '点击条目进入学习卡；向左滑动可收藏或练习。'))
          .fontSize(13)
          .fontColor(Palette.sub)
          .lineHeight(19)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 8 })

      Row({ space: 8 }) {
        TextInput({ placeholder: this.t('Filter this list', '过滤当前列表'), text: this.query })
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontColor(Palette.ink)
          .placeholderColor(Palette.sub)
          .backgroundColor(Palette.surface)
          .borderRadius(12)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.onQueryChange(value);
          })
        // 输入框只过滤当前列表；跨来源搜索（本地库 → 系统库 → 在线）走这个按钮
        Row() {
          Text(this.t('Search', '搜索'))
            .fontSize(13)
            .fontColor(Palette.onPrimary)
        }
        .height(42)
        .padding({ left: 16, right: 16 })
        .backgroundColor(Palette.primary)
        .borderRadius(12)
        .onClick(() => this.openSearch())
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 8 })

      this.tabsRow()
      if (this.tab === TAB_POOL) {
        this.modeRow()
      }

      List({ space: 10 }) {
        if (this.total() === 0) {
          ListItem() {
            this.emptyState()
          }
        } else if (this.tab === TAB_POOL) {
          this.poolList()
        } else {
          this.favoriteList()
        }
        ListItem() {
          this.pager()
        }
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 28 })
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
      Blank()
      // 分数倒序只对学习列表有意义：收藏没有分数，已毕业列表按毕业时间排
      if (this.tab === TAB_POOL && this.mode !== MODE_GRAD) {
        this.sortChip()
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 8 })
  }

  @Builder
  tabChip(key: string, label: string) {
    Row({ space: 4 }) {
      Text(label)
        .fontSize(13)
        .fontColor(this.tab === key ? Palette.onPrimary : Palette.ink)
      if (key === TAB_FAVORITE && this.favoriteTotal() > 0) {
        Text(`${this.favoriteTotal()}`)
          .fontSize(10)
          .fontColor(this.tab === key ? Palette.primary : Palette.sub)
          .padding({ left: 4, right: 4, top: 1, bottom: 1 })
          .backgroundColor(this.tab === key ? Palette.surface : Palette.chipBg)
          .borderRadius(6)
      }
    }
    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
    .backgroundColor(this.tab === key ? Palette.primary : Palette.surface)
    .borderRadius(10)
    .onClick(() => {
      this.tab = key;
      this.page = 0;
      this.resetRows();
      this.refresh();
    })
  }

  // 三个过滤都是开关：一个也不选就是全部
  @Builder
  modeRow() {
    Row({ space: 8 }) {
      this.modeChip(MODE_OTHER, this.t('Not graduated', '未毕业'))
      this.modeChip(MODE_ERROR, this.t('Weak items', '薄弱项'))
      this.modeChip(MODE_GRAD, this.t('Graduated', '已毕业'))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 20, right: 20, bottom: 10 })
  }

  @Builder
  sortChip() {
    Row({ space: 4 }) {
      Text(this.t('Score ↓', '分数倒序'))
        .fontSize(12)
        .fontColor(this.scoreFirst ? Palette.primary : Palette.sub)
    }
    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
    .backgroundColor(this.scoreFirst ? Palette.primarySoft : Palette.surface)
    .borderRadius(8)
    .onClick(() => {
      this.scoreFirst = !this.scoreFirst;
      this.page = 0;
      this.resetRows();
      this.refilter();
    })
  }

  private modeCount(kind: string): number {
    if (kind === MODE_OTHER) {
      return this.otherTotal;
    }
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
      // 再点一次当前过滤就取消它，回到全部
      this.mode = this.mode === key ? MODE_ALL : key;
      // 已毕业列表不显示分数开关，顺手复位，避免排序状态在暗处生效
      if (this.mode === MODE_GRAD) {
        this.scoreFirst = false;
      }
      this.page = 0;
      this.resetRows();
      this.refresh();
    })
  }

  @Builder
  poolList() {
    ForEach(this.poolPage(), (entry: PoolEntry, index: number) => {
      ListItem() {
        this.poolRow(entry, index)
      }
      .id(this.rowNodeId(entry.kind, entry.key))
      .swipeAction({
        end: {
          builder: this.rowActions(entry),
          onStateChange: (state: SwipeActionState) => {
            this.onRowSwipeState(`${entry.kind}|${entry.key}`, state);
          }
        },
        edgeEffect: SwipeEdgeEffect.None
      })
    }, (entry: PoolEntry) =>
      `${this.pinTick}|${this.rowGen}|${entry.kind}|${entry.key}|${entry.errorCount}|${entry.correctCount}|` +
        `${entry.source}|${entry.graduatedAt}|${entry.progress}`)
  }

  // 左滑露出的操作：收藏与练习。行内容自带底色，未滑动时完全盖住这一层
  @Builder
  rowActions(entry: PoolEntry) {
    Row({ space: 8 }) {
      if (this.canPinItem({ kind: entry.kind, key: entry.key })) {
        // 星标已经接在计数后面，按钮只负责动作，不再用会变色的星形图标
        Row() {
          Text(this.isPinned({ kind: entry.kind, key: entry.key })
            ? this.t('Unpin', '取消收藏')
            : this.t('Pin', '收藏'))
            .fontSize(12)
            .fontColor(Palette.primary)
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .backgroundColor(Palette.primarySoft)
        .borderRadius(10)
        .onClick(() => this.togglePin({ kind: entry.kind, key: entry.key }))
      }
      if (entry.source !== POOL_SOURCE_GRAD_TODAY) {
        Row() {
          Text(this.t('Practice', '练习'))
            .fontSize(13)
            .fontColor(Palette.onPrimary)
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .backgroundColor(Palette.primary)
        .borderRadius(10)
        .onClick(() => {
          this.resetSwipe();
          this.onPracticeFrom(this.practiceTargetList, this.practiceIndexOf(entry));
        })
      }
    }
    .height('100%')
    .padding({ left: 8 })
    .alignItems(VerticalAlign.Center)
  }

  // 进度条的固定宽度，不随内容变化
  private progressWidth(entry: PoolEntry): string {
    const value = entry.progress > 0 ? Math.min(1, entry.progress) : 0;
    return `${Math.round(value * 100)}%`;
  }

  // 单词行的进度脚注：直接显示毕业分数。
  // 抽查行满 100 表示这一轮循环已经完成（等级已 +1、进入冷却），
  // 再显示 100/100 会让人以为「卡在满分不给毕业」，所以改成复查倒数。
  private progressText(entry: PoolEntry): string {
    if (entry.kind !== ItemKind.WORD) {
      return '';
    }
    if (entry.source === POOL_SOURCE_SPOT && entry.score >= 100) {
      const left = entry.lastAt + SPOT_INTERVAL_MS - Date.now();
      const days = left > 0 ? Math.ceil(left / DAY_MS) : 0;
      return days > 0
        ? this.t(`Done · recheck in ${days}d`, `已完成 · ${days} 天后复查`)
        : this.t('Done', '已完成');
    }
    return `${entry.score}/100`;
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
            Text(`${entry.errorCount}`)
              .fontSize(11)
              .fontColor(Palette.warning)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(Palette.warningSoft)
              .borderRadius(6)
          }
          if (entry.correctCount > 0) {
            Text(`${entry.correctCount}`)
              .fontSize(11)
              .fontColor(Palette.success)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(Palette.successSoft)
              .borderRadius(6)
          }
          // 收藏星标：接在正确/错误计数后面；未收藏时透明以保留占位
          Image($r('app.media.ic_star'))
            .width(13)
            .height(13)
            .fillColor(Palette.star)
            .opacity(this.isPinned({ kind: entry.kind, key: entry.key }) ? 1 : 0)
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
          if ((entry.source === POOL_SOURCE_UNFINISHED || entry.source === POOL_SOURCE_SPOT) &&
            this.progressText(entry).length > 0) {
            Text(this.progressText(entry))
              .fontSize(11)
              .fontColor(Palette.sub)
              .maxLines(1)
          }
        }
        .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        if (this.openRowKey.length > 0) {
          this.resetSwipe();
          return;
        }
        this.onOpenCards(this.poolTargetList, this.pageIndex() * PAGE_SIZE + index);
      })

      SpeakerButton({
        canPlay: this.canSpeak({ kind: entry.kind, key: entry.key }),
        diameter: 30,
        source: this.sourceOf({ kind: entry.kind, key: entry.key }),
        accent: entry.kind === ItemKind.PHONEME ? '' : accentOf(this.store.settings().ipaAccent),
        playKey: this.playKeyOf({ kind: entry.kind, key: entry.key }),
        onTap: () => this.speak({ kind: entry.kind, key: entry.key })
      })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
  }

  @Builder
  favoriteList() {
    ForEach(this.favoritesPage(), (item: CardTarget, index: number) => {
      ListItem() {
        this.simpleRow(item, index)
      }
      .id(this.rowNodeId(item.kind, item.key))
      .swipeAction({
        end: {
          builder: this.favoriteActions(item),
          onStateChange: (state: SwipeActionState) => {
            this.onRowSwipeState(`${item.kind}|${item.key}`, state);
          }
        },
        edgeEffect: SwipeEdgeEffect.None
      })
    }, (item: CardTarget) => `${this.pinTick}|${this.rowGen}|${item.kind}|${item.key}`)
  }

  // 收藏 tab 只有取消收藏一个操作
  @Builder
  favoriteActions(item: CardTarget) {
    Row() {
      if (this.canPinItem(item)) {
        Row() {
          Text(this.isPinned(item) ? this.t('Unpin', '取消收藏') : this.t('Pin', '收藏'))
            .fontSize(12)
            .fontColor(Palette.primary)
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .backgroundColor(Palette.primarySoft)
        .borderRadius(10)
        .onClick(() => this.togglePin(item))
      }
    }
    .height('100%')
    .padding({ left: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  simpleRow(item: CardTarget, index: number) {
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
          // 与学习列表同位置：左侧内容的末尾、发声按钮之前
          Image($r('app.media.ic_star'))
            .width(13)
            .height(13)
            .fillColor(Palette.star)
            .opacity(this.isPinned(item) ? 1 : 0)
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
        if (this.openRowKey.length > 0) {
          this.resetSwipe();
          return;
        }
        this.onOpenCards(this.favoritesNow(), this.pageIndex() * PAGE_SIZE + index);
      })

      SpeakerButton({
        canPlay: this.canSpeak(item),
        diameter: 30,
        source: this.sourceOf(item),
        accent: item.kind === ItemKind.PHONEME ? '' : accentOf(this.store.settings().ipaAccent),
        playKey: this.playKeyOf(item),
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
              this.resetRows();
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
              this.resetRows();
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
