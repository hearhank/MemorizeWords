import { AppStore } from '../data/AppStore';
import { ChildProfile, Library, SessionCard, recallSecondsOf, ttsPersonOf, ttsRateOf } from '../model/Models';
import { TtsService, TtsVoice } from '../service/TtsService';
import { masteredCount } from '../logic/Scheduler';
import { AppButton, Chip, EmptyState, Palette, Tag } from '../common/Ui';
import { tr } from '../common/I18n';

const RECALL_OPTIONS: number[] = [10, 20, 30, 45, 60];
const TTS_RATE_OPTIONS: number[] = [0.7, 0.8, 0.9, 1.0, 1.1, 1.2];

@Component
export struct ChildView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onBack: () => void = () => {};
  onSwitch: (childId: string) => void = () => {};
  onOpenLibrary: (libraryId: string) => void = () => {};
  onStartWeakStudy: () => void = () => {};
  onChange: () => void = () => {};
  @State ttsVoices: TtsVoice[] = [];
  // 本地镜像，点击后立即刷新选中样式，不依赖重新进入页面
  @State recallValue: number = 30;
  @State ttsRateValue: number = 0.9;
  @State ttsPersonValue: number = 0;

  aboutToAppear(): void {
    this.recallValue = recallSecondsOf(this.child());
    this.ttsRateValue = ttsRateOf(this.child());
    this.ttsPersonValue = ttsPersonOf(this.child());
    TtsService.englishVoices().then((voices: TtsVoice[]) => {
      this.ttsVoices = voices;
    });
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private children(): ChildProfile[] {
    return this.store.state.children;
  }

  private child(): ChildProfile | undefined {
    return this.store.activeChild();
  }

  // 弱项词：按弱项分从高到低排序，最多展示前 10 个
  private weak(): SessionCard[] {
    const child = this.child();
    return child ? this.store.weakCards(child.id, 10) : [];
  }

  private libraries(): Library[] {
    const child = this.child();
    if (!child) {
      return [];
    }
    return this.store.state.libraries.filter((l: Library) => l.childId === child.id);
  }

  private wordCount(library: Library): number {
    let count = 0;
    for (const unit of library.units) {
      count += unit.words.length;
    }
    return count;
  }

  private mastered(library: Library): number {
    const child = this.child();
    if (!child) {
      return 0;
    }
    let count = 0;
    for (const unit of library.units) {
      count += masteredCount(this.store.state, child.id, unit);
    }
    return count;
  }

  private isCurrentChild(child: ChildProfile): boolean {
    const active = this.child();
    return active !== undefined && active.id === child.id;
  }

  private recallSeconds(): number {
    return this.recallValue;
  }

  private setRecall(seconds: number): void {
    const child = this.child();
    if (!child) {
      return;
    }
    this.recallValue = seconds;
    this.store.updateRecallSeconds(child.id, seconds).then(() => this.onChange());
  }

  private ttsRate(): number {
    return this.ttsRateValue;
  }

  private ttsPerson(): number {
    return this.ttsPersonValue;
  }

  private setTtsRate(rate: number): void {
    const child = this.child();
    if (!child) {
      return;
    }
    this.ttsRateValue = rate;
    const person = this.ttsPersonValue;
    this.store.updateTtsSettings(child.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  private setTtsVoice(person: number): void {
    const child = this.child();
    if (!child) {
      return;
    }
    this.ttsPersonValue = person;
    const rate = this.ttsRateValue;
    this.store.updateTtsSettings(child.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  private previewVoice(): void {
    TtsService.get().configure(this.ttsRate(), this.ttsPerson());
    TtsService.get().speak('Hello, this is your reading voice.');
  }

  private isPinned(key: string): boolean {
    const child = this.child();
    return child !== undefined && this.store.isPinned(child.id, key);
  }

  private togglePin(key: string): void {
    const child = this.child();
    if (!child) {
      return;
    }
    this.store.togglePinned(child.id, key);
    this.onChange();
  }

  private isCurrent(library: Library): boolean {
    const child = this.child();
    if (!child) {
      return false;
    }
    const current = this.store.currentLibraryFor(child.id);
    return current !== undefined && current.id === library.id;
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Users', '用户'))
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
          Column({ space: 8 }) {
            Text(this.t('Switch user', '切换用户'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .width('100%')
            ForEach(this.children(), (child: ChildProfile) => {
              Row({ space: 8 }) {
                Text(child.name)
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                if (this.isCurrentChild(child)) {
                  Tag({ label: this.t('Current', '当前'), bg: Palette.primarySoft, fg: Palette.primary })
                }
                Blank()
              }
              .width('100%')
              .padding(16)
              .backgroundColor(Palette.surface)
              .borderRadius(16)
              .onClick(() => this.onSwitch(child.id))
            }, (child: ChildProfile) => child.id)
          }
          .width('100%')

          Column({ space: 10 }) {
            Row() {
              Text(this.t('Recall break', '闭眼回想'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(`${this.recallSeconds()}s`)
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Text(this.t('After learning, a countdown asks the child to close eyes and recall before practice.',
              '学完后倒计时提示闭眼回想，结束后再进入练习。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(RECALL_OPTIONS, (seconds: number) => {
                Column() {
                  Chip({
                    label: `${seconds}s`,
                    active: this.recallSeconds() === seconds,
                    onTap: () => this.setRecall(seconds)
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (seconds: number) => `recall_${this.recallSeconds()}_${seconds}`)
            }
            .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            Row() {
              Text(this.t('Reading voice', '朗读声音'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(`${this.ttsRate().toFixed(1)}x`)
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Text(this.t('Applies to word and example speech. Phoneme recordings keep their original speed.',
              '作用于单词和例句朗读，音标录音保持原始速度。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(TTS_RATE_OPTIONS, (rate: number) => {
                Column() {
                  Chip({
                    label: `${rate.toFixed(1)}x`,
                    active: Math.abs(this.ttsRate() - rate) < 0.01,
                    onTap: () => this.setTtsRate(rate)
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (rate: number) => `tts_rate_${this.ttsRate().toFixed(1)}_${rate}`)
            }
            .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              Column() {
                Chip({
                  label: this.t('Auto', '自动'),
                  active: this.ttsPerson() === 0,
                  onTap: () => this.setTtsVoice(0)
                })
              }
              .margin({ right: 8, bottom: 6 })

              ForEach(this.ttsVoices, (voice: TtsVoice) => {
                Column() {
                  Chip({
                    label: voice.label,
                    active: this.ttsPerson() === voice.person,
                    onTap: () => this.setTtsVoice(voice.person)
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (voice: TtsVoice) => `tts_voice_${this.ttsPerson()}_${voice.person}`)
            }
            .width('100%')

            Row() {
              Text(this.t('Listen', '试听'))
                .fontSize(13)
                .fontColor(Palette.primary)
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(10)
                .onClick(() => this.previewVoice())
            }
            .width('100%')
          }
          .width('100%')

          Column({ space: 8 }) {
            Row() {
              Text(this.t('Weak words', '弱项学习'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(`${this.weak().length}/10`)
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            if (this.weak().length === 0) {
              Text(this.t('No weak words yet. Words answered with Again or wrong will appear here.',
                '暂无弱项词。评 Again 或答错的词会出现在这里。'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .lineHeight(18)
                .width('100%')
            } else {
              Text(this.t('Sorted by weakness, up to 10 shown. Study them as many times as you like.',
                '按弱项程度排序，最多展示 10 个，可无限次学习。'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .lineHeight(16)
                .width('100%')

              ForEach(this.weak(), (card: SessionCard, index: number) => {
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
                    if (card.ipa.length > 0) {
                      Text(card.ipa)
                        .fontSize(12)
                        .fontColor(Palette.sub)
                    }
                  }
                  .alignItems(HorizontalAlign.Start)
                  Blank()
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
              }, (card: SessionCard, index: number) =>
                `${index}_${card.key}_${this.isPinned(card.key) ? 1 : 0}`)

              AppButton({
                label: this.t('Study these weak words', '学习这些弱项词'),
                onTap: () => this.onStartWeakStudy()
              })
            }
          }
          .width('100%')

          Column({ space: 8 }) {
            Text(this.t('Word libraries', '词库'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .width('100%')
            if (this.libraries().length === 0) {
              EmptyState({
                title: this.t('No word library yet', '还没有词库'),
                body: this.t('A parent can add a library in Settings: Settings > Word libraries.',
                  '家长可以在设置 > 词库中添加词库。')
              })
            } else {
              ForEach(this.libraries(), (library: Library) => {
                Column({ space: 10 }) {
                  Row({ space: 8 }) {
                    Column({ space: 3 }) {
                      Text(library.name)
                        .fontSize(18)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(Palette.ink)
                      Text(this.t(`${library.units.length} units · ${this.wordCount(library)} words`,
                        `${library.units.length} 个单元 · ${this.wordCount(library)} 个词`))
                        .fontSize(12)
                        .fontColor(Palette.sub)
                    }
                    .alignItems(HorizontalAlign.Start)
                    if (this.isCurrent(library)) {
                      Tag({ label: this.t('Current', '当前'), bg: Palette.primarySoft, fg: Palette.primary })
                    }
                    Blank()
                    Text(this.t('Open', '打开'))
                      .fontSize(13)
                      .fontColor(Palette.primary)
                  }
                  .width('100%')

                  Progress({
                    value: this.mastered(library),
                    total: this.wordCount(library) === 0 ? 1 : this.wordCount(library),
                    type: ProgressType.Linear
                  })
                    .color(Palette.primary)
                    .backgroundColor(Palette.primarySoft)
                    .height(6)
                    .width('100%')

                  Text(this.t(`${this.mastered(library)} mastered`, `已掌握 ${this.mastered(library)} 个`))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .width('100%')
                }
                .width('100%')
                .padding(16)
                .backgroundColor(Palette.surface)
                .borderRadius(16)
                .onClick(() => this.onOpenLibrary(library.id))
              }, (library: Library) => library.id)
            }
          }
          .width('100%')
        }
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
