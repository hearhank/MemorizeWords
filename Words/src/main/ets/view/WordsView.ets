import { AppStore } from '../data/AppStore';
import { ChildProfile, Cursor, Library, Unit } from '../model/Models';
import { masteredCount, findEntry } from '../logic/Scheduler';
import { EmptyState, Palette, Tag } from '../common/Ui';

@Component
export struct WordsView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onOpenLibrary: (libraryId: string) => void = () => {};

  private child(): ChildProfile | undefined {
    return this.store.activeChild();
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

  private missing(library: Library): number {
    let count = 0;
    for (const unit of library.units) {
      for (const spelling of unit.words) {
        if (!findEntry(this.store.state, spelling)) {
          count += 1;
        }
      }
    }
    return count;
  }

  private currentUnitId(): string {
    const child = this.child();
    if (!child) {
      return '';
    }
    const cursor = this.store.state.cursors.find((c: Cursor) => c.childId === child.id);
    return cursor ? cursor.unitId : '';
  }

  private isCurrent(library: Library): boolean {
    const unitId = this.currentUnitId();
    if (unitId.length === 0) {
      return false;
    }
    return library.units.some((u: Unit) => u.id === unitId);
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text('Words')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text('Choose a library, then a unit. A library usually holds one semester. Libraries are managed in Settings.')
            .fontSize(13)
            .fontColor(Palette.sub)
            .lineHeight(19)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        if (this.libraries().length === 0) {
          EmptyState({
            title: 'No library yet',
            body: 'A parent can add a library in Settings: Settings > Word libraries.'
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
                  Text(`${library.units.length} units · ${this.wordCount(library)} words`)
                    .fontSize(12)
                    .fontColor(Palette.sub)
                }
                .alignItems(HorizontalAlign.Start)
                if (this.isCurrent(library)) {
                  Tag({ label: 'Current', bg: Palette.primarySoft, fg: Palette.primary })
                }
                Blank()
                Text('Open')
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

              Row({ space: 8 }) {
                Text(`${this.mastered(library)} mastered`)
                  .fontSize(11)
                  .fontColor(Palette.sub)
                if (this.missing(library) > 0) {
                  Tag({
                    label: `${this.missing(library)} missing words`,
                    bg: Palette.warningSoft,
                    fg: Palette.warning
                  })
                }
              }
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
      .padding({ left: 20, right: 20, bottom: 24 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }
}
