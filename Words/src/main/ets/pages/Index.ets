import { common } from '@kit.AbilityKit';
import { AppStore, ImportReport } from './../data/AppStore';
import { CardTarget, ChildProfile, ItemKind, PlanResult, REASON_ALL_DONE, REASON_DAILY_LIMIT, REASON_NO_CARDS, REASON_NO_CHILD, REASON_NO_LEARNED, REASON_NO_LIBRARY, normWord, ttsPersonOf, ttsRateOf } from './../model/Models';
import { FileService, SaveResult } from './../service/FileService';
import { TtsService } from './../service/TtsService';
import { ReminderService } from './../service/ReminderService';
import { AppButton, Palette, applyTheme } from './../common/Ui';
import { TodayView } from './../view/TodayView';
import { SoundsView } from './../view/SoundsView';
import { ChartView } from './../view/ChartView';
import { ChildView } from './../view/ChildView';
import { StudyView } from './../view/StudyView';
import { PracticeView } from './../view/PracticeView';
import { CardView } from './../view/CardView';
import { SoundPracticeView } from './../view/SoundPracticeView';
import { PinView } from './../view/PinView';
import { LibraryDetailView } from './../view/LibraryDetailView';
import { LibraryManageView } from './../view/LibraryManageView';
import { ReportView } from './../view/ReportView';
import { UnitDetailView } from './../view/UnitDetailView';
import { DictionaryView } from './../view/DictionaryView';
import { SettingsView } from './../view/SettingsView';
import { CardConfigView } from './../view/CardConfigView';
import { MessagesView } from './../view/MessagesView';
import { tr } from './../common/I18n';
import { serializeBackup } from './../logic/Scheduler';

const CARD_STACK_LIMIT = 50;

@Entry
@Component
struct Index {
  private store: AppStore = AppStore.get();
  @State ready: boolean = false;
  // 数据/界面版本号：写操作或导航后 +1，驱动各 Tab 子视图重新读取 store（不销毁 Tabs）
  @State revision: number = 0;
  @State tab: number = 1;
  @State route: string = 'boot';
  @State routeSymbol: string = '';
  @State soundSymbols: string[] = [];
  @State routeLibraryId: string = '';
  @State routeUnitId: string = '';
  @State libraryBackRoute: string = 'main';
  @State dictBackRoute: string = 'main';
  @State reportBackRoute: string = 'settings';
  @State newChildName: string = '';
  @State cardStack: CardTarget[] = [];
  @State cardIndex: number = 0;
  @State cardReturnRoute: string = 'main';
  @State cardFormId: string = '';
  @State practiceReturnTab: number = 1;
  @State studyBackRoute: string = 'main';
  @State practiceBackRoute: string = 'main';
  @State settingsSection: string = '';
  @State settingsBackTick: number = 0;
  // 主界面重建计数器：返回主界面时 +1，重建 Today/Chart 等子树；切换孩子不再使用
  @State mainKey: number = 0;
  // 主题重建计数器：明暗色切换时 +1，按新配色重建整页容器
  @State themeKey: number = 0;
  @StorageProp('memorizeDark') @Watch('onThemeChanged') isDark: boolean = false;
  @StorageProp('cardRouteSeq') @Watch('onCardRoute') cardRouteSeq: number = 0;

  aboutToAppear(): void {
    applyTheme(this.isDark);
    this.boot();
  }

  // 按进入顺序支持系统返回：设置/词库/词条等回到各自进入它的页面
  onBackPress(): boolean {
    if (this.route === 'messages') {
      this.route = 'main';
      this.tab = 1;
      this.bump();
      return true;
    }
    if (this.route === 'sound-practice') {
      this.route = this.cardStack.length > 0 ? 'card' : 'main';
      this.bump();
      return true;
    }
    if (this.route === 'card') {
      this.closeCard();
      return true;
    }
    if (this.route === 'study') {
      this.leaveStudy();
      return true;
    }
    if (this.route === 'weak-study') {
      this.route = 'child';
      this.bump();
      return true;
    }
    if (this.route === 'practice') {
      this.leavePractice();
      return true;
    }
    if (this.route === 'child') {
      this.goMain(1);
      return true;
    }
    if (this.route === 'library') {
      this.closeLibrary();
      return true;
    }
    if (this.route === 'library-manage') {
      this.route = 'settings';
      this.bump();
      return true;
    }
    if (this.route === 'unit') {
      this.route = 'library';
      this.bump();
      return true;
    }
    if (this.route === 'dictionary') {
      this.route = this.dictBackRoute;
      this.bump();
      return true;
    }
    if (this.route === 'report') {
      this.route = this.reportBackRoute;
      this.bump();
      return true;
    }
    if (this.route === 'settings') {
      // 设置二级页先回到设置列表，再退出设置
      if (this.settingsSection.length > 0) {
        this.settingsBackTick += 1;
        return true;
      }
      this.goMain(1);
      return true;
    }
    if (this.route === 'pin' || this.route === 'card-config') {
      this.goMain(1);
      return true;
    }
    return false;
  }

  onCardRoute(): void {
    this.consumeCardRoute();
  }

  private consumeCardRoute(): void {
    if (!this.ready) {
      return;
    }
    const route = AppStorage.get<string>('cardRoute');
    if (route === 'word') {
      const word = AppStorage.get<string>('cardWord');
      AppStorage.setOrCreate('cardRoute', '');
      AppStorage.setOrCreate('cardWord', '');
      if (word !== undefined && word.length > 0) {
        this.tab = 1;
        this.startCard(ItemKind.WORD, word, 'main');
      }
      return;
    }
    if (route === 'chart') {
      AppStorage.setOrCreate('cardRoute', '');
      this.goMain(2);
      return;
    }
    if (route === 'settings') {
      AppStorage.setOrCreate('cardRoute', '');
      this.route = this.store.settings().pinSettings ? 'pin' : 'settings';
      this.bump();
      return;
    }
    if (route === 'card-config') {
      const formId = AppStorage.get<string>('cardFormId');
      AppStorage.setOrCreate('cardRoute', '');
      AppStorage.setOrCreate('cardFormId', '');
      this.cardFormId = formId === undefined ? '' : formId;
      this.route = 'card-config';
      this.bump();
      return;
    }
    if (route !== 'study') {
      return;
    }
    AppStorage.setOrCreate('cardRoute', '');
    this.tab = 1;
    this.route = 'main';
    this.startStudy();
  }

  onThemeChanged(): void {
    applyTheme(this.isDark);
    this.themeKey += 1;
  }

  private async boot(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.store.init(context);
    } catch (error) {
      this.toast(this.t('Failed to load local data', '本地数据加载失败'));
    }
    this.ready = true;
    this.route = this.store.state.children.length > 0 ? 'main' : 'onboarding';
    this.bump();
    this.syncTts();
    this.consumeCardRoute();
    // 启动时按当前设置刷新提醒；当天任务已完成会跳过今天
    ReminderService.reschedule(this.store).catch(() => {});
  }

  private bump(): void {
    this.revision += 1;
  }

  private createFirstLearner(): void {
    const name = this.newChildName.trim().length > 0 ? this.newChildName.trim() : 'User';
    this.newChildName = '';
    this.store.createChild(name);
    this.syncTts();
    this.route = 'main';
    this.bump();
  }

  // 把当前孩子的语速与音色同步给 TTS；切换孩子后同样调用
  private syncTts(): void {
    const child = this.store.activeChild();
    if (!child) {
      return;
    }
    TtsService.get().configure(ttsRateOf(child), ttsPersonOf(child));
  }

  // record 为空表示只弹提示；result/error 会同时写入 24 小时消息中心
  private toast(message: string, record: string = ''): void {
    if (record.length > 0) {
      const title = record === 'error' ? this.t('Error', '错误') : this.t('Result', '结果');
      this.store.logMessage(record, title, message);
    }
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
    } catch (error) {
    }
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private switchChild(childId: string): void {
    this.store.switchChild(childId);
    this.syncTts();
    // 提醒跳过今天的判断依赖当前孩子，切换后重新发布
    ReminderService.reschedule(this.store).catch(() => {});
    this.tab = 1;
    // 只通过 revision 让依赖当前孩子的子树刷新，避免整页 Tabs 重建导致闪动
    this.bump();
  }

  private activeChildName(): string {
    const child = this.store.activeChild();
    return child ? child.name : '';
  }

  private goMain(tabIndex: number): void {
    this.tab = tabIndex;
    this.route = this.store.state.children.length === 0 ? 'onboarding' : 'main';
    // 返回主界面时重建一次，确保今天页读取到最新的轮次状态
    this.mainKey += 1;
    this.bump();
  }

  private closeLibrary(): void {
    if (this.libraryBackRoute === 'child') {
      this.route = 'child';
      this.bump();
      return;
    }
    this.goMain(1);
  }

  private startCard(kind: ItemKind, key: string, returnRoute: string): void {
    this.cardStack = [{ kind: kind, key: key }];
    this.cardIndex = 0;
    this.cardReturnRoute = returnRoute;
    this.route = 'card';
    this.bump();
  }

  private pushCard(kind: ItemKind, key: string): void {
    const kept = this.cardStack.slice(0, this.cardIndex + 1);
    kept.push({ kind: kind, key: key });
    // 卡片历史最多保留 50 张，超出时丢弃最早的
    while (kept.length > CARD_STACK_LIMIT) {
      kept.shift();
    }
    this.cardStack = kept;
    this.cardIndex = kept.length - 1;
    this.route = 'card';
    this.bump();
  }

  private closeCard(): void {
    this.cardStack = [];
    this.cardIndex = 0;
    this.route = this.cardReturnRoute;
    this.bump();
  }

  private currentCardKind(): string {
    if (this.cardStack.length === 0 || this.cardIndex >= this.cardStack.length) {
      return 'word';
    }
    return this.cardStack[this.cardIndex].kind === ItemKind.WORD ? 'word' : 'phoneme';
  }

  private currentCardKey(): string {
    if (this.cardStack.length === 0 || this.cardIndex >= this.cardStack.length) {
      return '';
    }
    return this.cardStack[this.cardIndex].key;
  }

  private reasonText(reason: string): string {
    if (reason === REASON_NO_CHILD) {
      return this.t('Add a user first', '请先添加用户');
    }
    if (reason === REASON_NO_LIBRARY) {
      return this.t('Add a word library first', '请先添加词库');
    }
    if (reason === REASON_ALL_DONE) {
      return this.t('No more words to learn', '没有更多单词了');
    }
    if (reason === REASON_DAILY_LIMIT) {
      return this.t('Daily rounds finished. Come back tomorrow', '今天的学习轮次已用完，明天再来');
    }
    if (reason === REASON_NO_LEARNED) {
      return this.t('Learn a few words before practising', '先学几个词再练习');
    }
    if (reason === REASON_NO_CARDS) {
      return this.t('Nothing is due right now', '现在没有到期的内容');
    }
    return this.t('Nothing to do right now', '现在没有需要学习的内容');
  }

  // backRoute 记录学习从哪个页面进入，退出时原路返回
  private startStudy(backRoute: string = 'main'): void {
    const child = this.store.activeChild();
    if (!child) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    // 从单元进入是明确指定内容，不恢复上一轮学习快照
    const plan: PlanResult = this.store.startStudy(child.id, backRoute !== 'unit');
    if (plan.cards.length === 0) {
      this.toast(this.reasonText(plan.reason));
      this.bump();
      return;
    }
    this.studyBackRoute = backRoute;
    this.route = 'study';
    this.bump();
  }

  private leaveStudy(): void {
    if (this.studyBackRoute === 'unit') {
      this.route = 'unit';
      this.bump();
      return;
    }
    this.goMain(1);
  }

  // Today 页的复习提醒：只复习到期内容，数量取用户设置的每轮学习个数
  private startReview(): void {
    const child = this.store.activeChild();
    if (!child) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const plan: PlanResult = this.store.startReview(child.id);
    if (plan.cards.length === 0) {
      this.toast(this.reasonText(plan.reason));
      this.bump();
      return;
    }
    this.studyBackRoute = 'main';
    this.route = 'study';
    this.bump();
  }

  private startPractice(backRoute: string = 'main'): void {
    const child = this.store.activeChild();
    if (!child) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    // 练习刚学完的那一轮内容，单词与音标在同一个队列里
    const reason = this.store.startPractice(child.id);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.bump();
      return;
    }
    this.practiceBackRoute = backRoute;
    this.practiceReturnTab = 1;
    this.route = 'practice';
    this.bump();
  }

  private leavePractice(): void {
    if (this.practiceBackRoute === 'unit') {
      this.route = 'unit';
      this.bump();
      return;
    }
    this.goMain(this.practiceReturnTab);
  }

  // 图表页选中某一天后直接复习该天到期的词，不计入每日轮次
  private reviewDay(keys: string[]): void {
    const child = this.store.activeChild();
    if (!child) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const reason = this.store.startQuickReview(child.id, keys);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.bump();
      return;
    }
    this.practiceBackRoute = 'main';
    this.practiceReturnTab = 2;
    this.route = 'practice';
    this.bump();
  }

  // 首页错词本的一键重练：同样是临时队列，不消耗每日轮次
  private startPinnedReview(): void {
    const child = this.store.activeChild();
    if (!child) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const keys = this.store.pinnedWords(child.id);
    if (keys.length === 0) {
      this.toast(this.t('No pinned words yet', '还没有固定的错词'));
      this.bump();
      return;
    }
    const reason = this.store.startQuickReview(child.id, keys);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.bump();
      return;
    }
    this.practiceBackRoute = 'main';
    this.practiceReturnTab = 1;
    this.route = 'practice';
    this.bump();
  }

  // 弱项学习入口：最多取 10 个弱项词，可反复学习，不消耗每日轮次
  private startWeakStudy(): void {
    const child = this.store.activeChild();
    if (!child) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const count = this.store.startWeakStudy(child.id);
    if (count === 0) {
      this.toast(this.t('No weak words yet', '暂无弱项词'));
      this.bump();
      return;
    }
    this.route = 'weak-study';
    this.bump();
  }

  private async importWords(targetLibraryId: string): Promise<void> {
    const child = this.store.activeChild();
    if (!child) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const picked = await FileService.pickText(context);
      if (!picked) {
        return;
      }
      if (picked.tooLarge) {
        this.toast(this.t('This file is too large. Split it into smaller files and try again.',
          '文件太大，请拆分成多个小文件后再导入。'), 'error');
        return;
      }
      const report: ImportReport = this.store.parseImport(picked.text, picked.name, child.id, targetLibraryId);
      if (report.empty) {
        this.toast(this.t('No new words found in this file', '这个文件里没有新词'), 'result');
        return;
      }
      await this.store.applyImport(report);
      let message = this.t(`${report.wordCount} words imported · ${report.duplicates} duplicates skipped`,
        `已导入 ${report.wordCount} 个词 · 跳过 ${report.duplicates} 个重复词`);
      if (report.skipped > 0) {
        message += this.t(` · ${report.skipped} invalid lines skipped`, ` · 跳过 ${report.skipped} 行无效内容`);
      }
      if (report.missing.length > 0) {
        message += this.t(` · ${report.missing.length} missing from dictionary`,
          ` · 词典缺 ${report.missing.length} 个词`);
      }
      message += this.t(' · Export a backup to keep it safe', ' · 建议导出一次备份');
      this.toast(message, 'result');
      this.bump();
    } catch (error) {
      this.toast(this.t('Could not read the text file', '无法读取这个文本文件'), 'error');
    }
  }

  private async exportBackup(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      // 备份文件里写入本次导出时间，但不提前改动运行中的提醒状态
      const content = serializeBackup(this.store.state, Date.now());
      const result = await FileService.saveText(context, 'memorize-backup.json', content);
      if (result === SaveResult.SAVED) {
        await this.store.markBackupExported();
        this.toast(this.t('Backup saved', '备份已保存'), 'result');
        this.bump();
        return;
      }
      this.toast(result === SaveResult.CANCELLED
        ? this.t('Export cancelled', '已取消导出')
        : this.t('Could not export the backup', '无法导出备份'),
        result === SaveResult.CANCELLED ? 'result' : 'error');
    } catch (error) {
      this.toast(this.t('Could not export the backup', '无法导出备份'), 'error');
    }
  }

  private async importBackup(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const picked = await FileService.pickBackup(context);
      if (!picked) {
        return;
      }
      if (picked.tooLarge) {
        this.toast(this.t('This backup file is too large', '备份文件太大'), 'error');
        return;
      }
      const preview = this.store.previewBackup(picked.text);
      if (!preview) {
        this.toast(this.t('This file is not a Memorize backup', '这不是 Memorize 的备份文件'), 'error');
        return;
      }
      const message = this.t(
        `${preview.children} users, ${preview.libraries} libraries, ${preview.dictionary} words.\n\n` +
        'Skip existing keeps local data and adds only new items. Overwrite replaces all local data.',
        `${preview.children} 个用户、${preview.libraries} 个词库、${preview.dictionary} 个词条。\n\n` +
        '跳过已有：保留本地数据，只补充新内容。覆盖：用备份替换全部本地数据。');
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: this.t('Import backup', '导入备份'),
        message: message,
        buttons: [
          { text: this.t('Cancel', '取消'), color: '#6B7590' },
          { text: this.t('Skip existing', '跳过已有'), color: '#4F7CFF' },
          { text: this.t('Overwrite', '覆盖'), color: '#E5484D' }
        ]
      });
      if (result.index === 1 || result.index === 2) {
        const ok = await this.store.applyBackup(picked.text, result.index === 2);
        this.toast(ok
          ? this.t('Backup imported', '备份已导入')
          : this.t('Could not import this backup', '无法导入这个备份'), ok ? 'result' : 'error');
        this.bump();
      }
    } catch (error) {
      this.toast(this.t('Could not import the backup', '导入备份失败'), 'error');
    }
  }

  build() {
    Column() {
      ForEach([this.themeKey], (key: number) => {
        this.pageView()
      }, (key: number) => `${key}`)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  pageView() {
    Stack() {
      if (!this.ready) {
        Column() {
          Text('Memorize')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
          Text(this.t('Loading local data...', '正在载入本地数据...'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Palette.bg)
      } else if (this.route === 'onboarding') {
        this.onboardingView()
      } else if (this.route === 'main') {
        this.mainView()
      } else if (this.route === 'study') {
        StudyView({
          onChange: () => this.bump(),
          onExit: () => this.leaveStudy(),
          onDone: () => this.startPractice(this.studyBackRoute),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'study'),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, 'study'),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'child') {
        ChildView({
          revision: this.revision,
          onBack: () => this.goMain(1),
          onSwitch: (childId: string) => {
            this.switchChild(childId);
            this.route = 'main';
            this.bump();
          },
          onOpenLibrary: (libraryId: string) => {
            this.libraryBackRoute = 'child';
            this.routeLibraryId = libraryId;
            this.route = 'library';
            this.bump();
          },
          onStartWeakStudy: () => this.startWeakStudy(),
          onChange: () => this.bump()
        })
      } else if (this.route === 'weak-study') {
        StudyView({
          onChange: () => this.bump(),
          onExit: () => {
            this.route = 'child';
            this.bump();
          },
          onDone: () => {
            this.route = 'child';
            this.bump();
          },
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'weak-study'),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, 'weak-study'),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'practice') {
        PracticeView({
          onChange: () => this.bump(),
          onExit: () => this.leavePractice(),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, 'practice'),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'practice'),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'card') {
        CardView({
          revision: this.revision,
          cardKind: this.currentCardKind(),
          cardKey: this.currentCardKey(),
          cardIndex: this.cardIndex,
          cardTotal: this.cardStack.length,
          onRoot: () => {
            this.cardIndex = 0;
            this.bump();
          },
          onClose: () => this.closeCard(),
          onOpenWord: (word: string) => this.pushCard(ItemKind.WORD, normWord(word)),
          onOpenPhoneme: (symbol: string) => this.pushCard(ItemKind.PHONEME, symbol),
          onPracticeSound: (symbol: string) => {
            this.routeSymbol = symbol;
            this.soundSymbols = [];
            this.route = 'sound-practice';
            this.bump();
          },
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'sound-practice') {
        SoundPracticeView({
          revision: this.revision,
          symbol: this.routeSymbol,
          symbols: this.soundSymbols,
          onBack: () => {
            this.route = this.cardStack.length > 0 ? 'card' : 'main';
            this.bump();
          },
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'pin') {
        PinView({
          revision: this.revision,
          onSuccess: () => {
            this.route = 'settings';
            this.bump();
          },
          onBack: () => this.goMain(1)
        })
      } else if (this.route === 'library') {
        LibraryDetailView({
          revision: this.revision,
          libraryId: this.routeLibraryId,
          onBack: () => this.closeLibrary(),
          onOpenUnit: (libraryId: string, unitId: string) => {
            const child = this.store.activeChild();
            if (child) {
              this.store.focusUnit(child.id, libraryId, unitId);
            }
            this.routeLibraryId = libraryId;
            this.routeUnitId = unitId;
            this.route = 'unit';
            this.bump();
          },
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'library'),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'report') {
        ReportView({
          revision: this.revision,
          onBack: () => {
            this.route = this.reportBackRoute;
            this.bump();
          },
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'report')
        })
      } else if (this.route === 'library-manage') {
        LibraryManageView({
          revision: this.revision,
          libraryId: this.routeLibraryId,
          onBack: () => {
            this.route = 'settings';
            this.bump();
          },
          onImportUnits: (libraryId: string) => this.importWords(libraryId),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'unit') {
        UnitDetailView({
          revision: this.revision,
          libraryId: this.routeLibraryId,
          unitId: this.routeUnitId,
          onBack: () => {
            this.route = 'library';
            this.bump();
          },
          onStudy: () => this.startStudy('unit'),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'unit'),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'dictionary') {
        DictionaryView({
          revision: this.revision,
          onBack: () => {
            this.route = this.dictBackRoute;
            this.bump();
          },
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'dictionary'),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === 'card-config') {
        CardConfigView({
          revision: this.revision,
          formId: this.cardFormId,
          onBack: () => this.goMain(1),
          onChange: () => this.bump()
        })
      } else if (this.route === 'settings') {
        SettingsView({
          revision: this.revision,
          backTick: this.settingsBackTick,
          onSectionChange: (section: string) => {
            this.settingsSection = section;
          },
          onBack: () => this.goMain(1),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message),
          onImportWords: () => this.importWords(''),
          onImportBackup: () => this.importBackup(),
          onManageLibrary: (libraryId: string) => {
            this.routeLibraryId = libraryId;
            this.route = 'library-manage';
            this.bump();
          },
          onExportBackup: () => {
            this.exportBackup();
          },
          onOpenDictionary: () => {
            this.dictBackRoute = 'settings';
            this.route = 'dictionary';
            this.bump();
          },
          onOpenReport: () => {
            this.reportBackRoute = 'settings';
            this.route = 'report';
            this.bump();
          }
        })
      } else if (this.route === 'messages') {
        MessagesView({
          revision: this.revision,
          onBack: () => {
            this.route = 'main';
            this.tab = 1;
            this.bump();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  onboardingView() {
    Column({ space: 16 }) {
      Blank()
      Text('Memorize')
        .fontSize(34)
        .fontWeight(FontWeight.Bold)
        .fontColor(Palette.ink)
      Text(this.t('Learn English sounds and words with a memory curve.',
        '用记忆曲线学习英语音标和单词。'))
        .fontSize(14)
        .fontColor(Palette.sub)
        .textAlign(TextAlign.Center)
      Text(this.t('Create a profile for the first user to begin.', '给第一个用户建档，开始学习。'))
        .fontSize(13)
        .fontColor(Palette.sub)
      TextInput({ placeholder: this.t('User name', '用户名字'), text: this.newChildName })
        .constraintSize({ minHeight: 48 })
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .margin({ top: 8 })
        .onChange((value: string) => {
          this.newChildName = value;
        })
        .onSubmit(() => {
          this.createFirstLearner();
        })
      AppButton({
        label: this.t('Create user', '创建用户档案'),
        onTap: () => {
          this.createFirstLearner();
        }
      })
      Text(this.t('A starter library with 11 units is added automatically.',
        '会自动添加一个包含 11 个单元的初始词库。'))
        .fontSize(12)
        .fontColor(Palette.sub)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 28, right: 28, top: 48 })
    .justifyContent(FlexAlign.Start)
    .backgroundColor(Palette.bg)
  }

  @Builder
  mainView() {
    ForEach([this.mainKey], (key: number) => {
      this.mainBody()
    }, (key: number) => `${key}`)
  }

  @Builder
  mainBody() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Text('Memorize')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
        Row() {
          Text(this.t('Settings', '设置'))
            .fontSize(13)
            .fontColor(Palette.primary)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => {
              this.route = this.store.settings().pinSettings ? 'pin' : 'settings';
              this.bump();
            })
          Blank()
          Text(this.activeChildName())
            .fontSize(13)
            .fontColor(Palette.primary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 120 })
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => {
              this.route = 'child';
              this.bump();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Tabs({ barPosition: BarPosition.End, index: this.tab }) {
        TabContent() {
          SoundsView({
            revision: this.revision,
            onOpenSound: (symbol: string) => {
              this.tab = 0;
              this.startCard(ItemKind.PHONEME, symbol, 'main');
            }
          })
        }
        .tabBar(this.t('Sounds', '音标'))

        TabContent() {
          TodayView({
            revision: this.revision,
            onStudy: () => this.startStudy(),
            onOpenReport: () => {
              this.reportBackRoute = 'main';
              this.route = 'report';
              this.bump();
            },
            onOpenChart: () => {
              this.tab = 2;
              this.bump();
            },
            onExportBackup: () => {
              this.exportBackup();
            },
            onReviewPinned: () => this.startPinnedReview(),
            onReviewDue: () => this.startReview(),
            onPractice: () => this.startPractice(),
            onOpenMessages: () => {
              this.route = 'messages';
              this.bump();
            },
            onChange: () => this.bump()
          })
        }
        .tabBar(this.t('Today', '今天'))

        TabContent() {
          ChartView({
            revision: this.revision,
            onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), 'main'),
            onReviewWords: (keys: string[]) => this.reviewDay(keys)
          })
        }
        .tabBar(this.t('Chart', '图表'))
      }
      .layoutWeight(1)
      .barHeight(58)
      .onChange((index: number) => {
        this.tab = index;
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
