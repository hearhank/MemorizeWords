import { AppStore } from '../data/AppStore';
import { UserProfile, ItemKind, Library, ReviewState, SessionCard } from '../model/Models';
import { dueWordBuckets } from '../logic/Scheduler';
import { EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 语义分组：今天起第 1、2、4、7、15 天的复习量
interface ReviewGroup {
  label: string;
  keys: string[];
}

@Component
export struct ChartView {
  store: AppStore = AppStore.get();
  @Prop @Watch('onRevisionChanged') revision: number = 0;
  onOpenWord: (word: string) => void = () => {};
  onReviewWords: (keys: string[]) => void = () => {};
  onStartWeakStudy: () => void = () => {};
  onChange: () => void = () => {};
  // 本地镜像：pin 后立即更新星标与收藏列表，不依赖重新进入页面
  @State pinnedKeys: string[] = [];

  aboutToAppear(): void {
    this.pinnedKeys = this.pinnedSnapshot();
  }

  private onRevisionChanged(): void {
    this.pinnedKeys = this.pinnedSnapshot();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private user(): UserProfile | undefined {
    return this.store.activeUser();
  }

  private libraries(): Library[] {
    const user = this.user();
    if (!user) {
      return [];
    }
    return this.store.state.libraries.filter((l: Library) => l.userId === user.id);
  }

  private currentLibrary(): Library | undefined {
    const user = this.user();
    return user ? this.store.currentLibraryFor(user.id) : undefined;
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
    const id = this.currentLibraryId();
    return id.length > 0 ? [id] : [];
  }

  private buckets(): string[][] {
    const user = this.user();
    if (!user) {
      return [];
    }
    return dueWordBuckets(this.store.state, user.id, this.selectedIds(), Date.now(), 15);
  }

  private hasLearnedWords(): boolean {
    const user = this.user();
    if (!user) {
      return false;
    }
    return this.store.state.reviews.some((r: ReviewState) =>
      r.userId === user.id && r.kind === ItemKind.WORD && r.dueAt > 0);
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

  // 固定展示今天起第 1、2、4、7、15 天的到期数量，逾期并入第 1 天
  private groups(): ReviewGroup[] {
    const raw = this.buckets();
    const days: number[] = [1, 2, 4, 7, 15];
    const result: ReviewGroup[] = [];
    for (const day of days) {
      const keys: string[] = [];
      if (day === 1 && raw.length > 0) {
        for (const key of raw[0]) {
          keys.push(key);
        }
      }
      if (day < raw.length) {
        for (const key of raw[day]) {
          if (!keys.includes(key)) {
            keys.push(key);
          }
        }
      }
      result.push({ label: this.t(`Day ${day}`, `第 ${day} 天`), keys: keys });
    }
    return result;
  }

  // 弱项词表：按弱项程度取前 10 个，可加星收藏到用户页
  private weakCards(): SessionCard[] {
    const user = this.user();
    return user ? this.store.weakCards(user.id, 10) : [];
  }

  private pinnedSnapshot(): string[] {
    const user = this.user();
    return user ? this.store.pinnedWords(user.id) : [];
  }

  private isPinned(key: string): boolean {
    return this.pinnedKeys.includes(key);
  }

  private togglePin(key: string): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.store.togglePinned(user.id, key);
    this.pinnedKeys = this.store.pinnedWords(user.id);
    this.onChange();
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text(this.t('Review chart', '复习图表'))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.t(`${this.currentLibraryLabel()} · Words to review on days 1, 2, 4, 7 and 15.`,
            `${this.currentLibraryLabel()} · 第 1、2、4、7、15 天需要复习的单词数。`))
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
          this.barChart()

          if (this.weakCards().length > 0) {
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

  // 第 1、2、4、7、15 天各一行，点击直接复习当天的词
  @Builder
  barChart() {
    Column({ space: 2 }) {
      ForEach(this.groups(), (group: ReviewGroup) => {
        Row({ space: 10 }) {
          Text(group.label)
            .fontSize(12)
            .fontColor(Palette.sub)
            .width(92)
            .maxLines(1)
          Row() {
            Row()
              .width(this.barPercent(group.keys.length))
              .height(10)
              .backgroundColor(group.keys.length > 0 ? Palette.chartBar : Palette.chartTrack)
              .borderRadius(5)
          }
          .layoutWeight(1)
          .height(10)
          .backgroundColor(Palette.chartTrack)
          .borderRadius(5)
          Text(`${group.keys.length}`)
            .fontSize(11)
            .fontColor(Palette.sub)
            .width(26)
            .textAlign(TextAlign.End)
        }
        .width('100%')
        .padding({ top: 5, bottom: 5 })
        .onClick(() => {
          if (group.keys.length > 0) {
            this.onReviewWords(group.keys);
          }
        })
      }, (group: ReviewGroup) => `group_${group.label}_${group.keys.length}`)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(16)
  }

  @Builder
  weakList() {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Text(this.t(`Weak words · ${this.weakCards().length}`, `弱项 · ${this.weakCards().length} 个`))
          .fontSize(13)
          .fontColor(Palette.sub)
          .layoutWeight(1)
        Text(this.t('Study these weak words', '学习这些弱项词'))
          .fontSize(13)
          .fontColor(Palette.primary)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(10)
          .onClick(() => this.onStartWeakStudy())
      }
      .width('100%')

      Text(this.t('Sorted by weakness, up to 10 shown. Study them as many times as you like.',
        '按弱项程度排序，最多展示 10 个，可无限次学习。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .lineHeight(16)
        .width('100%')

      ForEach(this.weakCards(), (card: SessionCard, index: number) => {
        Row({ space: 10 }) {
          Text(`${index + 1}`)
            .fontSize(11)
            .fontColor(Palette.sub)
            .width(18)
          Column({ space: 2 }) {
            Text(card.word)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(Palette.ink)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (card.ipa.length > 0) {
              Text(card.ipa)
                .fontSize(12)
                .fontColor(Palette.sub)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .onClick(() => this.onOpenWord(card.key))
          Text(this.isPinned(card.key) ? '★' : '☆')
            .fontSize(18)
            .fontColor(this.isPinned(card.key) ? Palette.primary : Palette.sub)
            .padding({ left: 6, right: 6 })
            .onClick(() => this.togglePin(card.key))
          if (card.pos.length > 0) {
            Text(card.pos)
              .fontSize(10)
              .fontColor(Palette.sub)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .backgroundColor(Palette.chipBg)
              .borderRadius(6)
          }
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
      }, (card: SessionCard, index: number) => `${card.key}_${this.isPinned(card.key) ? 1 : 0}`)
    }
    .width('100%')
  }
}
