import { AppStore } from '../data/AppStore';
import { DEFAULT_LOOKUP_URL } from '../logic/DictionaryLookup';
import { LookupService } from '../service/LookupService';
import { AudioFacade } from '../service/AudioFacade';
import { findEntry } from '../logic/Scheduler';
import { DictEntry } from '../model/Models';
import { AppButton, Palette } from '../common/Ui';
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
  onSaved: () => void = () => {};
  // 由父组件持有的 controller 关闭弹窗，避免注入的 controller 不可用
  onClosed: () => void = () => {};
  onToast: (message: string) => void = () => {};

  @State query: string = '';
  @State busy: boolean = false;
  @State found: boolean = false;
  @State targetExists: boolean = false;
  @State status: string = '';
  @State formWord: string = '';
  @State formIpa: string = '';
  @State formIpaUs: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formMeaningCn: string = '';
  @State formExample: string = '';
  // 真人发音：试听 / 保存到本机，替代读不准的 TTS
  @StorageProp('audioBusy') audioBusy: boolean = false;
  @State savingAudio: boolean = false;
  @State audioSaved: boolean = false;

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

  private accent(): string {
    return this.store.settings().ipaAccent;
  }

  // 试听：有道在线发音，不落盘
  private previewAudio(): void {
    const word = this.targetWord();
    if (word.length > 0 && !this.audioBusy) {
      AudioFacade.previewWord(word, this.accent());
    }
  }

  private refreshAudioSaved(): void {
    const word = this.targetWord();
    this.audioSaved = word.length > 0 && AudioFacade.hasWordRecording(this.context(), word);
  }

  private async saveAudio(): Promise<void> {
    const word = this.targetWord();
    if (word.length === 0 || this.savingAudio) {
      return;
    }
    this.savingAudio = true;
    const ok = await AudioFacade.downloadWord(this.context(), word, this.accent());
    this.savingAudio = false;
    this.refreshAudioSaved();
    this.onToast(ok
      ? this.t('Recording saved. This word will play the recording.', '发音已保存，以后这个单词播放录音。')
      : this.t('Download failed. Check your network.', '下载失败，请检查网络。'));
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
    const result = await LookupService.fetchWord(word, settings.lookupUrl, settings.lookupHosts);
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
        this.onToast(this.t('Could not update this word', '无法更新该词条'));
        return;
      }
      this.onToast(this.t('Word overwritten', '词条已覆盖'));
      this.onSaved();
      this.onClosed();
      return;
    }
    const existing = this.existingEntry();
    if (existing) {
      const updated = await this.store.updateWord(existing.word, word, this.formIpa, this.formPos,
        this.formMeaning, this.formExample, this.formMeaningCn, this.formIpaUs);
      if (!updated) {
        this.onToast(this.t('Could not update this word', '无法更新该词条'));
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
    this.onSaved();
    this.onClosed();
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

      if (this.status.length > 0) {
        Text(this.status)
          .fontSize(11)
          .fontColor(Palette.danger)
          .width('100%')
      }

      if (this.targetWord().length > 0) {
        Row({ space: 8 }) {
          Text(this.t('Preview', '试听'))
            .fontSize(12)
            .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(Palette.surface)
            .borderRadius(8)
            .onClick(() => this.previewAudio())
          Text(this.audioSaved
            ? this.t('Recording saved', '已有录音')
            : (this.savingAudio ? this.t('Saving…', '保存中…') : this.t('Save recording', '保存发音')))
            .fontSize(12)
            .fontColor(this.audioSaved || this.savingAudio ? Palette.sub : Palette.primary)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(Palette.surface)
            .borderRadius(8)
            .onClick(() => {
              if (!this.audioSaved && !this.savingAudio) {
                this.saveAudio();
              }
            })
          Blank()
        }
        .width('100%')
      }

      if (this.found) {
        Scroll() {
          Column({ space: 8 }) {
            TextInput({ placeholder: this.t('Word', '单词'), text: this.formWord })
              .constraintSize({ minHeight: 42 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12 })
              .onChange((value: string) => {
                this.formWord = value;
                this.refreshExisting(value);
              })
            Row({ space: 8 }) {
              TextInput({ placeholder: this.t('IPA (UK)', '英式音标'), text: this.formIpa })
                .layoutWeight(1)
                .constraintSize({ minHeight: 42 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.formIpa = value;
                })
              TextInput({ placeholder: this.t('IPA (US)', '美式音标'), text: this.formIpaUs })
                .layoutWeight(1)
                .constraintSize({ minHeight: 42 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.formIpaUs = value;
                })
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
        .constraintSize({ maxHeight: 420 })
        .scrollBar(BarState.Off)
      }
    }
    .width('92%')
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(16)
  }

  private lookupSource(): string {
    const url = this.store.settings().lookupUrl;
    return url.length > 0 ? url : DEFAULT_LOOKUP_URL;
  }
}
