import { AppStore } from '../data/AppStore';
import { ChildProfile, DictEntry, ItemKind, Library, ReviewState, ipaFor, normWord } from '../model/Models';
import { dueWordBuckets } from '../logic/Scheduler';
import { Chip, EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

const ALL_LIBRARIES = '__all__';
const CURRENT_LIBRARY = '__current__';

// 语义分组：逾期、今天、明天、后天、本周剩余、下周、之后
interface ReviewGroup {
  label: string;
  keys: string[];
}

@Component
export struct ChartView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onOpenWord: (word: string) => void = () => {};
  onReviewWords: (keys: string[]) => void = () => {};
  @State selectedLibraryId: string = CURRENT_LIBRARY;
  @State selectedBucket: number = -1;
  @State periodDays: number = 14;

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private child(): ChildProfile | undefined {
    return this.store.activeChild();
  }

  private libraries(): Library[] {
    const child = this.child();
    if (!child) {
      return [];
    }
    return this.store.state.libraries.filter((l: Library) => l.childId === child.id);
  }

  private currentLibrary(): Library | undefined {
    const child = this.child();
    return child ? this.store.currentLibraryFor(child.id) : undefined;
  }

  private currentLibraryId(): string {
    const library = this.currentLibrary();
    return library ? library.id : '';
  }

  private currentLibraryLabel(): string {
    const library = this.currentLibrary();
    return library ? library.name : this.t('Current', '当前');
  }

  private selectedIds(): string[] {
    if (this.selectedLibraryId === ALL_LIBRARIES) {
      return [];
    }
    if (this.selectedLibraryId === CURRENT_LIBRARY) {
      const id = this.currentLibraryId();
      return id.length > 0 ? [id] : [];
    }
    return [this.selectedLibraryId];
  }

  private buckets(): string[][] {
    const child = this.child();
    if (!child) {
      return [];
    }
    return dueWordBuckets(this.store.state, child.id, this.selectedIds(), Date.now(), this.periodDays);
  }

  private hasLearnedWords(): boolean {
    const child = this.child();
    if (!child) {
      return false;
    }
    return this.store.state.reviews.some((r: ReviewState) =>
      r.childId === child.id && r.kind === ItemKind.WORD && r.dueAt > 0);
  }

  private maxCount(): number {
    let max = 1;
    for (const group of this.groups()) {
      if (group.keys.length > max) {
        max = group.keys.length;
      }
    }
    return max;
  }

  private barPercent(count: number): string {
    if (count === 0) {
      return '0%';
    }
    return `${Math.max(3, Math.round(count / this.maxCount() * 100))}%`;
  }

  // 把逐日的到期数量合并成语义分组，避免 30/90 天出现几十行
  private groups(): ReviewGroup[] {
    const raw = this.buckets();
    const period = this.periodDays;
    const daysToSunday = (7 - new Date().getDay()) % 7;
    const result: ReviewGroup[] = [];
    const push = (label: string, from: number, to: number, always: boolean): void => {
      if (from > period) {
        return;
      }
      const end = Math.min(to, period);
      if (end < from) {
        return;
      }
      const keys = this.collect(raw, from, end);
      if (!always && keys.length === 0) {
        return;
      }
      result.push({ label: label, keys: keys });
    };
    result.push({ label: this.t('Overdue', '逾期'), keys: raw.length > 0 ? raw[0] : [] });
    push(this.t('Today', '今天'), 0, 0, true);
    push(this.t('Tomorrow', '明天'), 1, 1, true);
    push(this.t('In 2 days', '后天'), 2, 2, true);
    push(this.t('Rest of week', '本周剩余'), 3, daysToSunday, false);
    const nextStart = Math.max(daysToSunday + 1, 3);
    push(this.t('Next week', '下周'), nextStart, daysToSunday + 7, false);
    push(this.t('Later', '之后'), Math.max(daysToSunday + 8, 3), period, false);
    return result;
  }

  private collect(raw: string[][], from: number, to: number): string[] {
    const keys: string[] = [];
    for (let offset = from; offset <= to; offset++) {
      const index = offset + 1;
      if (index < 0 || index >= raw.length) {
        continue;
      }
      for (const key of raw[index]) {
        if (!keys.includes(key)) {
          keys.push(key);
        }
      }
    }
    return keys;
  }

  private groupLabel(index: number): string {
    const groups = this.groups();
    if (index < 0 || index >= groups.length) {
      return '';
    }
    return groups[index].label;
  }

  private selectedKeys(): string[] {
    const groups = this.groups();
    if (this.selectedBucket < 0 || this.selectedBucket >= groups.length) {
      return [];
    }
    return groups[this.selectedBucket].keys;
  }

  // 弱项词表：按弱项程度取前 20 个，供不限次数的巩固练习
  private weakKeys(): string[] {
    const child = this.child();
    if (!child) {
      return [];
    }
    const cards = this.store.weakCards(child.id, 20);
    const keys: string[] = [];
    for (const card of cards) {
      keys.push(card.key);
    }
    return keys;
  }

  private wordIpa(key: string): string {
    const entry = this.store.state.dictionary.find((e: DictEntry) => normWord(e.word) === key);
    const child = this.child();
    const accent = child ? this.store.settingsFor(child.id).ipaAccent : 'uk';
    return entry ? ipaFor(entry, accent) : '';
  }

  private wordMeaning(key: string): string {
    const entry = this.store.state.dictionary.find((e: DictEntry) => normWord(e.word) === key);
    if (!entry) {
      return '';
    }
    // 复习图表只显示英文释义，不出现中文
    return entry.meaning;
  }

  private wordText(key: string): string {
    const entry = this.store.state.dictionary.find((e: DictEntry) => normWord(e.word) === key);
    return entry ? entry.word : key;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text(this.t('Review chart', '复习图表'))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.t(`Review plan for the next ${this.periodDays} days.`,
            `未来 ${this.periodDays} 天的复习分布。`))
            .fontSize(13)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        if (this.libraries().length === 0) {
          EmptyState({
            title: this.t('No word library yet', '还没有词库'),
            body: this.t('A parent can add a library in Settings: Settings > Word libraries.',
              '家长可以在设置 > 词库中添加词库。')
          })
        } else if (!this.hasLearnedWords()) {
          EmptyState({
            title: this.t('Nothing to chart yet', '还没有可统计的单词'),
            body: this.t('Start a learning round first, then come back to see the review plan.',
              '先完成一轮学习，再回来看看复习计划。')
          })
        } else {
          this.libraryChips()
          this.periodChips()
          this.barChart()

          if (this.selectedBucket >= 0) {
            this.bucketList()
          }

          if (this.weakKeys().length > 0) {
            this.weakList()
          }
        }

        Column().height(24)
      }
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Start)
      .padding({ left: 20, right: 20 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }

  @Builder
  libraryChips() {
    Flex({ wrap: FlexWrap.Wrap }) {
      Chip({
        label: this.currentLibraryLabel(),
        active: this.selectedLibraryId === CURRENT_LIBRARY,
        onTap: () => {
          this.selectedLibraryId = CURRENT_LIBRARY;
          this.selectedBucket = -1;
        }
      })
        .margin({ right: 8, bottom: 8 })
      ForEach(this.libraries(), (library: Library) => {
        if (library.id !== this.currentLibraryId()) {
          Chip({
            label: library.name,
            active: this.selectedLibraryId === library.id,
            onTap: () => {
              this.selectedLibraryId = library.id;
              this.selectedBucket = -1;
            }
          })
            .margin({ right: 8, bottom: 8 })
        }
      }, (library: Library) => library.id)
      Chip({
        label: this.t('All', '全部'),
        active: this.selectedLibraryId === ALL_LIBRARIES,
        onTap: () => {
          this.selectedLibraryId = ALL_LIBRARIES;
          this.selectedBucket = -1;
        }
      })
        .margin({ right: 8, bottom: 8 })
    }
    .width('100%')
  }

  @Builder
  periodChips() {
    Row({ space: 8 }) {
      ForEach([14, 30, 90], (days: number) => {
        Chip({
          label: this.t(`${days} days`, `${days} 天`),
          active: this.periodDays === days,
          onTap: () => {
            this.periodDays = days;
            this.selectedBucket = -1;
          }
        })
      }, (days: number) => `period_${days}`)
    }
    .width('100%')
  }

  // 语义分组后每类一行，逾期在最上，之后按时间推移排列
  @Builder
  barChart() {
    Column({ space: 2 }) {
      ForEach(this.groups(), (group: ReviewGroup, index: number) => {
        Row({ space: 10 }) {
          Text(group.label)
            .fontSize(12)
            .fontColor(index === this.selectedBucket ? Palette.primary : Palette.sub)
            .width(92)
            .maxLines(1)
          Row() {
            Row()
              .width(this.barPercent(group.keys.length))
              .height(10)
              .backgroundColor(index === this.selectedBucket ? Palette.primary :
                (group.keys.length > 0 ? Palette.primarySoft : Palette.chipBg))
              .borderRadius(5)
          }
          .layoutWeight(1)
          .height(10)
          .backgroundColor(Palette.chipBg)
          .borderRadius(5)
          Text(`${group.keys.length}`)
            .fontSize(11)
            .fontColor(index === this.selectedBucket ? Palette.primary : Palette.sub)
            .width(26)
            .textAlign(TextAlign.End)
        }
        .width('100%')
        .padding({ top: 5, bottom: 5 })
        .onClick(() => {
          this.selectedBucket = this.selectedBucket === index ? -1 : index;
        })
      }, (group: ReviewGroup, index: number) =>
        `group_${index}_${group.keys.length}_${this.selectedBucket === index ? 1 : 0}`)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(16)
  }

  @Builder
  bucketList() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Text(this.t(`${this.selectedKeys().length} words · ${this.groupLabel(this.selectedBucket)}`,
          `${this.selectedKeys().length} 个词 · ${this.groupLabel(this.selectedBucket)}`))
          .fontSize(13)
          .fontColor(Palette.sub)
          .layoutWeight(1)
        if (this.selectedKeys().length > 0) {
          Text(this.t('Review these', '复习这些'))
            .fontSize(13)
            .fontColor(Palette.primary)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => this.onReviewWords(this.selectedKeys()))
        }
      }
      .width('100%')
      ForEach(this.selectedKeys(), (key: string) => {
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text(this.wordText(key))
              .fontSize(16)
              .fontColor(Palette.ink)
            if (this.wordIpa(key).length > 0) {
              Text(this.wordIpa(key))
                .fontSize(12)
                .fontColor(Palette.sub)
            }
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Text(this.wordMeaning(key))
            .fontSize(13)
            .fontColor(Palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
        .onClick(() => this.onOpenWord(key))
      }, (key: string) => key)
    }
    .width('100%')
  }

  @Builder
  weakList() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Text(this.t(`Weak words · ${this.weakKeys().length}`, `弱项 · ${this.weakKeys().length} 个`))
          .fontSize(13)
          .fontColor(Palette.sub)
          .layoutWeight(1)
        Text(this.t('Practice', '巩固练习'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(10)
          .onClick(() => this.onReviewWords(this.weakKeys()))
      }
      .width('100%')
      ForEach(this.weakKeys(), (key: string) => {
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text(this.wordText(key))
              .fontSize(16)
              .fontColor(Palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.wordIpa(key).length > 0) {
              Text(this.wordIpa(key))
                .fontSize(12)
                .fontColor(Palette.sub)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text(this.wordMeaning(key))
            .fontSize(13)
            .fontColor(Palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '55%' })
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
        .onClick(() => this.onOpenWord(key))
      }, (key: string) => `weak_${key}`)
    }
    .width('100%')
  }
}
