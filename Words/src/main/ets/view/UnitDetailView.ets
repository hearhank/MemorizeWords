import { common } from '@kit.AbilityKit';
import { AppStore } from '../data/AppStore';
import { UserProfile, DictEntry, Library, Unit, accentOf, accentTagOf, ipaAccentOf, ipaFor, meaningText } from '../model/Models';
import { displayIpaByAccent } from '../data/PhonemeData';
import { findEntry, masteredCount } from '../logic/Scheduler';
import { AudioFacade } from '../service/AudioFacade';
import { AppButton, Palette, SpeakerButton, Tag } from '../common/Ui';
import { tr } from '../common/I18n';
import { OnlineLookup } from '../service/OnlineLookup';

@Component
export struct UnitDetailView {
  store: AppStore = AppStore.get();
  // 在线查词是否可用：关闭时不提供「添加词条」入口。
  // 每次使用时求值，不在首帧固化：切到「仅本地功能」后不必重进页面
  private onlineAvailable(): boolean {
    return OnlineLookup.available();
  }
  @StorageProp('stateRev') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  libraryId: string = '';
  unitId: string = '';
  onBack: () => void = () => {};
  onStudy: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onAddWord: (word: string) => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  // 这个单词会放音频文件还是交给 TTS：用于给播放按钮描边
  private wordSource(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.store.settings().ipaAccent);
  }

  private user(): UserProfile | undefined {
    return this.store.activeUser();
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
    const user = this.user();
    const unit = this.unit();
    if (!user || !unit) {
      return 0;
    }
    return masteredCount(this.store.state, user.id, unit);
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
    const user = this.user();
    if (!user) {
      return;
    }
    this.store.focusUnit(user.id, this.libraryId, this.unitId);
    // 今天已建好的池若是别的词库/单元建的，先按这个单元重建，否则会学到池里的旧内容
    this.store.prepareUnitStudy(user.id, this.libraryId, this.unitId);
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
            Text(this.t(`${this.mastered()} / ${this.words().length} graduated`,
              `已毕业 ${this.mastered()} / ${this.words().length}`))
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
                      .onClick(() => {
                        // 在线查词/编辑关闭时不提供“添加词条”入口
                        if (this.onlineAvailable()) {
                          this.onAddWord(spelling);
                        }
                      })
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
                  SpeakerButton({
                    canPlay: !this.audioBusy,
                    diameter: 28,
                    source: this.wordSource(spelling),
                    accent: accentOf(this.store.settings().ipaAccent),
                    playKey: AudioFacade.playKeyWord(spelling, this.store.settings().ipaAccent),
                    onTap: () => AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context,
                      spelling, this.store.settings().ipaAccent)
                  })
                } else {
                  if (this.onlineAvailable()) {
                    Text(this.t('Add entry', '添加词条'))
                      .fontSize(12)
                      .fontColor(Palette.warning)
                      .onClick(() => this.onAddWord(spelling))
                  }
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
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  private entryIpa(spelling: string): string {
    const entry = this.entry(spelling);
    if (entry === undefined) {
      return '';
    }
    const accent = this.store.settings().ipaAccent;
    const shown = ipaAccentOf(entry, accent);
    const ipa = displayIpaByAccent(ipaFor(entry, accent), shown);
    if (ipa.length === 0) {
      return '';
    }
    // 音标旁标出实际显示的是英式还是美式
    return `${ipa} ${accentTagOf(shown)}`;
  }

  private entryMeaning(spelling: string): string {
    const entry = this.entry(spelling);
    return entry ? meaningText(entry) : '';
  }
}
