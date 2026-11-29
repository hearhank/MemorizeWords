import { common } from '@kit.AbilityKit';
import { AppStore, ImportReport } from './../data/AppStore';
import { CardTarget, UserProfile, ItemKind, PlanResult, REASON_ALL_DONE, REASON_DAILY_LIMIT, REASON_NO_CARDS, REASON_NO_USER, REASON_NO_LEARNED, REASON_NO_LIBRARY, normWord, ttsPersonOf, ttsRateOf } from './../model/Models';
import { FileService, SaveResult } from './../service/FileService';
import { AudioFacade } from './../service/AudioFacade';

import { AppButton, Palette, applyTheme } from './../common/Ui';
import { TodayView } from './../view/TodayView';
import { SoundsView } from './../view/SoundsView';
import { RecordsView } from './../view/RecordsView';
import { UserView } from './../view/UserView';
import { FavoritesView } from './../view/FavoritesView';
import { UserLibrariesView } from './../view/UserLibrariesView';
import { StudyView } from './../view/StudyView';
import { PracticeView } from './../view/PracticeView';
import { CardView } from './../view/CardView';
import { SoundPracticeView } from './../view/SoundPracticeView';
import { PinView } from './../view/PinView';
import { LibraryDetailView } from './../view/LibraryDetailView';
import { LibraryManageView } from './../view/LibraryManageView';
import { ReportView } from './../view/ReportView';
import { RoundWordsView } from './../view/RoundWordsView';
import { UnitDetailView } from './../view/UnitDetailView';
import { DictionaryView } from './../view/DictionaryView';
import { SettingsView } from './../view/SettingsView';
import { CardConfigView } from './../view/CardConfigView';
import { MessagesView } from './../view/MessagesView';
import { ConfirmDialog } from './../view/ConfirmDialog';
import { ImportResultDialog } from './../view/ImportResultDialog';
import { tr } from './../common/I18n';
import { serializeBackup } from './../logic/Scheduler';
import { BackCommand, BackKind, NavState, resolveBack } from './../logic/NavState';
import {
  CARD_LINK_CHART, CARD_LINK_CONFIG, CARD_LINK_SETTINGS, CARD_LINK_STUDY, CARD_LINK_WORD,
  ROUTE_BOOT, ROUTE_CARD, ROUTE_CARD_CONFIG, ROUTE_CARD_DEMO, ROUTE_DICTIONARY, ROUTE_FAVORITES,
  ROUTE_LIBRARY, ROUTE_LIBRARY_MANAGE, ROUTE_MAIN, ROUTE_MESSAGES, ROUTE_ONBOARDING, ROUTE_PIN,
  ROUTE_PRACTICE, ROUTE_REPORT, ROUTE_ROUND_WORDS, ROUTE_SETTINGS, ROUTE_SOUND_PRACTICE,
  ROUTE_STUDY, ROUTE_UNIT, ROUTE_USER, ROUTE_USER_LIBRARIES, ROUTE_WEAK_STUDY
} from './../logic/Routes';
import {
  DEMO_SOUND_CARD,
  DEMO_SOUND_VIEW_CARD,
  DEMO_STUDY_PHONEME,
  DEMO_STUDY_WORD,
  DEMO_WORD_CARD,
  demoCardWords,
  demoPhonemeSymbols,
  demoQuiz,
  demoQuizQuestions,
  demoQuizType,
  demoSession,
  demoStudyCards
} from './../logic/CardDemo';
import { sliceFrom } from './../logic/Records';
import {
  CardStackState,
  cardAt,
  cardKindName,
  cardListStack,
  emptyCardStack,
  pushCardStack,
  singleCardStack
} from './../logic/CardStack';

@Entry
@Component
struct Index {
  private store: AppStore = AppStore.get();
  @State ready: boolean = false;
  // 数据/界面版本号：写操作或导航后 +1，驱动各 Tab 子视图重新读取 store（不销毁 Tabs）
  @State revision: number = 0;
  @State tab: number = 1;
  @State route: string = ROUTE_BOOT;
  @State routeSymbol: string = '';
  @State soundSymbols: string[] = [];
  @State routeLibraryId: string = '';
  @State routeUnitId: string = '';
  @State dictSpecMode: boolean = false;
  @State dictAddWord: string = '';
  // 词典页标题跟着进入它的菜单项走
  @State dictTitle: string = '';
  @State newUserName: string = '';
  @State cardStack: CardTarget[] = [];
  @State cardIndex: number = 0;
  @State cardFormId: string = '';
  // 收藏学习结束后接一轮练习；弱项/收藏学习的去向由 nav 记录
  @State weakPracticeAfter: boolean = false;
  @State pinnedStudyKeys: string[] = [];
  @State settingsSection: string = '';
  @State settingsBackTick: number = 0;
  private switchDialog: CustomDialogController | null = null;
  private importDialog: CustomDialogController | null = null;
  // 卡片示例：当前示例类型，以及词卡示例的随机词表
  @State demoType: string = '';
  @State demoWordKeys: string[] = [];
  @State demoCardIndex: number = 0;
  // 回到主界面时重建 Today 子树：常驻挂载下 revision 变化不足以保证重算轮次状态
  @State todayKey: number = 0;
  // 页面栈与回退目标；route 仍以 @State 镜像供 build 使用
  private nav: NavState = new NavState();
  // 主界面常驻后，返回主界面时用控制器切回指定 tab
  private tabsController: TabsController = new TabsController();
  // 主题重建计数器：明暗色切换时 +1，按新配色重建整页容器
  @State themeKey: number = 0;
  // 整页重建计数器：语言切换、切换用户、首次建档后强制重绘，否则外层 ForEach 会复用旧节点
  @State pageGen: number = 0;
  // 顶部用户名的展示副本：store 里的 activeUserId 不是可观测状态，必须落到 @State 才会重绘
  @State activeUserName: string = '';
  private uiLang: string = '';
  private uiUser: string = '';
  @StorageProp('memorizeDark') @Watch('onThemeChanged') isDark: boolean = false;
  @StorageProp('cardRouteSeq') @Watch('onCardRoute') cardRouteSeq: number = 0;

  aboutToAppear(): void {
    applyTheme(this.isDark);
    this.uiLang = this.store.state.settings.uiLanguage;
    this.uiUser = this.store.state.activeUserId;
    this.activeUserName = this.userNameOfActive();
    this.boot();
  }

  // 返回规则集中在 logic/NavState.resolveBack，这里只负责执行副作用
  onBackPress(): boolean {
    const command = resolveBack(this.nav.route(), this.nav.backTo(),
      { cardDepth: this.cardStack.length, sectionOpen: this.settingsSection.length > 0 });
    return this.applyBack(command);
  }

  private applyBack(command: BackCommand): boolean {
    if (command.kind === BackKind.POP) {
      if (this.route === ROUTE_CARD_DEMO) {
        this.store.endDemo();
      }
      this.popOr(command.route);
      return true;
    }
    if (command.kind === BackKind.ROUTE) {
      this.route = command.route;
      this.bump();
      return true;
    }
    if (command.kind === BackKind.EXIT_MAIN) {
      this.goMain(command.tab);
      return true;
    }
    if (command.kind === BackKind.CLOSE_CARD) {
      this.closeCard();
      return true;
    }
    if (command.kind === BackKind.LEAVE_STUDY) {
      this.leaveStudy();
      return true;
    }
    if (command.kind === BackKind.LEAVE_WEAK) {
      this.leaveWeakStudy();
      return true;
    }
    if (command.kind === BackKind.LEAVE_PRACTICE) {
      this.leavePractice();
      return true;
    }
    if (command.kind === BackKind.SECTION_BACK) {
      this.settingsBackTick += 1;
      return true;
    }
    return false;
  }

  // 页面上的返回按钮与系统返回一致，避免两套规则分叉
  private back(): void {
    this.onBackPress();
  }

  // 弹回上一页；栈里不是预期页面时按预期路由落位，避免卡在原页
  private popOr(expected: string): void {
    const prev = this.nav.backEntry();
    if (prev !== null && prev.route === expected && this.nav.pop()) {
      this.route = this.nav.route();
      const tab = this.nav.tab();
      if (tab >= 0) {
        this.tab = tab;
      }
      // 回到首页时 Today 也要重算：它按 todayKey 重建，只靠 revision 不够
      if (this.route === ROUTE_MAIN) {
        this.todayKey += 1;
      }
      this.bump();
      return;
    }
    // 栈与当前路由脱节时按预期路由落位，并同步 nav，避免后续返回读到脏条目
    this.nav.replace(expected, this.nav.backTo());
    this.route = expected;
    this.bump();
  }

  onCardRoute(): void {
    this.consumeCardRoute();
  }

  private consumeCardRoute(): void {
    if (!this.ready) {
      return;
    }
    const route = AppStorage.get<string>('cardRoute');
    if (route === CARD_LINK_WORD) {
      AppStorage.setOrCreate('cardRoute', '');
      AppStorage.setOrCreate('cardWord', '');
      // 单词卡片点开显示本轮的一组单词，而不是单个词
      this.selectTab(1);
      this.nav.enter(ROUTE_ROUND_WORDS, ROUTE_MAIN);
      this.route = ROUTE_ROUND_WORDS;
      this.bump();
      return;
    }
    if (route === CARD_LINK_CHART) {
      AppStorage.setOrCreate('cardRoute', '');
      // 桌面卡片的长图入口指向学习报告：真正带图表的就是这个页面
      this.selectTab(1);
      this.nav.enter(ROUTE_REPORT, ROUTE_MAIN);
      this.route = ROUTE_REPORT;
      this.bump();
      return;
    }
    if (route === CARD_LINK_SETTINGS) {
      AppStorage.setOrCreate('cardRoute', '');
      const target = this.store.settings().pinSettings ? ROUTE_PIN : ROUTE_SETTINGS;
      this.settingsSection = '';
      this.nav.enter(target, ROUTE_MAIN);
      this.route = target;
      this.bump();
      return;
    }
    if (route === CARD_LINK_CONFIG) {
      const formId = AppStorage.get<string>('cardFormId');
      AppStorage.setOrCreate('cardRoute', '');
      AppStorage.setOrCreate('cardFormId', '');
      this.cardFormId = formId === undefined ? '' : formId;
      this.nav.enter(ROUTE_CARD_CONFIG, ROUTE_MAIN);
      this.route = ROUTE_CARD_CONFIG;
      this.bump();
      return;
    }
    if (route !== CARD_LINK_STUDY) {
      return;
    }
    AppStorage.setOrCreate('cardRoute', '');
    this.selectTab(1);
    this.nav.reset(ROUTE_MAIN, 1);
    this.route = ROUTE_MAIN;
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
    this.nav.reset(this.store.state.users.length > 0 ? ROUTE_MAIN : ROUTE_ONBOARDING, 1);
    this.route = this.nav.route();
    this.bump();
    this.syncTts();
    this.consumeCardRoute();
    // 启动时按当前设置刷新提醒；当天任务已完成会跳过今天
    this.store.refreshReminder();
  }

  private bump(): void {
    // 语言切换后所有静态文案（含标签页标题）都要重算，靠 revision 不够
    const lang = this.store.state.settings.uiLanguage;
    if (lang !== this.uiLang) {
      this.uiLang = lang;
      this.pageGen += 1;
    }
    // 当前用户同理：首页顶部的用户名、词库、轮次都是构建期算出的，换人必须整页重建
    const activeUserId = this.store.state.activeUserId;
    if (activeUserId !== this.uiUser) {
      this.uiUser = activeUserId;
      this.pageGen += 1;
    }
    // 顶部用户名是构建期算出的裸字符串，只有写回 @State 才能让那个 chip 重绘
    this.activeUserName = this.userNameOfActive();
    this.revision += 1;
  }

  // tab 与导航栈保持同步：手动切标签后返回主界面才能回到原标签
  private selectTab(index: number): void {
    const changed = this.tab !== index;
    this.tab = index;
    this.nav.setTab(index);
    // 挂载时的 onChange 与当前值相同时不重复刷新，避免渲染循环
    if (!changed) {
      return;
    }
    // 切到哪个标签就刷新哪个：Today 子树按 todayKey 重建，其余靠 revision
    if (index === 1) {
      this.todayKey += 1;
    }
    this.bump();
  }

  private createFirstLearner(): void {
    const name = this.newUserName.trim().length > 0 ? this.newUserName.trim() : 'User';
    this.newUserName = '';
    this.store.createUser(name);
    this.syncTts();
    this.nav.reset(ROUTE_MAIN, 1);
    this.route = ROUTE_MAIN;
    // 从引导页切到主界面：必须重建整页，否则外层 ForEach 复用旧节点会停在空白页
    this.pageGen += 1;
    this.bump();
  }

  // 把当前用户的语速与音色同步给 TTS；切换用户后同样调用
  private syncTts(): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    AudioFacade.configure(ttsRateOf(user), ttsPersonOf(user));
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

  private switchUser(userId: string): void {
    this.store.switchUser(userId);
    this.syncTts();
    this.selectTab(1);
    // 整页重建交给 bump() 里的 activeUserId 检测
    this.bump();
  }

  private userNameOfActive(): string {
    const user = this.store.activeUser();
    return user ? user.name : '';
  }

  private goMain(tabIndex: number): void {
    this.tab = tabIndex;
    try {
      this.tabsController.changeIndex(tabIndex);
    } catch (error) {
      // Tabs 尚未挂载时忽略，index 参数仍会生效
    }
    this.settingsSection = '';
    this.todayKey += 1;
    this.nav.reset(this.store.state.users.length === 0 ? ROUTE_ONBOARDING : ROUTE_MAIN, tabIndex);
    this.route = this.nav.route();
    this.bump();
  }

  private closeLibrary(): void {
    const back = this.nav.backTo();
    if (back === ROUTE_USER || back === ROUTE_USER_LIBRARIES) {
      this.popOr(back);
      return;
    }
    this.goMain(1);
  }

  // 打开其他词库的单元等于切换当前词库：先说明进度不会丢，再落游标
  private requestOpenUnit(libraryId: string, unitId: string): void {
    const user = this.store.activeUser();
    if (!user) {
      this.openUnit(libraryId, unitId);
      return;
    }
    const current = this.store.currentLibraryFor(user.id);
    if (current === undefined || current.id === libraryId) {
      this.openUnit(libraryId, unitId);
      return;
    }
    const dialog = new CustomDialogController({
      builder: ConfirmDialog({
        title: this.t('Switch library', '切换词库'),
        body: this.t(
          'The next round will study words from this library. Progress in another library is kept — switch back any time to continue.',
          '下一轮会改成学习本词库的词。其他词库的学习进度会保留，随时切回可以继续。'),
        confirmLabel: this.t('Switch', '切换'),
        cancelLabel: this.t('Cancel', '取消'),
        onConfirm: (): void => {
          this.switchDialog?.close();
          this.openUnit(libraryId, unitId);
        },
        onClosed: (): void => {
          this.switchDialog?.close();
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.switchDialog = dialog;
    dialog.open();
  }

  private openUnit(libraryId: string, unitId: string): void {
    const user = this.store.activeUser();
    if (user) {
      this.store.focusUnit(user.id, libraryId, unitId);
    }
    this.routeLibraryId = libraryId;
    this.routeUnitId = unitId;
    this.nav.enter(ROUTE_UNIT, ROUTE_LIBRARY);
    this.route = ROUTE_UNIT;
    this.bump();
  }

  // 导入有缺词时弹结果层，把缺词和处理入口一起给出来
  private showImportResult(report: ImportReport): void {
    const dialog = new CustomDialogController({
      builder: ImportResultDialog({
        imported: report.wordCount,
        duplicates: report.duplicates,
        skipped: report.skipped,
        missing: report.missing.slice(),
        onOpenMissing: (): void => {
          this.importDialog?.close();
          this.openMissingDictionary();
        },
        onClosed: (): void => {
          this.importDialog?.close();
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.importDialog = dialog;
    dialog.open();
  }

  private openMissingDictionary(): void {
    const from = this.nav.route();
    this.dictSpecMode = true;
    this.dictAddWord = '';
    this.dictTitle = this.t('Normalize entries', '词条规范');
    this.nav.enter(ROUTE_DICTIONARY, from.length > 0 ? from : ROUTE_SETTINGS);
    this.route = ROUTE_DICTIONARY;
    this.bump();
  }

  private startCard(kind: ItemKind, key: string, returnRoute: string): void {
    const next: CardStackState = singleCardStack(kind, key);
    this.cardStack = next.items;
    this.cardIndex = next.index;
    this.nav.enter(ROUTE_CARD, returnRoute);
    this.route = ROUTE_CARD;
    this.bump();
  }

  private pushCard(kind: ItemKind, key: string): void {
    const next: CardStackState = pushCardStack(this.cardStack, this.cardIndex, kind, key);
    this.cardStack = next.items;
    this.cardIndex = next.index;
    this.route = ROUTE_CARD;
    this.bump();
  }

  private closeCard(): void {
    const next: CardStackState = emptyCardStack();
    this.cardStack = next.items;
    this.cardIndex = next.index;
    const back = this.nav.backTo();
    if (back.length === 0) {
      this.route = ROUTE_MAIN;
      this.bump();
      return;
    }
    this.popOr(back);
  }

  private currentCardKind(): string {
    const target = cardAt(this.cardStack, this.cardIndex);
    return target === undefined ? 'word' : cardKindName(target.kind);
  }

  private currentCardKey(): string {
    const target = cardAt(this.cardStack, this.cardIndex);
    return target === undefined ? '' : target.key;
  }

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
  private startStudy(backRoute: string = ROUTE_MAIN): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    // 从单元进入是明确指定内容，不恢复上一轮学习快照
    const plan: PlanResult = this.store.startStudy(user.id, backRoute !== ROUTE_UNIT);
    if (plan.cards.length === 0) {
      this.toast(this.reasonText(plan.reason));
      this.bump();
      return;
    }
    this.nav.enter(ROUTE_STUDY, backRoute);
    this.route = ROUTE_STUDY;
    this.bump();
  }

  private leaveStudy(): void {
    if (this.nav.backTo() === ROUTE_UNIT) {
      this.popOr(ROUTE_UNIT);
      return;
    }
    this.goMain(1);
  }

  // Today 页的复习提醒：只复习到期内容，数量取用户设置的每轮学习个数
  private startReview(): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const plan: PlanResult = this.store.startReview(user.id);
    if (plan.cards.length === 0) {
      this.toast(this.reasonText(plan.reason));
      this.bump();
      return;
    }
    this.nav.enter(ROUTE_STUDY, ROUTE_MAIN);
    this.route = ROUTE_STUDY;
    this.bump();
  }

  private startPractice(backRoute: string = ROUTE_MAIN): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    // 练习刚学完的那一轮内容，单词与音标在同一个队列里
    const reason = this.store.startPractice(user.id);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.bump();
      return;
    }
    // 学完直接进练习是同一段流程内的切换，不叠返回记录
    if (this.nav.route() === ROUTE_STUDY) {
      this.nav.replace(ROUTE_PRACTICE, backRoute, 1);
    } else {
      this.nav.enter(ROUTE_PRACTICE, backRoute, 1);
    }
    this.route = ROUTE_PRACTICE;
    this.bump();
  }

  // 短时巩固：沿用第 1 轮冻结的整轮卡片与题型，按普通练习流程进入
  // replay = true：从消息中心补练，不计任何一轮的完成
  private startConsolidation(replay: boolean = false): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const reason = this.store.startConsolidationQuiz(user.id, replay);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.bump();
      return;
    }
    this.nav.enter(ROUTE_PRACTICE, ROUTE_MAIN, 1);
    this.route = ROUTE_PRACTICE;
    this.bump();
  }

  // 回到前台/切页时结算当天作答并刷新巩固链，再让 Today 重新计算提示
  onPageShow(): void {
    if (!this.ready) {
      return;
    }
    this.store.onForeground();
    this.bump();
  }

  private leavePractice(): void {    // 兜底结算：所有题已处理完但没走到小结页就直接退出时，也要计入今日轮次
    this.store.ensureRoundCompleted().catch((): void => {});
    const back = this.nav.backTo();
    if (back === ROUTE_UNIT || back === ROUTE_USER) {
      this.popOr(back);
      return;
    }
    const tab = this.nav.tab();
    this.goMain(tab >= 0 ? tab : 1);
  }

  // 记录页：整份列表作为卡组，从点击的位置开始滑
  private openCardList(items: CardTarget[], index: number): void {
    if (items.length === 0) {
      return;
    }
    const next: CardStackState = cardListStack(items, index);
    this.cardStack = next.items;
    this.cardIndex = next.index;
    this.nav.enter(ROUTE_CARD, ROUTE_MAIN);
    this.route = ROUTE_CARD;
    this.bump();
  }

  private stepCard(delta: number): void {
    const next = this.cardIndex + delta;
    if (next < 0 || next >= this.cardStack.length) {
      return;
    }
    this.cardIndex = next;
    this.bump();
  }

  // 弱项/收藏的一键练习：从指定卡片往后取一轮的数量，单词与音标同一队列
  private practiceFromCards(items: CardTarget[], index: number): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const count = Math.max(1, this.store.settingsFor(user.id).wordsPerSession);
    const picked = sliceFrom(items, index, count);
    const reason = this.store.startMixedPractice(user.id, picked);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.bump();
      return;
    }
    this.nav.enter(ROUTE_PRACTICE, ROUTE_MAIN, 2);
    this.route = ROUTE_PRACTICE;
    this.bump();
  }

  // 首页错词本的一键重练：同样是临时队列，不消耗每日轮次
  private startPinnedReview(): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const keys = this.store.pinnedWords(user.id);
    if (keys.length === 0) {
      this.toast(this.t('No pinned words yet', '还没有固定的错词'));
      this.bump();
      return;
    }
    const reason = this.store.startQuickReview(user.id, keys);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.bump();
      return;
    }
    this.nav.enter(ROUTE_PRACTICE, ROUTE_MAIN, 1);
    this.route = ROUTE_PRACTICE;
    this.bump();
  }

  private leaveWeakStudy(): void {
    if (this.nav.backTo() === ROUTE_USER) {
      this.popOr(ROUTE_USER);
      return;
    }
    this.goMain(2);
  }

  // 从缺失单词处进入词典，并预填新增表单
  private openDictionaryAdd(word: string, backRoute: string): void {
    this.dictAddWord = word;
    this.dictSpecMode = false;
    this.dictTitle = this.t('Entry management', '词条管理');
    // 补词是从零开始的动作，清掉上次的搜索上下文
    AppStorage.setOrCreate<string>('dictQuery', '');
    AppStorage.setOrCreate<string>('dictCategory', 'ALL');
    AppStorage.setOrCreate<number>('dictPage', 0);
    this.nav.enter(ROUTE_DICTIONARY, backRoute);
    this.route = ROUTE_DICTIONARY;
    this.bump();
  }

  // 收藏夹点词：从该词起取一段学习，学完接着练这一段
  private startPinnedStudy(keys: string[], backRoute: string = ROUTE_USER): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const count = this.store.startPinnedStudy(user.id, keys);
    if (count === 0) {
      this.toast(this.t('No pinned words yet', '还没有固定的错词'));
      this.bump();
      return;
    }
    this.pinnedStudyKeys = keys;
    this.nav.enter(ROUTE_WEAK_STUDY, backRoute);
    this.weakPracticeAfter = true;
    this.route = ROUTE_WEAK_STUDY;
    this.bump();
  }

  private startPinnedPractice(): void {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    const reason = this.store.startQuickReview(user.id, this.pinnedStudyKeys);
    if (reason.length > 0) {
      this.toast(this.reasonText(reason));
      this.leaveWeakStudy();
      return;
    }
    this.nav.enter(ROUTE_PRACTICE, ROUTE_USER, 1);
    this.route = ROUTE_PRACTICE;
    this.bump();
  }

  // 卡片示例：内容每次随机生成，全程不写 state、不落盘
  private startCardDemo(demoId: string): void {
    const user = this.store.activeUser();
    const userId = user ? user.id : '';
    this.demoType = demoId;
    this.demoWordKeys = [];
    this.demoCardIndex = 0;
    this.routeSymbol = '';
    this.soundSymbols = [];
    if (demoId === DEMO_STUDY_WORD) {
      this.store.startDemo(demoSession(userId, demoStudyCards(this.store.state, ItemKind.WORD)), null);
    } else if (demoId === DEMO_STUDY_PHONEME) {
      this.store.startDemo(demoSession(userId, demoStudyCards(this.store.state, ItemKind.PHONEME)), null);
    } else if (demoId === DEMO_WORD_CARD) {
      this.demoWordKeys = demoCardWords(this.store.state);
      this.store.startDemo(null, null);
    } else if (demoId === DEMO_SOUND_VIEW_CARD) {
      const symbols = demoPhonemeSymbols(1);
      this.routeSymbol = symbols.length > 0 ? symbols[0] : '';
      this.store.startDemo(null, null);
    } else if (demoId === DEMO_SOUND_CARD) {
      const symbols = demoPhonemeSymbols(1);
      this.routeSymbol = symbols.length > 0 ? symbols[0] : '';
      this.store.startDemo(null, null);
    } else {
      const type = demoQuizType(demoId);
      this.store.startDemo(null, demoQuiz(userId, demoQuizQuestions(this.store.state, type, 5)));
    }
    this.nav.enter(ROUTE_CARD_DEMO, ROUTE_SETTINGS);
    this.route = ROUTE_CARD_DEMO;
    this.bump();
  }

  private demoCardKey(): string {
    if (this.demoType === DEMO_SOUND_VIEW_CARD) {
      return this.routeSymbol;
    }
    if (this.demoCardIndex < 0 || this.demoCardIndex >= this.demoWordKeys.length) {
      return '';
    }
    return this.demoWordKeys[this.demoCardIndex];
  }

  private demoCardKind(): string {
    return this.demoType === DEMO_SOUND_VIEW_CARD ? ItemKind.PHONEME : ItemKind.WORD;
  }

  private demoCardTotal(): number {
    return this.demoType === DEMO_SOUND_VIEW_CARD ? 1 : this.demoWordKeys.length;
  }

  private stepDemoCard(delta: number): void {
    // 音标卡示例只有一张，不参与左右翻页
    if (this.demoType === DEMO_SOUND_VIEW_CARD) {
      return;
    }
    const next = this.demoCardIndex + delta;
    if (next < 0 || next >= this.demoWordKeys.length) {
      return;
    }
    this.demoCardIndex = next;
    this.bump();
  }

  private async importWords(targetLibraryId: string): Promise<void> {
    const user = this.store.activeUser();
    if (!user) {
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
      await this.importFromText(picked.text, picked.name, targetLibraryId, user.id);
    } catch (error) {
      this.toast(this.t('Could not read the text file', '无法读取这个文本文件'), 'error');
    }
  }

  // 粘贴导入与文件导入共用同一套解析与落盘逻辑
  private async importPastedWords(text: string, targetLibraryId: string): Promise<void> {
    const user = this.store.activeUser();
    if (!user) {
      this.toast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    try {
      await this.importFromText(text, this.pastedLibraryName(text), targetLibraryId, user.id);
    } catch (error) {
      this.toast(this.t('Could not import the pasted text', '无法导入粘贴的内容'), 'error');
    }
  }

  // 粘贴内容没有文件名，优先用首个 ### 单元标题作为新词库名
  private pastedLibraryName(text: string): string {
    for (const rawLine of text.replace(/\r/g, '').split('\n')) {
      const line = rawLine.trim();
      if (line.length === 0) {
        continue;
      }
      if (line.startsWith('###') && line.substring(3).trim().length > 0) {
        return line.substring(3).trim();
      }
      break;
    }
    return 'Pasted';
  }

  private async importFromText(text: string, fileName: string, targetLibraryId: string,
    userId: string): Promise<void> {
    const report: ImportReport = this.store.parseImport(text, fileName, userId, targetLibraryId);
    if (report.empty) {
      this.toast(this.t('No new words found in this content', '没有可导入的新词'), 'result');
      return;
    }
    await this.store.applyImport(report);
    this.bump();
    if (report.missing.length > 0) {
      this.showImportResult(report);
      return;
    }
    let message = this.t(`${report.wordCount} words imported · ${report.duplicates} duplicates skipped`,
      `已导入 ${report.wordCount} 个词 · 跳过 ${report.duplicates} 个重复词`);
    if (report.skipped > 0) {
      message += this.t(` · ${report.skipped} invalid lines skipped`, ` · 跳过 ${report.skipped} 行无效内容`);
    }
    message += this.t(' · Export a backup to keep it safe', ' · 建议导出一次备份');
    this.toast(message, 'result');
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
        `${preview.users} users, ${preview.libraries} libraries, ${preview.dictionary} words.\n\n` +
        'Skip existing keeps local data and adds only new items. Overwrite replaces all local data.',
        `${preview.users} 个用户、${preview.libraries} 个词库、${preview.dictionary} 个词条。\n\n` +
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
      ForEach([`${this.themeKey}|${this.pageGen}`], (key: string) => {
        this.pageView()
      }, (key: string) => key)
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
      }
      // 主界面常驻挂载：有用户时始终存在，非 main 路由只做显隐切换，避免每次返回重建 3 个 Tab
      if (this.ready && this.store.state.users.length > 0 && this.route !== ROUTE_ONBOARDING) {
        this.mainView()
      }
      if (this.ready && this.route === ROUTE_ONBOARDING) {
        this.onboardingView()
      } else if (this.route === ROUTE_STUDY) {
        StudyView({
          onChange: () => this.bump(),
          onExit: () => this.leaveStudy(),
          onDone: () => this.startPractice(this.nav.backTo()),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_STUDY),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_STUDY),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === ROUTE_USER) {
        UserView({
          revision: this.revision,
          onBack: () => this.goMain(1),
          onSwitch: (userId: string) => {
            this.switchUser(userId);
          },
          onOpenFavorites: () => {
            this.nav.enter(ROUTE_FAVORITES, ROUTE_USER);
            this.route = ROUTE_FAVORITES;
            this.bump();
          },
          onOpenLibraries: () => {
            this.nav.enter(ROUTE_USER_LIBRARIES, ROUTE_USER);
            this.route = ROUTE_USER_LIBRARIES;
            this.bump();
          },
          onOpenSettings: () => {
            const target = this.store.settings().pinSettings ? ROUTE_PIN : ROUTE_SETTINGS;
            this.settingsSection = target === ROUTE_SETTINGS ? 'general' : '';
            this.nav.enter(target, ROUTE_MAIN);
            this.route = target;
            this.bump();
          },
          onChange: () => this.bump()
        })
      } else if (this.route === ROUTE_ROUND_WORDS) {
        RoundWordsView({
          revision: this.revision,
          onBack: () => this.goMain(1),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_ROUND_WORDS)
        })
      } else if (this.route === ROUTE_FAVORITES) {
        FavoritesView({
          revision: this.revision,
          onBack: () => this.back(),
          onStartPinnedStudy: (keys: string[]) => this.startPinnedStudy(keys, ROUTE_FAVORITES),
          onChange: () => this.bump()
        })
      } else if (this.route === ROUTE_USER_LIBRARIES) {
        UserLibrariesView({
          revision: this.revision,
          onBack: () => this.back(),
          onOpenLibrary: (libraryId: string) => {
            this.routeLibraryId = libraryId;
            // 从列表重新进入词库时清掉上次的搜索词，避免看到旧结果
            AppStorage.setOrCreate<string>('libraryQuery', '');
            this.nav.enter(ROUTE_LIBRARY, ROUTE_USER_LIBRARIES);
            this.route = ROUTE_LIBRARY;
            this.bump();
          }
        })
      } else if (this.route === ROUTE_WEAK_STUDY) {
        StudyView({
          onChange: () => this.bump(),
          onExit: () => this.leaveWeakStudy(),
          onDone: () => {
            if (this.weakPracticeAfter) {
              this.startPinnedPractice();
              return;
            }
            this.leaveWeakStudy();
          },
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_WEAK_STUDY),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_WEAK_STUDY),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === ROUTE_PRACTICE) {
        PracticeView({
          onChange: () => this.bump(),
          onExit: () => this.leavePractice(),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_PRACTICE),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_PRACTICE),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === ROUTE_CARD_DEMO) {
        this.cardDemoView()
      } else if (this.route === ROUTE_CARD) {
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
          onAddWord: (word: string) => this.openDictionaryAdd(word, ROUTE_CARD),
          onOpenPhoneme: (symbol: string) => this.pushCard(ItemKind.PHONEME, symbol),
          onPracticeSound: (symbol: string) => {
            this.routeSymbol = symbol;
            this.soundSymbols = [];
            this.nav.enter(ROUTE_SOUND_PRACTICE, ROUTE_CARD);
            this.route = ROUTE_SOUND_PRACTICE;
            this.bump();
          },
          onToast: (message: string) => this.toast(message),
          onChanged: () => this.bump(),
          onStep: (delta: number) => this.stepCard(delta)
        })
      } else if (this.route === ROUTE_SOUND_PRACTICE) {
        SoundPracticeView({
          revision: this.revision,
          symbol: this.routeSymbol,
          symbols: this.soundSymbols,
          onBack: () => this.back(),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === ROUTE_PIN) {
        PinView({
          revision: this.revision,
          onSuccess: () => {
            this.settingsSection = '';
            this.nav.replace(ROUTE_SETTINGS, this.nav.backTo());
            this.route = ROUTE_SETTINGS;
            this.bump();
          },
          onBack: () => this.goMain(1)
        })
      } else if (this.route === ROUTE_LIBRARY) {
        LibraryDetailView({
          revision: this.revision,
          libraryId: this.routeLibraryId,
          onBack: () => this.closeLibrary(),
          onOpenUnit: (libraryId: string, unitId: string) => {
            this.requestOpenUnit(libraryId, unitId);
          },
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_LIBRARY),
          onAddWord: (word: string) => this.openDictionaryAdd(word, ROUTE_LIBRARY),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === ROUTE_REPORT) {
        ReportView({
          revision: this.revision,
          onBack: () => this.back(),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_REPORT)
        })
      } else if (this.route === ROUTE_LIBRARY_MANAGE) {
        LibraryManageView({
          revision: this.revision,
          libraryId: this.routeLibraryId,
          onBack: () => this.back(),
          onImportUnits: (libraryId: string) => this.importWords(libraryId),
          onPasteImportUnits: (libraryId: string, text: string) => this.importPastedWords(text, libraryId),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message),
          onOpenDictionarySpec: () => {
            this.dictSpecMode = true;
            this.dictAddWord = '';
            this.dictTitle = this.t('Normalize entries', '词条规范');
            this.nav.enter(ROUTE_DICTIONARY, ROUTE_LIBRARY_MANAGE);
            this.route = ROUTE_DICTIONARY;
            this.bump();
          }
        })
      } else if (this.route === ROUTE_UNIT) {
        UnitDetailView({
          revision: this.revision,
          libraryId: this.routeLibraryId,
          unitId: this.routeUnitId,
          onBack: () => this.back(),
          onStudy: () => this.startStudy(ROUTE_UNIT),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_UNIT),
          onAddWord: (word: string) => this.openDictionaryAdd(word, ROUTE_UNIT),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === ROUTE_DICTIONARY) {
        DictionaryView({
          revision: this.revision,
          startSpec: this.dictSpecMode,
          prefillWord: this.dictAddWord,
          titleText: this.dictTitle,
          onBack: () => this.back(),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_DICTIONARY),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
      } else if (this.route === ROUTE_CARD_CONFIG) {
        CardConfigView({
          revision: this.revision,
          formId: this.cardFormId,
          onBack: () => this.goMain(1),
          onChange: () => this.bump()
        })
      } else if (this.route === ROUTE_SETTINGS) {
        SettingsView({
          revision: this.revision,
          backTick: this.settingsBackTick,
          initialSection: this.settingsSection,
          onSectionChange: (section: string) => {
            this.settingsSection = section;
          },
          onBack: () => this.goMain(1),
          onChange: () => this.bump(),
          onSwitchUser: (userId: string) => this.switchUser(userId),
          onToast: (message: string) => this.toast(message),
          onImportWords: () => this.importWords(''),
          onPasteImportWords: (text: string) => this.importPastedWords(text, ''),
          onImportBackup: () => this.importBackup(),
          onManageLibrary: (libraryId: string) => {
            this.routeLibraryId = libraryId;
            this.nav.enter(ROUTE_LIBRARY_MANAGE, ROUTE_SETTINGS);
            this.route = ROUTE_LIBRARY_MANAGE;
            this.bump();
          },
          onExportBackup: () => {
            this.exportBackup();
          },
          onOpenDictionary: () => {
            this.dictSpecMode = false;
            this.dictAddWord = '';
            this.dictTitle = this.t('Browse entries', '浏览词条');
            // 从菜单重新进入时清掉上次的搜索词与分页，避免看到旧结果
            AppStorage.setOrCreate<string>('dictQuery', '');
            AppStorage.setOrCreate<string>('dictCategory', 'ALL');
            AppStorage.setOrCreate<number>('dictPage', 0);
            this.nav.enter(ROUTE_DICTIONARY, ROUTE_SETTINGS);
            this.route = ROUTE_DICTIONARY;
            this.bump();
          },
          onOpenDictionarySpec: () => {
            this.dictSpecMode = true;
            this.dictAddWord = '';
            this.dictTitle = this.t('Normalize entries', '词条规范');
            AppStorage.setOrCreate<string>('dictQuery', '');
            AppStorage.setOrCreate<string>('dictCategory', 'ALL');
            AppStorage.setOrCreate<number>('dictPage', 0);
            this.nav.enter(ROUTE_DICTIONARY, ROUTE_SETTINGS);
            this.route = ROUTE_DICTIONARY;
            this.bump();
          },
          onOpenReport: () => {
            this.nav.enter(ROUTE_REPORT, ROUTE_SETTINGS);
            this.route = ROUTE_REPORT;
            this.bump();
          },
          onOpenCardDemo: (demoId: string) => this.startCardDemo(demoId)
        })
      } else if (this.route === ROUTE_MESSAGES) {
        MessagesView({
          revision: this.revision,
          onBack: () => this.back(),
          onReview: () => this.startReview(),
          onExportBackup: () => {
            this.exportBackup();
          },
          onOpenReport: () => {
            this.nav.enter(ROUTE_REPORT, ROUTE_MAIN);
            this.route = ROUTE_REPORT;
            this.bump();
          },
          onConsolidation: () => this.startConsolidation(true)
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  // 卡片示例：与真实学习/练习完全同构，但不写任何数据
  @Builder
  cardDemoView() {
    if (this.demoType === DEMO_WORD_CARD || this.demoType === DEMO_SOUND_VIEW_CARD) {
      CardView({
        revision: this.revision,
        demo: true,
        cardKind: this.demoCardKind(),
        cardKey: this.demoCardKey(),
        cardIndex: this.demoType === DEMO_SOUND_VIEW_CARD ? 0 : this.demoCardIndex,
        cardTotal: this.demoCardTotal(),
        onRoot: () => {
          this.demoCardIndex = 0;
          this.bump();
        },
        onClose: () => this.back(),
        onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_CARD_DEMO),
        onAddWord: () => {},
        onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_CARD_DEMO),
        onPracticeSound: () => {},
        onToast: (message: string) => this.toast(message),
        onChanged: () => this.bump(),
        onStep: (delta: number) => this.stepDemoCard(delta)
      })
    } else if (this.demoType === DEMO_SOUND_CARD) {
      SoundPracticeView({
        revision: this.revision,
        symbol: this.routeSymbol,
        symbols: this.soundSymbols,
        onBack: () => this.back(),
        onChange: () => this.bump(),
        onToast: (message: string) => this.toast(message)
      })
    } else if (this.store.session !== null) {
      StudyView({
        onChange: () => this.bump(),
        onExit: () => this.back(),
        onDone: () => this.back(),
        onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_CARD_DEMO),
        onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_CARD_DEMO),
        onToast: (message: string) => this.toast(message)
      })
    } else {
      PracticeView({
        demo: true,
        onChange: () => this.bump(),
        onExit: () => this.back(),
        onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_CARD_DEMO),
        onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_CARD_DEMO),
        onToast: (message: string) => this.toast(message)
      })
    }
  }

  @Builder
  onboardingView() {
    Column({ space: 16 }) {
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
      TextInput({ placeholder: this.t('User name', '用户名字'), text: this.newUserName })
        .constraintSize({ minHeight: 48 })
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .margin({ top: 8 })
        .onChange((value: string) => {
          this.newUserName = value;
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
      Text(this.t('A level 1 library with 10 units is added automatically.',
        '会自动添加一个「第 1 级」词库（ 10 个单元）。'))
        .fontSize(12)
        .fontColor(Palette.sub)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 28, right: 28, top: 48, bottom: 48 })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Palette.bg)
  }

  @Builder
  mainView() {
    Column() {
      this.mainBody()
    }
    .width('100%')
    .height('100%')
    .visibility(this.route === ROUTE_MAIN ? Visibility.Visible : Visibility.None)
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
              const target = this.store.settings().pinSettings ? ROUTE_PIN : ROUTE_SETTINGS;
              this.settingsSection = '';
              this.nav.enter(target, ROUTE_MAIN);
              this.route = target;
              this.bump();
            })
          Blank()
          Text(this.activeUserName)
            .fontSize(13)
            .fontColor(Palette.primary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 120 })
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => {
              this.nav.enter(ROUTE_USER, ROUTE_MAIN);
              this.route = ROUTE_USER;
              this.bump();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      Tabs({ barPosition: BarPosition.End, index: this.tab, controller: this.tabsController }) {
        TabContent() {
          SoundsView({
            revision: this.revision,
            onOpenSound: (symbol: string) => {
              this.selectTab(0);
              this.startCard(ItemKind.PHONEME, symbol, ROUTE_MAIN);
            },
            onOpenLetter: (letter: string) => {
              this.selectTab(0);
              this.startCard(ItemKind.LETTER, letter, ROUTE_MAIN);
            }
          })
        }
        .tabBar(this.t('Sounds', '音标'))

        TabContent() {
          Column() {
            ForEach([this.todayKey], (key: number) => {
              TodayView({
              revision: this.revision,
              onStudy: () => this.startStudy(),
              onOpenReport: () => {
                this.nav.enter(ROUTE_REPORT, ROUTE_MAIN);
                this.route = ROUTE_REPORT;
                this.bump();
              },
              onOpenChart: () => {
                this.selectTab(2);
                this.bump();
              },
              onExportBackup: () => {
                this.exportBackup();
              },
              onReviewPinned: () => this.startPinnedReview(),
              onReviewDue: () => this.startReview(),
              onConsolidation: () => this.startConsolidation(),
              onOpenMessages: () => {
                this.nav.enter(ROUTE_MESSAGES, ROUTE_MAIN);
                this.route = ROUTE_MESSAGES;
                this.bump();
              },
              onChange: () => this.bump()
              })
            }, (key: number) => `${key}`)
          }
          .width('100%')
          .height('100%')
        }
        .tabBar(this.t('Today', '今天'))

        TabContent() {
          RecordsView({
            revision: this.revision,
            active: this.route === ROUTE_MAIN && this.tab === 2,
            onOpenCards: (items: CardTarget[], index: number) => this.openCardList(items, index),
            onPracticeFrom: (items: CardTarget[], index: number) => this.practiceFromCards(items, index),
            onToast: (message: string) => this.toast(message)
          })
        }
        .tabBar(this.t('Records', '记录'))
      }
      .layoutWeight(1)
      .barHeight(58)
      .onChange((index: number) => {
        this.selectTab(index);
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }
}
