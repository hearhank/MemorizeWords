import { AppStore } from '../data/AppStore';
import {
  DOMAIN_DICTIONARY, DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS
} from '../logic/BackupBundle';
import { AppButton, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

export const BACKUP_MODE_EXPORT: string = 'export';
export const BACKUP_MODE_IMPORT: string = 'import';

// 备份的分区选择：导出时勾什么写什么，导入时包里有什么就勾什么
@CustomDialog
export struct BackupDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  mode: string = BACKUP_MODE_EXPORT;
  // 可选域，按固定顺序展示
  domains: string[] = [];
  dictionaryCount: number = 0;
  userWordCount: number = 0;
  userCount: number = 0;
  audioCount: number = 0;
  onConfirm: (domains: string[], mergeToSystem: boolean) => void = () => {};
  onClosed: () => void = () => {};

  @State selected: Record<string, boolean> = {};
  // 导入专有：把用户词库并进系统词库，导入后只剩一份词典
  @State mergeToSystem: boolean = false;

  aboutToAppear(): void {
    const next: Record<string, boolean> = {};
    for (const domain of this.domains) {
      next[domain] = true;
    }
    this.selected = next;
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private isImport(): boolean {
    return this.mode === BACKUP_MODE_IMPORT;
  }

  private isOn(domain: string): boolean {
    return this.selected[domain] === true;
  }

  private toggle(domain: string): void {
    const next: Record<string, boolean> = {};
    for (const key of Object.keys(this.selected)) {
      next[key] = this.selected[key];
    }
    next[domain] = !this.isOn(domain);
    this.selected = next;
  }

  private chosen(): string[] {
    return this.domains.filter((domain: string) => this.isOn(domain));
  }

  private titleOf(domain: string): string {
    if (domain === DOMAIN_DICTIONARY) {
      return this.t('System dictionary', '系统词库');
    }
    if (domain === DOMAIN_USERWORDS) {
      return this.t('Your words', '用户词库');
    }
    if (domain === DOMAIN_USERS) {
      return this.t('Learners and progress', '用户信息');
    }
    return this.t('App settings', '通用配置');
  }

  private descOf(domain: string): string {
    if (domain === DOMAIN_DICTIONARY) {
      return this.t('Entries that ship with the app.', '随包词条。');
    }
    if (domain === DOMAIN_USERWORDS) {
      return this.isImport()
        ? this.t(`Word edits and added words, plus ${this.audioCount} recordings.`,
          `编辑与新增的词条，以及 ${this.audioCount} 段发音。`)
        : this.t('Word edits, added words and downloaded recordings.', '在线添加、编辑的词条与已下载的发音。');
    }
    if (domain === DOMAIN_USERS) {
      return this.isImport()
        ? this.t(`${this.userCount} learners with their libraries, rounds and records.`,
          `${this.userCount} 位学习者的词库、进度与记录。`)
        : this.t('Learners, libraries, progress and records.', '学习者、词库、进度与记录。');
    }
    return this.t('Display, pronunciation and lookup preferences.', '显示、发音与查词偏好。');
  }

  private countOf(domain: string): string {
    if (!this.isImport()) {
      return '';
    }
    if (domain === DOMAIN_DICTIONARY) {
      return `${this.dictionaryCount}`;
    }
    if (domain === DOMAIN_USERWORDS) {
      return `${this.userWordCount}`;
    }
    if (domain === DOMAIN_USERS) {
      return `${this.userCount}`;
    }
    return '';
  }

  @Builder
  domainRow(domain: string) {
    Row({ space: 10 }) {
      Text(this.isOn(domain) ? '☑' : '☐')
        .fontSize(18)
        .fontColor(this.isOn(domain) ? Palette.primary : Palette.sub)
      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(this.titleOf(domain))
            .fontSize(14)
            .fontColor(Palette.ink)
          if (this.countOf(domain).length > 0) {
            Text(this.countOf(domain))
              .fontSize(11)
              .fontColor(Palette.sub)
          }
        }
        Text(this.descOf(domain))
          .fontSize(11)
          .fontColor(Palette.sub)
          .lineHeight(15)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10, left: 12, right: 12 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
    .onClick(() => this.toggle(domain))
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.isImport()
          ? this.t('Import backup', '导入备份')
          : this.t('Export backup', '导出备份'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('✕')
          .fontSize(16)
          .fontColor(Palette.sub)
          .padding(6)
          .onClick(() => this.onClosed())
      }
      .width('100%')

      Text(this.isImport()
        ? this.t('Only the ticked parts are imported; everything else stays as it is.',
          '只导入勾选的部分，未勾选的本地数据保持不变。')
        : this.t('Only the ticked parts are written to the backup file.',
          '只把勾选的部分写进备份文件。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')

      ForEach(this.domains, (domain: string) => {
        this.domainRow(domain)
      }, (domain: string) => domain)

      if (this.isImport()) {
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text(this.t('Merge into the system dictionary', '合并到系统词库'))
              .fontSize(14)
              .fontColor(Palette.ink)
            Text(this.t('Folds your edits into the system entries so only one copy of each word remains.',
              '把你的编辑并进系统词条，导入后每个词只剩一份。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(15)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.mergeToSystem })
            .onChange((isOn: boolean) => {
              this.mergeToSystem = isOn;
            })
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
      }

      AppButton({
        label: this.isImport()
          ? this.t('Import selected', '导入所选')
          : this.t('Export selected', '导出所选'),
        isEnabled: this.chosen().length > 0,
        onTap: () => {
          if (this.chosen().length > 0) {
            this.onConfirm(this.chosen(), this.mergeToSystem);
          }
        }
      })
      AppButton({
        label: this.t('Cancel', '取消'),
        bg: Palette.chipBg,
        fg: Palette.sub,
        onTap: () => this.onClosed()
      })
    }
    .width('94%')
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(16)
  }
}
