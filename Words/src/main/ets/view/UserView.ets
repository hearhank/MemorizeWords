import { AppStore } from '../data/AppStore';
import { UserProfile, ItemKind, Library, SessionCard, recallSecondsOf, ttsPersonOf, ttsRateOf } from '../model/Models';
import { TtsService, TtsVoice } from '../service/TtsService';
import { masteredCount } from '../logic/Scheduler';
import { Chip, EmptyState, Palette, SpeakerButton, Tag } from '../common/Ui';
import { tr } from '../common/I18n';

const RECALL_OPTIONS: number[] = [10, 20, 30, 45, 60];
const TTS_RATE_OPTIONS: number[] = [0.7, 0.8, 0.9, 1.0, 1.1, 1.2];

@Component
export struct UserView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onSwitch: (userId: string) => void = () => {};
  onOpenLibrary: (libraryId: string) => void = () => {};
  onStartPinnedStudy: (keys: string[]) => void = () => {};
  onChange: () => void = () => {};
  @State ttsVoices: TtsVoice[] = [];
  // 收藏夹词表，pin 后立即刷新，不依赖重新进入页面
  @State pinnedKeys: string[] = [];
  // 本地镜像，点击后立即刷新选中样式，不依赖重新进入页面
  @State recallValue: number = 30;
  @State ttsRateValue: number = 0.9;
  @State ttsPersonValue: number = 0;

  aboutToAppear(): void {
    this.recallValue = recallSecondsOf(this.user());
    this.ttsRateValue = ttsRateOf(this.user());
    this.ttsPersonValue = ttsPersonOf(this.user());
    this.pinnedKeys = this.pinnedSnapshot();
    TtsService.englishVoices().then((voices: TtsVoice[]) => {
      this.ttsVoices = voices;
    });
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private users(): UserProfile[] {
    return this.store.state.users;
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

  private wordCount(library: Library): number {
    let count = 0;
    for (const unit of library.units) {
      count += unit.words.length;
    }
    return count;
  }

  private mastered(library: Library): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    let count = 0;
    for (const unit of library.units) {
      count += masteredCount(this.store.state, user.id, unit);
    }
    return count;
  }

  private isCurrentUser(user: UserProfile): boolean {
    const active = this.user();
    return active !== undefined && active.id === user.id;
  }

  private recallSeconds(): number {
    return this.recallValue;
  }

  private setRecall(seconds: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.recallValue = seconds;
    this.store.updateRecallSeconds(user.id, seconds).then(() => this.onChange());
  }

  private ttsRate(): number {
    return this.ttsRateValue;
  }

  private ttsPerson(): number {
    return this.ttsPersonValue;
  }

  private setTtsRate(rate: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.ttsRateValue = rate;
    const person = this.ttsPersonValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  private setTtsVoice(person: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    this.ttsPersonValue = person;
    const rate = this.ttsRateValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  private previewVoice(): void {
    TtsService.get().configure(this.ttsRate(), this.ttsPerson());
    TtsService.get().speak('Hello, this is your reading voice.');
  }

  // 收藏夹：按收藏顺序展示用户固定过的单词
  private pinnedSnapshot(): string[] {
    const user = this.user();
    return user ? this.store.pinnedWords(user.id) : [];
  }

  private pinCard(key: string): SessionCard | undefined {
    return this.store.cardFor(ItemKind.WORD, key);
  }

  private pinWord(key: string): string {
    const card = this.pinCard(key);
    return card ? card.word : key;
  }

  private pinIpa(key: string): string {
    const card = this.pinCard(key);
    return card ? card.ipa : '';
  }

  private pinMeaning(key: string): string {
    const card = this.pinCard(key);
    return card ? card.meaning : '';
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

  // 从第 index 个收藏词开始，取“每轮学习个数”那么多词进入学习
  private startPinnedFrom(index: number): void {
    const user = this.user();
    if (!user) {
      return;
    }
    const perRound = this.store.settingsFor(user.id).wordsPerSession;
    const limit = perRound > 0 ? perRound : this.pinnedKeys.length;
    const keys = this.pinnedKeys.slice(index, index + limit);
    if (keys.length > 0) {
      this.onStartPinnedStudy(keys);
    }
  }

  private isCurrent(library: Library): boolean {
    const user = this.user();
    if (!user) {
      return false;
    }
    const current = this.store.currentLibraryFor(user.id);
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
            ForEach(this.users(), (user: UserProfile) => {
              Row({ space: 8 }) {
                Text(user.name)
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                if (this.isCurrentUser(user)) {
                  Tag({ label: this.t('Current', '当前'), bg: Palette.primarySoft, fg: Palette.primary })
                }
                Blank()
              }
              .width('100%')
              .padding(16)
              .backgroundColor(Palette.surface)
              .borderRadius(16)
              .onClick(() => this.onSwitch(user.id))
            }, (user: UserProfile) => user.id)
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

            Text(this.t('After learning, a countdown asks the user to close eyes and recall before practice.',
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
              SpeakerButton({
                canPlay: !this.audioBusy,
                diameter: 38,
                onTap: () => this.previewVoice()
              })
            }
            .width('100%')
          }
          .width('100%')

          Column({ space: 8 }) {
            Row() {
              Text(this.t('Favorites', '收藏夹'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(`${this.pinnedKeys.length}`)
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            if (this.pinnedKeys.length === 0) {
              Text(this.t('No favorites yet. Tap the star beside a weak word to add it here.',
                '暂无收藏。点弱项词旁的星标即可收藏到这里。'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .lineHeight(18)
                .width('100%')
            } else {
              Text(this.t('Tap a word to study it and the next words, up to the per-round setting.',
                '点任意单词，从它开始学习后面的单词，最多到设置的每轮数量。'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .lineHeight(16)
                .width('100%')

              ForEach(this.pinnedKeys, (key: string, index: number) => {
                Row({ space: 10 }) {
                  Column({ space: 2 }) {
                    Text(this.pinWord(key))
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(Palette.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    if (this.pinIpa(key).length > 0) {
                      Text(this.pinIpa(key))
                        .fontSize(12)
                        .fontColor(Palette.sub)
                    }
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  .onClick(() => this.startPinnedFrom(index))
                  Text(this.pinMeaning(key))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: '40%' })
                    .onClick(() => this.startPinnedFrom(index))
                  Text(this.isPinned(key) ? '★' : '☆')
                    .fontSize(18)
                    .fontColor(this.isPinned(key) ? Palette.primary : Palette.sub)
                    .padding({ left: 6, right: 6 })
                    .onClick(() => this.togglePin(key))
                }
                .width('100%')
                .padding(12)
                .backgroundColor(Palette.surface)
                .borderRadius(12)
              }, (key: string) => key)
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
