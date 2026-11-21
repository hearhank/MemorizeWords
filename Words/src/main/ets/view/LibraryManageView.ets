import { AppStore } from '../data/AppStore';
import { Library, Unit } from '../model/Models';
import { findEntry } from '../logic/Scheduler';
import { AppButton, Palette, SectionTitle, Tag } from '../common/Ui';

@Component
export struct LibraryManageView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  libraryId: string = '';
  onBack: () => void = () => {};
  onImportUnits: (libraryId: string) => Promise<void> = async () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  @State units: Unit[] = [];
  @State missing: string[] = [];
  @State expandedUnitId: string = '';
  @State newUnitTitle: string = '';
  @State renamingUnitId: string = '';
  @State renameUnitText: string = '';
  @State deletingUnitId: string = '';
  @State addWordsText: string = '';
  @State missingWord: string = '';
  @State missingIpa: string = '';
  @State missingPos: string = '';
  @State missingMeaning: string = '';

  aboutToAppear(): void {
    this.refresh();
  }

  private library(): Library | undefined {
    return this.store.state.libraries.find((l: Library) => l.id === this.libraryId);
  }

  private libraryName(): string {
    const library = this.library();
    return library ? library.name : 'Library';
  }

  private refresh(): void {
    const library = this.library();
    this.units = library ? library.units.slice() : [];
    this.missing = this.store.missingWordsFor(this.libraryId);
  }

  private async addUnit(): Promise<void> {
    const title = this.newUnitTitle.trim();
    if (title.length === 0) {
      this.onToast('Enter a unit title first');
      return;
    }
    await this.store.addUnit(this.libraryId, title);
    this.newUnitTitle = '';
    this.refresh();
    this.onChange();
  }

  private startRenameUnit(unit: Unit): void {
    this.renamingUnitId = unit.id;
    this.renameUnitText = unit.title;
    this.deletingUnitId = '';
  }

  private async applyRenameUnit(): Promise<void> {
    await this.store.renameUnit(this.libraryId, this.renamingUnitId, this.renameUnitText);
    this.renamingUnitId = '';
    this.refresh();
    this.onChange();
  }

  private async deleteUnit(unitId: string): Promise<void> {
    await this.store.deleteUnit(this.libraryId, unitId);
    this.deletingUnitId = '';
    if (this.expandedUnitId === unitId) {
      this.expandedUnitId = '';
    }
    this.refresh();
    this.onToast('Unit deleted');
    this.onChange();
  }

  private async addWords(unitId: string): Promise<void> {
    const raw = this.addWordsText.replace(/，/g, ',').split(',');
    const added = await this.store.addWordsToUnit(this.libraryId, unitId, raw);
    this.addWordsText = '';
    this.refresh();
    this.onToast(added > 0 ? `${added} words added` : 'Those words are already in this unit');
    this.onChange();
  }

  private async removeWord(unitId: string, spelling: string): Promise<void> {
    await this.store.removeWordFromUnit(this.libraryId, unitId, spelling);
    this.refresh();
    this.onChange();
  }

  private async importUnits(): Promise<void> {
    await this.onImportUnits(this.libraryId);
    this.refresh();
  }

  private startAddMissing(word: string): void {
    this.missingWord = word;
    this.missingIpa = '';
    this.missingPos = '';
    this.missingMeaning = '';
  }

  private async saveMissing(): Promise<void> {
    if (this.missingWord.length === 0) {
      return;
    }
    const ok = await this.store.addWord(this.missingWord, this.missingIpa, this.missingPos, this.missingMeaning, '');
    if (!ok) {
      this.onToast('This word already exists in the dictionary');
      return;
    }
    this.onToast('Word added to the dictionary');
    this.missingWord = '';
    this.refresh();
    this.onChange();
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
        Column({ space: 16 }) {
          Row({ space: 8 }) {
            Text(`${this.units.length} units`)
              .fontSize(12)
              .fontColor(Palette.primary)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor(Palette.primarySoft)
              .borderRadius(10)
            if (this.missing.length > 0) {
              Tag({
                label: `${this.missing.length} missing words`,
                bg: Palette.warningSoft,
                fg: Palette.warning
              })
            }
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: 'Units' })
            if (this.units.length === 0) {
              Text('No units yet. Add one below or import a text file.')
                .fontSize(12)
                .fontColor(Palette.sub)
                .width('100%')
            }
            ForEach(this.units, (unit: Unit) => {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Text(unit.title)
                    .fontSize(16)
                    .fontColor(Palette.ink)
                    .decoration({ type: TextDecorationType.Underline, color: Palette.ink })
                    .onClick(() => {
                      this.expandedUnitId = this.expandedUnitId === unit.id ? '' : unit.id;
                      this.addWordsText = '';
                    })
                  Text(`${unit.words.length}`)
                    .fontSize(11)
                    .fontColor(Palette.sub)
                  Blank()
                  Text(this.expandedUnitId === unit.id ? 'Hide' : 'Words')
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => {
                      this.expandedUnitId = this.expandedUnitId === unit.id ? '' : unit.id;
                      this.addWordsText = '';
                    })
                  Text('Rename')
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startRenameUnit(unit))
                  Text('Delete')
                    .fontSize(12)
                    .fontColor(Palette.danger)
                    .onClick(() => {
                      this.deletingUnitId = unit.id;
                      this.renamingUnitId = '';
                    })
                }
                .width('100%')

                if (this.renamingUnitId === unit.id) {
                  Row({ space: 8 }) {
                    TextInput({ text: this.renameUnitText })
                      .layoutWeight(1)
                      .height(40)
                      .borderRadius(10)
                      .backgroundColor(Palette.bg)
                      .onChange((value: string) => {
                        this.renameUnitText = value;
                      })
                    Text('Save')
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .onClick(() => this.applyRenameUnit())
                  }
                  .width('100%')
                }

                if (this.deletingUnitId === unit.id) {
                  Row({ space: 8 }) {
                    Text('Delete this unit and its word list?')
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .layoutWeight(1)
                    Text('Cancel')
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .onClick(() => {
                        this.deletingUnitId = '';
                      })
                    Text('Delete')
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .onClick(() => this.deleteUnit(unit.id))
                  }
                  .width('100%')
                }

                if (this.expandedUnitId === unit.id) {
                  Flex({ wrap: FlexWrap.Wrap }) {
                    ForEach(unit.words, (word: string) => {
                      Row({ space: 6 }) {
                        Text(word)
                          .fontSize(12)
                          .fontColor(findEntry(this.store.state, word) ? Palette.ink : Palette.warning)
                        Text('x')
                          .fontSize(12)
                          .fontColor(Palette.danger)
                          .onClick(() => this.removeWord(unit.id, word))
                      }
                      .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                      .backgroundColor(Palette.bg)
                      .borderRadius(9)
                      .margin({ right: 6, bottom: 6 })
                    }, (word: string, index: number) => `${index}_${word}`)
                  }
                  .width('100%')

                  Row({ space: 8 }) {
                    TextInput({ placeholder: 'Add words, separated by commas', text: this.addWordsText })
                      .layoutWeight(1)
                      .height(40)
                      .borderRadius(10)
                      .backgroundColor(Palette.bg)
                      .onChange((value: string) => {
                        this.addWordsText = value;
                      })
                    Text('Add')
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .onClick(() => this.addWords(unit.id))
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .padding(12)
              .backgroundColor(Palette.surface)
              .borderRadius(12)
            }, (unit: Unit) => `${unit.id}_${unit.title}`)

            Row({ space: 8 }) {
              TextInput({ placeholder: 'New unit title', text: this.newUnitTitle })
                .layoutWeight(1)
                .height(40)
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.newUnitTitle = value;
                })
              Text('Add unit')
                .fontSize(12)
                .fontColor(Palette.primary)
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(10)
                .onClick(() => this.addUnit())
            }
            .width('100%')

            AppButton({
              label: 'Import units from a text file',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.importUnits()
            })
          }
          .width('100%')

          if (this.missing.length > 0) {
            Column({ space: 10 }) {
              SectionTitle({ title: 'Missing words' })
              Text('These spellings are not in the shared dictionary yet. Add them here so they can be studied.')
                .fontSize(12)
                .fontColor(Palette.sub)
                .lineHeight(18)
                .width('100%')
              ForEach(this.missing, (word: string) => {
                Row() {
                  Text(word)
                    .fontSize(14)
                    .fontColor(Palette.warning)
                  Blank()
                  Text('Add')
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startAddMissing(word))
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .backgroundColor(Palette.surface)
                .borderRadius(10)
              }, (word: string, index: number) => `${index}_${word}`)

              if (this.missingWord.length > 0) {
                Column({ space: 8 }) {
                  Text(`Add "${this.missingWord}" to the dictionary`)
                    .fontSize(13)
                    .fontColor(Palette.ink)
                    .width('100%')
                  TextInput({ placeholder: 'IPA, e.g. /ˈæpl/', text: this.missingIpa })
                    .height(40)
                    .borderRadius(10)
                    .backgroundColor(Palette.bg)
                    .onChange((value: string) => {
                      this.missingIpa = value;
                    })
                  TextInput({ placeholder: 'Part of speech, e.g. n.', text: this.missingPos })
                    .height(40)
                    .borderRadius(10)
                    .backgroundColor(Palette.bg)
                    .onChange((value: string) => {
                      this.missingPos = value;
                    })
                  TextInput({ placeholder: 'English meaning', text: this.missingMeaning })
                    .height(40)
                    .borderRadius(10)
                    .backgroundColor(Palette.bg)
                    .onChange((value: string) => {
                      this.missingMeaning = value;
                    })
                  Row({ space: 10 }) {
                    Text('Cancel')
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .onClick(() => {
                        this.missingWord = '';
                      })
                    Blank()
                    Text('Add to dictionary')
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .onClick(() => this.saveMissing())
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(12)
                .backgroundColor(Palette.surface)
                .borderRadius(12)
              }
            }
            .width('100%')
          }
        }
        .padding({ left: 20, right: 20, bottom: 28 })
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
