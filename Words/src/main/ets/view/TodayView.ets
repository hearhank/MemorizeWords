import { AppStore } from '../data/AppStore';
import { Library, SessionCard, Unit } from '../model/Models';
import { masteredCount } from '../logic/Scheduler';
import { AppButton, EmptyState, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

@Component
export struct TodayView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onStudy: () => void = () => {};
  onPractice: () => void = () => {};
  onPracticeWeak: () => void = () => {};
  onOpenWords: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onToast: (message: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private soundsOnly(): boolean {
    const child = this.store.activeChild();
    if (!child) {
      return this.store.settings().studyMode === 'sounds';
    }
    const cfg = this.store.settingsFor(child.id);
    return cfg.studyMode === 'sounds' && !this.store.soundsComplete(child.id);
  }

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

  private week(): number[] {
    const child = this.store.activeChild();
    return child ? this.store.weekSessions(child.id) : [0, 0, 0, 0, 0, 0, 0];
  }

  private barHeight(count: number): number {
    if (count === 0) {
      return 5;
    }
    return 10 + Math.min(count, 6) * 6;
  }

  private barColor(count: number): string {
    return count > 0 ? Palette.primary : Palette.primarySoft;
  }

  private maxSessions(): number {
    const child = this.store.activeChild();
    if (!child) {
      return this.store.settings().maxSessionsPerDay;
    }
    return this.store.settingsFor(child.id).maxSessionsPerDay;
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
          Text(this.t(`Hi, ${this.childName()}`, `你好，${this.childName()}`))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.t('Learn a little every day, and the words will stay.',
            '每天学一点，单词就会留下来。'))
            .fontSize(13)
            .fontColor(Palette.sub)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        if (!this.hasLibrary()) {
          EmptyState({
            title: this.t('No word library yet', '还没有词库'),
            body: this.t('A parent can add a library in Settings: Settings > Word libraries.',
              '家长可以在设置 > 词库中添加词库。')
          })
          AppButton({ label: this.t('Go to Words', '去词库'), onTap: () => this.onOpenWords() })
        } else if (this.done()) {
          EmptyState({
            title: this.t('No more words to learn', '没有更多单词了'),
            body: this.t('Every word in your libraries is mastered. Import a new library to keep going.',
              '词库里的单词都已掌握。导入新词库可以继续学习。')
          })
          AppButton({
            label: this.t('Practice again', '再练一次'),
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
              this.stat(`${this.mastered()}/${this.total()}`, this.t('Mastered', '已掌握'))
              Blank()
              this.stat(`${this.due()}`, this.t('Due for review', '待复习'))
              Blank()
              this.stat(`${this.sessionsToday()}`, this.t('Sessions today', '今日轮次'))
            }
            .width('100%')

            Row({ space: 8 }) {
              Text(this.t(`${this.streak()} day streak`, `${this.streak()} 天连续`))
                .fontSize(11)
                .fontColor(Palette.primary)
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(9)
              if (this.soundsDue() > 0) {
                Text(this.t(`${this.soundsDue()} sounds due`, `${this.soundsDue()} 个音标待复习`))
                  .fontSize(11)
                  .fontColor(Palette.warning)
                  .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                  .backgroundColor(Palette.warningSoft)
                  .borderRadius(9)
              }
            }
            .width('100%')

            Column({ space: 6 }) {
              Row({ space: 6 }) {
                ForEach(this.week(), (count: number, index: number) => {
                  Column({ space: 3 }) {
                    Column()
                      .width(16)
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
              Text(this.t('Sessions in the last 7 days', '最近 7 天学习轮次'))
                .fontSize(10)
                .fontColor(Palette.sub)
                .width('100%')
            }
            .width('100%')
          }
          .width('100%')
          .padding(18)
          .backgroundColor(Palette.surface)
          .borderRadius(20)

          AppButton({
            label: this.soundsOnly() ? this.t('Study sounds', '学音标') : this.t('Study', '学习'),
            onTap: () => this.onStudy()
          })
          AppButton({
            label: this.t('Practice', '练习'),
            bg: Palette.primarySoft,
            fg: Palette.primary,
            onTap: () => this.onPractice()
          })

          if (this.weak().length > 0) {
            Column({ space: 8 }) {
              Text(this.t('Words to revisit', '需要回顾的词'))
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

            AppButton({
              label: this.t('Practice weak words', '练习弱项词'),
              bg: Palette.warningSoft,
              fg: Palette.warning,
              onTap: () => this.onPracticeWeak()
            })
          }

          Text(this.soundsOnly()
            ? this.t('Sounds first: finish all 48 sounds before words begin.',
              '音标优先：先把 48 个音标学完，再开始学单词。')
            : this.t('Mixed learning: words with sounds, about 7 : 3 per round.',
              '混合学习：单词和音标同时学，单词为主、音标为辅，比例约 7 : 3。'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .lineHeight(18)
        }

        Row({ space: 8 }) {
          Text(this.t('Memory curve', '记忆曲线'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
          Text(this.t('Every card returns when you are about to forget it.',
            '每张卡会在你快忘记时再次出现。'))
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
