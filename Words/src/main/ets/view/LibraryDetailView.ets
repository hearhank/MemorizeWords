import { AppStore } from '../data/AppStore';
import { UserProfile, Cursor, Library, Unit, meaningText } from '../model/Models';
import { findEntry, masteredCount } from '../logic/Scheduler';
import { Palette, Tag } from '../common/Ui';
import { tr } from '../common/I18n';
import { OnlineLookup } from '../service/OnlineLookup';

@Component
export struct LibraryDetailView {
  store: AppStore = AppStore.get();
  // 在线查词是否可用：关闭时不提供「添加词条」入口。
  // 每次使用时求值，不在首帧固化：切到「仅本地功能」后不必重进页面
  private onlineAvailable(): boolean {
    return OnlineLookup.available();
  }
  @StorageProp('stateRev') revision: number = 0;
  libraryId: string = '';
  onBack: () => void = () => {};
  onOpenUnit: (libraryId: string, unitId: string) => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onAddWord: (word: string) => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};
  @StorageLink('libraryQuery') query: string = '';

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private library(): Library | undefined {
    return this.store.state.libraries.find((l: Library) => l.id === this.libraryId);
  }

  private libraryName(): string {
    const library = this.library();
    return library ? library.name : 'Library';
  }

  private units(): Unit[] {
    const library = this.library();
    return library ? library.units : [];
  }

  private user(): UserProfile | undefined {
    return this.store.activeUser();
  }

  private currentUnitId(): string {
    const user = this.user();
    if (!user) {
      return '';
    }
    // 光标每个用户只有一份：只在本词库上标「当前」，不要在别的库里误标
    const cursor = this.store.state.cursors.find((c: Cursor) =>
      c.userId === user.id && c.libraryId === this.libraryId);
    return cursor ? cursor.unitId : '';
  }

  private missingInUnit(unit: Unit): number {
    let count = 0;
    for (const spelling of unit.words) {
      if (!findEntry(this.store.state, spelling)) {
        count += 1;
      }
    }
    return count;
  }

  private mastered(unit: Unit): number {
    const user = this.user();
    if (!user) {
      return 0;
    }
    return masteredCount(this.store.state, user.id, unit);
  }

  private results(): string[] {
    const query = this.query.trim().toLowerCase();
    if (query.length === 0) {
      return [];
    }
    const found: string[] = [];
    for (const unit of this.units()) {
      for (const spelling of unit.words) {
        if (found.length >= 30) {
          return found;
        }
        if (spelling.toLowerCase().includes(query) && !found.includes(spelling)) {
          found.push(spelling);
        }
      }
    }
    return found;
  }

  private wordMeaning(word: string): string {
    const entry = findEntry(this.store.state, word);
    return entry ? meaningText(entry) : this.t('Not in dictionary yet', '词典中还没有这个词');
  }

  private hasEntry(word: string): boolean {
    return findEntry(this.store.state, word) !== undefined;
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.libraryName())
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
        Column({ space: 12 }) {
          TextInput({ placeholder: this.t('Search words in this library', '在这个词库中搜索单词'), text: this.query })
            .constraintSize({ minHeight: 44 })
            .borderRadius(12)
            .backgroundColor(Palette.surface)
            .padding({ left: 14, right: 14 })
            .onChange((value: string) => {
              this.query = value;
            })

          if (this.query.trim().length > 0) {
            if (this.results().length === 0) {
              Text(this.t('No words match this search.', '没有匹配的单词。'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .width('100%')
            }
            ForEach(this.results(), (word: string) => {
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(word)
                    .fontSize(15)
                    .fontColor(this.hasEntry(word) ? Palette.primary : Palette.warning)
                    .decoration({
                      type: this.hasEntry(word) ? TextDecorationType.Underline : TextDecorationType.None,
                      color: Palette.primary
                    })
                  Text(this.wordMeaning(word))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (this.hasEntry(word)) {
                  Text(this.t('Open', '打开'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                } else {
                  if (this.onlineAvailable()) {
                    Text(this.t('Add entry', '添加词条'))
                      .fontSize(12)
                      .fontColor(Palette.warning)
                  }
                }
              }
              .width('100%')
              .padding(12)
              .backgroundColor(Palette.surface)
              .borderRadius(12)
              .onClick(() => {
                if (this.hasEntry(word)) {
                  this.onOpenWord(word);
                } else if (this.onlineAvailable()) {
                  this.onAddWord(word);
                }
              })
            }, (word: string, index: number) => `${index}_${word}`)
          } else if (this.units().length > 0) {
            ForEach(this.units(), (unit: Unit) => {
              Column({ space: 8 }) {
                Row() {
                  Column({ space: 3 }) {
                    Row({ space: 6 }) {
                      Text(unit.title)
                        .fontSize(17)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(Palette.ink)
                      if (unit.id === this.currentUnitId()) {
                        Tag({ label: this.t('Current', '当前'), bg: Palette.primarySoft, fg: Palette.primary })
                      }
                    }
                    Text(this.t(`${this.mastered(unit)} / ${unit.words.length} graduated`,
                      `已毕业 ${this.mastered(unit)} / ${unit.words.length}`))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                  }
                  .alignItems(HorizontalAlign.Start)
                  Blank()
                  if (this.missingInUnit(unit) > 0) {
                    Text(this.t(`${this.missingInUnit(unit)} missing`, `缺 ${this.missingInUnit(unit)} 个词`))
                      .fontSize(11)
                      .fontColor(Palette.warning)
                  }
                }
                .width('100%')

                Progress({
                  value: this.mastered(unit),
                  total: unit.words.length === 0 ? 1 : unit.words.length,
                  type: ProgressType.Linear
                })
                  .color(Palette.primary)
                  .backgroundColor(Palette.primarySoft)
                  .height(5)
                  .width('100%')
              }
              .width('100%')
              .padding(14)
              .backgroundColor(Palette.surface)
              .borderRadius(14)
              .onClick(() => this.onOpenUnit(this.libraryId, unit.id))
            }, (unit: Unit) => unit.id)
          }
        }
        .padding({ left: 20, right: 20 })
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
}
