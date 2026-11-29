import { common } from '@kit.AbilityKit';
import { AppStore, ImportReport } from '../data/AppStore';
import { FileService, SaveResult } from '../service/FileService';
import { serializeBackup } from '../logic/Scheduler';
import { pastedLibraryName } from '../logic/ImportName';
import { tr } from '../common/I18n';

// 一次导入/导出的结果。动作层只负责“读文件 → 解析 → 落盘 → 组织一句话”，
// 怎么显示（toast / 弹层）由视图决定——弹层需要组件上下文，不能搬到这里。
export class ActionOutcome {
  // 要说的那句话；空串表示用户取消，什么也不用说
  message: string = '';
  // 'result' / 'error'；空串表示只弹 toast，不写消息中心
  record: string = '';
  // 非空表示还要弹「缺词」结果层
  report: ImportReport | undefined = undefined;
  // 是否改动了数据：视图据此决定要不要 bump()
  changed: boolean = false;
}

// 「导入备份」的三选一确认。文案由动作层按当前语言生成，视图只负责弹出来。
export class BackupPrompt {
  title: string = '';
  message: string = '';
  cancel: string = '';
  skip: string = '';
  overwrite: string = '';
}

// Index 的媒体与业务动作，第一批：导入导出的文件编排。
// 视图只保留弹层与导航（都依赖组件上下文），其余都推到这里。
export class IndexActions {
  private store: AppStore;

  constructor(store: AppStore) {
    this.store = store;
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private noUser(): ActionOutcome {
    const outcome = new ActionOutcome();
    outcome.message = this.t('Add a user first', '请先添加用户');
    return outcome;
  }

  // 从文本文件导入：文件名即新词库名
  async importFromFile(context: common.UIAbilityContext, targetLibraryId: string): Promise<ActionOutcome> {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUser();
    }
    try {
      const picked = await FileService.pickText(context);
      if (picked === null) {
        return new ActionOutcome();
      }
      if (picked.tooLarge) {
        const outcome = new ActionOutcome();
        outcome.message = this.t('This file is too large. Split it into smaller files and try again.',
          '文件太大，请拆分成多个小文件后再导入。');
        outcome.record = 'error';
        return outcome;
      }
      return await this.importFromText(picked.text, picked.name, targetLibraryId, user.id);
    } catch (error) {
      const outcome = new ActionOutcome();
      outcome.message = this.t('Could not read the text file', '无法读取这个文本文件');
      outcome.record = 'error';
      return outcome;
    }
  }

  // 粘贴导入与文件导入共用同一套解析与落盘逻辑
  async importFromPasted(text: string, targetLibraryId: string): Promise<ActionOutcome> {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUser();
    }
    try {
      return await this.importFromText(text, pastedLibraryName(text), targetLibraryId, user.id);
    } catch (error) {
      const outcome = new ActionOutcome();
      outcome.message = this.t('Could not import the pasted text', '无法导入粘贴的内容');
      outcome.record = 'error';
      return outcome;
    }
  }

  private async importFromText(text: string, fileName: string, targetLibraryId: string,
    userId: string): Promise<ActionOutcome> {
    const outcome = new ActionOutcome();
    const report: ImportReport = this.store.parseImport(text, fileName, userId, targetLibraryId);
    if (report.empty) {
      outcome.message = this.t('No new words found in this content', '没有可导入的新词');
      outcome.record = 'result';
      return outcome;
    }
    await this.store.applyImport(report);
    outcome.changed = true;
    if (report.missing.length > 0) {
      // 缺词清单交给视图的结果层展示
      outcome.report = report;
      return outcome;
    }
    let message = this.t(`${report.wordCount} words imported · ${report.duplicates} duplicates skipped`,
      `已导入 ${report.wordCount} 个词 · 跳过 ${report.duplicates} 个重复词`);
    if (report.skipped > 0) {
      message += this.t(` · ${report.skipped} invalid lines skipped`, ` · 跳过 ${report.skipped} 行无效内容`);
    }
    message += this.t(' · Export a backup to keep it safe', ' · 建议导出一次备份');
    outcome.message = message;
    outcome.record = 'result';
    return outcome;
  }

  async exportBackup(context: common.UIAbilityContext): Promise<ActionOutcome> {
    const outcome = new ActionOutcome();
    try {
      // 备份文件里写入本次导出时间，但不提前改动运行中的提醒状态
      const content = serializeBackup(this.store.state, Date.now());
      const result = await FileService.saveText(context, 'memorize-backup.json', content);
      if (result === SaveResult.SAVED) {
        await this.store.markBackupExported();
        outcome.message = this.t('Backup saved', '备份已保存');
        outcome.record = 'result';
        outcome.changed = true;
        return outcome;
      }
      if (result === SaveResult.CANCELLED) {
        outcome.message = this.t('Export cancelled', '已取消导出');
        outcome.record = 'result';
        return outcome;
      }
      outcome.message = this.t('Could not export the backup', '无法导出备份');
      outcome.record = 'error';
      return outcome;
    } catch (error) {
      outcome.message = this.t('Could not export the backup', '无法导出备份');
      outcome.record = 'error';
      return outcome;
    }
  }

  // 覆盖还是跳过已有：用回调把「问用户」交回视图，动作层不碰 UI
  async importBackup(context: common.UIAbilityContext,
    ask: (prompt: BackupPrompt) => Promise<number>): Promise<ActionOutcome> {
    const outcome = new ActionOutcome();
    try {
      const picked = await FileService.pickBackup(context);
      if (picked === null) {
        return outcome;
      }
      if (picked.tooLarge) {
        outcome.message = this.t('This backup file is too large', '备份文件太大');
        outcome.record = 'error';
        return outcome;
      }
      const preview = this.store.previewBackup(picked.text);
      if (preview === null) {
        outcome.message = this.t('This file is not a Memorize backup', '这不是 Memorize 的备份文件');
        outcome.record = 'error';
        return outcome;
      }
      const prompt = new BackupPrompt();
      prompt.title = this.t('Import backup', '导入备份');
      prompt.message = this.t(
        `${preview.users} users, ${preview.libraries} libraries, ${preview.dictionary} words.\n\n` +
        'Skip existing keeps local data and adds only new items. Overwrite replaces all local data.',
        `${preview.users} 个用户、${preview.libraries} 个词库、${preview.dictionary} 个词条。\n\n` +
        '跳过已有：保留本地数据，只补充新内容。覆盖：用备份替换全部本地数据。');
      prompt.cancel = this.t('Cancel', '取消');
      prompt.skip = this.t('Skip existing', '跳过已有');
      prompt.overwrite = this.t('Overwrite', '覆盖');
      const choice = await ask(prompt);
      if (choice !== 1 && choice !== 2) {
        return outcome;
      }
      const ok = await this.store.applyBackup(picked.text, choice === 2);
      outcome.message = ok
        ? this.t('Backup imported', '备份已导入')
        : this.t('Could not import this backup', '无法导入这个备份');
      outcome.record = ok ? 'result' : 'error';
      outcome.changed = true;
      return outcome;
    } catch (error) {
      outcome.message = this.t('Could not import the backup', '导入备份失败');
      outcome.record = 'error';
      return outcome;
    }
  }
}
