import { AppStore } from '../data/AppStore';
import { ChildProfile, Library, Unit, normWord } from '../model/Models';
import { masteredCount, findEntry } from '../logic/Scheduler';
import { AppButton, EmptyState, Palette, Tag } from '../common/Ui';

@Component
export struct WordsView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onOpenLibrary: (libraryId: string) => void = () => {};
  onImport: () => void = () => {};
  onOpenDictionary: () => void = () => {};
  onToast: (message: string) => void = () => {};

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

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text('Words')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text('A library is an index of the words this learner wants to master. Content comes from the shared dictionary.')
            .fontSize(13)
            .fontColor(Palette.sub)
            .lineHeight(19)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 8 })

        Row({ space: 10 }) {
          Column() {
            AppButton({ label: 'Import text', onTap: () => this.onImport() })
          }
          .layoutWeight(1)
          Column() {
            AppButton({
              label: 'Dictionary',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onOpenDictionary()
            })
          }
          .layoutWeight(1)
        }
        .width('100%')

        if (this.libraries().length === 0) {
          EmptyState({
            title: 'No library yet',
            body: 'Create a starter library or import a text file. Put ### before a line to start a new unit.'
          })
          AppButton({
            label: 'Add starter library',
            onTap: () => {
              const child = this.child();
              if (child) {
                this.store.addStarterLibrary(child.id);
                this.onToast('Starter library added');
              }
            }
          })
        } else {
          ForEach(this.libraries(), (library: Library) => {
            Column({ space: 10 }) {
              Row() {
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

          AppButton({
            label: 'Add another starter library',
            bg: Palette.primarySoft,
            fg: Palette.primary,
            onTap: () => {
              const child = this.child();
              if (child) {
                this.store.addStarterLibrary(child.id);
                this.onToast('Starter library added');
              }
            }
          })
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
