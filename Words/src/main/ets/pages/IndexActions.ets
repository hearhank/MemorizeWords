import { common } from '@kit.AbilityKit';
import { AppStore, ImportReport } from '../data/AppStore';
import { CardTarget, PlanResult, REASON_ALL_DONE, REASON_DAY_DONE, REASON_NO_CARDS, REASON_NO_LEARNED, REASON_NO_LIBRARY, REASON_NO_USER, REASON_ROUNDS_DONE } from '../model/Models';
import { FileService, SaveResult } from '../service/FileService';
import { serializeBackup } from '../logic/Scheduler';
import { pastedLibraryName } from '../logic/ImportName';
import { sliceFrom } from '../logic/Records';
import { ROUTE_MAIN, ROUTE_PRACTICE, ROUTE_STUDY, ROUTE_UNIT, ROUTE_USER, ROUTE_WEAK_STUDY, ROUTE_DICTIONARY, ROUTE_SETTINGS } from '../logic/Routes';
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
  // 以下四项是「跳转意图」：动作层只声明该去哪儿，执行与页面栈仍归 Index
  route: string = '';
  backTo: string = '';
  // 返回主界面时要回到哪个标签；-1 表示不变
  tab: number = -1;
  // true 表示同一段流程内换页（nav.replace），不叠返回记录
  replace: boolean = false;
  // 弱项/收藏学习结束后练习开不起来时，视图应离开该页
  leaveOnFailure: boolean = false;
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

  // 开不了的原因转成一句人话（原来在 Index 里，只被这些入口用到）
  private reasonText(reason: string): string {
    if (reason === REASON_NO_USER) {
      return this.t('Add a user first', '请先添加用户');
    }
    if (reason === REASON_NO_LIBRARY) {
      return this.t('Add a word library first', '请先添加词库');
    }
    if (reason === REASON_ALL_DONE) {
      return this.t('No more words to learn', '没有更多单词了');
    }
    if (reason === REASON_ROUNDS_DONE) {
      return this.t('Today\'s rounds are used up. Come back tomorrow', '今天的轮次已用完，明天再来');
    }
    if (reason === REASON_DAY_DONE) {
      return this.t("Today's words are all done. Come back tomorrow", '今天的词都练完了，明天再来');
    }
    if (reason === REASON_NO_LEARNED) {
      return this.t('Learn a few words before practising', '先学几个词再练习');
    }
    if (reason === REASON_NO_CARDS) {
      return this.t('Nothing is due right now', '现在没有到期的内容');
    }
    return this.t('Nothing to do right now', '现在没有需要学习的内容');
  }

  private noUserOutcome(): ActionOutcome {
    const outcome = new ActionOutcome();
    outcome.message = this.t('Add a user first', '请先添加用户');
    return outcome;
  }

  // 开始一轮学习。backRoute 记录从哪进来，退出时原路返回
  learn(backRoute: string): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    // 从单元进入是明确指定内容，不恢复上一轮学习快照
    const plan: PlanResult = this.store.startStudy(user.id, backRoute !== ROUTE_UNIT);
    if (plan.cards.length === 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.reasonText(plan.reason);
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_STUDY;
    outcome.backTo = backRoute;
    outcome.changed = true;
    return outcome;
  }

  // Today 页的复习提醒：只复习到期内容，数量取每轮学习个数
  review(): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    const plan: PlanResult = this.store.startReview(user.id);
    if (plan.cards.length === 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.reasonText(plan.reason);
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_STUDY;
    outcome.backTo = ROUTE_MAIN;
    outcome.changed = true;
    return outcome;
  }

  // fromStudy：学完直接进练习是同一段流程内的切换，不叠返回记录
  practice(backRoute: string, fromStudy: boolean): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    // 练习刚学完的那一轮内容，单词与音标在同一个队列里
    const reason = this.store.startPractice(user.id);
    if (reason.length > 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.reasonText(reason);
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_PRACTICE;
    outcome.backTo = backRoute;
    outcome.tab = 1;
    outcome.replace = fromStudy;
    outcome.changed = true;
    return outcome;
  }

  // 短时巩固：沿用该轮冻结的卡片与题型，按普通练习流程进；day 为空时取最近一条可练的链
  consolidation(day: string = '', round: number = -1): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    const reason = this.store.startConsolidationQuiz(user.id, day, round);
    if (reason.length > 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.reasonText(reason);
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_PRACTICE;
    outcome.backTo = ROUTE_MAIN;
    outcome.tab = 1;
    outcome.changed = true;
    return outcome;
  }

  // 弱项/收藏的一键练习：从指定卡片往后取一轮的数量
  mixedPractice(items: CardTarget[], index: number): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    const count = Math.max(1, this.store.settingsFor(user.id).wordsPerSession);
    const picked = sliceFrom(items, index, count);
    const reason = this.store.startMixedPractice(user.id, picked);
    if (reason.length > 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.reasonText(reason);
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_PRACTICE;
    outcome.backTo = ROUTE_MAIN;
    outcome.tab = 2;
    outcome.changed = true;
    return outcome;
  }

  // 首页错词本的一键重练：临时队列，不消耗每日轮次
  quickReview(): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    const keys = this.store.pinnedWords(user.id);
    if (keys.length === 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.t('No pinned words yet', '还没有固定的错词');
      outcome.changed = true;
      return outcome;
    }
    const reason = this.store.startQuickReview(user.id, keys);
    if (reason.length > 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.reasonText(reason);
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_PRACTICE;
    outcome.backTo = ROUTE_MAIN;
    outcome.tab = 1;
    outcome.changed = true;
    return outcome;
  }

  // 首页薄弱项入口：直接开一轮弱项学习
  weakStudy(): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    const count = this.store.startWeakStudy(user.id);
    if (count === 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.t('No weak items yet', '还没有薄弱项');
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_WEAK_STUDY;
    outcome.backTo = ROUTE_MAIN;
    outcome.changed = true;
    return outcome;
  }

  // 收藏夹点词：从该词起取一段学习，学完接着练这一段
  pinnedStudy(keys: string[], backRoute: string): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    const count = this.store.startPinnedStudy(user.id, keys);
    if (count === 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.t('No pinned words yet', '还没有固定的错词');
      outcome.changed = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_WEAK_STUDY;
    outcome.backTo = backRoute;
    outcome.changed = true;
    return outcome;
  }

  // 弱项学习结束后的那一轮练习；开不起来时由视图离开该页
  pinnedPractice(keys: string[]): ActionOutcome {
    const user = this.store.activeUser();
    if (!user) {
      return this.noUserOutcome();
    }
    const reason = this.store.startQuickReview(user.id, keys);
    if (reason.length > 0) {
      const outcome = new ActionOutcome();
      outcome.message = this.reasonText(reason);
      outcome.leaveOnFailure = true;
      return outcome;
    }
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_PRACTICE;
    outcome.backTo = ROUTE_USER;
    outcome.tab = 1;
    outcome.changed = true;
    return outcome;
  }

  // 词条管理页：补词是从零开始的动作；backRoute 为空时回设置
  openDictionary(backRoute: string): ActionOutcome {
    const outcome = new ActionOutcome();
    outcome.route = ROUTE_DICTIONARY;
    outcome.backTo = backRoute.length > 0 ? backRoute : ROUTE_SETTINGS;
    outcome.changed = true;
    return outcome;
  }
}
