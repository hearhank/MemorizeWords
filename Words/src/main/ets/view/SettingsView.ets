import { AppStore } from '../data/AppStore';
import { UserProfile, Library, Settings, MAX_TTS_RATE, MIN_TTS_RATE, ttsPersonOf, ttsRateOf } from '../model/Models';
import { TtsService } from '../service/TtsService';

import { DEFAULT_LOOKUP_URL, lookupUrlError } from '../logic/DictionaryLookup';
import { dailySettings } from '../logic/Scheduler';
import { CONSOLIDATION_FULL, CONSOLIDATION_SAMPLE } from '../logic/Consolidation';
import { WORD_QUIZ_TYPES, quizTypeLabelEn, quizTypeLabelZh } from '../logic/Score';
import { DemoCardInfo, DEMO_CARDS } from '../logic/CardDemo';
import { LibraryPackMeta } from '../logic/LibraryPacks';
import { TtsVoice, sortVoices } from '../logic/VoiceOrder';
import { AppButton, Chip, Palette, SectionTitle, SpeakerButton, Tag } from '../common/Ui';
import { PasteImportDialog } from './PasteImportDialog';
import { WordLookupDialog } from './WordLookupDialog';

@Component
export struct SettingsView {
  store: AppStore = AppStore.get();
  @Prop @Watch('onRevisionChanged') revision: number = 0;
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
  @State consolidationMode: string = CONSOLIDATION_FULL;
  @State consolidationSize: number = 6;
  @State disabledTypes: string[] = [];
  // TTS：本地镜像 + 设备音色列表（只在 aboutToAppear 拉一次，listVoices 是 IPC）
  @State ttsRateValue: number = 1;
  @State ttsPersonValue: number = 0;
  @State ttsVoices: TtsVoice[] = [];
  @State voiceBusy: boolean = false;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  @State studyMode: string = 'mixed';
  @State ipaAccent: string = 'uk';
  @State showMeaningCn: boolean = false;
  @State autoSpeak: boolean = true;
  @State resetUserConfirm: boolean = false;
  @State resetAllConfirm: boolean = false;
  @State resetAllText: string = '';
  @State learnerList: UserProfile[] = [];
  @State libraryList: Library[] = [];
  // 词库内容原地变化时用 tick 让 ForEach 重建对应行，避免名称/数量不刷新
  @State libraryTick: number = 0;
  @State packPickerOpen: boolean = false;
  @State activeUserId: string = '';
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
  @State lookupHosts: string = '';
  // '' / 'scheme' / 'chars' / 'host'，用于设置页即时校验
  @State lookupError: string = '';
  @State lookupSaved: boolean = false;
  // 空串显示分类列表，其余值进入对应二级设置页
  @State section: string = '';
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
    this.lookupUrl = settings.lookupUrl;
    this.lookupHosts = settings.lookupHosts;
    this.lookupError = lookupUrlError(settings.lookupUrl, settings.lookupHosts);
    this.refreshLists();
    TtsService.englishVoices().then((voices: TtsVoice[]) => {
      this.ttsVoices = sortVoices(voices);
    });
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
    this.ipaAccent = this.store.settings().ipaAccent;
    this.showMeaningCn = this.store.settings().showMeaningCn;
    this.autoSpeak = this.store.settings().autoSpeakOnCard !== false;
    this.syncRoundSettings();
    const active = this.store.activeUser();
    this.ttsRateValue = ttsRateOf(active);
    this.ttsPersonValue = ttsPersonOf(active);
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

  // 开启后卡片释义优先显示中文；关闭时全部保持英文
  private setShowMeaningCn(enabled: boolean): void {
    this.showMeaningCn = enabled;
    const next = this.store.settings();
    next.showMeaningCn = enabled;
    this.saveSettings(next);
  }

  // 打开学习卡时是否自动发声
  private setAutoSpeak(enabled: boolean): void {
    this.autoSpeak = enabled;
    const next = this.store.settings();
    next.autoSpeakOnCard = enabled;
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
    this.consolidationMode = cfg.consolidationMode;
    this.consolidationSize = cfg.consolidationSize;
    this.disabledTypes = this.store.state.disabledQuizTypes.slice();
  }

  private activeLearnerName(): string {
    const user = this.store.activeUser();
    return user ? user.name : 'User';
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
    if (this.section === 'quizzes') {
      return this.t('Practice types', '练习题型');
    }
    if (this.section === 'voice') {
      return this.t('Lookup & voice', '查词与发音');
    }
    if (this.section === 'data') {
      return this.t('Data & backup', '数据与备份');
    }
    if (this.section === 'terms') {
      return this.t('Entry management', '词条管理');
    }
    if (this.section === 'cards') {
      return this.t('Card gallery', '卡片示例');
    }
    if (this.section === 'pin') {
      return this.t('Parent PIN', '家长密码');
    }
    return this.t('Settings', '设置');
  }

  // 只统计下面的六种词题型，别再给音标开关加一——否则会出现「已开启 7 / 6 种题型」
  private enabledTypeCount(): number {
    let count = 0;
    for (const type of WORD_QUIZ_TYPES) {
      if (!this.disabledTypes.includes(type)) {
        count += 1;
      }
    }
    return count;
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
    if (kind === 'reset-user') {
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
    if (action === 'reset-user') {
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
    return `${this.phonemesPerDay}`;
  }

  private stepValue(kind: string, delta: number): void {
    if (kind === 'words') {
      const value = this.wordsPerSession + delta;
      if (value >= 8 && value <= 16) {
        this.wordsPerSession = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'rounds') {
      const value = this.roundsPerDay + delta;
      if (value >= 1 && value <= 20) {
        this.roundsPerDay = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'newWords') {
      const value = this.newWordsPerDay + delta;
      if (value >= 0 && value <= 12) {
        this.newWordsPerDay = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'phonemes') {
      const value = this.phonemesPerDay + delta;
      if (value >= 0 && value <= 6) {
        this.phonemesPerDay = value;
        this.saveRoundSettings();
      }
      return;
    }
    if (kind === 'consolidation') {
      const value = this.consolidationSize + delta;
      if (value >= 4 && value <= 12) {
        this.consolidationSize = value;
        this.saveConsolidationMode(this.consolidationMode, value);
      }
    }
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

  // 至少保留一个词题型；全部关闭时直接回退
  private toggleQuizType(type: string, enabled: boolean): void {
    const next = this.store.state.disabledQuizTypes.slice();
    const at = next.indexOf(type);
    if (enabled && at >= 0) {
      next.splice(at, 1);
    }
    if (!enabled && at < 0) {
      next.push(type);
    }
    let enabledCount = 0;
    for (const item of WORD_QUIZ_TYPES) {
      if (!next.includes(item)) {
        enabledCount += 1;
      }
    }
    if (enabledCount === 0) {
      this.onToast(this.t('Keep at least one word question type', '至少保留一个词题型'));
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

  private async installVoice(): Promise<void> {
    const ok = await TtsService.get().installEnglishVoice();
    this.onToast(ok
      ? this.t('English voice is ready', '英文语音已就绪')
      : this.t('Could not install the English voice', '无法安装英文语音'));
  }

  private setTtsRate(rate: number): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    this.ttsRateValue = rate;
    const person = this.ttsPersonValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  // 拖动只改本地显示，松手或点击轨道后才写入
  private onSpeedChange(value: number, mode: SliderChangeMode): void {
    const rate = Math.round(value * 10) / 10;
    if (rate !== this.ttsRateValue) {
      this.ttsRateValue = rate;
    }
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      this.setTtsRate(rate);
    }
  }

  private setTtsVoice(person: number): void {
    const user = this.store.activeUser();
    if (!user) {
      return;
    }
    this.ttsPersonValue = person;
    const rate = this.ttsRateValue;
    this.store.updateTtsSettings(user.id, rate, person).then(() => {
      TtsService.get().configure(rate, person);
      this.onChange();
    });
  }

  private previewVoice(): void {
    TtsService.get().configure(this.ttsRateValue, this.ttsPersonValue);
    TtsService.get().speak('Hello, this is your reading voice.');
  }

  // 「需下载」的 chip：按 person 下载该音色，完成后刷新列表
  private async fetchVoice(person: number): Promise<void> {
    if (this.voiceBusy) {
      return;
    }
    this.voiceBusy = true;
    try {
      const ok = await TtsService.get().installVoice(person);
      this.onToast(ok
        ? this.t('Voice is ready', '语音已就绪')
        : this.t('Could not download this voice', '无法下载该语音'));
      const voices = await TtsService.englishVoices();
      this.ttsVoices = sortVoices(voices);
    } finally {
      this.voiceBusy = false;
    }
  }

  private voiceLabel(voice: TtsVoice): string {
    const n = `${voice.person}`;
    const gender = voice.gender.toLowerCase();
    if (gender === 'female') {
      return this.t(`Female voice · ${n}`, `女声 · ${n}`);
    }
    if (gender === 'male') {
      return this.t(`Male voice · ${n}`, `男声 · ${n}`);
    }
    return this.t(`Voice · ${n}`, `音色 · ${n}`);
  }

  private voiceNote(voice: TtsVoice): string {
    if (!voice.installed) {
      return this.t('Needs download', '需下载');
    }
    return voice.description.length > 0 ? voice.description : this.t('Installed', '已安装');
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
              this.menuRow(this.t('Study preferences', '学习偏好'),
                this.t(`${this.wordsPerSession} words/round · ${this.roundsPerDay} rounds/day`,
                  `每轮 ${this.wordsPerSession} 词 · 每天 ${this.roundsPerDay} 轮`),
                'study')
              this.menuRow(this.t('Practice types', '练习题型'),
                this.t(`${this.enabledTypeCount()} of 6 question types on`,
                  `已开启 ${this.enabledTypeCount()} / 6 种题型`),
                'quizzes')
              this.menuRow(this.t('Lookup & voice', '查词与发音'),
                this.t(`${this.ipaAccent === 'us' ? 'US' : 'UK'} IPA · Online lookup`,
                  `${this.ipaAccent === 'us' ? '美式' : '英式'}音标 · 在线查词`),
                'voice')
              this.menuRow(this.t('Data & backup', '数据与备份'),
                this.t('Backup and reset', '备份与重置'),
                'data')
              this.menuRow(this.t('Card gallery', '卡片示例'),
                this.t('Try every card without recording anything', '查看各类卡片，不记录任何数据'),
                'cards')
              this.menuRow(this.t('Entry management', '词条管理'),
                this.t('Search, edit and normalize entries', '查询、编辑与规范词条'),
                'terms')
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
                  if (this.pinGateAction === `library:${library.id}`) {
                    this.pinGate()
                  }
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
            this.stepper(this.t('Words per round', '每轮词数'), 'words')
            this.stepper(this.t('Rounds per day', '每天轮数'), 'rounds')
            this.stepper(this.t('New words per day', '每天新词'), 'newWords')
            this.stepper(this.t('Phonemes per day', '每天音标'), 'phonemes')
            Text(this.t('Changing this re-picks today\u2019s sounds right away; sounds you already studied stay.',
              '修改后今天要学的音标会立即重新选择，已经学过的保留。'))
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
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(this.t('Chinese meanings on cards', '卡片显示中文意思'))
                  .fontSize(14)
                  .fontColor(Palette.ink)
                Text(this.t('Off: all card meanings stay in English.', '关闭时卡片释义全部显示英文。'))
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
            .padding({ top: 4, bottom: 4 })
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

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Practice types', '练习题型') })
            Text(this.t('Hidden types are not asked, scored, or counted for graduation. At least one word type stays on.',
              '隐藏的题型不出题、不计分、不计入毕业；至少保留一个词题型。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(17)
              .width('100%')
            ForEach(WORD_QUIZ_TYPES, (type: string) => {
              this.typeRow(type)
            }, (type: string) => type)
          }
          .width('100%')
          .visibility(this.shown('quizzes'))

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
                  : this.t('Only https URLs on the allowlist are allowed. Register your own domain below first.',
                    '只允许白名单内的 https 地址，自建域名请先在下方的输入框登记。')))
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

            Column({ space: 8 }) {
              if (!this.resetUserConfirm) {
                Text(this.t("Reset this user's progress", '重置该用户的学习进度'))
                  .fontSize(13)
                  .fontColor(Palette.danger)
                  .width('100%')
                  .onClick(() => {
                    this.resetUserConfirm = true;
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
                if (this.pinGateAction === 'reset-user') {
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
                    this.resetUserConfirm = false;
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

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Voice', '发音') })
            Text(this.t(`These values apply to ${this.activeLearnerName()} only.`,
              `以下设置仅对 ${this.activeLearnerName()} 生效。`))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')

            Row({ space: 12 }) {
              Text(this.t('Reading speed', '朗读速度'))
                .fontSize(14)
                .fontColor(Palette.ink)
                .layoutWeight(1)
              Text(`${this.ttsRateValue.toFixed(1)}×`)
                .fontSize(13)
                .fontColor(Palette.sub)
            }
            .width('100%')

            Slider({
              value: this.ttsRateValue,
              min: MIN_TTS_RATE,
              max: MAX_TTS_RATE,
              step: 0.1,
              style: SliderStyle.OutSet
            })
              .width('100%')
              .onChange((value: number, mode: SliderChangeMode) => {
                this.onSpeedChange(value, mode);
              })

            Text(this.t('Reading voice', '朗读声音'))
              .fontSize(14)
              .fontColor(Palette.ink)
              .width('100%')
            Text(this.t('Applies to word and example speech. Phoneme recordings keep their original speed.',
              '作用于单词和例句朗读，音标录音保持原始速度。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .lineHeight(16)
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

              ForEach(this.ttsVoices, (voice: TtsVoice) => {
                Column() {
                  Chip({
                    label: this.voiceLabel(voice),
                    note: this.voiceNote(voice),
                    active: this.ttsPersonValue === voice.person,
                    onTap: () => {
                      if (voice.installed) {
                        this.setTtsVoice(voice.person);
                      } else {
                        this.fetchVoice(voice.person);
                      }
                    }
                  })
                }
                .margin({ right: 8, bottom: 6 })
              }, (voice: TtsVoice) => `voice_${this.ttsPersonValue}_${voice.person}_${voice.installed}`)
            }
            .width('100%')

            Row({ space: 12 }) {
              SpeakerButton({
                canPlay: !this.audioBusy,
                diameter: 38,
                onTap: () => this.previewVoice()
              })
              Text(this.t('Preview', '试听'))
                .fontSize(12)
                .fontColor(Palette.sub)
            }
            .width('100%')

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

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Dictionary', '词典') })
            this.actionRow(this.t('Browse entries', '浏览词条'),
              this.t('Search, edit and add words', '查询、编辑与新增词条'), 'browse')
            this.actionRow(this.t('Normalize entries', '词条规范'),
              this.t('Empty English meaning, non-standard IPA, or missing words',
                '英文释义缺失、音标不规范或缺词'), 'spec')
          }
          .width('100%')
          .visibility(this.shown('terms'))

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
            ForEach(DEMO_CARDS.slice(2, 8), (item: DemoCardInfo) => {
              this.demoRow(this.zh() ? item.labelZh : item.labelEn,
                this.zh() ? item.noteZh : item.noteEn, item.id,
                this.zh() ? item.aliasZh : item.aliasEn)
            }, (item: DemoCardInfo) => item.id)
          }
          .width('100%')
          .visibility(this.shown('cards'))

          Column({ space: 10 }) {
            SectionTitle({ title: this.t('Cards', '卡片') })
            ForEach(DEMO_CARDS.slice(8), (item: DemoCardInfo) => {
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
      .onClick(() => this.onOpenCardDemo(`quiz-${type}`))
      Toggle({ type: ToggleType.Switch, isOn: !this.disabledTypes.includes(type) })
        .onChange((isOn: boolean) => {
          this.toggleQuizType(type, isOn);
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(Palette.surface)
    .borderRadius(14)
  }

  // 题型名与说明直接取卡片示例的同一条目，两处不会再说两套话
  private demoOfType(type: string): DemoCardInfo | undefined {
    const id = `quiz-${type}`;
    return DEMO_CARDS.find((item: DemoCardInfo) => item.id === id);
  }

  private typeTitle(type: string): string {
    const info = this.demoOfType(type);
    if (!info) {
      return this.typeLabel(type);
    }
    const alias = this.zh() ? info.aliasZh : info.aliasEn;
    const label = this.zh() ? info.labelZh : info.labelEn;
    return alias.length > 0 ? `${alias}-${label}` : label;
  }

  private typeNote(type: string): string {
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
      this.onOpenDictionarySpec();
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
    if (key === 'quizzes') {
      return this.t(`${this.enabledTypeCount()} of 6 question types on`,
        `已开启 ${this.enabledTypeCount()} / 6 种题型`);
    }
    if (key === 'voice') {
      return this.t(`${this.ipaAccent === 'us' ? 'US' : 'UK'} IPA · Online lookup`,
        `${this.ipaAccent === 'us' ? '美式' : '英式'}音标 · 在线查词`);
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
