import { AppStore } from '../data/AppStore';
import { displayUkIpa, displayUsIpa } from '../data/PhonemeData';
import { CardTarget, DictEntry, ItemKind, SessionCard, accentOf, normWord } from '../model/Models';
import { findEntry } from '../logic/Scheduler';
import { SHAPE_ALL, SHAPE_FILTERS, SHAPE_OTHER, PhonicsWord, allPhonicsWords, filterPhonics,
  phonicsTaskWords } from '../logic/Phonics';
import { PHONICS_SCORE_MAX, phonicsProgressOf, phonicsScoreOf } from '../logic/PhonicsScore';
import { PhonicsDrill } from './PhonicsDrill';
import { StudyView } from './StudyView';
import { AudioFacade } from '../service/AudioFacade';
import { wordAudioFile } from '../data/WordAudioFiles';
import { Palette, SpeakerButton } from '../common/Ui';
import { tr } from '../common/I18n';
import { common } from '@kit.AbilityKit';

// 自然拼读：顶部固定标题与结构过滤条，下面按记录页的行样式上下滑动浏览；
// 点单词行复用卡片栈翻看，「开始练习」进入独立的听音练习（只写拼读分数，不占轮次）
@Component
export struct PhonicsView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onEditWord: (word: string) => void = () => {};
  // 复用卡片栈：把当前筛选结果整批交给 Index 打开，支持逐张翻看
  onOpenCards: (items: CardTarget[], index: number) => void = () => {};

  @State shape: string = SHAPE_ALL;
  @State words: PhonicsWord[] = [];
  // list = 列表，study = 学习卡，practice = 听音练习
  @State phase: string = 'list';
  @State taskWords: PhonicsWord[] = [];
  @State optionPool: PhonicsWord[] = [];

  // 词库索引：220 行逐个查库太慢，进页时建一次 Map
  private dict: Map<string, DictEntry> = new Map();

  aboutToAppear(): void {
    this.words = allPhonicsWords();
    const map: Map<string, DictEntry> = new Map();
    for (const entry of this.store.state.dictionary) {
      const key: string = entry.word.toLowerCase();
      if (!map.has(key)) {
        map.set(key, entry);
      }
    }
    this.dict = map;
  }

  aboutToDisappear(): void {
    if (this.phase === 'study') {
      this.store.clearPhonicsSession();
    }
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private visible(): PhonicsWord[] {
    return filterPhonics(this.words, this.shape);
  }

  private userId(): string {
    const user = this.store.activeUser();
    return user === undefined ? '' : user.id;
  }

  private scoreOf(word: string): number {
    return phonicsScoreOf(this.store.state, this.userId(), word);
  }

  private pendingWords(): PhonicsWord[] {
    return phonicsTaskWords(this.store.state, this.userId(), this.words, this.shape);
  }

  private progressWidth(word: string): string {
    return `${Math.round(phonicsProgressOf(this.scoreOf(word)) * 100)}%`;
  }

  private progressText(word: string): string {
    const score: number = this.scoreOf(word);
    if (score >= PHONICS_SCORE_MAX) {
      return this.t('Mastered', '已掌握');
    }
    return `${score}/100`;
  }

  private startTask(): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    const candidates: PhonicsWord[] = this.pendingWords();
    if (candidates.length === 0) {
      return;
    }
    const cards: SessionCard[] = [];
    for (const item of candidates) {
      const key: string = normWord(item.word);
      const card: SessionCard | undefined = this.store.cardFor(ItemKind.WORD, key);
      if (card !== undefined) {
        cards.push(card);
      } else {
        cards.push({ kind: ItemKind.WORD, key: key, word: item.word, ipa: '', pos: '', meaning: '' });
      }
    }
    const count: number = this.store.startPhonicsStudy(user.id, cards);
    if (count <= 0) {
      return;
    }
    const visible: PhonicsWord[] = this.visible();
    this.taskWords = candidates;
    this.optionPool = visible.length >= 4 ? visible : this.words;
    this.phase = 'study';
  }

  private ipaText(word: string): string {
    const entry: DictEntry | undefined = this.dict.get(normWord(word).toLowerCase());
    const found: DictEntry | undefined = entry === undefined ? findEntry(this.store.state, normWord(word)) : entry;
    if (found === undefined) {
      return '';
    }
    if (accentOf(this.store.settings().ipaAccent) === 'us') {
      return displayUsIpa(found.ipaUs, found.ipa);
    }
    return displayUkIpa(found.ipa);
  }

  private sourceOf(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.store.settings().ipaAccent);
  }

  private speak(word: string): void {
    if (this.audioBusy) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.Context;
    const file = wordAudioFile(context, word, this.store.settings().ipaAccent);
    if (file.length > 0) {
      AudioFacade.playRawFile(context, file);
      return;
    }
    AudioFacade.playWord(context, word, this.store.settings().ipaAccent);
  }

  // 把当前筛选结果整批交给卡片栈，从 index 开始翻看
  private openCards(index: number): void {
    const list: PhonicsWord[] = this.visible();
    if (list.length === 0) {
      return;
    }
    const targets: CardTarget[] = [];
    for (const item of list) {
      targets.push({ kind: ItemKind.WORD, key: normWord(item.word) });
    }
    this.onOpenCards(targets, index);
  }

  @Builder
  filters() {
    Column({ space: 8 }) {
      Scroll() {
        Row() {
          PhonicsChip({
            label: this.t('All', '全部'),
            active: this.shape === SHAPE_ALL,
            onTap: () => {
              this.shape = SHAPE_ALL;
            }
          })
          ForEach(SHAPE_FILTERS, (key: string) => {
            PhonicsChip({
              label: key === SHAPE_OTHER ? this.t('Other', '其它') : key,
              active: this.shape === key,
              onTap: () => {
                this.shape = key;
              }
            })
          }, (key: string) => `sh${key}_${this.shape === key ? 1 : 0}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 8 })
  }

  // 行样式与记录页一致：左列「单词 + 音标 / 结构」，右侧发声按钮
  @Builder
  row(item: PhonicsWord, index: number) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Text(item.word)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.ipaText(item.word).length > 0) {
            Text(this.ipaText(item.word))
              .fontSize(12)
              .fontColor(Palette.sub)
          }
        }
        Text(item.shape)
          .fontSize(11)
          .fontColor(Palette.sub)
        Row({ space: 8 }) {
          Row() {
            Row()
              .width(this.progressWidth(item.word))
              .height(4)
              .backgroundColor(Palette.primary)
              .borderRadius(2)
          }
          .width(120)
          .height(4)
          .backgroundColor(Palette.line)
          .borderRadius(2)
          .alignItems(VerticalAlign.Center)
          Text(this.progressText(item.word))
            .fontSize(11)
            .fontColor(this.scoreOf(item.word) >= PHONICS_SCORE_MAX ? Palette.success
              : (this.scoreOf(item.word) < 0 ? Palette.danger : Palette.sub))
            .maxLines(1)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => this.openCards(index))

      SpeakerButton({
        canPlay: !this.audioBusy,
        diameter: 30,
        source: this.sourceOf(item.word),
        accent: accentOf(this.store.settings().ipaAccent),
        playKey: AudioFacade.playKeyWord(item.word, this.store.settings().ipaAccent),
        onTap: () => this.speak(item.word)
      })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      if (this.phase === 'study') {
        StudyView({
          phonics: true,
          onExit: () => {
            this.store.clearPhonicsSession();
            this.phase = 'list';
          },
          onDone: () => {
            this.phase = 'practice';
          },
          onEditWord: (word: string) => this.onEditWord(word)
        })
      } else if (this.phase === 'practice') {
        PhonicsDrill({
          words: this.taskWords,
          optionPool: this.optionPool,
          onEditWord: (word: string) => this.onEditWord(word),
          onExit: () => {
            this.store.clearPhonicsSession();
            this.phase = 'list';
            this.taskWords = [];
            this.optionPool = [];
          }
        })
      } else {
        Row() {
          Text(this.t('Back', '返回'))
            .fontSize(15)
            .fontColor(Palette.primary)
            .onClick(() => this.onBack())
          Text(this.t('Phonics', '自然拼读'))
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
          Text(this.t('Start', '开始练习'))
            .fontSize(15)
            .fontColor(this.pendingWords().length > 0 ? Palette.primary : Palette.sub)
            .onClick(() => {
              if (this.pendingWords().length > 0) {
                this.startTask();
              }
            })
        }
        .width('100%')
        .height(48)
        .padding({ left: 16, right: 16 })
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)

        Text(this.t(`${this.visible().length} words`, `共 ${this.visible().length} 个词`))
          .fontSize(13)
          .fontColor(Palette.sub)
          .width('100%')
          .padding({ left: 16, right: 16 })

        this.filters()

        List() {
          ForEach(this.visible(), (item: PhonicsWord, index: number) => {
            ListItem() {
              this.row(item, index)
            }
          }, (item: PhonicsWord) => `w${item.word}`)
        }
        .layoutWeight(1)
        .width('100%')
        .divider({ strokeWidth: 0.5, color: Palette.line })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}

// 过滤按钮单独拆成组件：@Prop 才能跟着父组件状态刷新。
// 直接用 @Builder 传 active 是「按值传递」，状态变了按钮外观不会更新
@Component
struct PhonicsChip {
  @Prop label: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.label)
      .fontSize(12)
      .fontColor(this.active ? Palette.primary : Palette.sub)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .margin({ right: 8 })
      .borderRadius(8)
      .backgroundColor(this.active ? Palette.primarySoft : Palette.surface)
      .onClick(() => this.onTap())
  }
}
