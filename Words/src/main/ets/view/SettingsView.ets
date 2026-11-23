import { AppStore } from '../data/AppStore';
import { ChildProfile, Library, Settings } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { ReminderService } from '../service/ReminderService';
import { DEFAULT_LOOKUP_URL } from '../logic/DictionaryLookup';
import { AppButton, Chip, Palette, SectionTitle, Tag } from '../common/Ui';
import { WordLookupDialog } from './WordLookupDialog';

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
  @State reminderEnabled: boolean = false;
  @State reminderHour: number = 19;
  @State reminderMinute: number = 0;
  @State pinSettings: boolean = true;
  @State pinDelete: boolean = true;
  @State pinReset: boolean = true;
  @State pinGateAction: string = '';
  @State pinGateText: string = '';
  @State pinGateError: string = '';
  @State lookupUrl: string = '';
  @State lookupSaved: boolean = false;
  @State missingWords: string[] = [];
  @State missingQuery: string = '';
  @State missingAddWord: string = '';
  private lookupDialog: CustomDialogController | null = null;
  // 空串显示分类列表，其余值进入对应二级设置页
  @State section: string = '';

  aboutToAppear(): void {
    this.section = '';
    const settings = this.store.settings();
    this.lang = settings.uiLanguage;
    this.reminderEnabled = settings.reminderEnabled;
    this.reminderHour = settings.reminderHour;
    this.reminderMinute = settings.reminderMinute;
    this.pinSettings = settings.pinSettings;
    this.pinDelete = settings.pinDelete;
    this.pinReset = settings.pinReset;
    this.lookupUrl = settings.lookupUrl;
    this.refreshLists();
  }

  private refreshLists(): void {
    this.learnerList = this.store.state.children.slice();
    this.activeChildId = this.store.state.activeChildId;
    this.libraryList = this.libraries();
    this.missingWords = this.store.missingWordsForAllLibraries();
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
    return child ? child.name : 'User';
  }

  private zh(): boolean {
    return this.lang === 'zh';
  }

  private t(en: string, zhText: string): string {
    return this.zh() ? zhText : en;
  }

  private shown(section: string): Visibility {
    return this.section === section ? Visibility.Visible : Visibility.None;
  }

  // 只有一个设置项的分类直接放在一级页，不再进入二级
  private shownInline(): Visibility {
    return this.section === '' ? Visibility.Visible : Visibility.None;
  }

  private sectionTitle(): string {
    if (this.section === 'users') {
      return this.t('Users & libraries', '用户与词库');
    }
    if (this.section === 'study') {
      return this.t('Study preferences', '学习偏好');
    }
    if (this.section === 'voice') {
      return this.t('Lookup & voice', '查词与发音');
    }
    if (this.section === 'data') {
      return this.t('Data & backup', '数据与备份');
    }
    if (this.section === 'missing') {
      return this.t('Missing words', '缺失词条');
    }
    if (this.section === 'pin') {
      return this.t('Parent PIN', '家长密码');
    }
    return this.t('Settings', '设置');
  }

  private async saveSettings(next: Settings): Promise<void> {
    await this.store.updateSettings(next);
    this.onChange();
  }

  private saveLookupUrl(): void {
    const next = this.store.settings();
    const trimmed = this.lookupUrl.trim();
    next.lookupUrl = trimmed.length > 0 ? trimmed : DEFAULT_LOOKUP_URL;
    this.lookupUrl = next.lookupUrl;
    this.lookupSaved = true;
    this.saveSettings(next);
  }

  private missingList(): string[] {
    const q = this.missingQuery.trim().toLowerCase();
    if (q.length === 0) {
      return this.missingWords;
    }
    return this.missingWords.filter((word: string) => word.toLowerCase().includes(q));
  }

  // 打开时预填缺失词，查询成功后回填，确认后写入共享词典
  private openMissingLookup(word: string, showForm: boolean = true): void {
    const dialog = new CustomDialogController({
      builder: WordLookupDialog({
        initialWord: word,
        showForm: showForm,
        onSaved: () => {
          this.refreshLists();
          this.onChange();
        },
        onClosed: (): void => {
          this.lookupDialog?.close();
        },
        onToast: (message: string) => this.onToast(message)
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.lookupDialog = dialog;
    dialog.open();
  }

  // 手动输入任意单词或短语，打开查词弹窗后查询并确认入库
  private openMissingAdd(): void {
    const word = this.missingAddWord.trim();
    if (word.length === 0) {
      this.onToast(this.t('Enter a word first', '请先输入单词'));
      return;
    }
    this.missingAddWord = '';
    this.openMissingLookup(word, false);
  }

  private reminderTimeText(): string {
    const hh = this.reminderHour < 10 ? `0${this.reminderHour}` : `${this.reminderHour}`;
    const mm = this.reminderMinute < 10 ? `0${this.reminderMinute}` : `${this.reminderMinute}`;
    return `${hh}:${mm}`;
  }

  private setReminderEnabled(enabled: boolean): void {
    this.reminderEnabled = enabled;
    const next = this.store.settings();
    next.reminderEnabled = enabled;
    next.reminderHour = this.reminderHour;
    next.reminderMinute = this.reminderMinute;
    this.saveSettings(next);
    ReminderService.reschedule(this.store).catch(() => {});
    this.onToast(enabled
      ? this.t('Daily reminder is on', '每日提醒已开启')
      : this.t('Daily reminder is off', '每日提醒已关闭'));
  }

  private shiftReminder(delta: number): void {
    const total = (this.reminderHour * 60 + this.reminderMinute + delta + 1440) % 1440;
    this.reminderHour = Math.floor(total / 60);
    this.reminderMinute = total % 60;
    const next = this.store.settings();
    next.reminderHour = this.reminderHour;
    next.reminderMinute = this.reminderMinute;
    this.saveSettings(next);
    ReminderService.reschedule(this.store).catch(() => {});
  }

  private changePinScope(kind: string, value: boolean): void {
    const next = this.store.settings();
    if (kind === 'settings') {
      this.pinSettings = value;
      next.pinSettings = value;
    } else if (kind === 'delete') {
      this.pinDelete = value;
      next.pinDelete = value;
    } else {
      this.pinReset = value;
      next.pinReset = value;
    }
    this.saveSettings(next);
  }

  private gateDeleteLibrary(libraryId: string): void {
    if (this.store.settings().pinDelete) {
      this.pinGateAction = `library:${libraryId}`;
      this.pinGateText = '';
      this.pinGateError = '';
      return;
    }
    this.deleteLibrary(libraryId);
  }

  private gateReset(kind: string): void {
    if (this.store.settings().pinReset) {
      this.pinGateAction = kind;
      this.pinGateText = '';
      this.pinGateError = '';
      return;
    }
    if (kind === 'reset-child') {
      this.resetCurrentProgress();
    } else {
      this.resetEverything();
    }
  }

  private confirmPinGate(): void {
    if (!this.store.verifyPin(this.pinGateText)) {
      this.pinGateError = this.t('Wrong PIN. Try again.', '密码错误，请重试。');
      return;
    }
    const action = this.pinGateAction;
    this.pinGateAction = '';
    this.pinGateText = '';
    this.pinGateError = '';
    if (action === 'reset-child') {
      this.resetCurrentProgress();
    } else if (action === 'reset-all') {
      this.resetEverything();
    } else if (action.indexOf('library:') === 0) {
      this.deleteLibrary(action.substring('library:'.length));
    }
  }

  private cancelPinGate(): void {
    this.pinGateAction = '';
    this.pinGateText = '';
    this.pinGateError = '';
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
      this.onToast(this.t('This user already exists', '这个用户档案已存在'));
      return;
    }
    this.store.createChild(name);
    this.newChildName = '';
    this.refreshLists();
    this.onToast(this.t('User added', '已添加用户'));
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
      this.onToast(this.t('Add a user first', '请先添加用户'));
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
    this.onToast(this.t('Progress reset for this user', '已重置该用户的学习进度'));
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
          .onClick(() => {
            if (this.section.length > 0) {
              this.section = '';
            } else {
              this.onBack();
            }
          })
        Blank()
        Text(this.sectionTitle())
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
          if (this.section === '') {
            Column({ space: 8 }) {
              this.menuRow(this.t('Users & libraries', '用户与词库'),
                this.t(`${this.learnerList.length} learners · ${this.libraryList.length} libraries`,
                  `${this.learnerList.length} 位学习者 · ${this.libraryList.length} 个词库`),
                'users')
              this.menuRow(this.t('Study preferences', '学习偏好'),
                this.t(`${this.wordsPerSession} words/round · ${this.roundsPerDay} rounds/day`,
                  `每轮 ${this.wordsPerSession} 词 · 每天 ${this.roundsPerDay} 轮`),
                'study')
              this.menuRow(this.t('Lookup & voice', '查词与发音'),
                this.t(`${this.ipaAccent === 'us' ? 'US' : 'UK'} IPA · Online lookup`,
                  `${this.ipaAccent === 'us' ? '美式' : '英式'}音标 · 在线查词`),
                'voice')
              this.menuRow(this.t('Data & backup', '数据与备份'),
                this.t('Backup, dictionary and reset', '备份、词条与重置'),
                'data')
              this.menuRow(this.t('Missing words', '缺失词条'),
                this.t(`${this.missingWords.length} words not in the dictionary`,
                  `${this.missingWords.length} 个词未被词典收录`),
                'missing')
              this.menuRow(this.t('Parent PIN', '家长密码'),
                this.t('PIN and protection scope', '密码与保护范围'),
                'pin')
            }
            .width('100%')
          }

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
          .visibility(this.shown('study'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Users', '用户档案') })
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
                    Text(this.t('Delete this user and all progress?', '删除这个用户及其全部学习进度？'))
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
                        this.onToast(this.t('User deleted', '已删除用户'));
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
              TextInput({ placeholder: this.t('New user name', '新用户的名字'), text: this.newChildName })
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
          .visibility(this.shown('users'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Word libraries', '词库') })
            Text(this.t('A library usually holds one semester. Users choose a library and its units in the Words tab.',
              '一个词库一般是一学期的内容。用户在学习页的 Words 标签里选择词库和单元。'))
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
                      .onClick(() => this.gateDeleteLibrary(library.id))
                  }
                  .width('100%')
                  if (this.pinGateAction === `library:${library.id}`) {
                    this.pinGate()
                  }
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
          .visibility(this.shown('users'))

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
          .visibility(this.shown('study'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Daily reminder', '每日提醒') })
            Row() {
              Text(this.t('Daily reminder', '每日提醒'))
                .fontSize(14)
                .fontColor(Palette.ink)
              Blank()
              if (this.reminderEnabled) {
                Text(this.reminderTimeText())
                  .fontSize(13)
                  .fontColor(Palette.primary)
                  .margin({ right: 10 })
              }
              Toggle({ type: ToggleType.Switch, isOn: this.reminderEnabled })
                .onChange((isOn: boolean) => {
                  this.setReminderEnabled(isOn);
                })
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            if (this.reminderEnabled) {
              Row({ space: 8 }) {
                this.reminderTimeButton('-1h', -60)
                this.reminderTimeButton('-5m', -5)
                this.reminderTimeButton('+5m', 5)
                this.reminderTimeButton('+1h', 60)
              }
              .width('100%')
            }
            Text(this.t('If today\'s rounds are already finished, the reminder skips today.',
              '如果今天的轮次已经完成，提醒会跳过当天。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .visibility(this.shownInline())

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
              : this.t('Words with sounds, about 7 : 3 per round.',
                '单词为主、音标为辅，每轮比例约 7 : 3。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .visibility(this.shown('study'))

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
          .visibility(this.shown('study'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Online word lookup', '在线查词') })
            Text(this.t('Use {word} as the placeholder in the lookup URL. JSON dictionaries such as Youdao work best.',
              '查词地址用 {word} 作为占位符，推荐使用有道等 JSON 词典接口。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
            TextInput({ placeholder: DEFAULT_LOOKUP_URL, text: this.lookupUrl })
              .constraintSize({ minHeight: 44 })
              .borderRadius(12)
              .backgroundColor(Palette.surface)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.lookupUrl = value;
                this.lookupSaved = false;
              })
            if (this.lookupSaved) {
              Text(this.t('Lookup URL saved', '查词地址已保存'))
                .fontSize(11)
                .fontColor(Palette.primary)
                .width('100%')
            }
            AppButton({
              label: this.t('Save lookup URL', '保存查词地址'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.saveLookupUrl()
            })
          }
          .width('100%')
          .visibility(this.shown('voice'))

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
                Text(this.t("Reset this user's progress", '重置该用户的学习进度'))
                  .fontSize(13)
                  .fontColor(Palette.danger)
                  .width('100%')
                  .onClick(() => {
                    this.resetChildConfirm = true;
                    this.resetAllConfirm = false;
                  })
              } else {
                Row({ space: 8 }) {
                  Text(this.t('Reset reviews and history for this user?', '重置这个用户的复习记录与历史？'))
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
                      this.gateReset('reset-child');
                    })
                }
                .width('100%')
                if (this.pinGateAction === 'reset-child') {
                  this.pinGate()
                }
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
                  Text(this.t('This deletes all users, libraries and progress. Type DELETE to confirm.',
                    '这会删除所有用户、词库和学习进度。请输入 DELETE 确认。'))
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
                        this.gateReset('reset-all');
                      })
                  }
                  .width('100%')
                  if (this.pinGateAction === 'reset-all') {
                    this.pinGate()
                  }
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
          .visibility(this.shown('data'))

          if (this.section === 'missing') {
            Column({ space: 10 }) {
              SectionTitle({ title: this.t('Missing words', '缺失词条') })
              Text(this.t(
                'Words and phrases used in any user\'s libraries that the dictionary does not contain. Look one up online and add it here.',
                '所有用户词库中出现、但词典尚未收录的单词和短语。可以按已配置的在线词典查询后直接添加。'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .lineHeight(18)
                .width('100%')

              Row({ space: 8 }) {
                TextInput({
                  placeholder: this.t('Word or phrase to add', '输入要添加的单词或短语'),
                  text: this.missingAddWord
                })
                  .layoutWeight(1)
                  .constraintSize({ minHeight: 44 })
                  .borderRadius(12)
                  .backgroundColor(Palette.surface)
                  .padding({ left: 14, right: 14 })
                  .onChange((value: string) => {
                    this.missingAddWord = value;
                  })
                Text(this.t('Add', '添加'))
                  .fontSize(12)
                  .fontColor(Palette.onPrimary)
                  .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                  .backgroundColor(Palette.primary)
                  .borderRadius(10)
                  .onClick(() => this.openMissingAdd())
              }
              .width('100%')

              if (this.missingWords.length === 0) {
                Text(this.t('Every word in your libraries is already in the dictionary.',
                  '词库里的单词都已收录。'))
                  .fontSize(12)
                  .fontColor(Palette.sub)
                  .width('100%')
                  .padding(14)
                  .backgroundColor(Palette.surface)
                  .borderRadius(14)
              } else {
                TextInput({
                  placeholder: this.t('Search missing words', '搜索缺失词条'),
                  text: this.missingQuery
                })
                  .constraintSize({ minHeight: 44 })
                  .borderRadius(12)
                  .backgroundColor(Palette.surface)
                  .padding({ left: 14, right: 14 })
                  .onChange((value: string) => {
                    this.missingQuery = value;
                  })
                Text(this.t(`${this.missingList().length} of ${this.missingWords.length}`,
                  `${this.missingList().length} / ${this.missingWords.length}`))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width('100%')
                if (this.missingList().length === 0) {
                  Text(this.t('No matching words', '没有匹配的词条'))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .width('100%')
                } else {
                  ForEach(this.missingList(), (word: string) => {
                    Row() {
                      Text(word)
                        .fontSize(14)
                        .fontColor(Palette.warning)
                        .layoutWeight(1)
                      Text(this.t('Look up & add', '查询并添加'))
                        .fontSize(12)
                        .fontColor(Palette.primary)
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .backgroundColor(Palette.primarySoft)
                        .borderRadius(8)
                        .onClick(() => this.openMissingLookup(word))
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                    .backgroundColor(Palette.surface)
                    .borderRadius(10)
                  }, (word: string, index: number) => `${index}_${word}`)
                }
              }
            }
            .width('100%')
            .padding({ bottom: 24 })
          }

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
          .visibility(this.shown('voice'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Parent PIN', '家长密码') })
            Text(this.t('Used to protect this settings page from users.', '用于防止用户自行修改设置。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .width('100%')
            Text(this.t('Ask for the PIN when:', '以下操作需要密码：'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .width('100%')
            this.pinScopeRow(this.t('Opening settings', '打开设置'), 'settings', this.pinSettings)
            this.pinScopeRow(this.t('Deleting a word library', '删除词库'), 'delete', this.pinDelete)
            this.pinScopeRow(this.t('Resetting progress', '重置进度'), 'reset', this.pinReset)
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
          .visibility(this.shown('pin'))

          Text(this.t('Memorize 1.0 · Local only · No account', 'Memorize 1.0 · 仅本地 · 无账号'))
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 8, bottom: 28 })
            .visibility(this.shown(''))
        }
        .padding({ left: 20, right: 20 })
        .width('100%')
        .justifyContent(FlexAlign.Start)
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  menuRow(title: string, subtitle: string, key: string) {
    Row() {
      Column({ space: 3 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Text(subtitle)
          .fontSize(11)
          .fontColor(Palette.sub)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›')
        .fontSize(20)
        .fontColor(Palette.sub)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
    .onClick(() => {
      this.section = key;
    })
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

  @Builder
  reminderTimeButton(label: string, delta: number) {
    Text(label)
      .fontSize(12)
      .fontColor(Palette.primary)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .padding({ top: 8, bottom: 8 })
      .backgroundColor(Palette.primarySoft)
      .borderRadius(10)
      .onClick(() => this.shiftReminder(delta))
  }

  @Builder
  pinScopeRow(label: string, kind: string, value: boolean) {
    Row({ space: 8 }) {
      Text(label)
        .fontSize(13)
        .fontColor(Palette.ink)
        .layoutWeight(1)
      Chip({
        label: this.t('Ask', '需要'),
        active: value,
        onTap: () => this.changePinScope(kind, true)
      })
      Chip({
        label: this.t('Skip', '不需要'),
        active: !value,
        onTap: () => this.changePinScope(kind, false)
      })
    }
    .width('100%')
  }

  @Builder
  pinGate() {
    Column({ space: 8 }) {
      Text(this.t('Enter the parent PIN to continue.', '请输入家长密码后继续。'))
        .fontSize(12)
        .fontColor(Palette.sub)
        .width('100%')
      TextInput({ placeholder: this.t('4-digit PIN', '4 位数字密码'), text: this.pinGateText })
        .type(InputType.NUMBER_PASSWORD)
        .maxLength(4)
        .constraintSize({ minHeight: 44 })
        .borderRadius(10)
        .backgroundColor(Palette.bg)
        .onChange((value: string) => {
          this.pinGateText = value;
          this.pinGateError = '';
        })
        .onSubmit(() => {
          this.confirmPinGate();
        })
      if (this.pinGateError.length > 0) {
        Text(this.pinGateError)
          .fontSize(12)
          .fontColor(Palette.danger)
          .width('100%')
      }
      Row({ space: 10 }) {
        Text(this.t('Cancel', '取消'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .onClick(() => this.cancelPinGate())
        Blank()
        Text(this.t('Unlock', '解锁'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .onClick(() => this.confirmPinGate())
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(Palette.bg)
    .borderRadius(10)
  }
}
