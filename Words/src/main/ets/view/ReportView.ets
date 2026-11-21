import { AppStore } from '../data/AppStore';
import { PHONEMES, PhonemeInfo } from '../data/PhonemeData';
import { ChildProfile, Library, ReviewState, SessionCard } from '../model/Models';
import { childLibraries, masteredCount } from '../logic/Scheduler';
import { Palette, SectionTitle } from '../common/Ui';
import { isChinese, tr } from '../common/I18n';

@Component
export struct ReportView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onBack: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private child(): ChildProfile | undefined {
    return this.store.activeChild();
  }

  private learnerName(): string {
    const child = this.child();
    return child ? child.name : 'Learner';
  }

  private totalWords(): number {
    const child = this.child();
    if (!child) {
      return 0;
    }
    let total = 0;
    for (const library of childLibraries(this.store.state, child.id)) {
      for (const unit of library.units) {
        total += unit.words.length;
      }
    }
    return total;
  }

  private masteredWords(): number {
    const child = this.child();
    if (!child) {
      return 0;
    }
    let total = 0;
    for (const library of childLibraries(this.store.state, child.id)) {
      for (const unit of library.units) {
        total += masteredCount(this.store.state, child.id, unit);
      }
    }
    return total;
  }

  private masteredSounds(): number {
    const child = this.child();
    if (!child) {
      return 0;
    }
    let count = 0;
    for (const info of PHONEMES) {
      const review: ReviewState | undefined = this.store.phonemeReview(child.id, info.symbol);
      if (review && review.mastered) {
        count += 1;
      }
    }
    return count;
  }

  private weak(): SessionCard[] {
    const child = this.child();
    return child ? this.store.weakCards(child.id, 12) : [];
  }

  private week(): number[] {
    const child = this.child();
    return child ? this.store.weekSessions(child.id) : [0, 0, 0, 0, 0, 0, 0];
  }

  private streak(): number {
    const child = this.child();
    return child ? this.store.streak(child.id) : 0;
  }

  private barHeight(count: number): number {
    return count === 0 ? 5 : 10 + Math.min(count, 6) * 6;
  }

  private barColor(count: number): string {
    return count > 0 ? Palette.primary : Palette.primarySoft;
  }

  private monthDays(): number[] {
    const child = this.child();
    return child ? this.store.monthSessions(child.id) : [];
  }

  private monthOffset(): number {
    const now = new Date();
    return (new Date(now.getFullYear(), now.getMonth(), 1).getDay() + 6) % 7;
  }

  private blankDays(): number[] {
    const result: number[] = [];
    for (let i = 0; i < this.monthOffset(); i++) {
      result.push(i);
    }
    return result;
  }

  private monthActive(): number {
    let count = 0;
    for (const sessions of this.monthDays()) {
      if (sessions > 0) {
        count += 1;
      }
    }
    return count;
  }

  private monthTotal(): number {
    let total = 0;
    for (const sessions of this.monthDays()) {
      total += sessions;
    }
    return total;
  }

  private heatColor(count: number): string {
    if (count <= 0) {
      return Palette.dark ? '#232C40' : '#F1F4FA';
    }
    if (count <= 2) {
      return Palette.dark ? '#2C3C60' : '#D8E4FF';
    }
    if (count <= 4) {
      return Palette.dark ? '#3F5C9E' : '#9AB6FF';
    }
    return Palette.primary;
  }

  private heatText(count: number): string {
    return count >= 3 ? Palette.onPrimary : Palette.sub;
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Progress report', '学习报告'))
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
        Column({ space: 16 }) {
          Column({ space: 4 }) {
            Text(this.learnerName())
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Text(this.t('A quick look at progress for this learner.', '查看这个孩子的学习进展。'))
              .fontSize(12)
              .fontColor(Palette.sub)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          Row() {
            this.stat(`${this.masteredWords()}/${this.totalWords()}`, this.t('Words mastered', '已掌握单词'))
            Blank()
            this.stat(`${this.masteredSounds()}/48`, this.t('Sounds mastered', '已掌握音标'))
            Blank()
            this.stat(`${this.streak()}`, this.t('Day streak', '连续天数'))
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          Column({ space: 8 }) {
            SectionTitle({ title: this.t('Last 7 days', '最近 7 天') })
            Row({ space: 6 }) {
              ForEach(this.week(), (count: number, index: number) => {
                Column({ space: 3 }) {
                  Column()
                    .width(18)
                    .height(this.barHeight(count))
                    .backgroundColor(this.barColor(count))
                    .borderRadius(4)
                  Text(`${count}`)
                    .fontSize(9)
                    .fontColor(Palette.sub)
                }
                .layoutWeight(1)
                .height(64)
                .justifyContent(FlexAlign.End)
              }, (count: number, index: number) => `${index}_${count}`)
            }
            .width('100%')
            Text(this.t('Sessions per day', '每天学习轮次'))
              .fontSize(10)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          Column({ space: 8 }) {
            SectionTitle({ title: this.t('This month', '本月') })
            Row() {
              ForEach(isChinese(this.store) ? ['一', '二', '三', '四', '五', '六', '日'] : ['M', 'T', 'W', 'T', 'F', 'S', 'S'], (label: string, index: number) => {
                Text(label)
                  .fontSize(9)
                  .fontColor(Palette.sub)
                  .textAlign(TextAlign.Center)
                  .layoutWeight(1)
              }, (label: string, index: number) => `${index}_${label}`)
            }
            .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.blankDays(), (blank: number) => {
                Column()
                  .width(34)
                  .height(30)
                  .margin(2)
              }, (blank: number, index: number) => `b${index}`)
              ForEach(this.monthDays(), (count: number, index: number) => {
                Column() {
                  Text(`${index + 1}`)
                    .fontSize(9)
                    .fontColor(this.heatText(count))
                }
                .width(34)
                .height(30)
                .margin(2)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(this.heatColor(count))
                .borderRadius(6)
              }, (count: number, index: number) => `${index}_${count}`)
            }
            .width('100%')

            Text(this.t(`${this.monthActive()} active days · ${this.monthTotal()} sessions this month`,
              `本月活跃 ${this.monthActive()} 天 · 共 ${this.monthTotal()} 轮`))
              .fontSize(10)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          Column({ space: 8 }) {
            SectionTitle({ title: this.t('Words to revisit', '需要回顾的词') })
            if (this.weak().length === 0) {
              Text(this.t('No weak words yet. Words answered with Again will appear here.',
                '暂时没有弱项词。评 Again 或答错的词会出现在这里。'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .width('100%')
            }
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.weak(), (card: SessionCard) => {
                Text(card.word)
                  .fontSize(13)
                  .fontColor(Palette.warning)
                  .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                  .backgroundColor(Palette.warningSoft)
                  .borderRadius(9)
                  .margin({ right: 6, bottom: 6 })
                  .onClick(() => this.onOpenWord(card.word))
              }, (card: SessionCard, index: number) => `${index}_${card.key}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          Column({ space: 8 }) {
            SectionTitle({ title: this.t('Libraries', '词库') })
            ForEach(this.libraries(), (library: Library) => {
              Row() {
                Text(library.name)
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Blank()
                Text(this.t(`${library.units.length} units`, `${library.units.length} 个单元`))
                  .fontSize(12)
                  .fontColor(Palette.sub)
              }
              .width('100%')
              .padding({ top: 6, bottom: 6 })
            }, (library: Library) => library.id)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)
        }
        .padding({ left: 20, right: 20, bottom: 28 })
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  stat(value: string, label: string) {
    Column({ space: 4 }) {
      Text(value)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(label)
        .fontSize(10)
        .fontColor(Palette.sub)
    }
    .layoutWeight(1)
  }

  private libraries(): Library[] {
    const child = this.child();
    return child ? childLibraries(this.store.state, child.id) : [];
  }
}
