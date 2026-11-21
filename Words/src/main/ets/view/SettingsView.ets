import { AppStore } from '../data/AppStore';
import { ChildProfile, Settings } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { AppButton, Chip, Palette, SectionTitle, Tag } from '../common/Ui';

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
  @State newPin: string = '';
  @State pinError: string = '';

  private zh(): boolean {
    return this.store.settings().uiLanguage === 'zh';
  }

  private t(en: string, zhText: string): string {
    return this.zh() ? zhText : en;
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

  private changeLanguage(lang: string): void {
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
            ForEach(this.store.state.children, (child: ChildProfile) => {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Text(child.name)
                    .fontSize(16)
                    .fontColor(Palette.ink)
                  if (child.id === this.store.state.activeChildId) {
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
                .height(44)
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
            SectionTitle({ title: this.t('Daily rounds', '每日学习节奏') })
            this.stepper(this.t('Words per round', '每轮词数'), `${this.settingsOrDefault().wordsPerSession}`, -1, 1)
            this.stepper(this.t('Rounds per day', '每天轮数'), `${this.settingsOrDefault().maxSessionsPerDay}`, -2, 2)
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
            SectionTitle({ title: this.t('Data', '数据') })
            AppButton({
              label: this.t('Import words from a text file', '从文本文件导入词库'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => this.onImportWords()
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
              .height(46)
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
      .fontColor(this.settingsOrDefault().pauseNewRatio === value ? '#FFFFFF' : Palette.ink)
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .backgroundColor(this.settingsOrDefault().pauseNewRatio === value ? Palette.primary : Palette.primarySoft)
      .borderRadius(10)
      .onClick(() => this.changePause(value))
  }
}
