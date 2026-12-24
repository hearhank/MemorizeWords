import { AppStore } from '../data/AppStore';
import { PHONEMES } from '../data/PhonemeData';
import { UserProfile, Library } from '../model/Models';
import { userLibraries, masteredCount } from '../logic/Scheduler';
import { PHONEME_MAX_SCORE } from '../logic/PhonemePlan';
import { WORD_QUIZ_TYPES, effectiveDisabledTypes, quizTypeLabelEn, quizTypeLabelZh } from '../logic/Score';
import { FIRST_GRADUATE_LEVEL } from '../logic/Graduation';
import { Palette, SectionTitle } from '../common/Ui';
import { isChinese, tr } from '../common/I18n';

@Component
export struct ReportView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  onBack: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private user(): UserProfile | undefined {
    return this.store.activeUser();
  }

  private learnerName(): string {
    const user = this.user();
    return user ? user.name : 'User';
  }

  private totalWords(): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    let total = 0;
    for (const library of userLibraries(this.store.state, user.id)) {
      for (const unit of library.units) {
        total += unit.words.length;
      }
    }
    return total;
  }

  private masteredWords(): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    let total = 0;
    for (const library of userLibraries(this.store.state, user.id)) {
      for (const unit of library.units) {
        total += masteredCount(this.store.state, user.id, unit);
      }
    }
    return total;
  }

  private masteredSounds(): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    let count = 0;
    for (const info of PHONEMES) {
      if (this.store.phonemeScore(user.id, info.symbol) >= PHONEME_MAX_SCORE) {
        count += 1;
      }
    }
    return count;
  }

  private graduatedTotal(): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    let count = 0;
    for (const word of this.store.state.graduatedWords) {
      if (word.userId === user.id && word.graduated === 1) {
        count += 1;
      }
    }
    return count;
  }

  // 毕业次数分布：1 次（首次毕业）/ 2 次 / 3 次 / 4 次及以上
  // graduateCount 首次毕业置 2、每重新毕业 +1，所以毕业次数 = graduateCount - 1
  private graduationBuckets(): number[] {
    const user = this.user();
    const result: number[] = [0, 0, 0, 0];
    if (!user) {
      return result;
    }
    for (const word of this.store.state.graduatedWords) {
      if (word.userId !== user.id || word.graduated !== 1) {
        continue;
      }
      const level = word.graduateCount === undefined ? FIRST_GRADUATE_LEVEL : word.graduateCount;
      const times = Math.max(1, level - 1);
      result[Math.min(3, times - 1)] += 1;
    }
    return result;
  }

  // 题型通过进度：该题型已有通过日的词数 / 已进入学习的词数
  private typePassed(type: string): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    let count = 0;
    for (const score of this.store.state.typeScores) {
      if (score.userId === user.id && score.type === type && score.passDay !== '') {
        count += 1;
      }
    }
    return count;
  }

  private taughtWords(): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    const seen: string[] = [];
    for (const item of this.store.state.itemStates) {
      if (item.userId === user.id && !seen.includes(item.wordKey)) {
        seen.push(item.wordKey);
      }
    }
    for (const word of this.store.state.graduatedWords) {
      if (word.userId === user.id && !seen.includes(word.wordKey)) {
        seen.push(word.wordKey);
      }
    }
    return seen.length;
  }

  private enabledTypes(): string[] {
    const result: string[] = [];
    // 隐藏题型按用户存：用当前学习者解析，未设置时回退设备级默认
    const current = this.user();
    const disabled = effectiveDisabledTypes(this.store.state, current === undefined ? '' : current.id);
    for (const type of WORD_QUIZ_TYPES) {
      if (!disabled.includes(type)) {
        result.push(type);
      }
    }
    return result;
  }

  private typeLabel(type: string): string {
    return this.t(quizTypeLabelEn(type), quizTypeLabelZh(type));
  }

  private percent(value: number, total: number): number {
    if (total <= 0) {
      return 0;
    }
    return Math.min(100, Math.round(value / total * 100));
  }

  private week(): number[] {
    const user = this.user();
    return user ? this.store.weekSessions(user.id) : [0, 0, 0, 0, 0, 0, 0];
  }

  private streak(): number {
    const user = this.user();
    return user ? this.store.streak(user.id) : 0;
  }

  private barHeight(count: number): number {
    return count === 0 ? 5 : 10 + Math.min(count, 6) * 6;
  }

  private barColor(count: number): string {
    return count > 0 ? Palette.primary : Palette.primarySoft;
  }

  private monthDays(): number[] {
    const user = this.user();
    return user ? this.store.monthSessions(user.id) : [];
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
            Text(this.t('A quick look at progress for this user.', '查看这个用户的学习进展。'))
              .fontSize(12)
              .fontColor(Palette.sub)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          Row() {
            ReportStat({
              value: `${this.masteredWords()}/${this.totalWords()}`,
              label: this.t('Words graduated', '已毕业单词')
            })
            Blank()
            ReportStat({
              value: `${this.masteredSounds()}/${PHONEMES.length}`,
              label: this.t('Sounds at full score', '音标满分')
            })
            Blank()
            ReportStat({ value: `${this.streak()}`, label: this.t('Day streak', '连续天数') })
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
            SectionTitle({ title: this.t('Graduations', '毕业次数分布') })
            ForEach(this.graduationBuckets(), (count: number, index: number) => {
              Row({ space: 10 }) {
                Text(index >= 3 ? this.t('4+ times', '4 次及以上') : this.t(`${index + 1} time(s)`, `${index + 1} 次`))
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .width(92)
                Row() {
                  Row()
                    .width(`${this.percent(count, this.graduatedTotal())}%`)
                    .height(10)
                    .backgroundColor(count > 0 ? Palette.chartBar : Palette.chartTrack)
                    .borderRadius(5)
                }
                .layoutWeight(1)
                .height(10)
                .backgroundColor(Palette.chartTrack)
                .borderRadius(5)
                Text(`${count}`)
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width(26)
                  .textAlign(TextAlign.End)
              }
              .width('100%')
            }, (count: number, index: number) => `grad_${index}_${count}`)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Palette.surface)
          .borderRadius(16)

          Column({ space: 8 }) {
            SectionTitle({ title: this.t('Question type progress', '题型通过进度') })
            ForEach(this.enabledTypes(), (type: string) => {
              Row({ space: 10 }) {
                Text(this.typeLabel(type))
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .width(92)
                Row() {
                  Row()
                    .width(`${this.percent(this.typePassed(type), this.taughtWords())}%`)
                    .height(10)
                    .backgroundColor(this.typePassed(type) > 0 ? Palette.chartBar : Palette.chartTrack)
                    .borderRadius(5)
                }
                .layoutWeight(1)
                .height(10)
                .backgroundColor(Palette.chartTrack)
                .borderRadius(5)
                Text(`${this.typePassed(type)}`)
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width(26)
                  .textAlign(TextAlign.End)
              }
              .width('100%')
            }, (type: string) => type)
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
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  private libraries(): Library[] {
    const user = this.user();
    return user ? userLibraries(this.store.state, user.id) : [];
  }
}

// 一个统计格：值随状态变化，必须走 @Prop 传参（@Builder 按值传参不参与状态订阅）
@Component
struct ReportStat {
  @Prop value: string = '';
  @Prop label: string = '';

  build() {
    Column({ space: 4 }) {
      Text(this.value)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(this.label)
        .fontSize(10)
        .fontColor(Palette.sub)
    }
    .layoutWeight(1)
  }
}
