import { AppStore } from '../data/AppStore';
import { ChildProfile, Settings } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette, SectionTitle, Tag } from '../common/Ui';

@Component
export struct SettingsView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onBack: () => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};
  onImportWords: () => void = () => {};
  onExportBackup: () => void = () => {};
  onOpenDictionary: () => void = () => {};

  @State newChildName: string = '';
  @State renamingId: string = '';
  @State renameText: string = '';
  @State deletingId: string = '';

  private touch(): void {
    this.onChange();
  }

  private async saveSettings(next: Settings): Promise<void> {
    await this.store.updateSettings(next);
    this.onChange();
  }

  private settingsOrDefault(): Settings {
    return this.store.settings();
  }

  private changeWords(delta: number): void {
    const next = this.store.settings();
    const value = next.wordsPerSession + delta;
    if (value >= 4 && value <= 30) {
      next.wordsPerSession = value;
      this.saveSettings(next);
    }
  }

  private changeRounds(delta: number): void {
    const next = this.store.settings();
    const value = next.maxSessionsPerDay + delta;
    if (value >= 1 && value <= 20) {
      next.maxSessionsPerDay = value;
      this.saveSettings(next);
    }
  }

  private changePause(value: number): void {
    const next = this.store.settings();
    next.pauseNewRatio = value;
    this.saveSettings(next);
  }

  private createLearner(): void {
    if (this.newChildName.trim().length === 0) {
      this.onToast('Enter a name first');
      return;
    }
    this.store.createChild(this.newChildName);
    this.newChildName = '';
    this.onToast('Learner added');
    this.onChange();
  }

  private confirmRename(child: ChildProfile): void {
    this.renamingId = child.id;
    this.renameText = child.name;
    this.deletingId = '';
  }

  private applyRename(): void {
    if (this.renamingId.length > 0) {
      this.store.renameChild(this.renamingId, this.renameText);
      this.renamingId = '';
      this.onToast('Name updated');
      this.onChange();
    }
  }

  private async installVoice(): Promise<void> {
    const ok = await TtsService.get().installEnglishVoice();
    this.onToast(ok ? 'English voice is ready' : 'Could not install the English voice');
  }

  build() {
    Column() {
      Row() {
        Text('Back')
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text('Settings')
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
          Column({ space: 10 }) {
            SectionTitle({ title: 'Learners' })
            ForEach(this.store.state.children, (child: ChildProfile) => {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Text(child.name)
                    .fontSize(16)
                    .fontColor(Palette.ink)
                  if (child.id === this.store.state.activeChildId) {
                    Tag({ label: 'Current' })
                  }
                  Blank()
                  Text('Rename')
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.confirmRename(child))
                  Text('Delete')
                    .fontSize(12)
                    .fontColor(Palette.danger)
                    .onClick(() => {
                      this.deletingId = child.id;
                      this.renamingId = '';
                    })
                }
                .width('100%')
                .onClick(() => {
                  this.store.switchChild(child.id);
                  this.onChange();
                })

                if (this.renamingId === child.id) {
                  Row({ space: 8 }) {
                    TextInput({ text: this.renameText })
                      .layoutWeight(1)
                      .height(40)
                      .borderRadius(10)
                      .backgroundColor(Palette.bg)
                      .onChange((value: string) => {
                        this.renameText = value;
                      })
                    Text('Save')
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .onClick(() => this.applyRename())
                  }
                  .width('100%')
                }

                if (this.deletingId === child.id) {
                  Row({ space: 8 }) {
                    Text('Delete this learner and all progress?')
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .layoutWeight(1)
                    Text('Cancel')
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .onClick(() => {
                        this.deletingId = '';
                      })
                    Text('Delete')
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .onClick(() => {
                        this.store.deleteChild(child.id);
                        this.deletingId = '';
                        this.onToast('Learner deleted');
                        this.onChange();
                      })
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor(Palette.surface)
              .borderRadius(14)
            }, (child: ChildProfile) => child.id)

            Row({ space: 8 }) {
              TextInput({ placeholder: 'New learner name', text: this.newChildName })
                .layoutWeight(1)
                .height(44)
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.newChildName = value;
                })
              Text('Add')
                .fontSize(13)
                .fontColor(Palette.primary)
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .backgroundColor(Palette.primarySoft)
                .borderRadius(10)
                .onClick(() => this.createLearner())
            }
            .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: 'Daily rounds' })
            this.stepper('Words per round', `${this.settingsOrDefault().wordsPerSession}`, -1, 1)
            this.stepper('Rounds per day', `${this.settingsOrDefault().maxSessionsPerDay}`, -2, 2)
            Column({ space: 6 }) {
              Text('Pause new words when too many are unmastered')
                .fontSize(12)
                .fontColor(Palette.sub)
                .width('100%')
              Row({ space: 8 }) {
                this.pauseChip('40%', 0.4)
                this.pauseChip('50%', 0.5)
                this.pauseChip('60%', 0.6)
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)
            Text('When review load is high, the round may grow by up to 30%.')
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: 'Data' })
            AppButton({
              label: 'Import words from a text file',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onImportWords()
            })
            AppButton({
              label: 'Export backup',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onExportBackup()
            })
            AppButton({
              label: 'Manage dictionary',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onOpenDictionary()
            })
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: 'Voice' })
            AppButton({
              label: 'Test English voice',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                TtsService.get().ensure();
                TtsService.get().speak('Hello, let us learn some English words.');
                this.onToast('Playing a test sentence');
              }
            })
            AppButton({
              label: 'Install English voice',
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.installVoice();
              }
            })
            Text('The English voice model may need to be downloaded in system settings the first time.')
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')

          Text('Memorize 1.0 · Local only · No account')
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 8, bottom: 28 })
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

  @Builder
  stepper(label: string, value: string, minusKind: number, plusKind: number) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor(Palette.ink)
      Blank()
      Text('-')
        .fontSize(18)
        .fontColor(Palette.primary)
        .width(32)
        .height(32)
        .textAlign(TextAlign.Center)
        .backgroundColor(Palette.primarySoft)
        .borderRadius(8)
        .onClick(() => {
          if (minusKind === -1) {
            this.changeWords(-2);
          } else {
            this.changeRounds(-1);
          }
        })
      Text(value)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
        .width(54)
        .textAlign(TextAlign.Center)
      Text('+')
        .fontSize(18)
        .fontColor(Palette.primary)
        .width(32)
        .height(32)
        .textAlign(TextAlign.Center)
        .backgroundColor(Palette.primarySoft)
        .borderRadius(8)
        .onClick(() => {
          if (plusKind === 1) {
            this.changeWords(2);
          } else {
            this.changeRounds(1);
          }
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(14)
  }

  @Builder
  pauseChip(label: string, value: number) {
    Text(label)
      .fontSize(13)
      .fontColor(this.settingsOrDefault().pauseNewRatio === value ? '#FFFFFF' : Palette.ink)
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .backgroundColor(this.settingsOrDefault().pauseNewRatio === value ? Palette.primary : Palette.primarySoft)
      .borderRadius(10)
      .onClick(() => this.changePause(value))
  }
}
