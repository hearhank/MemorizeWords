import { AppStore } from '../data/AppStore';
import { GraduatedWord, Library, UserProfile, normWord } from '../model/Models';
import { sortSpotCandidates, spotCandidates } from '../logic/Graduation';
import { EmptyState, Palette, SectionTitle } from '../common/Ui';
import { tr } from '../common/I18n';

// 抽查次数分桶：0 / 1 / 2 / 3 次及以上
interface CheckBucket {
  label: string;
  count: number;
}

@Component
export struct ChartView {
  store: AppStore = AppStore.get();
  @Prop @Watch('onRevisionChanged') revision: number = 0;
  onOpenWord: (word: string) => void = () => {};

  private onRevisionChanged(): void {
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

  private currentLibraryLabel(): string {
    const library = this.currentLibrary();
    return library ? library.name : this.t('Current', '当前');
  }

  // 当前词库内的单词集合，用于把统计限定在本词库
  private allowedKeys(): string[] {
    const library = this.currentLibrary();
    const keys: string[] = [];
    if (!library) {
      return keys;
    }
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        const key = normWord(spelling);
        if (!keys.includes(key)) {
          keys.push(key);
        }
      }
    }
    return keys;
  }

  private graduatedWords(): GraduatedWord[] {
    const user = this.user();
    if (!user) {
      return [];
    }
    const allowed = this.allowedKeys();
    return this.store.state.graduatedWords.filter((word: GraduatedWord) =>
      word.userId === user.id && word.graduated === 1 &&
        (allowed.length === 0 || allowed.includes(word.wordKey)));
  }

  private dueWords(): GraduatedWord[] {
    const user = this.user();
    if (!user) {
      return [];
    }
    const allowed = this.allowedKeys();
    const candidates = sortSpotCandidates(spotCandidates(this.store.state, user.id, Date.now()));
    return candidates.filter((word: GraduatedWord) =>
      allowed.length === 0 || allowed.includes(word.wordKey));
  }

  private buckets(): CheckBucket[] {
    const counts: number[] = [0, 0, 0, 0];
    for (const word of this.graduatedWords()) {
      counts[Math.min(3, word.checkCount)] += 1;
    }
    return [
      { label: this.t('0 times', '0 次'), count: counts[0] },
      { label: this.t('1 time', '1 次'), count: counts[1] },
      { label: this.t('2 times', '2 次'), count: counts[2] },
      { label: this.t('3+ times', '3 次及以上'), count: counts[3] }
    ];
  }

  private maxCount(): number {
    let max = 1;
    for (const bucket of this.buckets()) {
      if (bucket.count > max) {
        max = bucket.count;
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

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text(this.t('Spot check load', '抽查负载'))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.t(`${this.currentLibraryLabel()} · Graduated words and their spot-check load.`,
            `${this.currentLibraryLabel()} · 已毕业单词与抽查负载。`))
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
        } else if (this.graduatedWords().length === 0) {
          EmptyState({
            title: this.t('No graduated words yet', '还没有毕业的单词'),
            body: this.t('Finish the graduation days first, then come back to see the spot-check plan.',
              '先完成毕业所需的通过天数，再回来看看抽查计划。')
          })
        } else {
          Row() {
            this.stat(`${this.graduatedWords().length}`, this.t('Graduated', '已毕业'))
            Blank()
            this.stat(`${this.dueWords().length}`, this.t('Due today', '今日待抽查'))
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          Column({ space: 2 }) {
            SectionTitle({ title: this.t('By check count', '按抽查次数') })
            ForEach(this.buckets(), (bucket: CheckBucket) => {
              Row({ space: 10 }) {
                Text(bucket.label)
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .width(92)
                  .maxLines(1)
                Row() {
                  Row()
                    .width(this.barPercent(bucket.count))
                    .height(10)
                    .backgroundColor(bucket.count > 0 ? Palette.chartBar : Palette.chartTrack)
                    .borderRadius(5)
                }
                .layoutWeight(1)
                .height(10)
                .backgroundColor(Palette.chartTrack)
                .borderRadius(5)
                Text(`${bucket.count}`)
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width(26)
                  .textAlign(TextAlign.End)
              }
              .width('100%')
              .padding({ top: 5, bottom: 5 })
            }, (bucket: CheckBucket) => `bucket_${bucket.label}_${bucket.count}`)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          if (this.dueWords().length > 0) {
            Column({ space: 8 }) {
              SectionTitle({ title: this.t('Due for a spot check', '待抽查单词') })
              ForEach(this.dueWords(), (word: GraduatedWord, index: number) => {
                Row({ space: 10 }) {
                  Text(`${index + 1}`)
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .width(18)
                  Text(word.wordKey)
                    .fontSize(16)
                    .fontColor(Palette.primary)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .onClick(() => this.onOpenWord(word.wordKey))
                  Text(this.t(`checked ${word.checkCount}`, `已抽查 ${word.checkCount} 次`))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                }
                .width('100%')
                .padding(12)
                .backgroundColor(Palette.surface)
                .borderRadius(12)
              }, (word: GraduatedWord) => word.wordKey)
            }
            .width('100%')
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
  stat(value: string, label: string) {
    Column({ space: 4 }) {
      Text(value)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(label)
        .fontSize(11)
        .fontColor(Palette.sub)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}
