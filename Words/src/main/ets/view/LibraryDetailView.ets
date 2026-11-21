import { AppStore } from '../data/AppStore';
import { ChildProfile, Cursor, Library, Unit } from '../model/Models';
import { findEntry, masteredCount } from '../logic/Scheduler';
import { AppButton, Palette, Tag } from '../common/Ui';

@Component
export struct LibraryDetailView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  libraryId: string = '';
  onBack: () => void = () => {};
  onOpenUnit: (libraryId: string, unitId: string) => void = () => {};
  onAppendImport: (libraryId: string) => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};
  @State confirmDelete: boolean = false;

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

  private child(): ChildProfile | undefined {
    return this.store.activeChild();
  }

  private currentUnitId(): string {
    const child = this.child();
    if (!child) {
      return '';
    }
    const cursor = this.store.state.cursors.find((c: Cursor) => c.childId === child.id);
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
    const child = this.child();
    if (!child) {
      return 0;
    }
    return masteredCount(this.store.state, child.id, unit);
  }

  build() {
    Column() {
      Row() {
        Text('Back')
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
          if (this.units().length > 0) {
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
                        Tag({ label: 'Current', bg: Palette.primarySoft, fg: Palette.primary })
                      }
                    }
                    Text(`${this.mastered(unit)} / ${unit.words.length} mastered`)
                      .fontSize(12)
                      .fontColor(Palette.sub)
                  }
                  .alignItems(HorizontalAlign.Start)
                  Blank()
                  if (this.missingInUnit(unit) > 0) {
                    Text(`${this.missingInUnit(unit)} missing`)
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

            AppButton({
              label: 'Add units from a text file',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onAppendImport(this.libraryId)
            })

            if (!this.confirmDelete) {
              Text('Delete this library')
                .fontSize(13)
                .fontColor(Palette.danger)
                .padding({ top: 8, bottom: 24 })
                .onClick(() => {
                  this.confirmDelete = true;
                })
            } else {
              Column({ space: 8 }) {
                Text('Delete the library and its unit list? Learning progress stays in the history.')
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .lineHeight(18)
                Row({ space: 10 }) {
                  Column() {
                    AppButton({
                      label: 'Cancel',
                      bg: Palette.primarySoft,
                      fg: Palette.primary,
                      onTap: () => {
                        this.confirmDelete = false;
                      }
                    })
                  }
                  .layoutWeight(1)
                  Column() {
                    AppButton({
                      label: 'Delete',
                      bg: Palette.dangerSoft,
                      fg: Palette.danger,
                      onTap: () => {
                        this.store.deleteLibrary(this.libraryId);
                        this.onToast('Library deleted');
                        this.onChange();
                        this.onBack();
                      }
                    })
                  }
                  .layoutWeight(1)
                }
                .width('100%')
              }
              .width('100%')
              .padding({ top: 4, bottom: 24 })
            }
          }
        }
        .padding({ left: 20, right: 20 })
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
