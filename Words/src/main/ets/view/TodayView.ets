import { AppStore } from '../data/AppStore';
import { Library, SessionCard, Unit } from '../model/Models';
import { masteredCount } from '../logic/Scheduler';
import { AppButton, EmptyState, Palette } from '../common/Ui';

@Component
export struct TodayView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onStudy: () => void = () => {};
  onPractice: () => void = () => {};
  onOpenWords: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onToast: (message: string) => void = () => {};

  private childName(): string {
    const child = this.store.activeChild();
    return child ? child.name : 'Learner';
  }

  private libraryName(): string {
    const child = this.store.activeChild();
    if (!child) {
      return '';
    }
    const library = this.store.currentLibraryFor(child.id);
    return library ? library.name : '';
  }

  private unit(): Unit | undefined {
    const child = this.store.activeChild();
    if (!child) {
      return undefined;
    }
    return this.store.currentUnitFor(child.id);
  }

  private unitTitle(): string {
    const unit = this.unit();
    return unit ? unit.title : '';
  }

  private mastered(): number {
    const child = this.store.activeChild();
    const unit = this.unit();
    if (!child || !unit) {
      return 0;
    }
    return masteredCount(this.store.state, child.id, unit);
  }

  private total(): number {
    const unit = this.unit();
    return unit ? unit.words.length : 0;
  }

  private due(): number {
    const child = this.store.activeChild();
    return child ? this.store.dueCount(child.id) : 0;
  }

  private sessionsToday(): number {
    const child = this.store.activeChild();
    return child ? this.store.todaySessions(child.id) : 0;
  }

  private streak(): number {
    const child = this.store.activeChild();
    return child ? this.store.streak(child.id) : 0;
  }

  private soundsDue(): number {
    const child = this.store.activeChild();
    return child ? this.store.duePhonemeCount(child.id) : 0;
  }

  private weak(): SessionCard[] {
    const child = this.store.activeChild();
    return child ? this.store.weakCards(child.id, 6) : [];
  }

  private maxSessions(): number {
    return this.store.settings().maxSessionsPerDay;
  }

  private hasLibrary(): boolean {
    const child = this.store.activeChild();
    if (!child) {
      return false;
    }
    return this.store.state.libraries.some((l: Library) => l.childId === child.id);
  }

  private done(): boolean {
    const child = this.store.activeChild();
    return child ? this.store.allDoneFor(child.id) : false;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text(`Hi, ${this.childName()}`)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text('Learn a little every day, and the words will stay.')
            .fontSize(13)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        if (!this.hasLibrary()) {
          EmptyState({
            title: 'No word library yet',
            body: 'A parent can add a library in Settings: Settings > Word libraries.'
          })
          AppButton({ label: 'Go to Words', onTap: () => this.onOpenWords() })
        } else if (this.done()) {
          EmptyState({
            title: 'No more words to learn',
            body: 'Every word in your libraries is mastered. Import a new library to keep going.'
          })
          AppButton({
            label: 'Practice again',
            bg: Palette.primarySoft,
            fg: Palette.primary,
            onTap: () => this.onPractice()
          })
        } else {
          Column({ space: 14 }) {
            Row() {
              Column({ space: 4 }) {
                Text(this.libraryName())
                  .fontSize(12)
                  .fontColor(Palette.sub)
                Text(this.unitTitle())
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Palette.ink)
              }
              .alignItems(HorizontalAlign.Start)
              Blank()
              Text(`${this.sessionsToday()}/${this.maxSessions()}`)
                .fontSize(12)
                .fontColor(Palette.primary)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(10)
            }
            .width('100%')

            Progress({ value: this.mastered(), total: this.total() === 0 ? 1 : this.total(), type: ProgressType.Linear })
              .color(Palette.primary)
              .backgroundColor(Palette.primarySoft)
              .height(8)
              .width('100%')

            Row() {
              this.stat(`${this.mastered()}/${this.total()}`, 'Mastered')
              Blank()
              this.stat(`${this.due()}`, 'Due for review')
              Blank()
              this.stat(`${this.sessionsToday()}`, 'Sessions today')
            }
            .width('100%')

            Row({ space: 8 }) {
              Text(`${this.streak()} day streak`)
                .fontSize(11)
                .fontColor(Palette.primary)
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(9)
              if (this.soundsDue() > 0) {
                Text(`${this.soundsDue()} sounds due`)
                  .fontSize(11)
                  .fontColor(Palette.warning)
                  .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                  .backgroundColor(Palette.warningSoft)
                  .borderRadius(9)
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(18)
          .backgroundColor(Palette.surface)
          .borderRadius(20)

          AppButton({ label: 'Study', onTap: () => this.onStudy() })
          AppButton({
            label: 'Practice',
            bg: Palette.primarySoft,
            fg: Palette.primary,
            onTap: () => this.onPractice()
          })

          if (this.weak().length > 0) {
            Column({ space: 8 }) {
              Text('Words to revisit')
                .fontSize(13)
                .fontColor(Palette.sub)
                .width('100%')
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.weak(), (card: SessionCard) => {
                  Text(card.word)
                    .fontSize(13)
                    .fontColor(Palette.primary)
                    .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                    .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                    .backgroundColor(Palette.primarySoft)
                    .borderRadius(9)
                    .margin({ right: 6, bottom: 6 })
                    .onClick(() => this.onOpenWord(card.word))
                }, (card: SessionCard, index: number) => `${index}_${card.key}`)
              }
              .width('100%')
            }
            .width('100%')
          }

          Text('Today the first round is new words. Later rounds mix new words with review.')
            .fontSize(12)
            .fontColor(Palette.sub)
            .lineHeight(18)
        }

        Row({ space: 8 }) {
          Text('Memory curve')
            .fontSize(12)
            .fontColor(Palette.primary)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
          Text('Every card returns when you are about to forget it.')
            .fontSize(12)
            .fontColor(Palette.sub)
        }
        .width('100%')
        .padding({ top: 4, bottom: 24 })
      }
      .padding({ left: 20, right: 20, top: 8 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  stat(value: string, label: string) {
    Column({ space: 3 }) {
      Text(value)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(label)
        .fontSize(11)
        .fontColor(Palette.sub)
    }
    .alignItems(HorizontalAlign.Start)
  }
}
