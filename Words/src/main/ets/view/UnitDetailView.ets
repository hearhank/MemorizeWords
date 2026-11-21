import { AppStore } from '../data/AppStore';
import { ChildProfile, DictEntry, Library, Unit, ipaFor, meaningText } from '../model/Models';
import { findEntry, masteredCount } from '../logic/Scheduler';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette, Tag } from '../common/Ui';
import { tr } from '../common/I18n';

@Component
export struct UnitDetailView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  libraryId: string = '';
  unitId: string = '';
  onBack: () => void = () => {};
  onStudy: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private child(): ChildProfile | undefined {
    return this.store.activeChild();
  }

  private unit(): Unit | undefined {
    const library = this.store.state.libraries.find((l: Library) => l.id === this.libraryId);
    if (!library) {
      return undefined;
    }
    return library.units.find((u: Unit) => u.id === this.unitId);
  }

  private unitTitle(): string {
    const unit = this.unit();
    return unit ? unit.title : 'Unit';
  }

  private words(): string[] {
    const unit = this.unit();
    return unit ? unit.words : [];
  }

  private entry(spelling: string): DictEntry | undefined {
    return findEntry(this.store.state, spelling);
  }

  private mastered(): number {
    const child = this.child();
    const unit = this.unit();
    if (!child || !unit) {
      return 0;
    }
    return masteredCount(this.store.state, child.id, unit);
  }

  private missingCount(): number {
    let count = 0;
    for (const spelling of this.words()) {
      if (!this.entry(spelling)) {
        count += 1;
      }
    }
    return count;
  }

  private startStudy(): void {
    const child = this.child();
    if (!child) {
      return;
    }
    this.store.focusUnit(child.id, this.libraryId, this.unitId);
    this.onChange();
    this.onStudy();
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Unit', '单元'))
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
        Column({ space: 14 }) {
          Column({ space: 6 }) {
            Text(this.unitTitle())
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(Palette.ink)
            Text(this.t(`${this.mastered()} / ${this.words().length} mastered`,
              `已掌握 ${this.mastered()} / ${this.words().length}`))
              .fontSize(13)
              .fontColor(Palette.sub)
            if (this.missingCount() > 0) {
              Tag({
                label: this.t(`${this.missingCount()} words missing from the dictionary`,
                  `词典中缺 ${this.missingCount()} 个词`),
                bg: Palette.warningSoft,
                fg: Palette.warning
              })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')

          AppButton({ label: this.t('Study this unit', '学习这个单元'), onTap: () => this.startStudy() })

          Column({ space: 8 }) {
            ForEach(this.words(), (spelling: string) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  if (this.entry(spelling)) {
                    Text(spelling)
                      .fontSize(17)
                      .fontColor(Palette.primary)
                      .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                      .onClick(() => this.onOpenWord(spelling))
                  } else {
                    Text(spelling)
                      .fontSize(17)
                      .fontColor(Palette.warning)
                  }
                  if (this.entry(spelling)) {
                    Text(this.entryIpa(spelling))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                  } else {
                    Text(this.t('Not in dictionary yet', '词典中还没有这个词'))
                      .fontSize(11)
                      .fontColor(Palette.warning)
                  }
                }
                .alignItems(HorizontalAlign.Start)
                Blank()
                if (this.entry(spelling)) {
                  Text(this.entryMeaning(spelling))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .maxLines(2)
                    .textAlign(TextAlign.End)
                    .layoutWeight(1)
                  Text(this.t('Listen', '听发音'))
                    .fontSize(11)
                    .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .backgroundColor(this.audioBusy ? Palette.chipBg : Palette.primarySoft)
                    .borderRadius(8)
                    .onClick(() => {
                      if (!this.audioBusy) {
                        TtsService.get().speak(spelling);
                      }
                    })
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .backgroundColor(Palette.surface)
              .borderRadius(12)
            }, (spelling: string, index: number) => `${index}_${spelling}`)
          }
          .width('100%')
          .padding({ bottom: 24 })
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

  private entryIpa(spelling: string): string {
    const entry = this.entry(spelling);
    return entry ? ipaFor(entry, this.store.settings().ipaAccent) : '';
  }

  private entryMeaning(spelling: string): string {
    const entry = this.entry(spelling);
    return entry ? meaningText(entry) : '';
  }
}
