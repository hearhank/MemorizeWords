import { common } from '@kit.AbilityKit';
import { openNotificationSettings } from './../service/SystemSettings';
import { AppStore, ImportReport } from './../data/AppStore';
import { CardTarget, UserProfile, ItemKind, QuizSession, normWord, ttsLanguageForAccent, ttsPersonOf, ttsRateOf } from './../model/Models';
import { PHONEMES, phonemeAvailableForAccent } from './../data/PhonemeData';
import { AudioFacade } from './../service/AudioFacade';
import { FileService, SaveResult } from './../service/FileService';
import { BundleArchive } from './../service/BackupArchive';
import { DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS } from './../logic/BackupBundle';

import { AppButton, Palette, applyTheme } from './../common/Ui';
import { TodayView } from './../view/TodayView';
import { SoundsView } from './../view/SoundsView';
import { PhoneticsGuideView } from './../view/PhoneticsGuideView';
import { PhonicsView } from './../view/PhonicsView';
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
import { ReportIssueView } from './../view/ReportIssueView';
import { PrivacyGateView } from './../view/PrivacyGateView';
import { PrivacyPolicyView } from './../view/PrivacyPolicyView';
import { setBasicOnly } from './../logic/RuntimeMode';
import { RoundWordsView } from './../view/RoundWordsView';
import { UnitDetailView } from './../view/UnitDetailView';
import { DictionaryView } from './../view/DictionaryView';
import { SettingsView } from './../view/SettingsView';
import { CardConfigView } from './../view/CardConfigView';
import { MessagesView } from './../view/MessagesView';
import { ConfirmDialog } from './../view/ConfirmDialog';
import { ImportResultDialog } from './../view/ImportResultDialog';
import { tr } from './../common/I18n';
import { bumpStateRevision, ensureStateRevision } from './../common/StateRevision';
import { BackCommand, BackKind, NavState, resolveBack, resolveMainBack } from './../logic/NavState';
import { ActionOutcome, BackupPickResult, IndexActions } from './IndexActions';
import {
  CARD_LINK_CHART, CARD_LINK_CONFIG, CARD_LINK_SETTINGS, CARD_LINK_STUDY, CARD_LINK_WORD,
  ROUTE_BOOT, ROUTE_CARD, ROUTE_CARD_CONFIG, ROUTE_CARD_DEMO, ROUTE_DICTIONARY, ROUTE_FAVORITES,
  ROUTE_LIBRARY, ROUTE_LIBRARY_MANAGE, ROUTE_MAIN, ROUTE_MESSAGES, ROUTE_ONBOARDING, ROUTE_PIN,
  ROUTE_PRACTICE, ROUTE_REPORT, ROUTE_REPORT_ISSUE, ROUTE_PRIVACY, ROUTE_ROUND_WORDS, ROUTE_SETTINGS, ROUTE_SOUND_PRACTICE,
  ROUTE_STUDY, ROUTE_UNIT, ROUTE_USER, ROUTE_USER_LIBRARIES, ROUTE_WEAK_STUDY,
  ROUTE_PHONETICS_GUIDE, ROUTE_PHONICS
} from './../logic/Routes';
import { GATE_NONE, GATE_PIN, gateMode } from './../logic/PinGate';
import { GateDialog } from './../view/GateDialog';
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
import {
  CardStackState,
  cardAt,
  cardKindName,
  cardListStack,
  emptyCardStack,
  pushCardStack,
  singleCardStack
} from './../logic/CardStack';

// 主界面标签下标：0 音标、1 今天、2 记录
const TODAY_TAB: number = 1;
// 全屏页面转场：淡入淡出 250ms。云测要求不是单帧直切、且 8.5 英寸以下设备不短于 200ms，
// 主界面常驻挂载不做转场，只有进出这些全屏页时才用。
const PAGE_FADE: TransitionEffect =
  TransitionEffect.OPACITY.animation({ duration: 250, curve: Curve.Friction });
// 备份提醒等入口没有勾选界面，一律导出全部内容（系统词库与已下载发音不在备份范围内）
const BACKUP_ALL_DOMAINS: string[] = [DOMAIN_USERWORDS, DOMAIN_USERS, DOMAIN_SETTINGS];

@Entry
@Component
struct Index {
  private store: AppStore = AppStore.get();
  @State ready: boolean = false;
  // 未同意隐私政策时进入「仅本地功能」模式：在线查词与在线发音关闭
  @State basicOnly: boolean = false;
  // 启动时是否需要展示同意门（从未选择过，或政策版本升级）
  @State privacyPrompt: boolean = false;
  @State tab: number = 1;
  @State route: string = ROUTE_BOOT;
  @State routeSymbol: string = '';
  @State soundSymbols: string[] = [];
  @State routeLibraryId: string = '';
  @State routeUnitId: string = '';
  @State dictSpecMode: boolean = false;
  @State dictAddWord: string = '';
  // 非空表示进入词典页后直接打开该词条的编辑表单
  @State dictEditWord: string = '';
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
  // 从用户信息页跳「词条规范」：'' 表示普通设置；'spec' 表示解锁后直接落到词条规范页；
  // 其它字符串表示解锁后落到词条规范页并预填这个词
  @State pinThenSpec: string = '';
  private switchDialog: CustomDialogController | null = null;
  private practiceExitDialog: CustomDialogController | null = null;
  private studyExitDialog: CustomDialogController | null = null;
  private importDialog: CustomDialogController | null = null;
  // 门禁弹窗每次打开都重建，所以这里只持一个可空引用
  private gateDialog: CustomDialogController | null = null;
  // 卡片示例：当前示例类型，以及词卡示例的随机词表
  @State demoType: string = '';
  @State demoWordKeys: string[] = [];
  @State demoCardIndex: number = 0;
  // 回到主界面时重建 Today 子树：常驻挂载下 revision 变化不足以保证重算轮次状态
  @State todayKey: number = 0;
  // 页面栈与回退目标；route 仍以 @State 镜像供 build 使用
  private nav: NavState = new NavState();
  // 文件与业务编排：视图只留弹层与导航
  private actions: IndexActions = new IndexActions(AppStore.get());
  // 主界面常驻后，返回主界面时用控制器切回指定 tab
  private tabsController: TabsController = new TabsController();
  // 主题重建计数器：明暗色切换时 +1，按新配色重建整页容器
  @State themeKey: number = 0;
  // 最近一次在 Today 上按返回的时刻：2 秒内再按才真正回桌面
  private lastBackAt: number = 0;
  // 整页重建计数器：语言切换、切换用户、首次建档后强制重绘，否则外层 ForEach 会复用旧节点
  @State pageGen: number = 0;
  // 顶部用户名的展示副本：store 里的 activeUserId 不是可观测状态，必须落到 @State 才会重绘
  @State activeUserName: string = '';
  private uiLang: string = '';
  private uiUser: string = '';
  @StorageProp('memorizeDark') @Watch('onThemeChanged') isDark: boolean = false;
  @StorageProp('cardRouteSeq') @Watch('onCardRoute') cardRouteSeq: number = 0;

  aboutToAppear(): void {
    // 双保险：Ability 已经建好，这里再确认一次（热重载/异常路径下 Ability 可能没重新走 onCreate）
    ensureStateRevision();
    applyTheme(this.isDark);
    this.uiLang = this.store.state.settings.uiLanguage;
    this.uiUser = this.store.state.activeUserId;
    this.activeUserName = this.userNameOfActive();
    this.boot();
  }

  // 返回规则集中在 logic/NavState.resolveBack，这里只负责执行副作用
  onBackPress(): boolean {
    // 同意门未选择时吞掉返回键：必须先选同意或仅本地功能
    if (this.ready && this.privacyPrompt) {
      return true;
    }
    let command = resolveBack(this.nav.route(), this.nav.backTo(),
      { cardDepth: this.cardStack.length, sectionOpen: this.settingsSection.length > 0 });
    // 主界面内部（三个标签）的返回另行处理：先回 Today，再双击退出
    if (command.kind === BackKind.NONE && this.route === ROUTE_MAIN) {
      command = resolveMainBack(this.tab, TODAY_TAB, this.lastBackAt, Date.now());
    }
    return this.applyBack(command);
  }

  private applyBack(command: BackCommand): boolean {
    if (command.kind === BackKind.SWITCH_TAB) {
      this.lastBackAt = 0;
      this.selectTab(command.tab);
      return true;
    }
    if (command.kind === BackKind.CONFIRM_LEAVE) {
      this.lastBackAt = Date.now();
      this.toast(this.t('Press back again to return to the desktop', '再返回一次就回到桌面'));
      return true;
    }
    if (command.kind === BackKind.LEAVE_APP) {
      this.lastBackAt = 0;
      // 交给系统处理：单页应用里这就会回到桌面
      return false;
    }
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
      this.openSettings();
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
    this.basicOnly = !this.store.privacyAccepted();
    this.privacyPrompt = this.store.privacyNeedsPrompt();
    setBasicOnly(this.basicOnly);
    this.nav.reset(this.store.state.users.length > 0 ? ROUTE_MAIN : ROUTE_ONBOARDING, 1);
    this.route = this.nav.route();
    this.bump();
    this.syncTts();
    this.consumeCardRoute();
    // 启动时按当前设置刷新提醒；当天任务已完成会跳过今天
    this.store.refreshReminder();
    this.requestNotificationAfterLaunch();
  }

  // 首帧渲染完成后才申请通知授权：boot 里已经 await 过读盘，再留一段延迟确保首屏上屏。
  // 不能放在 onWindowStageCreate / onPageShow 里直接调用，界面未就绪时 requestEnableNotification 会报 1600001
  private requestNotificationAfterLaunch(): void {
    if (this.store.activeUser() === undefined) {
      return;
    }
    setTimeout(() => {
      this.store.requestNotificationOnLaunch().catch((): void => {});
    }, 1000);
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
    // 通知全部视图重算：数据层的标脏也会推同一个计数，这里只需管导航与设置/用户类写入
    bumpStateRevision();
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
    // 首次建档也算「首次打开」：主界面渲染完成后再申请通知授权
    this.requestNotificationAfterLaunch();
  }

  // 把当前用户的语速与音色同步给 TTS；切换用户后同样调用
  private syncTts(): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    AudioFacade.configure(ttsRateOf(user), ttsPersonOf(user), this.ttsLanguageOf());
  }

  // 朗读语言跟随口音设置：英式请求 en-GB，设备没装英式语音包时由 TTS 回退
  private ttsLanguageOf(): string {
    return ttsLanguageForAccent(this.store.settings().ipaAccent);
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
    // 回主界面必定退出卡片示例：示例态残留时收藏与在线加词只写内存，重启即丢
    this.store.endDemo();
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
    this.dictSpecMode = true;
    this.dictAddWord = '';
    this.dictTitle = this.t('Normalize entries', '词条规范');
    this.applyOutcome(this.actions.openDictionary(this.nav.route()));
  }

  // 进词典页的统一切口：模式、标题、搜索上下文一次清干净。
  // 之前三处入口各写一遍，漏改一处就会出现“进来还带着上次的搜索结果”。
  private openDictionary(specMode: boolean, title: string, backRoute: string, addWord: string = '',
    editWord: string = ''): void {
    this.dictSpecMode = specMode;
    this.dictAddWord = addWord;
    this.dictEditWord = editWord;
    this.dictTitle = title;
    AppStorage.setOrCreate<string>('dictQuery', '');
    AppStorage.setOrCreate<string>('dictCategory', 'ALL');
    AppStorage.setOrCreate<number>('dictPage', 0);
    this.applyOutcome(this.actions.openDictionary(backRoute));
  }

  // 进设置页：三态门禁（总开关放行 / 要密码 / 只要一次确认），分区入口留给调用方
  private openSettings(section: string = ''): void {
    this.pinThenSpec = '';
    const settings = this.store.settings();
    const mode = gateMode(settings.pinSettings, settings.pinDisabled);
    if (mode === GATE_NONE) {
      this.enterSettings(section, ROUTE_SETTINGS);
      return;
    }
    if (mode === GATE_PIN) {
      // 解锁页本来就有确认按钮，按原来的整页走
      this.enterSettings(section, ROUTE_PIN);
      return;
    }
    // 必须在组件方法里 new：模块级工厂拿不到 this，弹窗会静默不出来
    const dialog = new CustomDialogController({
      builder: GateDialog({
        title: this.t('Open settings', '打开设置'),
        message: this.t('Settings are not PIN-protected. Continue into settings?',
          '设置没有密码保护，确认进入设置？'),
        needPin: false,
        onDone: () => this.enterSettings(section, ROUTE_SETTINGS),
        onClosed: () => {
          if (this.gateDialog !== null) {
            this.gateDialog.close();
            this.gateDialog = null;
          }
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.gateDialog = dialog;
    dialog.open();
  }

  // 从用户信息页跳「词条规范」：与设置 › 数据 › 词条规范同一道 PIN 门，
  // 解锁后直接落到词条规范页（不再停在设置 data 分区）。
  // word 为空串时进入词条规范列表；非空时进入并预填该词。
  private openSpecFromUser(word: string = ''): void {
    this.pinThenSpec = word.length > 0 ? word : 'spec';
    const settings = this.store.settings();
    const mode = gateMode(settings.pinSettings, settings.pinDisabled);
    if (mode === GATE_NONE) {
      this.enterSpecFromUser(word, ROUTE_USER);
      return;
    }
    if (mode === GATE_PIN) {
      // 进 PIN 解锁页：解锁后走 PinView.onSuccess 的分支，落到词条规范
      this.nav.enter(ROUTE_PIN, ROUTE_USER);
      this.route = ROUTE_PIN;
      this.bump();
      return;
    }
    const dialog = new CustomDialogController({
      builder: GateDialog({
        title: this.t('Normalize entries', '词条规范'),
        message: this.t('Settings are not PIN-protected. Continue?',
          '设置没有密码保护，确认进入？'),
        needPin: false,
        onDone: () => this.enterSpecFromUser(word, ROUTE_USER),
        onClosed: () => {
          if (this.gateDialog !== null) {
            this.gateDialog.close();
            this.gateDialog = null;
          }
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.gateDialog = dialog;
    dialog.open();
  }

  private enterSpecFromUser(word: string, backRoute: string): void {
    this.pinThenSpec = '';
    this.openDictionary(true, this.t('Normalize entries', '词条规范'), backRoute, word);
  }

  private enterSettings(section: string, route: string): void {
    // 开了家长密码时先进解锁页，分区意图要留着：解锁后才看得到 SettingsView
    this.settingsSection = section;
    this.nav.enter(route, ROUTE_MAIN);
    this.route = route;
    this.bump();
  }

  // 举报与投诉：从设置页进入的全屏页
  private openReportIssue(): void {
    this.nav.enter(ROUTE_REPORT_ISSUE, ROUTE_SETTINGS);
    this.route = ROUTE_REPORT_ISSUE;
    this.bump();
  }

  // 隐私政策全文：从设置的隐私分区进入
  private openPrivacyPolicy(): void {
    this.nav.enter(ROUTE_PRIVACY, ROUTE_SETTINGS);
    this.route = ROUTE_PRIVACY;
    this.bump();
  }

  private acceptPrivacy(): void {
    this.store.acceptPrivacy();
    this.privacyPrompt = false;
    this.applyPrivacyMode(false);
  }

  // 不同意：保留本地基本功能，只关掉需要联网的在线查词与在线发音
  private useBasicMode(): void {
    this.store.declinePrivacy();
    this.privacyPrompt = false;
    this.applyPrivacyMode(true);
  }

  // 设置里同意/撤回后重新同步运行模式
  private syncPrivacyMode(): void {
    this.applyPrivacyMode(!this.store.privacyAccepted());
  }

  private applyPrivacyMode(basic: boolean): void {
    this.basicOnly = basic;
    setBasicOnly(basic);
    // 各视图在构造时缓存了在线能力，重建整页让它立即生效
    this.pageGen += 1;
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

  // 音标 Tab：当前口音的音标表当卡组，从点到的那个音标开始左右滑
  private openSoundChart(symbol: string): void {
    const accent = this.store.settings().ipaAccent;
    const items: CardTarget[] = [];
    let index = 0;
    for (let i = 0; i < PHONEMES.length; i++) {
      const info = PHONEMES[i];
      if (!phonemeAvailableForAccent(info.symbol, accent)) {
        continue;
      }
      const target: CardTarget = { kind: ItemKind.PHONEME, key: info.symbol };
      if (info.symbol === symbol) {
        index = items.length;
      }
      items.push(target);
    }
    this.openCardList(items, index);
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

  // backRoute 记录学习从哪个页面进入，退出时原路返回
  private startStudy(backRoute: string = ROUTE_MAIN): void {
    this.applyOutcome(this.actions.learn(backRoute));
  }

  private leaveStudy(): void {
    if (this.studyInProgress()) {
      this.askLeaveStudy();
      return;
    }
    this.exitStudy();
  }

  // 卡还没看完、也没进闭眼回想才算「中途」；学完进练习后不再拦
  private studyInProgress(): boolean {
    const session = this.store.session;
    return session !== null && session.mode !== 'demo' && session.index < session.cards.length;
  }

  private askLeaveStudy(): void {
    const dialog = new CustomDialogController({
      builder: ConfirmDialog({
        title: this.t('Leave this study?', '退出本次学习？'),
        body: this.t('Your place is kept. Come back and continue from the same card.',
          '进度会保留，下次进入可以从这张卡继续。'),
        confirmLabel: this.t('Leave', '退出'),
        cancelLabel: this.t('Keep studying', '继续学习'),
        onConfirm: (): void => {
          this.studyExitDialog?.close();
          this.exitStudy();
        },
        onClosed: (): void => {
          this.studyExitDialog?.close();
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.studyExitDialog = dialog;
    dialog.open();
  }

  private exitStudy(): void {
    if (this.nav.backTo() === ROUTE_UNIT) {
      this.popOr(ROUTE_UNIT);
      return;
    }
    this.goMain(1);
  }

  // Today 页的复习提醒：只复习到期内容，数量取用户设置的每轮学习个数
  private startReview(): void {
    this.applyOutcome(this.actions.review());
  }

  private startPractice(backRoute: string = ROUTE_MAIN): void {
    this.applyOutcome(this.actions.practice(backRoute, this.nav.route() === ROUTE_STUDY));
  }

  // 短时巩固：沿用该轮冻结的整轮卡片与题型，按普通练习流程进入；day 为空时取最近一条可练的链
  private startConsolidation(day: string = '', round: number = -1): void {
    this.applyOutcome(this.actions.consolidation(day, round));
  }

  // 错误消息点击：先试通知设置，再退到应用信息页；都打不开就告知手动路径
  private openSystemSettings(): void {
    let context: common.UIAbilityContext | undefined = undefined;
    try {
      context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    } catch (error) {
      context = undefined;
    }
    if (context === undefined) {
      this.toast(this.t('Open system Settings > Notifications to allow alerts.',
        '请在系统设置 › 通知 中允许 Memorize 发送提醒。'));
      return;
    }
    openNotificationSettings(context).then((ok: boolean) => {
      if (!ok) {
        this.toast(this.t('Could not open system settings. Allow notifications for Memorize manually.',
          '无法打开系统设置，请手动在 系统设置 › 通知 中允许 Memorize。'));
      }
    }).catch((): void => {});
  }

  // 回到前台/切页时结算当天作答并刷新巩固链，再让 Today 重新计算提示
  onPageShow(): void {
    if (!this.ready) {
      return;
    }
    // 语音引擎可能因为来电、语音包下载中断等原因被杀；回前台重新试一次
    AudioFacade.rearm();
    this.store.onForeground();
    this.bump();
  }

  // 轮次练习中途返回先确认：确认后再结算退出，避免误触丢掉这一轮
  private leavePractice(): void {
    if (this.roundInProgress()) {
      this.askLeavePractice();
      return;
    }
    this.exitPractice();
  }

  // 本轮还没做完、也不是小结页时才算「中途」
  private roundInProgress(): boolean {
    const quiz: QuizSession | null = this.store.quiz;
    return quiz !== null && !quiz.noRound && quiz.index < quiz.items.length;
  }

  private askLeavePractice(): void {
    const dialog = new CustomDialogController({
      builder: ConfirmDialog({
        title: this.t('Leave this round?', '退出本轮练习？'),
        body: this.t('Answers you have given are kept, but this round ends early.',
          '已经答过的题会保留，但这一轮会提前结束。'),
        confirmLabel: this.t('Leave', '退出'),
        cancelLabel: this.t('Keep practising', '继续练习'),
        onConfirm: (): void => {
          this.practiceExitDialog?.close();
          this.exitPractice();
        },
        onClosed: (): void => {
          this.practiceExitDialog?.close();
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.practiceExitDialog = dialog;
    dialog.open();
  }

  private exitPractice(): void {
    // 兜底结算：所有题已处理完但没走到小结页就直接退出时，也要计入今日轮次
    this.store.ensureRoundCompleted().catch((): void => {});
    const back = this.nav.backTo();
    if (back === ROUTE_UNIT || back === ROUTE_USER) {
      this.popOr(back);
      return;
    }
    const tab = this.nav.tab();
    this.goMain(tab >= 0 ? tab : 1);
  }

  // 列表点开的卡组：从点击的位置开始上下滑；返回时回到来源页（记录页默认回首页 Tab）
  private openCardList(items: CardTarget[], index: number, returnRoute: string = ROUTE_MAIN): void {
    if (items.length === 0) {
      return;
    }
    const next: CardStackState = cardListStack(items, index);
    this.cardStack = next.items;
    this.cardIndex = next.index;
    this.nav.enter(ROUTE_CARD, returnRoute);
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
    this.applyOutcome(this.actions.mixedPractice(items, index));
  }

  private startWeakFromHome(): void {
    this.applyOutcome(this.actions.weakStudy());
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
    this.openDictionary(false, this.t('Entry management', '词条管理'), backRoute, word);
  }

  // 学习卡的「编辑此词条」：直接落到词条编辑表单，不再先弹在线查词小窗
  private openDictionaryEdit(word: string, backRoute: string): void {
    this.openDictionary(false, this.t('Edit word', '编辑词条'), backRoute, '', word);
  }

  // 收藏夹点词：从该词起取一段学习，学完接着练这一段
  private startPinnedStudy(keys: string[], backRoute: string = ROUTE_USER): void {
    const outcome = this.actions.pinnedStudy(keys, backRoute);
    // 这两个是视图态：学完后要接着练，且练的是这批词
    if (outcome.route.length > 0) {
      this.pinnedStudyKeys = keys;
      this.weakPracticeAfter = true;
    }
    this.applyOutcome(outcome);
  }

  private startPinnedPractice(): void {
    const outcome = this.actions.pinnedPractice(this.pinnedStudyKeys);
    const leave = outcome.leaveOnFailure;
    this.applyOutcome(outcome);
    if (leave) {
      this.leaveWeakStudy();
    }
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
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.applyOutcome(await this.actions.importFromFile(context, targetLibraryId));
  }

  // 粘贴导入与文件导入共用同一套解析与落盘逻辑（编排在 IndexActions 里）
  private async importPastedWords(text: string, targetLibraryId: string): Promise<void> {
    this.applyOutcome(await this.actions.importFromPasted(text, targetLibraryId));
  }

  // 动作层只给结果与跳转意图，显示与导航执行留在视图
  private applyOutcome(outcome: ActionOutcome): void {
    if (outcome.message.length > 0) {
      this.toast(outcome.message, outcome.record);
    }
    if (outcome.report !== undefined) {
      this.showImportResult(outcome.report);
    }
    if (outcome.route.length > 0) {
      if (outcome.replace) {
        this.nav.replace(outcome.route, outcome.backTo, outcome.tab);
      } else {
        this.nav.enter(outcome.route, outcome.backTo, outcome.tab);
      }
      this.route = outcome.route;
    }
    if (outcome.changed || outcome.route.length > 0) {
      this.bump();
    }
  }

  private async exportBackup(domains: string[]): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.applyOutcome(await this.actions.exportBackup(context, domains));
  }

  // 导入分两步：先选包勘察，再由弹窗拿回要覆盖的域
  private async inspectBackup(): Promise<BackupPickResult> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    return await this.actions.inspectBackup(context);
  }

  private async applyBackup(archive: BundleArchive, domains: string[]): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.applyOutcome(await this.actions.applyBackup(context, archive, domains));
  }

  // 建档页：导入备份。带回了用户就直接进主界面，不必再手动建档
  private async importConfig(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const outcome = await this.actions.importConfig(context);
    this.applyOutcome(outcome);
    if (!outcome.changed || this.store.state.users.length === 0) {
      return;
    }
    // 与首次建档同一条路径：语速音色先同步，再整页重建进主界面
    this.syncTts();
    this.nav.reset(ROUTE_MAIN, 1);
    this.route = ROUTE_MAIN;
    this.pageGen += 1;
    this.bump();
    this.requestNotificationAfterLaunch();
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
      // 未选择隐私政策：整屏同意门盖在最上层；选「仅本地功能」后自动进入基本模式
      if (this.ready && this.privacyPrompt) {
        PrivacyGateView({
          zh: this.uiLang === 'zh',
          onAccept: () => this.acceptPrivacy(),
          onUseBasic: () => this.useBasicMode()
        })
          .zIndex(1000)
      }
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
          onEditWord: (word: string) => this.openDictionaryEdit(word, ROUTE_STUDY),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_STUDY),
          onToast: (message: string) => this.toast(message)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_USER) {
        UserView({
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
          // 备份与词条规范统一走设置；我的页只保留最近词条点击时的跳转
          onOpenSpecWord: (word: string) => this.openSpecFromUser(word),
          onToast: (message: string) => this.toast(message),
          onChange: () => this.bump()
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_ROUND_WORDS) {
        RoundWordsView({
          onBack: () => this.goMain(1),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_ROUND_WORDS)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_PHONETICS_GUIDE) {
        PhoneticsGuideView({
          onBack: () => this.back(),
          onOpenWord: (word: string) =>
            this.startCard(ItemKind.WORD, normWord(word), ROUTE_PHONETICS_GUIDE)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_PHONICS) {
        PhonicsView({
          onBack: () => this.back(),
          onEditWord: (word: string) => this.openDictionaryEdit(word, ROUTE_PHONICS),
          // 复用卡片栈：整批筛选结果一次压栈，逐张翻看
          onOpenCards: (items: CardTarget[], index: number) =>
            this.openCardList(items, index, ROUTE_PHONICS)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_FAVORITES) {
        FavoritesView({
          onBack: () => this.back(),
          onStartPinnedStudy: (keys: string[]) => this.startPinnedStudy(keys, ROUTE_FAVORITES),
          onChange: () => this.bump()
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_USER_LIBRARIES) {
        UserLibrariesView({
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
          .transition(PAGE_FADE)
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
          onEditWord: (word: string) => this.openDictionaryEdit(word, ROUTE_WEAK_STUDY),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_WEAK_STUDY),
          onToast: (message: string) => this.toast(message)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_PRACTICE) {
        PracticeView({
          onChange: () => this.bump(),
          onExit: () => this.leavePractice(),
          onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_PRACTICE),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_PRACTICE),
          onToast: (message: string) => this.toast(message)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_CARD_DEMO) {
        this.cardDemoView()
      } else if (this.route === ROUTE_CARD) {
        CardView({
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
          onEditWord: (word: string) => this.openDictionaryEdit(word, ROUTE_CARD),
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
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_SOUND_PRACTICE) {
        SoundPracticeView({
          symbol: this.routeSymbol,
          symbols: this.soundSymbols,
          onBack: () => this.back(),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_PIN) {
        PinView({
          onSuccess: () => {
            // 从用户信息页跳「词条规范」：解锁后把 PIN 页替换回我的页，再落到词条规范
            if (this.pinThenSpec.length > 0) {
              const word = this.pinThenSpec === 'spec' ? '' : this.pinThenSpec;
              this.pinThenSpec = '';
              this.nav.replace(ROUTE_USER, ROUTE_MAIN);
              this.openDictionary(true, this.t('Normalize entries', '词条规范'), ROUTE_USER, word);
              return;
            }
            // 不清 settingsSection：解锁后要直接落到调用方指定的分区
            this.nav.replace(ROUTE_SETTINGS, this.nav.backTo());
            this.route = ROUTE_SETTINGS;
            this.bump();
          },
          onBack: () => {
            this.pinThenSpec = '';
            this.goMain(1);
          }
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_LIBRARY) {
        LibraryDetailView({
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
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_REPORT) {
        ReportView({
          onBack: () => this.back(),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_REPORT)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_REPORT_ISSUE) {
        ReportIssueView({
          onBack: () => this.back(),
          onToast: (message: string) => this.toast(message),
          t: (en: string, zh: string) => this.t(en, zh)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_PRIVACY) {
        PrivacyPolicyView({
          zh: this.uiLang === 'zh',
          onBack: () => this.back()
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_LIBRARY_MANAGE) {
        LibraryManageView({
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
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_UNIT) {
        UnitDetailView({
          libraryId: this.routeLibraryId,
          unitId: this.routeUnitId,
          onBack: () => this.back(),
          onStudy: () => this.startStudy(ROUTE_UNIT),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_UNIT),
          onAddWord: (word: string) => this.openDictionaryAdd(word, ROUTE_UNIT),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_DICTIONARY) {
        DictionaryView({
          startSpec: this.dictSpecMode,
          prefillWord: this.dictAddWord,
          editWord: this.dictEditWord,
          titleText: this.dictTitle,
          onBack: () => this.back(),
          onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_DICTIONARY),
          onOpenCards: (items: CardTarget[], index: number) =>
            this.openCardList(items, index, ROUTE_DICTIONARY),
          onChange: () => this.bump(),
          onToast: (message: string) => this.toast(message)
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_CARD_CONFIG) {
        CardConfigView({
          formId: this.cardFormId,
          onBack: () => this.goMain(1),
          onChange: () => this.bump()
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_SETTINGS) {
        SettingsView({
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
          onInspectBackup: () => this.inspectBackup(),
          onApplyBackup: (context: common.UIAbilityContext, archive: BundleArchive, domains: string[]) =>
            this.applyBackup(archive, domains),
          onManageLibrary: (libraryId: string) => {
            this.routeLibraryId = libraryId;
            this.nav.enter(ROUTE_LIBRARY_MANAGE, ROUTE_SETTINGS);
            this.route = ROUTE_LIBRARY_MANAGE;
            this.bump();
          },
          onExportBackup: (domains: string[]) => {
            this.exportBackup(domains);
          },
          onOpenDictionary: () => {
            this.openDictionary(false, this.t('Browse entries', '浏览词条'), ROUTE_SETTINGS);
          },
          onOpenDictionarySpec: () => {
            this.openDictionary(true, this.t('Normalize entries', '词条规范'), ROUTE_SETTINGS);
          },
          onOpenCardDemo: (demoId: string) => this.startCardDemo(demoId),
          onOpenReport: () => this.openReportIssue(),
          onOpenPrivacy: () => this.openPrivacyPolicy(),
          onPrivacyChanged: () => this.syncPrivacyMode()
        })
          .transition(PAGE_FADE)
      } else if (this.route === ROUTE_MESSAGES) {
        MessagesView({
          onBack: () => this.back(),
          onReview: () => this.startReview(),
          onExportBackup: () => {
            this.exportBackup(BACKUP_ALL_DOMAINS);
          },
          onStartConsolidation: (day: string, round: number) => this.startConsolidation(day, round),
          onOpenSystemSettings: () => this.openSystemSettings()
        })
          .transition(PAGE_FADE)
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
        onEditWord: () => {},
        onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_CARD_DEMO),
        onPracticeSound: () => {},
        onToast: (message: string) => this.toast(message),
        onChanged: () => this.bump(),
        onStep: (delta: number) => this.stepDemoCard(delta)
      })
        .transition(PAGE_FADE)
    } else if (this.demoType === DEMO_SOUND_CARD) {
      SoundPracticeView({
        symbol: this.routeSymbol,
        symbols: this.soundSymbols,
        onBack: () => this.back(),
        onChange: () => this.bump(),
        onToast: (message: string) => this.toast(message)
      })
        .transition(PAGE_FADE)
    } else if (this.store.session !== null) {
      StudyView({
        onChange: () => this.bump(),
        onExit: () => this.back(),
        onDone: () => this.back(),
        onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_CARD_DEMO),
        onEditWord: () => {},
        onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_CARD_DEMO),
        onToast: (message: string) => this.toast(message)
      })
        .transition(PAGE_FADE)
    } else {
      PracticeView({
        demo: true,
        onChange: () => this.bump(),
        onExit: () => this.back(),
        onOpenPhoneme: (symbol: string) => this.startCard(ItemKind.PHONEME, symbol, ROUTE_CARD_DEMO),
        onOpenWord: (word: string) => this.startCard(ItemKind.WORD, normWord(word), ROUTE_CARD_DEMO),
        onToast: (message: string) => this.toast(message)
      })
        .transition(PAGE_FADE)
    }
  }

  @Builder
  onboardingView() {
    Stack({ alignContent: Alignment.TopStart }) {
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
      // 左上角：备份里带用户就整包恢复并直接进主界面，只带配置的老包仍要先建档
      Text(this.t('Import data', '导入数据'))
        .fontSize(13)
        .fontColor(Palette.primary)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor(Palette.primarySoft)
        .borderRadius(10)
        .margin({ left: 24, top: 24 })
        .onClick(() => this.importConfig())
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
    .transition(PAGE_FADE)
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
            .onClick(() => this.openSettings())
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
            onOpenSound: (symbol: string) => {
              this.selectTab(0);
              this.openSoundChart(symbol);
            },
            onOpenLetter: (letter: string) => {
              this.selectTab(0);
              this.startCard(ItemKind.LETTER, letter, ROUTE_MAIN);
            },
            onOpenGuide: () => {
              this.nav.enter(ROUTE_PHONETICS_GUIDE, ROUTE_MAIN, 0);
              this.route = ROUTE_PHONETICS_GUIDE;
              this.bump();
            },
            onOpenPhonics: () => {
              this.nav.enter(ROUTE_PHONICS, ROUTE_MAIN, 0);
              this.route = ROUTE_PHONICS;
              this.bump();
            },
            onChange: () => this.bump()
          })
        }
        .tabBar(this.t('Sounds', '音标'))

        TabContent() {
          Column() {
            ForEach([this.todayKey], (key: number) => {
              TodayView({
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
                this.exportBackup(BACKUP_ALL_DOMAINS);
              },
              onStartWeakStudy: () => this.startWeakFromHome(),
              onReviewDue: () => this.startReview(),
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
