import { AppStore } from '../data/AppStore';
import { PHONEMES, PHONEME_GROUPS, PhonemeInfo, displayPhoneme } from '../data/PhonemeData';
import { ReviewState } from '../model/Models';
import { Palette, SectionTitle } from '../common/Ui';

@Component
export struct SoundsView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onOpenSound: (symbol: string) => void = () => {};

  private masteredCount(): number {
    const child = this.store.activeChild();
    if (!child) {
      return 0;
    }
    let count = 0;
    for (const info of PHONEMES) {
      const review = this.store.phonemeReview(child.id, info.symbol);
      if (review && review.mastered) {
        count += 1;
      }
    }
    return count;
  }

  private groupItems(group: string): PhonemeInfo[] {
    return PHONEMES.filter((p: PhonemeInfo) => p.group === group);
  }

  private isMastered(symbol: string): boolean {
    const child = this.store.activeChild();
    if (!child) {
      return false;
    }
    const review: ReviewState | undefined = this.store.phonemeReview(child.id, symbol);
    return review !== undefined && review.mastered;
  }

  private hasProgress(symbol: string): boolean {
    const child = this.store.activeChild();
    if (!child) {
      return false;
    }
    return this.store.phonemeReview(child.id, symbol) !== undefined;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text('Sounds')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text('All 48 IPA sounds are open to every learner. Tap one to listen and practise.')
            .fontSize(13)
            .fontColor(Palette.sub)
            .lineHeight(19)
          Text(`${this.masteredCount()} of 48 sounds mastered`)
            .fontSize(12)
            .fontColor(Palette.primary)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        ForEach(PHONEME_GROUPS, (group: string) => {
          Column({ space: 10 }) {
            SectionTitle({ title: group })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.groupItems(group), (info: PhonemeInfo) => {
                Column({ space: 3 }) {
                  Text(displayPhoneme(info.symbol))
                    .fontSize(21)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.groupColor(info.group))
                    .decoration({ type: TextDecorationType.Underline, color: this.groupColor(info.group) })
                  Text(this.statusText(info.symbol))
                    .fontSize(9)
                    .fontColor(this.statusColor(info.symbol))
                }
                .width(70)
                .height(62)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.groupBg(info.group))
                .borderRadius(16)
                .border({ width: this.isMastered(info.symbol) ? 1.5 : 0, color: Palette.success })
                .margin({ right: 8, bottom: 8 })
                .onClick(() => this.onOpenSound(info.symbol))
              }, (info: PhonemeInfo) => info.symbol)
            }
            .width('100%')
          }
          .width('100%')
        })

        Text('Sounds are shared content. Progress is saved for the current learner.')
          .fontSize(12)
          .fontColor(Palette.sub)
          .padding({ top: 4, bottom: 24 })
      }
      .padding({ left: 20, right: 20 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  private groupBg(group: string): string {
    if (group === 'Short Vowels') {
      return '#FFF0E8';
    }
    if (group === 'Long Vowels') {
      return '#E9F1FF';
    }
    if (group === 'Diphthongs') {
      return '#FFF6DE';
    }
    return '#E7F7EF';
  }

  private groupColor(group: string): string {
    if (group === 'Short Vowels') {
      return '#C4501E';
    }
    if (group === 'Long Vowels') {
      return '#2F5FD0';
    }
    if (group === 'Diphthongs') {
      return '#A97400';
    }
    return '#1B8A5E';
  }

  private statusText(symbol: string): string {
    if (this.isMastered(symbol)) {
      return 'mastered';
    }
    if (this.hasProgress(symbol)) {
      return 'learning';
    }
    return 'new';
  }

  private statusColor(symbol: string): string {
    if (this.isMastered(symbol)) {
      return Palette.success;
    }
    if (this.hasProgress(symbol)) {
      return Palette.primary;
    }
    return Palette.sub;
  }
}
