import { AppStore } from '../data/AppStore';
import { ChildProfile, Library, Settings } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { AppButton, Chip, Palette, SectionTitle, Tag } from '../common/Ui';

@Component
export struct SettingsView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onBack: () => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};
  onImportWords: () => Promise<void> = async () => {};
  onImportBackup: () => Promise<void> = async () => {};
  onManageLibrary: (libraryId: string) => void = () => {};
  onExportBackup: () => void = () => {};
  onOpenDictionary: () => void = () => {};
  onOpenReport: () => void = () => {};

  @State newChildName: string = '';
  @State renamingId: string = '';
  @State renameText: string = '';
  @State deletingId: string = '';
  @State newPin: string = '';
  @State pinError: string = '';
  @State libraryRenamingId: string = '';
  @State libraryRenameText: string = '';
  @State libraryDeletingId: string = '';
  @State libraryMergingId: string = '';
  @State lang: string = 'en';
  @State wordsPerSession: number = 12;
  @State roundsPerDay: number = 10;
  @State pauseRatio: number = 0.5;
  @State studyMode: string = 'mixed';
  @State ipaAccent: string = 'uk';
  @State resetChildConfirm: boolean = false;
  @State resetAllConfirm: boolean = false;
  @State resetAllText: string = '';
  @State learnerList: ChildProfile[] = [];
  @State libraryList: Library[] = [];
  @State activeChildId: string = '';

  aboutToAppear(): void {
    const settings = this.store.settings();
    this.lang = settings.uiLanguage;
    this.refreshLists();
  }

  private refreshLists(): void {
    this.learnerList = this.store.state.children.slice();
    this.activeChildId = this.store.state.activeChildId;
    this.libraryList = this.libraries();
    this.studyMode = this.store.settings().studyMode;
    this.ipaAccent = this.store.settings().ipaAccent;
    this.syncRoundSettings();
  }

  private changeStudyMode(mode: string): void {
    this.studyMode = mode;
    const next = this.store.settings();
    next.studyMode = mode;
    this.saveSettings(next);
  }

  private changeIpaAccent(accent: string): void {
    this.ipaAccent = accent;
    const next = this.store.settings();
    next.ipaAccent = accent;
    this.saveSettings(next);
  }

  private syncRoundSettings(): void {
    const child = this.store.activeChild();
    const cfg = child ? this.store.settingsFor(child.id) : this.store.settings();
    this.wordsPerSession = cfg.wordsPerSession;
    this.roundsPerDay = cfg.maxSessionsPerDay;
    this.pauseRatio = cfg.pauseNewRatio;
  }

  private activeLearnerName(): string {
    const child = this.store.activeChild();
    return child ? child.name : 'Learner';
  }

  private zh(): boolean {
    return this.lang === 'zh';
  }

  private t(en: string, zhText: string): string {
    return this.zh() ? zhText : en;
  }

  private async saveSettings(next: Settings): Promise<void> {
    await this.store.updateSettings(next);
    this.onChange();
  }

  private changeWords(delta: number): void {
    const value = this.wordsPerSession + delta;
    if (value >= 4 && value <= 30) {
      this.wordsPerSession = value;
      this.saveRoundSettings();
    }
  }

  private changeRounds(delta: number): void {
    const value = this.roundsPerDay + delta;
    if (value >= 1 && value <= 20) {
      this.roundsPerDay = value;
      this.saveRoundSettings();
    }
  }

  private changePause(value: number): void {
    this.pauseRatio = value;
    this.saveRoundSettings();
  }

  private saveRoundSettings(): void {
    const child = this.store.activeChild();
    if (!child) {
      return;
    }
    this.store.updateChildSettings(child.id, this.wordsPerSession, this.roundsPerDay, this.pauseRatio);
    this.onChange();
  }

  private changeLanguage(lang: string): void {
    this.lang = lang;
    const next = this.store.settings();
    next.uiLanguage = lang;
    this.saveSettings(next);
  }

  private createLearner(): void {
    const name = this.newChildName.trim();
    if (name.length === 0) {
      this.onToast(this.t('Enter a name first', '请先输入名字'));
      return;
    }
    const exists = this.store.state.children.some((c: ChildProfile) => c.name.toLowerCase() === name.toLowerCase());
    if (exists) {
      this.onToast(this.t('This learner already exists', '这个孩子档案已存在'));
      return;
    }
    this.store.createChild(name);
    this.newChildName = '';
    this.refreshLists();
    this.onToast(this.t('Learner added', '已添加孩子'));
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
      this.refreshLists();
      this.onToast(this.t('Name updated', '名字已更新'));
      this.onChange();
    }
  }

  private async installVoice(): Promise<void> {
    const ok = await TtsService.get().installEnglishVoice();
    this.onToast(ok
      ? this.t('English voice is ready', '英文语音已就绪')
      : this.t('Could not install the English voice', '无法安装英文语音'));
  }

  private async savePin(): Promise<void> {
    if (this.newPin.length !== 4) {
      this.pinError = this.t('PIN must be 4 digits', '密码必须是 4 位数字');
      return;
    }
    await this.store.updatePin(this.newPin);
    this.newPin = '';
    this.pinError = '';
    this.onToast(this.t('PIN updated', '密码已更新'));
    this.onChange();
  }

  private libraries(): Library[] {
    const child = this.store.activeChild();
    if (!child) {
      return [];
    }
    return this.store.state.libraries.filter((l: Library) => l.childId === child.id);
  }

  private libraryWordCount(library: Library): number {
    let count = 0;
    for (const unit of library.units) {
      count += unit.words.length;
    }
    return count;
  }

  private startLibraryRename(library: Library): void {
    this.libraryRenamingId = library.id;
    this.libraryRenameText = library.name;
    this.libraryDeletingId = '';
  }

  private applyLibraryRename(): void {
    if (this.libraryRenamingId.length === 0) {
      return;
    }
    this.store.renameLibrary(this.libraryRenamingId, this.libraryRenameText);
    this.libraryRenamingId = '';
    this.refreshLists();
    this.onToast(this.t('Library name updated', '词库名称已更新'));
    this.onChange();
  }

  private addStarterLibrary(): void {
    const child = this.store.activeChild();
    if (!child) {
      this.onToast(this.t('Add a learner first', '请先添加孩子'));
      return;
    }
    this.store.addStarterLibrary(child.id);
    this.refreshLists();
    this.onToast(this.t('Starter library added', '已添加系统词库'));
    this.onChange();
  }

  private deleteLibrary(libraryId: string): void {
    this.store.deleteLibrary(libraryId);
    this.libraryDeletingId = '';
    this.refreshLists();
    this.onToast(this.t('Library deleted', '词库已删除'));
    this.onChange();
  }

  private async importLibrary(): Promise<void> {
    await this.onImportWords();
    this.refreshLists();
  }

  private copyLibrary(libraryId: string): void {
    this.store.copyLibrary(libraryId);
    this.refreshLists();
    this.onToast(this.t('Library copied', '词库已复制'));
    this.onChange();
  }

  private mergeInto(sourceId: string, targetId: string): void {
    this.store.mergeLibrary(sourceId, targetId);
    this.libraryMergingId = '';
    this.refreshLists();
    this.onToast(this.t('Libraries merged', '词库已合并'));
    this.onChange();
  }

  private async importBackup(): Promise<void> {
    await this.onImportBackup();
    this.refreshLists();
  }

  private async resetCurrentProgress(): Promise<void> {
    const child = this.store.activeChild();
    if (!child) {
      return;
    }
    await this.store.resetChildProgress(child.id);
    this.resetChildConfirm = false;
    this.refreshLists();
    this.onToast(this.t('Progress reset for this learner', '已重置该孩子的学习进度'));
    this.onChange();
  }

  private async resetEverything(): Promise<void> {
    if (this.resetAllText.trim().toUpperCase() !== 'DELETE') {
      this.onToast(this.t('Type DELETE to confirm', '请输入 DELETE 确认'));
      return;
    }
    await this.store.resetAllData();
    this.resetAllText = '';
    this.resetAllConfirm = false;
    this.refreshLists();
    this.onToast(this.t('All data cleared', '已清空全部数据'));
    this.onChange();
    this.onBack();
  }

  private otherLibraries(sourceId: string): Library[] {
    return this.libraryList.filter((l: Library) => l.id !== sourceId);
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Settings', '设置'))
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
            SectionTitle({ title: this.t('Language', '语言') })
            Row({ space: 8 }) {
              Chip({
                label: 'English',
                active: !this.zh(),
                onTap: () => this.changeLanguage('en')
              })
              Chip({
                label: '中文',
                active: this.zh(),
                onTap: () => this.changeLanguage('zh')
              })
            }
            .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Learners', '孩子档案') })
            ForEach(this.learnerList, (child: ChildProfile) => {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Text(child.name)
                    .fontSize(16)
                    .fontColor(Palette.ink)
                  if (child.id === this.activeChildId) {
                    Tag({ label: this.t('Current', '当前') })
                  }
                  Blank()
                  Text(this.t('Rename', '重命名'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.confirmRename(child))
                  Text(this.t('Delete', '删除'))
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
                  this.refreshLists();
                  this.onChange();
                })

                if (this.renamingId === child.id) {
                  Row({ space: 8 }) {
                    TextInput({ text: this.renameText })
                      .layoutWeight(1)
                      .constraintSize({ minHeight: 40 })
                      .borderRadius(10)
                      .backgroundColor(Palette.bg)
                      .onChange((value: string) => {
                        this.renameText = value;
                      })
                    Text(this.t('Save', '保存'))
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .onClick(() => this.applyRename())
                  }
                  .width('100%')
                }

                if (this.deletingId === child.id) {
                  Row({ space: 8 }) {
                    Text(this.t('Delete this learner and all progress?', '删除这个孩子及其全部学习进度？'))
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .layoutWeight(1)
                    Text(this.t('Cancel', '取消'))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .onClick(() => {
                        this.deletingId = '';
                      })
                    Text(this.t('Delete', '删除'))
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .onClick(() => {
                        this.store.deleteChild(child.id);
                        this.deletingId = '';
                        this.refreshLists();
                        this.onToast(this.t('Learner deleted', '已删除孩子'));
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
              TextInput({ placeholder: this.t('New learner name', '新孩子的名字'), text: this.newChildName })
                .layoutWeight(1)
                .constraintSize({ minHeight: 44 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.newChildName = value;
                })
              Text(this.t('Add', '添加'))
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
            SectionTitle({ title: this.t('Word libraries', '词库') })
            Text(this.t('A library usually holds one semester. Learners choose a library and its units in the Words tab.',
              '一个词库一般是一学期的内容。孩子在学习页的 Words 标签里选择词库和单元。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .lineHeight(18)
              .width('100%')

            if (this.libraries().length === 0) {
              Text(this.t('No library yet. Add a starter library or import a text file.',
                '还没有词库。可以添加系统词库，或从文本文件导入。'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .width('100%')
            }

            ForEach(this.libraryList, (library: Library) => {
              Column({ space: 8 }) {
                Column({ space: 3 }) {
                  Text(library.name)
                    .fontSize(15)
                    .fontColor(Palette.ink)
                  Text(`${library.units.length} units · ${this.libraryWordCount(library)} words`)
                    .fontSize(11)
                    .fontColor(Palette.sub)
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%')

                Row({ space: 14 }) {
                  Text(this.t('Manage', '管理'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.onManageLibrary(library.id))
                  Text(this.t('Rename', '重命名'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startLibraryRename(library))
                  Text(this.t('Copy', '复制'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.copyLibrary(library.id))
                  Text(this.t('Merge', '合并'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => {
                      this.libraryMergingId = library.id;
                      this.libraryDeletingId = '';
                      this.libraryRenamingId = '';
                    })
                  Text(this.t('Delete', '删除'))
                    .fontSize(12)
                    .fontColor(Palette.danger)
                    .onClick(() => {
                      this.libraryDeletingId = library.id;
                      this.libraryRenamingId = '';
                      this.libraryMergingId = '';
                    })
                }
                .width('100%')

                if (this.libraryMergingId === library.id) {
                  Column({ space: 6 }) {
                    Text(this.t('Merge this library into:', '把这个词库合并到：'))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .width('100%')
                    if (this.otherLibraries(library.id).length === 0) {
                      Text(this.t('Add another library first.', '请先添加另一个词库。'))
                        .fontSize(12)
                        .fontColor(Palette.sub)
                        .width('100%')
                    }
                    ForEach(this.otherLibraries(library.id), (target: Library) => {
                      Text(target.name)
                        .fontSize(13)
                        .fontColor(Palette.primary)
                        .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                        .onClick(() => this.mergeInto(library.id, target.id))
                    }, (target: Library) => target.id)
                    Text(this.t('Cancel', '取消'))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .onClick(() => {
                        this.libraryMergingId = '';
                      })
                  }
                  .width('100%')
                }

                if (this.libraryRenamingId === library.id) {
                  Row({ space: 8 }) {
                    TextInput({ text: this.libraryRenameText })
                      .layoutWeight(1)
                      .constraintSize({ minHeight: 40 })
                      .borderRadius(10)
                      .backgroundColor(Palette.bg)
                      .onChange((value: string) => {
                        this.libraryRenameText = value;
                      })
                    Text(this.t('Save', '保存'))
                      .fontSize(12)
                      .fontColor(Palette.primary)
                      .onClick(() => this.applyLibraryRename())
                  }
                  .width('100%')
                }

                if (this.libraryDeletingId === library.id) {
                  Row({ space: 8 }) {
                    Text(this.t('Delete this library and its units?', '删除这个词库及其单元？'))
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .layoutWeight(1)
                    Text(this.t('Cancel', '取消'))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .onClick(() => {
                        this.libraryDeletingId = '';
                      })
                    Text(this.t('Delete', '删除'))
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .onClick(() => this.deleteLibrary(library.id))
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor(Palette.surface)
              .borderRadius(14)
            }, (library: Library) => library.id)

            AppButton({
              label: this.t('Add starter library', '添加系统词库'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.addStarterLibrary()
            })
            AppButton({
              label: this.t('Import a new library from a text file', '从文本文件导入新词库'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.importLibrary();
              }
            })
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Daily rounds', '每日学习节奏') })
            Text(this.t(`These values apply to ${this.activeLearnerName()} only.`,
              `以下设置仅对 ${this.activeLearnerName()} 生效。`))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
            this.stepper(this.t('Words per round', '每轮词数'), `${this.wordsPerSession}`, -1, 1)
            this.stepper(this.t('Rounds per day', '每天轮数'), `${this.roundsPerDay}`, -2, 2)
            Column({ space: 6 }) {
              Text(this.t('Pause new words when too many are unmastered', '未掌握比例过高时暂停加新词'))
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
            Text(this.t('When review load is high, the round may grow by up to 30%.', '复习量较大时，单轮最多增加 30%。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Study mode', '学习模式') })
            Row({ space: 8 }) {
              Chip({
                label: this.t('Sounds first', '音标优先'),
                active: this.studyMode === 'sounds',
                onTap: () => this.changeStudyMode('sounds')
              })
              Chip({
                label: this.t('Mixed learning', '混合学习'),
                active: this.studyMode === 'mixed',
                onTap: () => this.changeStudyMode('mixed')
              })
            }
            .width('100%')
            Text(this.studyMode === 'sounds'
              ? this.t('Finish all 48 sounds first, then words begin.',
                '先把 48 个音标学完，再开始学单词。')
              : this.t('Learn sounds and words together, about 7 : 3 per round.',
                '音标与单词同时学，每轮比例约 7 : 3。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('IPA accent', '音标口音') })
            Row({ space: 8 }) {
              Chip({
                label: this.t('British', '英式'),
                active: this.ipaAccent === 'uk',
                onTap: () => this.changeIpaAccent('uk')
              })
              Chip({
                label: this.t('American', '美式'),
                active: this.ipaAccent === 'us',
                onTap: () => this.changeIpaAccent('us')
              })
            }
            .width('100%')
            Text(this.t('Words without an American transcription keep the British one.',
              '没有美式音标的单词会继续显示英式音标。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Data', '数据') })
            AppButton({
              label: this.t('Progress report', '学习报告'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onOpenReport()
            })
            AppButton({
              label: this.t('Import backup', '导入备份'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.importBackup();
              }
            })
            AppButton({
              label: this.t('Export backup', '导出备份'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onExportBackup()
            })
            AppButton({
              label: this.t('Manage dictionary', '管理词条'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onOpenDictionary()
            })

            Column({ space: 8 }) {
              if (!this.resetChildConfirm) {
                Text(this.t("Reset this learner's progress", '重置该孩子的学习进度'))
                  .fontSize(13)
                  .fontColor(Palette.danger)
                  .width('100%')
                  .onClick(() => {
                    this.resetChildConfirm = true;
                    this.resetAllConfirm = false;
                  })
              } else {
                Row({ space: 8 }) {
                  Text(this.t('Reset reviews and history for this learner?', '重置这个孩子的复习记录与历史？'))
                    .fontSize(11)
                    .fontColor(Palette.danger)
                    .layoutWeight(1)
                  Text(this.t('Cancel', '取消'))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .onClick(() => {
                      this.resetChildConfirm = false;
                    })
                  Text(this.t('Reset', '重置'))
                    .fontSize(12)
                    .fontColor(Palette.danger)
                    .onClick(() => {
                      this.resetCurrentProgress();
                    })
                }
                .width('100%')
              }

              if (!this.resetAllConfirm) {
                Text(this.t('Delete all data', '清空全部数据'))
                  .fontSize(13)
                  .fontColor(Palette.danger)
                  .width('100%')
                  .onClick(() => {
                    this.resetAllConfirm = true;
                    this.resetChildConfirm = false;
                  })
              } else {
                Column({ space: 8 }) {
                  Text(this.t('This deletes all learners, libraries and progress. Type DELETE to confirm.',
                    '这会删除所有孩子、词库和学习进度。请输入 DELETE 确认。'))
                    .fontSize(11)
                    .fontColor(Palette.danger)
                    .width('100%')
                  TextInput({ placeholder: 'DELETE', text: this.resetAllText })
                    .constraintSize({ minHeight: 40 })
                    .borderRadius(10)
                    .backgroundColor(Palette.bg)
                    .onChange((value: string) => {
                      this.resetAllText = value;
                    })
                  Row({ space: 10 }) {
                    Text(this.t('Cancel', '取消'))
                      .fontSize(12)
                      .fontColor(Palette.sub)
                      .onClick(() => {
                        this.resetAllConfirm = false;
                        this.resetAllText = '';
                      })
                    Blank()
                    Text(this.t('Delete all', '全部删除'))
                      .fontSize(12)
                      .fontColor(Palette.danger)
                      .onClick(() => {
                        this.resetEverything();
                      })
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(12)
                .backgroundColor(Palette.surface)
                .borderRadius(10)
              }
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Voice', '发音') })
            AppButton({
              label: this.t('Test English voice', '测试英文发音'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                TtsService.get().ensure();
                TtsService.get().speak('Hello, let us learn some English words.');
                this.onToast(this.t('Playing a test sentence', '正在播放测试语音'));
              }
            })
            AppButton({
              label: this.t('Install English voice', '安装英文语音'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.installVoice();
              }
            })
            Text(this.t('The English voice model may need to be downloaded the first time.',
              '首次使用时可能需要下载英文语音模型。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Parent PIN', '家长密码') })
            Text(this.t('Used to protect this settings page from children.', '用于防止孩子自行修改设置。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .width('100%')
            TextInput({ placeholder: this.t('New 4-digit PIN', '新的 4 位数字密码'), text: this.newPin })
              .type(InputType.NUMBER_PASSWORD)
              .maxLength(4)
              .constraintSize({ minHeight: 46 })
              .borderRadius(12)
              .backgroundColor(Palette.surface)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.newPin = value;
                this.pinError = '';
              })
            if (this.pinError.length > 0) {
              Text(this.pinError)
                .fontSize(12)
                .fontColor(Palette.danger)
                .width('100%')
            }
            AppButton({
              label: this.t('Save new PIN', '保存新密码'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.savePin();
              }
            })
          }
          .width('100%')

          Text(this.t('Memorize 1.0 · Local only · No account', 'Memorize 1.0 · 仅本地 · 无账号'))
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
      .fontColor(this.pauseRatio === value ? Palette.onPrimary : Palette.ink)
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .backgroundColor(this.pauseRatio === value ? Palette.primary : Palette.primarySoft)
      .borderRadius(10)
      .onClick(() => this.changePause(value))
  }
}
