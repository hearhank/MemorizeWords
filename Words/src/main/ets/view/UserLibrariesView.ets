import { AppStore } from '../data/AppStore';
import { Library, UserProfile } from '../model/Models';
import { masteredCount } from '../logic/Scheduler';
import { EmptyState, Palette, Tag } from '../common/Ui';
import { tr } from '../common/I18n';

// 用户词库二级页：列出当前用户的词库，点开进入词库详情
@Component
export struct UserLibrariesView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') revision: number = 0;
  onBack: () => void = () => {};
  onOpenLibrary: (libraryId: string) => void = () => {};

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

  private isCurrent(library: Library): boolean {
    const user = this.user();
    if (!user) {
      return false;
    }
    const current = this.store.currentLibraryFor(user.id);
    return current !== undefined && current.id === library.id;
  }

  // 光标每个用户只有一份，所以「当前单元」只属于当前词库
  private currentUnitTitle(): string {
    const user = this.user();
    if (!user) {
      return '';
    }
    const unit = this.store.currentUnitFor(user.id);
    return unit ? unit.title : '';
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Word libraries', '词库'))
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
                    if (this.isCurrent(library) && this.currentUnitTitle().length > 0) {
                      Text(this.t(`Current unit · ${this.currentUnitTitle()}`,
                        `当前单元 · ${this.currentUnitTitle()}`))
                        .fontSize(12)
                        .fontColor(Palette.primary)
                    }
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

                Text(this.t(`${this.mastered(library)} graduated`, `已毕业 ${this.mastered(library)} 个`))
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
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
