import { AppStore } from '../data/AppStore';
import { UserProfile, Library, Settings, ipaFor, ttsPersonOf, ttsRateOf } from '../model/Models';
import { displayIpa } from '../data/PhonemeData';
import { AudioFacade } from '../service/AudioFacade';

import { DEFAULT_LOOKUP_URL, lookupUrlError } from '../logic/DictionaryLookup';
import { dailySettings, findEntry, CONSOLIDATION_SIZE_MAX, CONSOLIDATION_SIZE_MIN, NEW_WORDS_PER_DAY_MAX,
  NEW_WORDS_PER_DAY_MIN, PHONEMES_PER_DAY_MAX, PHONEMES_PER_DAY_MIN, SESSIONS_PER_DAY_MAX,
  SESSIONS_PER_DAY_MIN, WORDS_PER_SESSION_MAX, WORDS_PER_SESSION_MIN } from '../logic/Scheduler';
import { POOL_MULTIPLIER_MAX, POOL_MULTIPLIER_MIN, poolMultiplierOf } from '../logic/RoundPlanner';
import { CONSOLIDATION_FULL, CONSOLIDATION_SAMPLE } from '../logic/Consolidation';
import { WORD_QUIZ_TYPES, PHONEME_QUIZ_TYPES, PHONEME_SOUND_TYPE, isShadowType,
  clampNearingProgress, nearingProgressOf, quizTypeLabelEn, quizTypeLabelZh } from '../logic/Score';
import { DemoCardInfo, DEMO_CARDS, DEMO_QUIZ_SHADOW, DEMO_QUIZ_SOUND_SHADOW, DEMO_SOUND_CARD } from '../logic/CardDemo';
import { TtsVoice, sortVoices } from '../logic/VoiceOrder';
import { LibraryPackMeta } from '../logic/LibraryPacks';
import { AppButton, Chip, Palette, SectionTitle, Tag } from '../common/Ui';
import { GATE_NONE, GATE_PIN, gateMode } from '../logic/PinGate';
import { GateDialog } from './GateDialog';
import { PasteImportDialog } from './PasteImportDialog';
import { WordLookupDialog } from './WordLookupDialog';
import { SettingsAboutSection } from './SettingsAboutSection';

@Component
export struct SettingsView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevisionChanged') revision: number = 0;
  @Prop @Watch('onBackTick') backTick: number = 0;
  onSectionChange: (section: string) => void = () => {};
  onBack: () => void = () => {};
  onChange: () => void = () => {};
  // 切换当前用户：交给 Index 处理，保证整页重建与 TTS / 提醒重配一起生效
  onSwitchUser: (userId: string) => void = () => {};
  // 从深层返回时恢复上次所在的分区；进入设置一级页时 Index 已置空
  initialSection: string = '';
  onToast: (message: string) => void = () => {};
  onImportWords: () => Promise<void> = async () => {};
  onPasteImportWords: (text: string) => Promise<void> = async () => {};
  onImportBackup: () => Promise<void> = async () => {};
  onManageLibrary: (libraryId: string) => void = () => {};
  onExportBackup: () => void = () => {};
  onOpenDictionary: () => void = () => {};
  onOpenDictionarySpec: () => void = () => {};
  onOpenCalibrate: () => void = () => {};
  // 导出校准结果：与「数据与备份」里的 app 备份导出区分开，仅导出词典校准副本 + 音频清单
  onExportCalibration: () => void = () => {};
  onOpenReport: () => void = () => {};
  onOpenCardDemo: (demoId: string) => void = () => {};

  @State newUserName: string = '';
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
  @State newWordsPerDay: number = 6;
  @State phonemeEnabled: boolean = true;
  @State phonemesPerDay: number = 3;
  @State poolMultiplier: number = 10;
  // 即将毕业阈值：毕业分达到这个百分比就优先回收，50–99
  @State nearingProgress: number = 80;
  @State refillGraduated: boolean = true;
  @State consolidationMode: string = CONSOLIDATION_FULL;
  @State consolidationSize: number = 6;
  @State disabledTypes: string[] = [];
  // 跟读总开关：关闭后所有跟读入口与题型都不生效
  @State shadowEnabled: boolean = true;
  @State studyMode: string = 'mixed';
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 朗读声音：只列系统已装的音色
  @State ttsVoices: TtsVoice[] = [];
  @State ttsPersonValue: number = 0;
  @State showMeaningCn: boolean = false;
  @State cardFollowUiLanguage: boolean = true;
  @State realProgress: boolean = false;
  @State studyIpaExpanded: boolean = false;
  @State autoSpeak: boolean = true;
  // 点「编辑此词条」直接开搜索弹窗；关着时只把词排进词条规范
  @State editEntrySearch: boolean = false;
  @State resetUserConfirm: boolean = false;
  @State resetTodayConfirm: boolean = false;
  @State resetAllConfirm: boolean = false;
  @State resetAllText: string = '';
  @State learnerList: UserProfile[] = [];
  @State libraryList: Library[] = [];
  // 词库内容原地变化时用 tick 让 ForEach 重建对应行，避免名称/数量不刷新
  @State libraryTick: number = 0;
  @State packPickerOpen: boolean = false;
  // 已校准词条数：用户在校准页保存过副本（dictionaryEdits 里 origin 非空）的数量
  @State calibratedCount: number = 0;
  @State activeUserId: string = '';
  @State reminderEnabled: boolean = false;
  @State reminderHour: number = 19;
  @State reminderMinute: number = 0;
  @State pinSettings: boolean = true;
  @State pinDelete: boolean = true;
  @State pinReset: boolean = true;
  // 总开关：打开后所有 PIN 门禁一律放行
  @State pinDisabled: boolean = false;
  @State lookupUrl: string = '';
  @State lookupHosts: string = '';
  // '' / 'scheme' / 'chars' / 'host'，用于设置页即时校验
  @State lookupError: string = '';
  @State lookupSaved: boolean = false;
  // 空串显示分类列表，其余值进入对应二级设置页
  @State section: string = '';
  // 门禁弹窗每次打开都重建，所以这里只持一个可空引用
  private gateDialog: CustomDialogController | null = null;
  private pasteDialog: CustomDialogController = new CustomDialogController({
    builder: PasteImportDialog({
      onImport: (text: string) => {
        this.pasteImport(text);
      },
      onClosed: (): void => {
        this.pasteDialog.close();
      },
      onToast: (message: string) => this.onToast(message)
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  private lookupDialog: CustomDialogController = new CustomDialogController({
    builder: WordLookupDialog({
      onSaved: () => {
        this.onToast(this.t('Entry saved', '词条已保存'));
        this.onChange();
      },
      onClosed: (): void => {
        this.lookupDialog.close();
      },
      onToast: (message: string) => this.onToast(message)
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  aboutToAppear(): void {
    this.section = this.initialSection;
    const settings = this.store.settings();
    this.lang = settings.uiLanguage;
    this.reminderEnabled = settings.reminderEnabled;
    this.reminderHour = settings.reminderHour;
    this.reminderMinute = settings.reminderMinute;
    this.pinSettings = settings.pinSettings;
    this.pinDelete = settings.pinDelete;
    this.pinReset = settings.pinReset;
    this.pinDisabled = settings.pinDisabled;
    this.lookupUrl = settings.lookupUrl;
    this.lookupHosts = settings.lookupHosts;
    this.lookupError = lookupUrlError(settings.lookupUrl, settings.lookupHosts);
    this.studyIpaExpanded = settings.studyIpaExpanded === true;
    this.refreshLists();
    this.loadVoices();
  }

  // 系统返回键在二级页时只回到设置列表，不直接退出设置
  onBackTick(): void {
    if (this.section.length > 0) {
      this.section = '';
      this.onSectionChange('');
    }
  }

  // 数据版本变化时重新同步本地显示，避免设置改完仍显示旧值
  onRevisionChanged(): void {
    this.refreshLists();
  }

  private refreshLists(): void {
    this.libraryTick += 1;
    this.learnerList = this.store.state.users.slice();
    this.activeUserId = this.store.state.activeUserId;
    this.libraryList = this.libraries();
    this.studyMode = this.store.settings().studyMode;
    this.showMeaningCn = this.store.settings().showMeaningCn;
    this.cardFollowUiLanguage = this.store.settings().cardFollowUiLanguage !== false;
    this.realProgress = this.store.settings().realProgress === true;
    this.autoSpeak = this.store.settings().autoSpeakOnCard !== false;
    this.editEntrySearch = this.store.settings().editEntrySearch === true;
    this.syncRoundSettings();
    this.ttsPersonValue = ttsPersonOf(this.store.activeUser());
    // 已校准项：用户保存过的内置词条副本（origin 非空表示从内置词衍生）
    let n = 0;
    for (const e of this.store.state.dictionaryEdits) {
      if (e.origin !== undefined && e.origin.length > 0) {
        n += 1;
      }
    }
    this.calibratedCount = n;
  }

  // listVoices 是 IPC，只在本页出现时拉一次
  private loadVoices(): void {
    AudioFacade.englishVoices().then((voices: TtsVoice[]) => {
      this.ttsVoices = sortVoices(voices);
    }).catch((): void => {});
  }

  // 只列已安装的音色：本页不负责下载，列出没装的只会点出失败
  private installedVoices(): TtsVoice[] {
    return this.ttsVoices.filter((voice: TtsVoice) => voice.installed);
  }

  private voiceLabel(voice: TtsVoice): string {
    const n = `${voice.person}`;
    const gender = voice.gender.toLowerCase();
    if (gender === 'female') {
      return this.t(`Female · ${n}`, `女声 · ${n}`);
    }
    if (gender === 'male') {
      return this.t(`Male · ${n}`, `男声 · ${n}`);
    }
    return this.t(`Voice · ${n}`, `音色 · ${n}`);
  }

  private setTtsVoice(person: number): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    this.ttsPersonValue = person;
    const rate = ttsRateOf(user);
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      AudioFacade.configure(rate, person, 'en-US');
      this.onChange();
    });
  }

  private changeStudyMode(mode: string): void {
    this.studyMode = mode;
    const next = this.store.settings();
    next.studyMode = mode;
    this.saveSettings(next);
  }

  // 试听：系统只有一套美式英文音色，读几个词确认音量与语速
  private previewAccent(): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    AudioFacade.configure(ttsRateOf(user), ttsPersonOf(user), 'en-US');
    AudioFacade.speak('schedule, car, tomato');
  }

  // 试听文本旁边标出音标，方便对着听
  private accentSample(): string {
    const words: string[] = ['schedule', 'car', 'tomato'];
    const parts: string[] = [];
    for (const word of words) {
      const entry = findEntry(this.store.state, word);
      const ipa = entry !== undefined ? displayIpa(ipaFor(entry, 'us')) : '';
      parts.push(ipa.length > 0 ? `${word} ${ipa}` : word);
    }
    return parts.join('  ·  ');
  }

  // 开启后卡片释义优先显示中文；关闭时全部保持英文
  private setShowMeaningCn(enabled: boolean): void {
    this.showMeaningCn = enabled;
    const next = this.store.settings();
    next.showMeaningCn = enabled;
    this.saveSettings(next);
  }

  // 卡片上的标签、按钮与提示是否跟随界面语言，不影响释义语言
  private setCardFollowUiLanguage(enabled: boolean): void {
    this.cardFollowUiLanguage = enabled;
    const next = this.store.settings();
    next.cardFollowUiLanguage = enabled;
    this.saveSettings(next);
  }

  // 首页状态框改用圆环显示今天练过的词占比
  private setRealProgress(enabled: boolean): void {
    this.realProgress = enabled;
    const next = this.store.settings();
    next.realProgress = enabled;
    this.saveSettings(next);
  }

  // 学习卡打开时音标是否默认拆成独立色块
  private setStudyIpaExpanded(enabled: boolean): void {
    this.studyIpaExpanded = enabled;
    const next = this.store.settings();
    next.studyIpaExpanded = enabled;
    this.saveSettings(next);
  }

  // 打开学习卡时是否自动发声
  private setAutoSpeak(enabled: boolean): void {
    this.autoSpeak = enabled;
    const next = this.store.settings();
    next.autoSpeakOnCard = enabled;
    this.saveSettings(next);
  }

  // 「编辑此词条」是直接开搜索，还是只排进词条规范等人工处理
  private setEditEntrySearch(enabled: boolean): void {
    this.editEntrySearch = enabled;
    const next = this.store.settings();
    next.editEntrySearch = enabled;
    this.saveSettings(next);
  }

  private consolidationEstimate(): string {
    if (this.consolidationMode === CONSOLIDATION_SAMPLE) {
      return this.t(`About ${this.consolidationSize} cards each time`,
        `每次约 ${this.consolidationSize} 题`);
    }
    let total = this.wordsPerSession;
    if (this.phonemeEnabled) {
      total += this.phonemesPerDay;
    }
    return this.t(`About ${total} cards each time`, `每次约 ${total} 题`);
  }

  private syncRoundSettings(): void {
    const user = this.store.activeUser();
    const cfg = dailySettings(this.store.state, user ? user.id : '');
    this.wordsPerSession = cfg.wordsPerSession;
    this.roundsPerDay = cfg.maxSessionsPerDay;
    this.newWordsPerDay = cfg.newWordsPerDay;
    this.phonemeEnabled = cfg.phonemeEnabled;
    this.phonemesPerDay = cfg.phonemesPerDay;
    this.poolMultiplier = poolMultiplierOf(this.store.state.settings);
    this.nearingProgress = nearingProgressOf(this.store.state.settings);
    this.refillGraduated = this.store.state.settings.refillPreference !== 'new';
    this.consolidationMode = cfg.consolidationMode;
    this.consolidationSize = cfg.consolidationSize;
    this.disabledTypes = this.store.state.disabledQuizTypes.slice();
    this.shadowEnabled = this.store.settings().shadowEnabled !== false;
  }

  private activeLearnerName(): string {
    const user = this.store.activeUser();
    return user ? user.name : 'User';
  }

  private zh(): boolean {
    return this.lang === 'zh';
  }

  // 子组件也共用同一个 t：保持文案与界面语言一致
  t(en: string, zhText: string): string {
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
      return this.t('Study plan', '学习安排');
    }
    if (this.section === 'general') {
      return this.t('Display & voice', '显示与发音');
    }
    if (this.section === 'lookup') {
      return this.t('Online lookup', '在线查词');
    }
    if (this.section === 'data') {
      return this.t('Data & tools', '数据与工具');
    }
    if (this.section === 'cards') {
      return this.t('Cards', '卡片');
    }
    if (this.section === 'about') {
      return this.t('About', '关于');
    }
    if (this.section === 'pin') {
      return this.t('Parent PIN', '家长密码');
    }
    return this.t('Settings', '设置');
  }

  private typeLabel(type: string): string {
    return this.t(quizTypeLabelEn(type), quizTypeLabelZh(type));
  }

  private async saveSettings(next: Settings): Promise<void> {
    await this.store.updateSettings(next);
    this.onChange();
  }

  private saveLookupUrl(): void {
    const next = this.store.settings();
    const trimmed = this.lookupUrl.trim();
    const extra = this.lookupHosts.trim();
    const error = lookupUrlError(trimmed.length > 0 ? trimmed : DEFAULT_LOOKUP_URL, extra);
    this.lookupError = error;
    if (error.length > 0) {
      return;
    }
    next.lookupUrl = trimmed.length > 0 ? trimmed : DEFAULT_LOOKUP_URL;
    next.lookupHosts = extra;
    this.lookupUrl = next.lookupUrl;
    this.lookupSaved = true;
    this.saveSettings(next);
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

  // 总开关：打开后程序里所有密码门禁一律放行，下面三项逐项设置也随之失效
  private setPinDisabled(disabled: boolean): void {
    this.pinDisabled = disabled;
    const next = this.store.settings();
    next.pinDisabled = disabled;
    this.saveSettings(next);
  }

  // 三处门禁共用的入口：总开关 → 单项开关 → 直接放行 / 操作确认框 / 密码框
  private runGate(scopeEnabled: boolean, title: string, message: string, action: () => void): void {
    const mode = gateMode(scopeEnabled, this.store.settings().pinDisabled);
    if (mode === GATE_NONE) {
      action();
      return;
    }
    // 必须在组件方法里 new：模块级工厂拿不到 this，弹窗会静默不出来
    const dialog = new CustomDialogController({
      builder: GateDialog({
        title: title,
        message: message,
        needPin: mode === GATE_PIN,
        onDone: () => action(),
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

  private gateDeleteLibrary(libraryId: string): void {
    this.runGate(this.store.settings().pinDelete,
      this.t('Delete library', '删除词库'),
      this.t('This removes the library and its units from this account.',
        '这会从当前账号移除该词库及其单元。'),
      () => this.deleteLibrary(libraryId));
  }

  private gateReset(kind: string): void {
    const resetUser = kind === 'reset-user';
    const resetToday = kind === 'reset-today';
    const title = resetToday
      ? this.t('Reset today\'s plan', '重置当日学习计划')
      : resetUser ? this.t('Reset progress', '重置进度') : this.t('Reset everything', '重置全部数据');
    const message = resetToday
      ? this.t('This clears today\'s ungraduated word progress, rounds and records, then rebuilds today\'s pool. Graduated words are kept.',
        '这会清零当天未毕业词的学习状态，还原当天轮次、学习记录与报告，并按条件重新拉取词组。毕业词不受影响。')
      : resetUser
        ? this.t('This clears the current learner\'s progress and keeps other accounts.',
          '这会清空当前学习者的学习进度，其它账号不受影响。')
        : this.t('This clears every account and all progress. It cannot be undone.',
          '这会清空所有账号与全部进度，不可恢复。');
    this.runGate(this.store.settings().pinReset, title, message,
      () => {
        if (resetToday) {
          this.resetToday();
        } else if (resetUser) {
          this.resetCurrentProgress();
        } else {
          this.resetEverything();
        }
      });
  }

  private stepText(kind: string): string {
    if (kind === 'words') {
      return `${this.wordsPerSession}`;
    }
    if (kind === 'rounds') {
      return `${this.roundsPerDay}`;
    }
    if (kind === 'newWords') {
      return `${this.newWordsPerDay}`;
    }
    if (kind === 'consolidation') {
      return `${this.consolidationSize}`;
    }
    if (kind === 'poolMultiplier') {
      return `${this.poolMultiplier}×`;
    }
    if (kind === 'nearingProgress') {
      return `${this.nearingProgress}%`;
    }
    return `${this.phonemesPerDay}`;
  }

  // 上下限一律取自 logic/Scheduler 的常量：与 dailySettings 的 clamp 同源，
  // 写死两份的话界面能调、实际被静默改回
  private stepValue(kind: string, delta: number): void {
    if (kind === 'words') {
      const value = this.wordsPerSession + delta;
      if (value >= WORDS_PER_SESSION_MIN && value <= WORDS_PER_SESSION_MAX) {
        this.wordsPerSession = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'rounds') {
      const value = this.roundsPerDay + delta;
      if (value >= SESSIONS_PER_DAY_MIN && value <= SESSIONS_PER_DAY_MAX) {
        this.roundsPerDay = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'newWords') {
      const value = this.newWordsPerDay + delta;
      if (value >= NEW_WORDS_PER_DAY_MIN && value <= NEW_WORDS_PER_DAY_MAX) {
        this.newWordsPerDay = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'phonemes') {
      const value = this.phonemesPerDay + delta;
      if (value >= PHONEMES_PER_DAY_MIN && value <= PHONEMES_PER_DAY_MAX) {
        this.phonemesPerDay = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'consolidation') {
      const value = this.consolidationSize + delta;
      if (value >= CONSOLIDATION_SIZE_MIN && value <= CONSOLIDATION_SIZE_MAX) {
        this.consolidationSize = value;
        this.saveConsolidationMode(this.consolidationMode, value);
      }
      return;
    }
    if (kind === 'poolMultiplier') {
      const value = this.poolMultiplier + delta;
      if (value >= POOL_MULTIPLIER_MIN && value <= POOL_MULTIPLIER_MAX) {
        this.poolMultiplier = value;
        this.savePoolMultiplier(value);
      }
      return;
    }
    if (kind === 'nearingProgress') {
      // 阈值按 5% 一档，夹在 50–99
      const value = clampNearingProgress(this.nearingProgress + delta * 5);
      if (value !== this.nearingProgress) {
        this.saveNearingProgress(value);
      }
    }
  }

  // 学习池容量倍率：每轮词数 × N
  private savePoolMultiplier(value: number): void {
    this.poolMultiplier = value;
    const next = this.store.settings();
    next.poolMultiplier = value;
    this.saveSettings(next);
  }

  // 「即将毕业」阈值：毕业分达到这个百分比就优先回收
  private saveNearingProgress(value: number): void {
    this.nearingProgress = value;
    const next = this.store.settings();
    next.nearingProgress = value;
    this.saveSettings(next);
  }

  // 卡位不足时优先补已毕业词（开）还是新词（关）
  private setRefillGraduated(enabled: boolean): void {
    this.refillGraduated = enabled;
    const next = this.store.settings();
    next.refillPreference = enabled ? 'graduated' : 'new';
    this.saveSettings(next);
  }

  // 巩固范围是全局设置，对所有学习者生效
  private saveConsolidationMode(mode: string, size: number): void {
    this.consolidationMode = mode;
    this.consolidationSize = size;
    const next = this.store.settings();
    next.consolidationMode = mode;
    next.consolidationSize = size;
    this.saveSettings(next);
  }

  private togglePhoneme(enabled: boolean): void {
    this.phonemeEnabled = enabled;
    this.saveRoundSettings();
  }

  private setShadowEnabled(enabled: boolean): void {
    this.shadowEnabled = enabled;
    const next = this.store.settings();
    next.shadowEnabled = enabled;
    this.saveSettings(next);
  }

  // 至少保留一个词题型、一个音标题型；跟读总开关关闭时两个跟读题型不可操作
  private toggleQuizType(type: string, enabled: boolean): void {
    // 总开关关闭时，从属开关会被强制渲染成 off；忽略这类程序性回调，
    // 否则会把所有题型误写进 disabledQuizTypes
    if (isShadowType(type) && !this.shadowEnabled) {
      return;
    }
    const next = this.store.state.disabledQuizTypes.slice();
    const at = next.indexOf(type);
    if (enabled && at >= 0) {
      next.splice(at, 1);
    }
    if (!enabled && at < 0) {
      next.push(type);
    }
    let wordCount = 0;
    for (const item of WORD_QUIZ_TYPES) {
      if (!next.includes(item)) {
        wordCount += 1;
      }
    }
    if (WORD_QUIZ_TYPES.includes(type) && wordCount === 0) {
      this.onToast(this.t('Keep at least one word question type', '至少保留一个词题型'));
      return;
    }
    let phonemeCount = 0;
    for (const item of PHONEME_QUIZ_TYPES) {
      if (!next.includes(item)) {
        phonemeCount += 1;
      }
    }
    if (PHONEME_QUIZ_TYPES.includes(type) && phonemeCount === 0) {
      this.onToast(this.t('Keep at least one sound question type', '至少保留一个音标题型'));
      return;
    }
    this.disabledTypes = next;
    this.store.updateDisabledQuizTypes(next);
    this.onChange();
  }

  private saveRoundSettings(): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    this.store.updateUserSettings(user.id, this.wordsPerSession, this.roundsPerDay,
      this.newWordsPerDay, this.phonemeEnabled ? 1 : 0, this.phonemesPerDay);
    this.onChange();
  }

  private changeLanguage(lang: string): void {
    this.lang = lang;
    const next = this.store.settings();
    next.uiLanguage = lang;
    this.saveSettings(next);
  }

  private createLearner(): void {
    const name = this.newUserName.trim();
    if (name.length === 0) {
      this.onToast(this.t('Enter a name first', '请先输入名字'));
      return;
    }
    const exists = this.store.state.users.some((c: UserProfile) => c.name.toLowerCase() === name.toLowerCase());
    if (exists) {
      this.onToast(this.t('This user already exists', '这个用户档案已存在'));
      return;
    }
    this.store.createUser(name);
    this.newUserName = '';
    this.refreshLists();
    this.onToast(this.t('User added', '已添加用户'));
    this.onChange();
  }

  private confirmRename(user: UserProfile): void {
    this.renamingId = user.id;
    this.renameText = user.name;
    this.deletingId = '';
  }

  private applyRename(): void {
    if (this.renamingId.length > 0) {
      this.store.renameUser(this.renamingId, this.renameText);
      this.renamingId = '';
      this.refreshLists();
      this.onToast(this.t('Name updated', '名字已更新'));
      this.onChange();
    }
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
    const user = this.store.activeUser();
    if (!user) {
      return [];
    }
    return this.store.state.libraries.filter((l: Library) => l.userId === user.id);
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

  private addPack(packId: string): void {
    const user = this.store.activeUser();
    if (!user) {
      this.onToast(this.t('Add a user first', '请先添加用户'));
      return;
    }
    if (packId === 'starter') {
      this.store.addStarterLibrary(user.id);
      this.onToast(this.t('Starter library added', '已添加系统词库'));
    } else if (!this.store.createBuiltinLibrary(user.id, packId)) {
      this.onToast(this.t('Library pack unavailable', '词库包不可用'));
      return;
    } else {
      this.onToast(this.t('Library added', '词库已添加'));
    }
    this.packPickerOpen = false;
    this.refreshLists();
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

  private async pasteImport(text: string): Promise<void> {
    await this.onPasteImportWords(text);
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

  private async resetToday(): Promise<void> {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    await this.store.resetTodayPlan(user.id);
    this.resetTodayConfirm = false;
    this.refreshLists();
    this.onToast(this.t('Today\'s plan reset', '已重置当日学习计划'));
    this.onChange();
  }

  private async resetCurrentProgress(): Promise<void> {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    await this.store.resetUserProgress(user.id);
    this.resetUserConfirm = false;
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

  // 消息测试：用户主动点击，所以每次都重新请求一次通知权限。
  // 失败时直接把诊断信息展示出来（错误码 + 当前有效提醒数），否则没法定位
  private sendTestNotification(): void {
    this.store.scheduleTestNotification().then((detail: string) => {
      this.onToast(detail.length === 0
        ? this.t('Test notification scheduled. It should arrive in about 5 seconds.',
          '测试通知已排入，约 5 秒后到达。')
        : this.t(`Not sent: ${detail}`, `没有发出：${detail}`));
    }).catch((error: Error) => {
      this.onToast(this.t(`Not sent: ${error.message}`, `没有发出：${error.message}`));
    });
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
              this.onSectionChange('');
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
              this.menuRow(this.t('Study plan', '学习安排'),
                this.t(`${this.wordsPerSession} words/round · ${this.roundsPerDay} rounds/day`,
                  `每轮 ${this.wordsPerSession} 词 · 每天 ${this.roundsPerDay} 轮`),
                'study')
              this.menuRow(this.t('Display & voice', '显示与发音'),
                this.t('US IPA · Card display', '美式音标 · 卡片显示'),
                'general')
              this.menuRow(this.t('Online lookup', '在线查词'),
                this.t('Lookup URL and allowed domains', '查词地址与允许的域名'),
                'lookup')
              this.menuRow(this.t('Data & tools', '数据与工具'),
                this.t('Backup, reset and entries', '备份、重置与词条管理'),
                'data')
              this.menuRow(this.t('Cards', '卡片'),
                this.t('Learning, practice and other cards', '学习卡、练习卡与其它卡片'),
                'cards')
              this.menuRow(this.t('Parent PIN', '家长密码'),
                this.t('PIN and protection scope', '密码与保护范围'),
                'pin')
              this.menuRow(this.t('About', '关于'),
                this.t('What this app does and a notification test', '功能简介与消息测试'),
                'about')
            }
            .width('100%')
          }

          Text(this.t('These display and language options apply to every learner on this device.',
            '以下显示与语言选项对这台设备上的所有学习者生效。'))
            .fontSize(11)
            .fontColor(Palette.sub)
            .lineHeight(16)
            .width('100%')
            .visibility(this.shown('general'))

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
          .visibility(this.shown('general'))

          Column({ space: 10 }) {
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Card meanings in Chinese', '卡片释义显示中文'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Off: card meanings stay in English. On: Chinese shows only when the app language is Chinese.',
                  '关闭时卡片释义全部显示英文；开启后仅在界面语言为中文时才显示中文。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.showMeaningCn })
                .onChange((isOn: boolean) => {
                  this.setShowMeaningCn(isOn);
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)

            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Card labels follow the app language', '卡片文字跟随界面语言'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Off: labels, buttons and hints on study and practice cards stay in English. The meaning language is set by the switch above.',
                  '关闭后学习卡与练习卡的标签、按钮和提示固定英文；释义语言由上面那个开关单独控制。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.cardFollowUiLanguage })
                .onChange((isOn: boolean) => {
                  this.setCardFollowUiLanguage(isOn);
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)
          }
          .width('100%')
          .visibility(this.shown('general'))

          Column({ space: 10 }) {
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Real progress', '真实进度'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Replaces the home status text with a ring: items practised today ÷ items to learn today (unfinished words, due checks, new words and phonemes).',
                  '首页状态框改用圆环显示：今天练过的项目 ÷ 今天要学的项目（未毕业词、待抽查、新词与音标）。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.realProgress })
                .onChange((isOn: boolean) => {
                  this.setRealProgress(isOn);
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)
          }
          .width('100%')
          .visibility(this.shown('general'))

          Column({ space: 10 }) {
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Expand by default', '学习卡默认打散'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('On: cards open with the IPA and the word split into coloured blocks. Off: they stay whole until tapped.',
                  '开启后学习卡一打开就把音标和单词（含短语）拆成色块；关闭时保持整行，点击才打散。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.studyIpaExpanded })
                .onChange((isOn: boolean) => {
                  this.setStudyIpaExpanded(isOn);
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)
          }
          .width('100%')
          .visibility(this.shown('general'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Users', '用户档案') })
            ForEach(this.learnerList, (user: UserProfile) => {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Text(user.name)
                    .fontSize(16)
                    .fontColor(Palette.ink)
                  if (user.id === this.activeUserId) {
                    Tag({ label: this.t('Current', '当前') })
                  }
                  Blank()
                  Text(this.t('Rename', '重命名'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.confirmRename(user))
                  Text(this.t('Delete', '删除'))
                    .fontSize(12)
                    .fontColor(Palette.danger)
                    .onClick(() => {
                      this.deletingId = user.id;
                      this.renamingId = '';
                    })
                }
                .width('100%')
                .onClick(() => {
                  this.onSwitchUser(user.id);
                  this.refreshLists();
                })

                if (this.renamingId === user.id) {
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

                if (this.deletingId === user.id) {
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
                        this.store.deleteUser(user.id);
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
            }, (user: UserProfile) => user.id)

            Row({ space: 8 }) {
              TextInput({ placeholder: this.t('New user name', '新用户的名字'), text: this.newUserName })
                .layoutWeight(1)
                .constraintSize({ minHeight: 44 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.newUserName = value;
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
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor(Palette.surface)
              .borderRadius(14)
            }, (library: Library) => `${library.id}_${this.libraryTick}`)

            AppButton({
              label: this.t('Add a built-in library', '添加内置词库'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.packPickerOpen = !this.packPickerOpen;
              }
            })
            if (this.packPickerOpen) {
              Column({ space: 8 }) {
                this.packRow('starter', this.t('Starter Library', '系统词库'),
                  this.t('11 units · 123 words', '11 个单元 · 123 词'))
                ForEach(this.store.builtinPacks(), (pack: LibraryPackMeta) => {
                  this.packRow(pack.id, this.zh() ? pack.nameZh : pack.nameEn,
                    `${pack.units} units · ${pack.words} words`)
                }, (pack: LibraryPackMeta) => pack.id)
              }
              .width('100%')
              .padding(12)
              .backgroundColor(Palette.chipBg)
              .borderRadius(14)
            }
            AppButton({
              label: this.t('Import a new library from a text file', '从文本文件导入新词库'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.importLibrary();
              }
            })
            AppButton({
              label: this.t('Import a new library by pasting text', '粘贴文本导入新词库'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.pasteDialog.open();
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
            this.stepper(this.t('Daily pool size', '每日学习池容量'), 'poolMultiplier')
            this.stepper(this.t('Words per round', '每轮词数'), 'words')
            this.stepper(this.t('Rounds per day', '每天轮数'), 'rounds')
            this.stepper(this.t('New words per day', '每天新词'), 'newWords')
            this.stepper(this.t('Phonemes per day', '每天音标'), 'phonemes')
            Text(this.t('Changing \u201cphonemes per day\u201d re-picks today\u2019s sounds right away; sounds you already studied stay.',
              '调整「每天音标」后，今天要学的音标会立即重新选择，已经学过的保留。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Learn phonemes', '学习音标'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Off: every slot goes to words.', '关闭时本轮名额全部给单词。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.phonemeEnabled })
                .onChange((isOn: boolean) => {
                  this.togglePhoneme(isOn);
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)
          }
          .width('100%')
          .visibility(this.shown('study'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Quick review', '短时巩固') })
            Row({ space: 8 }) {
              Chip({
                label: this.t('Full review', '完全复习'),
                active: this.consolidationMode === CONSOLIDATION_FULL,
                onTap: () => this.saveConsolidationMode(CONSOLIDATION_FULL, this.consolidationSize)
              })
              Chip({
                label: this.t('Spot-check', '抽查'),
                active: this.consolidationMode === CONSOLIDATION_SAMPLE,
                onTap: () => this.saveConsolidationMode(CONSOLIDATION_SAMPLE, this.consolidationSize)
              })
            }
            .width('100%')
            if (this.consolidationMode === CONSOLIDATION_SAMPLE) {
              this.stepper(this.t('Cards per review', '每次抽查题数'), 'consolidation')
            }
            Text(this.consolidationEstimate())
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
            Text(this.t('Applies to every learner.', '这个选择对所有学习者生效。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .visibility(this.shown('study'))

          // 抽查与补位：即将毕业阈值、池子补位偏好
          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Checks & refill', '抽查与补位') })
            this.stepper(this.t('Almost-graduated threshold', '即将毕业阈值'), 'nearingProgress')
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Refill with graduated words first', '补位优先用已毕业词'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Off: new words get the free slots first. On: spot words take 70%.',
                  '关闭时池子补位优先新词；开启时优先抽查词（新词:抽查 = 3:7，优先方占七成）。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.refillGraduated })
                .onChange((isOn: boolean) => {
                  this.setRefillGraduated(isOn);
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)
            Text(this.t('Applies to every learner.', '这个选择对所有学习者生效。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .visibility(this.shown('study'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Practice types', '练习题型') })
            Text(this.t('Hidden types are not asked, scored, or counted for graduation. At least one word type and one sound type stay on.\nWords need 100 points to graduate; sounds do not graduate and use -100 to 100 to show their state.',
              '隐藏的题型不出题、不计分、不计入毕业；至少保留一个词题型和一个音标题型。\n单词累到 100 分毕业；音标不毕业，用 -100 到 100 表示状态。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(17)
              .width('100%')
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Shadowing', '跟读'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Off hides every shadowing entry and question type.',
                  '关闭后所有跟读入口与跟读题型都不显示。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.shadowEnabled })
                .onChange((isOn: boolean) => {
                  this.setShadowEnabled(isOn);
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)

            Text(this.t('Words', '单词'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .width('100%')
            ForEach(WORD_QUIZ_TYPES, (type: string) => {
              this.typeRow(type)
            }, (type: string) => type)

            Text(this.t('Sounds', '音标'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .width('100%')
            ForEach(PHONEME_QUIZ_TYPES, (type: string) => {
              this.typeRow(type)
            }, (type: string) => type)
            Text(this.t('This choice applies to every learner.', '这个选择对所有学习者生效。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .visibility(this.shown('study'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Daily reminder', '每日提醒') })
            Row() {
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
            SectionTitle({ title: this.t('Pronunciation', '音标与发音') })
            // 系统 TTS 只有 en-US，没有英式语音包：不再提供口音切换
            Text(this.t('IPA and speech are both American English.',
              '音标显示与朗读发音均为美式英语。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
            Row({ space: 10 }) {
              AppButton({
                label: this.t('Try it', '试听'),
                isEnabled: !this.audioBusy,
                onTap: () => this.previewAccent()
              })
              Text(this.accentSample())
                .fontSize(11)
                .fontColor(Palette.sub)
                .layoutWeight(1)
                .maxLines(3)
            }
            .width('100%')
            Text(this.t('Words without an American transcription keep the British one.',
              '没有美式音标的单词会继续显示英式音标。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')

            Row() {
              Text(this.t('Reading voice', '朗读声音'))
                .fontSize(13)
                .fontColor(Palette.sub)
              Blank()
              Text(this.t('Used for words and examples', '用于单词和例句'))
                .fontSize(11)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              Column() {
                Chip({
                  label: this.t('Auto', '自动'),
                  active: this.ttsPersonValue === 0,
                  onTap: () => this.setTtsVoice(0)
                })
              }
              .margin({ right: 8, bottom: 6 })

              ForEach(this.installedVoices(), (voice: TtsVoice) => {
                Column() {
                  Chip({
                    label: this.voiceLabel(voice),
                    note: voice.description.length > 0 ? voice.description : this.t('Installed', '已安装'),
                    active: this.ttsPersonValue === voice.person,
                    onTap: () => this.setTtsVoice(voice.person)
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (voice: TtsVoice) => `svoice_${this.ttsPersonValue}_${voice.person}`)
            }
            .width('100%')

            Text(this.t('Only voices already installed in the system are listed. Reading speed stays in the profile page.',
              '这里只列出系统已安装的音色。朗读速度仍在「我的」页调整。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
              .width('100%')
          }
          .width('100%')
          .visibility(this.shown('general'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Card autoplay', '卡片自动发声') })
            Row() {
              Column({ space: 3 }) {
                Text(this.t('Speak when a card opens', '打开学习卡时自动发声'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Swiping to the next card speaks it too.', '左右滑动到下一张也会朗读。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.autoSpeak })
                .onChange((isOn: boolean) => {
                  this.setAutoSpeak(isOn);
                })
            }
            .width('100%')
          }
          .width('100%')
          .visibility(this.shown('general'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Editing an entry', '编辑词条') })
            Row() {
              Column({ space: 3 }) {
                Text(this.t('Open lookup when editing', '编辑时直接打开搜索'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Off: the word is queued in normalize entries and you edit it there later.',
                  '关闭：词会排进「词条规范」，之后由你在那里手动编辑。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .lineHeight(16)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.editEntrySearch })
                .onChange((isOn: boolean) => {
                  this.setEditEntrySearch(isOn);
                })
            }
            .width('100%')
          }
          .width('100%')
          .visibility(this.shown('general'))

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
                this.lookupError = lookupUrlError(value, this.lookupHosts);
              })
            TextInput({ placeholder: this.t('Own domains, comma separated', '自建域名，逗号分隔'),
              text: this.lookupHosts })
              .constraintSize({ minHeight: 44 })
              .borderRadius(12)
              .backgroundColor(Palette.surface)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.lookupHosts = value;
                this.lookupSaved = false;
                this.lookupError = lookupUrlError(this.lookupUrl, value);
              })
            if (this.lookupError.length > 0) {
              Text(this.lookupError === 'chars'
                ? this.t('The address contains unsupported characters (backslash or spaces).',
                  '地址包含不支持的字符（反斜杠或空格）。')
                : (this.lookupError === 'scheme'
                  ? this.t('Only https URLs are allowed.', '只允许 https 地址。')
                  : this.t('Only https URLs on the allowlist are allowed. Register your own domain in the field above first.',
                    '只允许白名单内的 https 地址，自建域名请先在上方的输入框登记。')))
                .fontSize(11)
                .fontColor(Palette.danger)
                .width('100%')
            }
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
            AppButton({
              label: this.t('Add a word online', '在线添加词条'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              onTap: () => {
                this.lookupDialog.open();
              }
            })
          }
          .width('100%')
          .visibility(this.shown('lookup'))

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

            Column({ space: 8 }) {
              if (!this.resetTodayConfirm) {
                Text(this.t("Reset today's plan", '重置当日学习计划'))
                  .fontSize(13)
                  .fontColor(Palette.primary)
                  .width('100%')
                  .onClick(() => {
                    this.resetTodayConfirm = true;
                    this.resetUserConfirm = false;
                    this.resetAllConfirm = false;
                  })
              } else {
                Row({ space: 8 }) {
                  Text(this.t('Clear today\'s ungraduated progress and rebuild the pool?',
                    '清零当天未毕业词的学习状态，还原当天轮次与记录，并重新拉取词组？'))
                    .fontSize(11)
                    .fontColor(Palette.primary)
                    .layoutWeight(1)
                  Text(this.t('Cancel', '取消'))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .onClick(() => {
                      this.resetTodayConfirm = false;
                    })
                  Text(this.t('Reset', '重置'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => {
                      this.gateReset('reset-today');
                    })
                }
                .width('100%')
              }

              if (!this.resetUserConfirm) {
                Text(this.t("Reset this user's progress", '重置该用户的学习进度'))
                  .fontSize(13)
                  .fontColor(Palette.danger)
                  .width('100%')
                  .onClick(() => {
                    this.resetUserConfirm = true;
                    this.resetTodayConfirm = false;
                    this.resetAllConfirm = false;
                  })
              } else {
                Row({ space: 8 }) {
                  Text(this.t('Reset learning progress and history for this user?', '重置这个用户的学习记录与历史？'))
                    .fontSize(11)
                    .fontColor(Palette.danger)
                    .layoutWeight(1)
                  Text(this.t('Cancel', '取消'))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .onClick(() => {
                      this.resetUserConfirm = false;
                    })
                  Text(this.t('Reset', '重置'))
                    .fontSize(12)
                    .fontColor(Palette.danger)
                    .onClick(() => {
                      this.gateReset('reset-user');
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
                    this.resetUserConfirm = false;
                    this.resetTodayConfirm = false;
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
            // 总开关：置顶，打开后下面三项直接失效
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(this.t('Turn off PIN protection', '关闭密码保护'))
                  .fontSize(13)
                  .fontColor(Palette.ink)
                Text(this.t('When on, nothing in the app asks for a PIN.',
                  '打开后程序里所有操作都不再询问密码。'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .lineHeight(15)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.pinDisabled })
                .onChange((isOn: boolean) => {
                  this.setPinDisabled(isOn);
                })
            }
            .width('100%')
            .padding({ top: 2, bottom: 2 })

            this.pinScopeRow(this.t('Opening settings', '打开设置'), 'settings')
            this.pinScopeRow(this.t('Deleting a word library', '删除词库'), 'delete')
            this.pinScopeRow(this.t('Resetting progress', '重置进度'), 'reset')
            Text(this.pinDisabled
              ? this.t('PIN protection is off, so the three options above are inactive.',
                '密码保护已关闭，上面三项不再生效。')
              : this.t('Without a PIN, the same action still asks for a confirmation.',
                '不需要密码时，操作前仍会弹一次确认框。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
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
          .visibility(this.shown('pin'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Dictionary', '词典') })
            this.actionRow(this.t('Browse entries', '浏览词条'),
              this.t('Search, edit and add words', '查询、编辑与新增词条'), 'browse')
            this.actionRow(this.t('Normalize entries', '词条规范'),
              this.t('Empty English meaning, non-standard IPA, or missing words',
                '英文释义缺失、音标不规范或缺词'), 'spec')
            this.actionRow(this.t('Calibrate', '校准'),
              this.t('Compare every entry with the online dictionary, level by level',
                '按级别逐条与在线词典比对'), 'calibrate')
            this.calibExportRow()
          }
          .width('100%')
          .visibility(this.shown('data'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Learning cards', '学习卡') })
            ForEach(DEMO_CARDS.slice(0, 2), (item: DemoCardInfo) => {
              this.demoRow(this.zh() ? item.labelZh : item.labelEn,
                this.zh() ? item.noteZh : item.noteEn, item.id,
                this.zh() ? item.aliasZh : item.aliasEn)
            }, (item: DemoCardInfo) => item.id)
          }
          .width('100%')
          .visibility(this.shown('cards'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Practice cards', '练习卡') })
            ForEach(this.catalogCards().slice(2, 2 + this.practiceCardCount()), (item: DemoCardInfo) => {
              this.demoRow(this.zh() ? item.labelZh : item.labelEn,
                this.zh() ? item.noteZh : item.noteEn, item.id,
                this.zh() ? item.aliasZh : item.aliasEn)
            }, (item: DemoCardInfo) => item.id)
          }
          .width('100%')
          .visibility(this.shown('cards'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Other cards', '其它卡片') })
            ForEach(this.catalogCards().slice(2 + this.practiceCardCount()), (item: DemoCardInfo) => {
              this.demoRow(this.zh() ? item.labelZh : item.labelEn,
                this.zh() ? item.noteZh : item.noteEn, item.id,
                this.zh() ? item.aliasZh : item.aliasEn)
            }, (item: DemoCardInfo) => item.id)
            Text(this.t('Nothing you do here is saved. Close the card to return.',
              '示例中的操作不会保存，收起卡片即返回。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')
          }
          .width('100%')
          .visibility(this.shown('cards'))

          Text(this.t('Local only · No account', '仅本地 · 无账号'))
            .fontSize(11)
            .fontColor(Palette.sub)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 8, bottom: 28 })
            .visibility(this.shown(''))

          SettingsAboutSection({
            section: this.section,
            onToast: (message: string) => this.onToast(message),
            onSendTestNotification: () => this.sendTestNotification(),
            t: (en: string, zhText: string) => this.t(en, zhText)
          })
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
  packRow(packId: string, title: string, subtitle: string) {
    Row() {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(14)
          .fontColor(Palette.ink)
        Text(subtitle)
          .fontSize(11)
          .fontColor(Palette.sub)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('+')
        .fontSize(16)
        .fontColor(Palette.primary)
        .padding({ left: 10, right: 10 })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
    .onClick(() => this.addPack(packId))
  }

  @Builder
  typeRow(type: string) {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text(this.typeTitle(type))
          .fontSize(14)
          .fontColor(Palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.typeNote(type))
          .fontSize(11)
          .fontColor(Palette.sub)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        if (isShadowType(type) && !this.shadowEnabled) {
          return;
        }
        this.onOpenCardDemo(this.demoIdOf(type));
      })
      // 分值调节：步进 5，越界由 store 夹到 1–99
      Row({ space: 1 }) {
        Text('\u2212')
          .fontSize(15)
          .fontColor(Palette.primary)
          .textAlign(TextAlign.Center)
          .width(22)
          .height(22)
          .backgroundColor(Palette.primarySoft)
          .borderRadius(6)
          .enabled(!isShadowType(type) || this.shadowEnabled)
          .onClick(() => this.stepQuizPoints(type, -5))
        Text(`${this.store.quizPointsFor(type)}`)
          .fontSize(13)
          .fontColor(Palette.ink)
          .textAlign(TextAlign.Center)
          .width(26)
        Text('+')
          .fontSize(15)
          .fontColor(Palette.primary)
          .textAlign(TextAlign.Center)
          .width(22)
          .height(22)
          .backgroundColor(Palette.primarySoft)
          .borderRadius(6)
          .enabled(!isShadowType(type) || this.shadowEnabled)
          .onClick(() => this.stepQuizPoints(type, 5))
      }
      .alignItems(VerticalAlign.Center)
      Toggle({ type: ToggleType.Switch, isOn: this.typeOn(type) })
        .enabled(!isShadowType(type) || this.shadowEnabled)
        .onChange((isOn: boolean) => {
          this.toggleQuizType(type, isOn);
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(14)
  }

  private typeOn(type: string): boolean {
    const enabled = !this.disabledTypes.includes(type);
    return isShadowType(type) ? this.shadowEnabled && enabled : enabled;
  }

  private stepQuizPoints(type: string, delta: number): void {
    const next = this.store.quizPointsFor(type) + delta;
    this.store.updateQuizPoints(type, next);
    this.onChange();
  }

  // 跟读总开关关闭时，练习卡目录里也不显示两张跟读卡
  private catalogCards(): DemoCardInfo[] {
    if (this.shadowEnabled) {
      return DEMO_CARDS;
    }
    return DEMO_CARDS.filter((item: DemoCardInfo) =>
      item.id !== DEMO_QUIZ_SHADOW && item.id !== DEMO_QUIZ_SOUND_SHADOW);
  }

  private practiceCardCount(): number {
    // 练习卡目录里 quiz-* 卡的数量：题型增减时不用再改这里
    let count = 0;
    for (const item of this.catalogCards()) {
      if (item.id.indexOf('quiz-') === 0) {
        count += 1;
      }
    }
    return count;
  }

  // 题型名与说明直接取卡片示例的同一条目，两处不会再说两套话
  private demoIdOf(type: string): string {
    return type === PHONEME_SOUND_TYPE ? DEMO_SOUND_CARD : `quiz-${type}`;
  }

  private demoOfType(type: string): DemoCardInfo | undefined {
    if (type === PHONEME_SOUND_TYPE) {
      return DEMO_CARDS.find((item: DemoCardInfo) => item.id === DEMO_SOUND_CARD);
    }
    const id = `quiz-${type}`;
    return DEMO_CARDS.find((item: DemoCardInfo) => item.id === id);
  }

  private typeTitle(type: string): string {
    if (type === PHONEME_SOUND_TYPE) {
      return this.t('Sound recognition', '音标辨音');
    }
    const info = this.demoOfType(type);
    if (!info) {
      return this.typeLabel(type);
    }
    const alias = this.zh() ? info.aliasZh : info.aliasEn;
    const label = this.zh() ? info.labelZh : info.labelEn;
    return alias.length > 0 ? `${alias}-${label}` : label;
  }

  private typeNote(type: string): string {
    if (type === PHONEME_SOUND_TYPE) {
      return this.t('Hear the sound and pick a word that contains it', '听音标，选出含该音标的词');
    }
    const info = this.demoOfType(type);
    return info ? (this.zh() ? info.noteZh : info.noteEn) : '';
  }

  @Builder
  demoRow(title: string, note: string, demoId: string, alias: string) {
    Row() {
      Column({ space: 3 }) {
        Text(alias.length > 0 ? `${alias}-${title}` : title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(note)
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
    .onClick(() => this.onOpenCardDemo(demoId))
  }

  @Builder
  actionRow(title: string, subtitle: string, kind: string) {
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
      if (kind === 'browse') {
        this.onOpenDictionary();
        return;
      }
      if (kind === 'calibrate') {
        this.onOpenCalibrate();
        return;
      }
      this.onOpenDictionarySpec();
    })
  }

  // 校准导出行：与「数据与备份」里的 app 备份导出区分，仅导出词典校准副本 + 音频清单
  @Builder
  calibExportRow() {
    Row() {
      Column({ space: 3 }) {
        Text(this.t('Export calibration', '导出校准结果'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Text(this.t('Dictionary edits + audio manifest, not the app backup',
          '仅导出词典校准副本与音频清单，非应用备份'))
          .fontSize(11)
          .fontColor(Palette.sub)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.calibratedCount > 0) {
        Text(`${this.calibratedCount}`)
          .fontSize(12)
          .fontColor(Palette.onPrimary)
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor(Palette.primary)
          .borderRadius(10)
          .margin({ right: 8 })
      }
      Text('›')
        .fontSize(20)
        .fontColor(Palette.sub)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
    .onClick(() => {
      this.onExportCalibration();
    })
  }

  @Builder
  menuRow(title: string, subtitle: string, key: string) {
    Row() {
      Column({ space: 3 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Text(this.menuSubtitle(key, subtitle))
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
      this.onSectionChange(key);
    })
  }

  // 摘要文字直接读组件状态，确保修改设置后立即刷新
  private menuSubtitle(key: string, fallback: string): string {
    if (key === 'users') {
      return this.t(`${this.learnerList.length} learners · ${this.libraryList.length} libraries`,
        `${this.learnerList.length} 位学习者 · ${this.libraryList.length} 个词库`);
    }
    if (key === 'study') {
      return this.t(`${this.wordsPerSession} words/round · ${this.roundsPerDay} rounds/day`,
        `每轮 ${this.wordsPerSession} 词 · 每天 ${this.roundsPerDay} 轮`);
    }
    if (key === 'general') {
      return this.t('US IPA · Speech & display', '美式音标 · 朗读与显示');
    }
    return fallback;
  }

  @Builder
  stepper(label: string, kind: string) {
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
          this.stepValue(kind, -1);
        })
      // 直接读组件状态，避免 @Builder 按值传参导致的显示不刷新
      Text(this.stepText(kind))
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
          this.stepValue(kind, 1);
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(14)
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

  private pinScopeValue(kind: string): boolean {
    if (kind === 'settings') {
      return this.pinSettings;
    }
    if (kind === 'delete') {
      return this.pinDelete;
    }
    return this.pinReset;
  }

  // 注意：pinDisabled 与各 scope 的值**不能当参数传进来**。
  // @Builder 的按值参数不参与状态订阅，改了不会重渲染（表现就是「点了没反应」、
  // 以及「重新进来还是不能调」）。直接读 this.xxx 才会被框架跟踪。
  @Builder
  pinScopeRow(label: string, kind: string) {
    Row({ space: 8 }) {
      Text(label)
        .fontSize(13)
        .fontColor(this.pinDisabled ? Palette.sub : Palette.ink)
        .layoutWeight(1)
      Chip({
        label: this.t('Ask', '需要'),
        // 总开关打开时展示的是「生效值」：全部不需要。
        // 存的值不动，关掉总开关后各自原来的设置原样回来。
        active: !this.pinDisabled && this.pinScopeValue(kind),
        onTap: () => {
          if (!this.pinDisabled) {
            this.changePinScope(kind, true);
          }
        }
      })
      Chip({
        label: this.t('Skip', '不需要'),
        active: this.pinDisabled || !this.pinScopeValue(kind),
        onTap: () => {
          if (!this.pinDisabled) {
            this.changePinScope(kind, false);
          }
        }
      })
    }
    .width('100%')
    // 总开关打开时这三项没有意义：置淡且不响应点击
    .opacity(this.pinDisabled ? 0.55 : 1)
  }
}
