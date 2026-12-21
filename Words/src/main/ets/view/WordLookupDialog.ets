import { AppStore } from '../data/AppStore';
import { DEFAULT_LOOKUP_URL, LOOKUP_SOURCE_CAMBRIDGE, LOOKUP_SOURCE_CUSTOM, lookupSourceOf }
  from '../logic/DictionaryLookup';
import { OnlineLookup } from '../service/OnlineLookup';
import { AudioFacade } from '../service/AudioFacade';
import { IpaEditorDialog } from './IpaEditorDialog';
import { findEntry } from '../logic/Scheduler';
import { DictEntry } from '../model/Models';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { tr } from '../common/I18n';
import { common } from '@kit.AbilityKit';

// 用户词库管理里的在线查词弹窗：查询后回填，确认后写入词典
@CustomDialog
export struct WordLookupDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  // 从缺失词列表打开时预填单词，并直接展示可编辑的录入表单
  initialWord: string = '';
  showForm: boolean = false;
  // 非空表示覆盖现有词条：查询结果确认后写回该词条
  editOriginal: string = '';
  // 打开即查一次并直接进对比模式（编辑表单里的「查询」用），其他入口保持原表单流程
  autoCompare: boolean = false;
  onSaved: () => void = () => {};
  // 由父组件持有的 controller 关闭弹窗，避免注入的 controller 不可用
  onClosed: () => void = () => {};
  onToast: (message: string) => void = () => {};

  // 词变了就重算本地音源：在线编辑回填、手改表单、换查询词都要跟上
  @State @Watch('onTargetWordChanged') query: string = '';
  @State busy: boolean = false;
  @State found: boolean = false;
  @State targetExists: boolean = false;
  @State status: string = '';
  @State @Watch('onTargetWordChanged') formWord: string = '';
  @State formIpa: string = '';
  @State formIpaUs: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formMeaningCn: string = '';
  @State formExample: string = '';
  // 真人发音：英式与美式各存一份录音，互不覆盖，替代读不准的 TTS
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 正在保存的口音，空串表示没有保存任务
  @State savingAccent: string = '';
  @State audioSavedUk: boolean = false;
  @State audioSavedUs: boolean = false;

  // —— 编辑模式：本地 vs 在线 双栏对比 ——
  // 编辑既有词条且查询到在线结果时进入对比模式，不再直接覆盖表单
  // 每个字段独立选择 'local' / 'remote'，默认 local（保留本地，避免误覆盖）
  @State compareMode: boolean = false;
  @State localWord: string = '';
  @State localIpa: string = '';
  @State localIpaUs: string = '';
  @State localPos: string = '';
  @State localMeaning: string = '';
  @State localMeaningCn: string = '';
  @State localExample: string = '';
  @State remoteWord: string = '';
  @State remoteIpa: string = '';
  @State remoteIpaUs: string = '';
  @State remotePos: string = '';
  @State remoteMeaning: string = '';
  @State remoteMeaningCn: string = '';
  @State remoteExample: string = '';
  // 字段选择：键是 fieldKey()，值 'local' | 'remote'
  @State fieldChoice: Record<string, string> = {};
  // 英式/美式共用一个音标编辑弹窗：点哪个输入框就先用哪个口音，弹窗内可切换
  private ipaDialog: CustomDialogController | null = null;

  private openIpaEditor(accent: string): void {
    const dialog = new CustomDialogController({
      builder: IpaEditorDialog({
        initialAccent: accent,
        readValue: (which: string) => which === 'us' ? this.formIpaUs : this.formIpa,
        tr: (en: string, zh: string) => this.t(en, zh),
        onConfirm: (value: string, which: string) => {
          if (which === 'us') {
            this.formIpaUs = value;
          } else {
            this.formIpa = value;
          }
        },
        onClosed: () => {
          this.ipaDialog?.close();
          this.ipaDialog = null;
        }
      }),
      customStyle: true,
      autoCancel: true
    });
    this.ipaDialog = dialog;
    dialog.open();
  }

  aboutToAppear(): void {
    if (this.initialWord.length > 0) {
      this.query = this.initialWord;
    } else if (this.editOriginal.length > 0) {
      this.query = this.editOriginal;
    }
    if (this.showForm && this.initialWord.length > 0) {
      this.formWord = this.initialWord;
      this.found = true;
      // 编辑既有词条时先把现值填进表单，否则用户面对的是一张空白表单
      this.fillFromExisting(this.initialWord);
    }
    this.refreshExisting(this.formWord.length > 0 ? this.formWord : this.query);
    this.refreshAudioSaved();
    // 从编辑表单的「查询」进来：直接取在线结果并展示对比，不再要用户点第二遍
    if (this.autoCompare && this.editOriginal.length > 0) {
      this.lookup();
    }
  }

  private fillFromExisting(word: string): void {
    const entry = findEntry(this.store.state, word);
    if (entry === undefined) {
      return;
    }
    this.formWord = entry.word;
    this.formIpa = entry.ipa;
    this.formIpaUs = entry.ipaUs;
    this.formPos = entry.pos;
    this.formMeaning = entry.meaning;
    this.formMeaningCn = entry.meaningCn;
    this.formExample = entry.example;
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private context(): common.Context {
    return this.getUIContext().getHostContext() as common.Context;
  }

  private refreshAudioSaved(): void {
    const word = this.targetWord();
    const ctx = this.context();
    this.audioSavedUk = word.length > 0 && AudioFacade.hasWordRecording(ctx, word, 'uk');
    this.audioSavedUs = word.length > 0 && AudioFacade.hasWordRecording(ctx, word, 'us');
  }

  private onTargetWordChanged(): void {
    this.refreshAudioSaved();
  }

  // 试听在线发音：按传入口音取源，与保存的是同一个来源
  private previewFor(accent: string): void {
    const word = this.targetWord();
    if (word.length > 0 && !this.audioBusy) {
      AudioFacade.previewWord(word, accent);
    }
  }

  private async saveAudioFor(accent: string): Promise<void> {
    const word = this.targetWord();
    if (word.length === 0 || this.savingAccent.length > 0) {
      return;
    }
    this.savingAccent = accent;
    const ok = await AudioFacade.downloadWord(this.context(), word, accent);
    this.savingAccent = '';
    this.refreshAudioSaved();
    this.onToast(ok
      ? this.t(`${accent === 'uk' ? 'UK' : 'US'} recording saved.`,
        `${accent === 'uk' ? '英式' : '美式'}发音已保存，以后按该口音播放录音。`)
      : this.t('Download failed. Check your network.', '下载失败，请检查网络。'));
  }

  // 播放已下载到本机的真人发音
  private playSavedFor(accent: string): void {
    const word = this.targetWord();
    if (word.length > 0 && !this.audioBusy) {
      AudioFacade.playSavedRecording(this.context(), word, accent);
    }
  }

  // 删除该口音已保存的真人发音，恢复默认的随包录音 / TTS 播放
  private removeAudioFor(accent: string): void {
    const word = this.targetWord();
    if (word.length === 0 || this.savingAccent.length > 0) {
      return;
    }
    AudioFacade.removeWordRecording(this.context(), word, accent);
    this.refreshAudioSaved();
    this.onToast(this.t(`${accent === 'uk' ? 'UK' : 'US'} recording deleted.`,
      `${accent === 'uk' ? '英式' : '美式'}发音已删除，会重新使用默认发音。`));
  }

  // 当前准备保存的词：优先用表单里的词，还没查询时用输入框内容
  private targetWord(): string {
    const form = this.formWord.trim();
    return form.length > 0 ? form : this.query.trim();
  }

  private existingEntry(): DictEntry | undefined {
    const word = this.targetWord();
    if (word.length === 0) {
      return undefined;
    }
    return findEntry(this.store.state, word);
  }

  // 覆盖编辑或目标词已存在时，弹窗进入在线编辑模式
  private editing(): boolean {
    return this.editOriginal.length > 0 || this.targetExists;
  }

  private refreshExisting(word: string): void {
    this.targetExists = word.trim().length > 0 && findEntry(this.store.state, word) !== undefined;
  }

  private async lookup(): Promise<void> {
    const word = this.query.trim();
    if (word.length === 0 || this.busy) {
      return;
    }
    this.busy = true;
    this.found = false;
    this.status = '';
    const settings = this.store.settings();
    const result = await OnlineLookup.fetch(word, settings.lookupSource, settings.lookupUrl, settings.lookupHosts);
    this.busy = false;
    if (result === null) {
      this.status = this.t('No result. Check the lookup URL in Settings.',
        '没有查询到结果，请检查设置里的查词地址。');
      return;
    }
    this.formWord = result.word.length > 0 ? result.word : word;
    this.formIpa = result.ipa;
    this.formIpaUs = result.ipaUs;
    this.formPos = result.pos;
    this.formMeaning = result.meaning;
    this.formMeaningCn = result.meaningCn;
    this.formExample = result.example;
    this.found = true;
    this.refreshExisting(this.formWord);
    // 编辑既有词条：进入对比模式，把本地值与在线值分开存放，等用户逐字段选择
    if (this.editOriginal.length > 0) {
      this.enterCompare();
    }
  }

  // 进入对比模式：把本地词条原值与在线查询结果分别装进 localXxx / remoteXxx
  // 不在 lookup 里直接覆盖 formXxx，避免在线结果悄悄冲掉用户已经修过的字段
  private enterCompare(): void {
    const local = findEntry(this.store.state, this.editOriginal);
    this.localWord = local !== undefined ? local.word : this.editOriginal;
    this.localIpa = local !== undefined ? local.ipa : '';
    this.localIpaUs = local !== undefined ? local.ipaUs : '';
    this.localPos = local !== undefined ? local.pos : '';
    this.localMeaning = local !== undefined ? local.meaning : '';
    this.localMeaningCn = local !== undefined ? local.meaningCn : '';
    this.localExample = local !== undefined ? local.example : '';
    this.remoteWord = this.formWord;
    this.remoteIpa = this.formIpa;
    this.remoteIpaUs = this.formIpaUs;
    this.remotePos = this.formPos;
    this.remoteMeaning = this.formMeaning;
    this.remoteMeaningCn = this.formMeaningCn;
    this.remoteExample = this.formExample;
    // 字段选择默认全部 'local'：英式与美式音标各自独立对比
    const keys: string[] = ['word', 'ipa', 'ipaUs', 'pos', 'meaning', 'meaningCn', 'example'];
    const next: Record<string, string> = {};
    for (const k of keys) {
      next[k] = 'local';
    }
    this.fieldChoice = next;
    this.compareMode = true;
  }

  // 字段值读取：按当前选择返回 local / remote
  private choiceOf(key: string): string {
    const v = this.fieldChoice[key];
    return v === 'remote' ? 'remote' : 'local';
  }

  private setChoice(key: string, side: string): void {
    const next: Record<string, string> = {};
    for (const k of Object.keys(this.fieldChoice)) {
      next[k] = this.fieldChoice[k];
    }
    next[key] = side;
    this.fieldChoice = next;
  }

  private allChoice(side: string): void {
    const next: Record<string, string> = {};
    for (const k of Object.keys(this.fieldChoice)) {
      next[k] = side;
    }
    this.fieldChoice = next;
  }

  private valueFor(key: string): string {
    const useRemote = this.choiceOf(key) === 'remote';
    if (key === 'word') {
      return useRemote ? this.remoteWord : this.localWord;
    }
    if (key === 'ipa') {
      return useRemote ? this.remoteIpa : this.localIpa;
    }
    if (key === 'ipaUs') {
      return useRemote ? this.remoteIpaUs : this.localIpaUs;
    }
    if (key === 'pos') {
      return useRemote ? this.remotePos : this.localPos;
    }
    if (key === 'meaning') {
      return useRemote ? this.remoteMeaning : this.localMeaning;
    }
    if (key === 'meaningCn') {
      return useRemote ? this.remoteMeaningCn : this.localMeaningCn;
    }
    return useRemote ? this.remoteExample : this.localExample;
  }

  private isDiff(key: string): boolean {
    let l = '';
    let r = '';
    if (key === 'word') {
      l = this.localWord;
      r = this.remoteWord;
    } else if (key === 'ipa') {
      l = this.localIpa;
      r = this.remoteIpa;
    } else if (key === 'ipaUs') {
      l = this.localIpaUs;
      r = this.remoteIpaUs;
    } else if (key === 'pos') {
      l = this.localPos;
      r = this.remotePos;
    } else if (key === 'meaning') {
      l = this.localMeaning;
      r = this.remoteMeaning;
    } else if (key === 'meaningCn') {
      l = this.localMeaningCn;
      r = this.remoteMeaningCn;
    } else {
      l = this.localExample;
      r = this.remoteExample;
    }
    return l.trim() !== r.trim();
  }

  // 试听本地：当前用户的 TTS 配置（音素、语速）
  private previewLocalTts(): void {
    const word = this.localWord.trim();
    if (word.length === 0 || this.audioBusy) {
      return;
    }
    AudioFacade.speak(word);
  }

  // 确认对比结果：把每个字段按用户选择合成最终 formXxx，再走原 confirm 的保存路径
  // word 字段不在对比列表里：保持原词（编辑不允许改名），后端 updateWord 也会强制忽略它
  private async confirmCompare(): Promise<void> {
    this.formWord = this.localWord;
    // 英式与美式音标各自按用户选择取值，互不牵连
    this.formIpa = this.valueFor('ipa');
    this.formIpaUs = this.valueFor('ipaUs');
    this.formPos = this.valueFor('pos');
    this.formMeaning = this.valueFor('meaning');
    this.formMeaningCn = this.valueFor('meaningCn');
    this.formExample = this.valueFor('example');
    await this.confirm();
  }

  // 保存门槛：至少一个音标（英式或美式）+ 至少一种释义（中文或英文）
  private hasIpa(): boolean {
    return this.formIpa.trim().length > 0 || this.formIpaUs.trim().length > 0;
  }

  private hasMeaning(): boolean {
    const en = this.formMeaning.trim();
    const cn = this.formMeaningCn.trim();
    return (en.length > 0 && en.toUpperCase() !== 'N/A') || cn.length > 0;
  }

  private canSave(): boolean {
    return this.hasIpa() && this.hasMeaning();
  }

  // 保存失败时的原因提示：示例模式 / 原词条已消失 / 其它存储问题
  private updateFailedMessage(): string {
    if (this.store.demo) {
      return this.t('Demo mode cannot save changes.', '示例模式不能保存修改。');
    }
    const key = this.editOriginal.length > 0 ? this.editOriginal : this.formWord.trim();
    if (key.length > 0 && findEntry(this.store.state, key) === undefined) {
      return this.t('This entry no longer exists. Reopen it and try again.',
        '原词条已不存在，请重新打开后再试。');
    }
    return this.t('Could not update this word', '无法更新该词条');
  }

  private async confirm(): Promise<void> {
    const word = this.formWord.trim();
    if (word.length === 0) {
      this.onToast(this.t('Enter a word first', '请先填写单词'));
      return;
    }
    if (!this.hasIpa()) {
      this.onToast(this.t('Add at least one IPA (UK or US)', '请至少填写一个音标（英式或美式）'));
      return;
    }
    if (!this.hasMeaning()) {
      this.onToast(this.t('Add at least one meaning', '请至少填写一种释义'));
      return;
    }
    if (this.editOriginal.length > 0) {
      const updated = await this.store.updateWord(this.editOriginal, word, this.formIpa, this.formPos,
        this.formMeaning, this.formExample, this.formMeaningCn, this.formIpaUs);
      if (!updated) {
        this.onToast(this.updateFailedMessage());
        return;
      }
      this.onToast(this.t('Word overwritten', '词条已覆盖'));
      // 先关窗再回调：回调可能整页跳转，弹窗留着会卡在旧页面上
      this.onClosed();
      this.onSaved();
      return;
    }
    const existing = this.existingEntry();
    if (existing) {
      const updated = await this.store.updateWord(existing.word, word, this.formIpa, this.formPos,
        this.formMeaning, this.formExample, this.formMeaningCn, this.formIpaUs);
      if (!updated) {
        this.onToast(this.updateFailedMessage());
        return;
      }
      this.onToast(this.t('This word already existed and was updated', '该词条已存在，已更新'));
    } else {
      const ok = await this.store.addWord(word, this.formIpa, this.formPos, this.formMeaning,
        this.formExample, this.formMeaningCn, this.formIpaUs);
      if (!ok) {
        this.onToast(this.t('This word already exists', '该词条已存在'));
        return;
      }
      this.onToast(this.t('Word added', '词条已添加'));
    }
    this.onClosed();
    this.onSaved();
  }

  // 一个口音一行：在线试听喇叭（UK 金环 / US 橙环）、本地 TTS 喇叭，再跟保存/播放/删除。
  // 不能带参数调用：@Builder 按值传参时状态变化不会刷新，按钮会一直停在初始状态
  @Builder
  audioBlock() {
    Row({ space: 8 }) {
      Text(this.t('UK audio', '英式发音'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .maxLines(1)
      Blank()
      SpeakerButton({
        canPlay: !this.audioBusy,
        source: '',
        accent: 'uk',
        diameter: 32,
        onTap: () => this.previewFor('uk')
      })
      SpeakerButton({
        canPlay: !this.audioBusy,
        source: 'tts',
        diameter: 32,
        onTap: () => this.previewLocalTts()
      })
      if (this.audioSavedUk) {
        Text(this.t('Play', '播放'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Palette.surface)
          .borderRadius(8)
          .onClick(() => this.playSavedFor('uk'))
        Text(this.t('Delete', '删除'))
          .fontSize(12)
          .fontColor(Palette.danger)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Palette.dangerSoft)
          .borderRadius(8)
          .onClick(() => this.removeAudioFor('uk'))
      } else {
        Text(this.savingAccent === 'uk' ? this.t('Saving…', '保存中…') : this.t('Save audio', '保存发音'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Palette.surface)
          .borderRadius(8)
          .onClick(() => {
            this.saveAudioFor('uk');
          })
      }
    }
    .width('100%')

    Row({ space: 8 }) {
      Text(this.t('US audio', '美式发音'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .maxLines(1)
      Blank()
      SpeakerButton({
        canPlay: !this.audioBusy,
        source: '',
        accent: 'us',
        diameter: 32,
        onTap: () => this.previewFor('us')
      })
      SpeakerButton({
        canPlay: !this.audioBusy,
        source: 'tts',
        diameter: 32,
        onTap: () => this.previewLocalTts()
      })
      if (this.audioSavedUs) {
        Text(this.t('Play', '播放'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Palette.surface)
          .borderRadius(8)
          .onClick(() => this.playSavedFor('us'))
        Text(this.t('Delete', '删除'))
          .fontSize(12)
          .fontColor(Palette.danger)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Palette.dangerSoft)
          .borderRadius(8)
          .onClick(() => this.removeAudioFor('us'))
      } else {
        Text(this.savingAccent === 'us' ? this.t('Saving…', '保存中…') : this.t('Save audio', '保存发音'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Palette.surface)
          .borderRadius(8)
          .onClick(() => {
            this.saveAudioFor('us');
          })
      }
    }
    .width('100%')
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(this.editing()
          ? this.t('Online edit', '在线编辑')
          : this.t('Online add word', '在线添加词条'))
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

      // 在线编辑（对比模式）直接用待编辑词查询，不再先弹“输入框 + 查询”这一层
      if (!this.compareMode && !this.autoCompare) {
        Text(this.t(`Source: ${this.lookupSource()}`, `查词地址：${this.lookupSource()}`))
          .fontSize(10)
          .fontColor(Palette.sub)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row({ space: 8 }) {
          TextInput({ placeholder: this.t('Word or phrase', '单词或短语'), text: this.query })
            .layoutWeight(1)
            .constraintSize({ minHeight: 42 })
            .borderRadius(10)
            .backgroundColor(Palette.surface)
            .padding({ left: 12, right: 12 })
            .onChange((value: string) => {
              this.query = value;
              this.refreshExisting(value);
              this.refreshAudioSaved();
            })
          Text(this.busy ? this.t('Looking up…', '查询中…') : this.t('Look up', '查询'))
            .fontSize(12)
            .fontColor(this.busy ? Palette.sub : Palette.onPrimary)
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .backgroundColor(this.busy ? Palette.chipBg : Palette.primary)
            .borderRadius(10)
            .onClick(() => {
              this.lookup();
            })
        }
        .width('100%')
      }

      if (!this.compareMode && this.autoCompare) {
        Text(this.busy
          ? this.t('Looking up the online dictionary…', '正在查询在线词典…')
          : this.t('Look up online again', '重新查询在线词典'))
          .fontSize(12)
          .fontColor(this.busy ? Palette.sub : Palette.primary)
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .onClick(() => {
            if (!this.busy) {
              this.lookup();
            }
          })
      }

      if (this.status.length > 0) {
        Text(this.status)
          .fontSize(11)
          .fontColor(Palette.danger)
          .width('100%')
      }

      if (this.targetWord().length > 0) {
        Column({ space: 6 }) {
          this.audioBlock()
        }
        .width('100%')
        .onAppear(() => {
          // 挂到 UI 上之后再算一次：在线编辑进来时 formWord 可能刚被回填
          this.refreshAudioSaved();
        })
      }

      // 编辑模式：查到在线结果后进入双栏对比，逐字段选择
      if (this.compareMode) {
        Scroll() {
          Column({ space: 10 }) {
            Text(this.t('Saving edits a copy. The bundled entry is never modified.',
              '保存的是副本，系统词条不会被修改。'))
              .fontSize(11)
              .fontColor(Palette.sub)
              .width('100%')

            // 两个试听入口已上移到每个口音行的喇叭按钮，这里只保留字段对比
            Row() {
              Text(this.t('Local', '本地'))
                .fontSize(13)
                .fontColor(Palette.sub)
                .layoutWeight(1)
              Text(this.t('Online', '在线'))
                .fontSize(13)
                .fontColor(Palette.sub)
                .layoutWeight(1)
            }
            .width('100%')

            // 单词短语的名字不参与对比；英式与美式音标各占一行，可分别选择
            this.compareRow('ipa', this.t('IPA (UK)', '英式音标'))
            this.compareRow('ipaUs', this.t('IPA (US)', '美式音标'))
            this.compareRow('pos', this.t('Part of speech', '词性'))
            this.compareRow('meaningCn', this.t('Chinese meaning', '中文释义'))
            this.compareRow('meaning', this.t('English meaning', '英文释义'))
            this.compareRow('example', this.t('Example', '例句'))

            Row({ space: 8 }) {
              Column() {
                AppButton({
                  label: this.t('All local', '全部用本地'),
                  bg: Palette.chipBg,
                  fg: Palette.ink,
                  buttonHeight: 40,
                  onTap: () => this.allChoice('local')
                })
              }
              .layoutWeight(1)
              Column() {
                AppButton({
                  label: this.t('All online', '全部用在线'),
                  bg: Palette.chipBg,
                  fg: Palette.ink,
                  buttonHeight: 40,
                  onTap: () => this.allChoice('remote')
                })
              }
              .layoutWeight(1)
            }
            .width('100%')

            AppButton({
              label: this.t('Confirm & save', '确认保存'),
              onTap: () => {
                this.confirmCompare();
              }
            })
            Text(this.t('Back to form', '返回表单'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 6, bottom: 4 })
              .onClick(() => {
                this.compareMode = false;
              })
          }
          .width('100%')
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .constraintSize({ maxHeight: 480 })
        .scrollBar(BarState.Off)
        .width('100%')
      }

      if (this.found && !this.compareMode) {
        Scroll() {
          Column({ space: 8 }) {
            TextInput({ placeholder: this.t('Word', '单词'), text: this.formWord })
              .constraintSize({ minHeight: 42 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12 })
              // 编辑既有词条：word 字段只读，名字不允许改
              .enabled(this.editOriginal.length === 0)
              .onChange((value: string) => {
                this.formWord = value;
                this.refreshExisting(value);
              })
            if (this.editOriginal.length > 0) {
              Text(this.t('The word cannot be renamed.', '单词短语的名字不可修改。'))
                .fontSize(10)
                .fontColor(Palette.sub)
                .width('100%')
            }
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(this.t('IPA (UK)', '英式音标'))
                  .fontSize(9)
                  .fontColor(Palette.sub)
                  .width('100%')
                Text(this.formIpa.length > 0 ? this.formIpa : '/ˈæpl/')
                  .fontSize(14)
                  .fontColor(this.formIpa.length > 0 ? Palette.ink : Palette.sub)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              .layoutWeight(1)
              .constraintSize({ minHeight: 42 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12, top: 4, bottom: 4 })
              .justifyContent(FlexAlign.Center)
              .onClick(() => this.openIpaEditor('uk'))
              Column({ space: 2 }) {
                Text(this.t('IPA (US)', '美式音标'))
                  .fontSize(9)
                  .fontColor(Palette.sub)
                  .width('100%')
                Text(this.formIpaUs.length > 0 ? this.formIpaUs : '/ˈæpl/')
                  .fontSize(14)
                  .fontColor(this.formIpaUs.length > 0 ? Palette.ink : Palette.sub)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              .layoutWeight(1)
              .constraintSize({ minHeight: 42 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12, top: 4, bottom: 4 })
              .justifyContent(FlexAlign.Center)
              .onClick(() => this.openIpaEditor('us'))
            }
            .width('100%')
            TextInput({ placeholder: this.t('Part of speech', '词性'), text: this.formPos })
              .constraintSize({ minHeight: 42 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12 })
              .onChange((value: string) => {
                this.formPos = value;
              })
            TextArea({ placeholder: this.t('Chinese meaning', '中文释义'), text: this.formMeaningCn })
              .constraintSize({ minHeight: 76 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .onChange((value: string) => {
                this.formMeaningCn = value;
              })
            TextArea({ placeholder: 'N/A', text: this.formMeaning })
              .constraintSize({ minHeight: 60 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .onChange((value: string) => {
                this.formMeaning = value;
              })
            Text(this.t('English meaning (leave N/A if none)',
              '英文释义（没有时显示 N/A）'))
              .fontSize(10)
              .fontColor(Palette.sub)
              .width('100%')
            TextArea({ placeholder: this.t('Example sentence', '例句'), text: this.formExample })
              .constraintSize({ minHeight: 60 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .onChange((value: string) => {
                this.formExample = value;
              })
            if (!this.canSave()) {
              Text(this.t('At least one IPA (UK or US) and one meaning are required.',
                '至少需要一个音标（英式或美式）和一种释义才能保存。'))
                .fontSize(10)
                .fontColor(Palette.warning)
                .width('100%')
            }
            AppButton({
              label: this.editing()
                ? this.t('Confirm & save', '确认保存')
                : this.t('Confirm and add', '确认添加'),
              isEnabled: this.canSave(),
              onTap: () => {
                this.confirm();
              }
            })
          }
          .width('100%')
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .constraintSize({ maxHeight: 420 })
        .scrollBar(BarState.Off)
      }
    }
    .width('92%')
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(16)
  }

  // 查词来源：内置来源显示名称，自定义来源显示地址
  private lookupSource(): string {
    const settings = this.store.settings();
    const kind = lookupSourceOf(settings.lookupSource);
    if (kind === LOOKUP_SOURCE_CAMBRIDGE) {
      return this.t('Cambridge', '剑桥');
    }
    if (kind === LOOKUP_SOURCE_CUSTOM) {
      const url = settings.lookupUrl;
      return url.length > 0 ? url : DEFAULT_LOOKUP_URL;
    }
    return this.t('Youdao', '有道');
  }

  // 一个字段的双栏对比行：标签 + 本地值 + 在线值 + 当前选中态切换。
  // 字段值不同的行用浅底色高亮，提示「这里需要决定」；相同的行也能切，但视觉更平静。
  @Builder
  compareRow(key: string, label: string) {
    Column({ space: 6 }) {
      Row() {
        Text(label)
          .fontSize(11)
          .fontColor(Palette.sub)
          .layoutWeight(1)
        if (this.isDiff(key)) {
          Text(this.t('differs', '不一致'))
            .fontSize(10)
            .fontColor(Palette.warning)
        }
      }
      .width('100%')
      Row({ space: 8 }) {
        Column() {
          Text(this.localValueFor(key).length > 0 ? this.localValueFor(key) : '—')
            .fontSize(12)
            .fontColor(this.choiceOf(key) === 'local' ? Palette.ink : Palette.sub)
            .width('100%')
        }
        .layoutWeight(1)
        .padding(8)
        .borderRadius(8)
        .backgroundColor(this.choiceOf(key) === 'local' ? Palette.primarySoft : Palette.surface)
        .onClick(() => this.setChoice(key, 'local'))

        Column() {
          Text(this.remoteValueFor(key).length > 0 ? this.remoteValueFor(key) : '—')
            .fontSize(12)
            .fontColor(this.choiceOf(key) === 'remote' ? Palette.ink : Palette.sub)
            .width('100%')
        }
        .layoutWeight(1)
        .padding(8)
        .borderRadius(8)
        .backgroundColor(this.choiceOf(key) === 'remote' ? Palette.primarySoft : Palette.surface)
        .onClick(() => this.setChoice(key, 'remote'))
      }
      .width('100%')
    }
    .width('100%')
    .padding(10)
    .borderRadius(10)
    .backgroundColor(this.isDiff(key) ? Palette.chipBg : Palette.bg)
  }

  private localValueFor(key: string): string {
    if (key === 'word') {
      return this.localWord;
    }
    if (key === 'ipa') {
      return this.localIpa;
    }
    if (key === 'ipaUs') {
      return this.localIpaUs;
    }
    if (key === 'pos') {
      return this.localPos;
    }
    if (key === 'meaning') {
      return this.localMeaning;
    }
    if (key === 'meaningCn') {
      return this.localMeaningCn;
    }
    return this.localExample;
  }

  private remoteValueFor(key: string): string {
    if (key === 'word') {
      return this.remoteWord;
    }
    if (key === 'ipa') {
      return this.remoteIpa;
    }
    if (key === 'ipaUs') {
      return this.remoteIpaUs;
    }
    if (key === 'pos') {
      return this.remotePos;
    }
    if (key === 'meaning') {
      return this.remoteMeaning;
    }
    if (key === 'meaningCn') {
      return this.remoteMeaningCn;
    }
    return this.remoteExample;
  }
}
