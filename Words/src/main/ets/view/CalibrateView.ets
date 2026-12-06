import { AppStore } from '../data/AppStore';
import { DictEntry, normWord } from '../model/Models';
import { AudioFacade } from '../service/AudioFacade';
import { LookupService } from '../service/LookupService';
import { LookupResult } from '../logic/DictionaryLookup';
import { AppButton, Chip, Palette, SectionTitle } from '../common/Ui';
import { tr } from '../common/I18n';
import { common } from '@kit.AbilityKit';
import { FileService, SaveResult } from '../service/FileService';
import { hasLocalAudio, localAudioPath } from '../service/WordAudioCache';

// 校准：开发者/内测家长用。按级别（zk / gk / phrase / 其它）逐个把内置词条与在线词典比对，
// 编辑后保存为副本（dictionaryEdits），可一键导出为 pep_dictionary.json 同格式与音频打包，
// 供合并进下一版系统词库。正式版本会下线。
//
// 进度：复用 state.ipaReviewed（任何入口标过的词条都算"看过了"），按级别分组展示。

// 顶部级别 chip 的取值。'all' 看所有内置词条；其余精确匹配 DictEntry.level。
const LEVEL_ALL: string = 'all';
const LEVEL_ZK: string = 'zk';
const LEVEL_GK: string = 'gk';
const LEVEL_PHRASE: string = 'phrase';
const LEVEL_OTHER: string = 'other';

interface CalibRow {
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
}

@Component
export struct CalibrateView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevision') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onToast: (message: string) => void = () => {};
  onChange: () => void = () => {};

  @State level: string = LEVEL_ZK;
  @State pool: DictEntry[] = [];
  @State done: number = 0;
  @State cursor: number = 0;
  @State busy: boolean = false;
  @State exporting: boolean = false;
  // 当前词条的本地值：来自 store.state.dictionary（内置 + 已有副本合并视图）
  @State local: CalibRow = CalibrateView.blankRow();
  // 在线结果：查询后填充
  @State remote: CalibRow = CalibrateView.blankRow();
  @State fetched: boolean = false;
  // 编辑表单：默认填本地值，查到在线后填在线值；用户在此基础上手改
  @State formIpa: string = '';
  @State formIpaUs: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formMeaningCn: string = '';
  @State formExample: string = '';
  @State audioDownloaded: boolean = false;

  private static blankRow(): CalibRow {
    return { word: '', ipa: '', ipaUs: '', pos: '', meaning: '', meaningCn: '', example: '' };
  }

  aboutToAppear(): void {
    this.reload();
  }

  onRevision(): void {
    this.reload();
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private context(): common.Context {
    return this.getUIContext().getHostContext() as common.Context;
  }

  private levelLabel(level: string): string {
    if (level === LEVEL_ZK) {
      return this.t('ZK', '中考');
    }
    if (level === LEVEL_GK) {
      return this.t('GK', '高考');
    }
    if (level === LEVEL_PHRASE) {
      return this.t('Phrase', '短语');
    }
    if (level === LEVEL_OTHER) {
      return this.t('Other', '其它');
    }
    return this.t('All', '全部');
  }

  private levelMatches(entry: DictEntry): boolean {
    if (this.level === LEVEL_ALL) {
      return true;
    }
    const lv = entry.level !== undefined ? entry.level : '';
    if (this.level === LEVEL_OTHER) {
      return lv !== LEVEL_ZK && lv !== LEVEL_GK && lv !== LEVEL_PHRASE;
    }
    return lv === this.level;
  }

  private reload(): void {
    // 池子：当前级别下所有内置词条；副本（已校准过的）也算进来，因为还要再精修
    const all: DictEntry[] = this.store.state.dictionary.filter((e: DictEntry) =>
      (e.builtin || (e.origin !== undefined && e.origin.length > 0)) && this.levelMatches(e));
    all.sort((a: DictEntry, b: DictEntry) => a.word.localeCompare(b.word));
    this.pool = all;
    // 已校准 = 在 state.ipaReviewed 里出现过的（任何入口标过的都算）
    let n = 0;
    for (const entry of all) {
      const k = normWord(entry.word);
      if (this.store.state.ipaReviewed.some((w: string) => normWord(w) === k)) {
        n += 1;
      }
    }
    this.done = n;
    // 当前指针：跳过已校准的，定位到下一个待处理词条
    if (this.cursor >= this.pool.length) {
      this.cursor = 0;
    }
    this.loadCurrent();
  }

  private currentEntry(): DictEntry | undefined {
    if (this.pool.length === 0) {
      return undefined;
    }
    const idx = Math.min(this.cursor, this.pool.length - 1);
    return this.pool[idx];
  }

  private loadCurrent(): void {
    const entry = this.currentEntry();
    if (entry === undefined) {
      this.local = CalibrateView.blankRow();
      this.remote = CalibrateView.blankRow();
      this.fetched = false;
      this.formIpa = '';
      this.formIpaUs = '';
      this.formPos = '';
      this.formMeaning = '';
      this.formMeaningCn = '';
      this.formExample = '';
      this.audioDownloaded = false;
      return;
    }
    this.local = {
      word: entry.word,
      ipa: entry.ipa,
      ipaUs: entry.ipaUs,
      pos: entry.pos,
      meaning: entry.meaning,
      meaningCn: entry.meaningCn,
      example: entry.example
    };
    this.formIpa = entry.ipa;
    this.formIpaUs = entry.ipaUs;
    this.formPos = entry.pos;
    this.formMeaning = entry.meaning;
    this.formMeaningCn = entry.meaningCn;
    this.formExample = entry.example;
    this.remote = CalibrateView.blankRow();
    this.fetched = false;
    this.audioDownloaded = hasLocalAudio(this.context(), entry.word);
  }

  private setLevel(level: string): void {
    this.level = level;
    this.cursor = 0;
    this.reload();
  }

  private jumpTo(index: number): void {
    if (index < 0 || index >= this.pool.length) {
      return;
    }
    this.cursor = index;
    this.loadCurrent();
  }

  private nextPending(): void {
    // 从当前位置向后找下一条「未校准」词条
    for (let i = this.cursor + 1; i < this.pool.length; i++) {
      const k = normWord(this.pool[i].word);
      const reviewed = this.store.state.ipaReviewed.some((w: string) => normWord(w) === k);
      if (!reviewed) {
        this.cursor = i;
        this.loadCurrent();
        return;
      }
    }
    this.onToast(this.t('No more pending entries in this level.', '本级别下没有待校准的词条了。'));
  }

  private skip(): void {
    if (this.cursor + 1 < this.pool.length) {
      this.cursor += 1;
      this.loadCurrent();
    } else {
      this.onToast(this.t('End of the list.', '已经到最后一条。'));
    }
  }

  private async fetchOnline(): Promise<void> {
    const word = this.local.word.trim();
    if (word.length === 0 || this.busy) {
      return;
    }
    this.busy = true;
    const settings = this.store.settings();
    const result: LookupResult | null = await LookupService.fetchWord(word, settings.lookupUrl,
      settings.lookupHosts);
    this.busy = false;
    if (result === null) {
      this.onToast(this.t('No result. Check the lookup URL in Settings.',
        '没有查询到结果，请检查设置里的查词地址。'));
      return;
    }
    this.remote = {
      word: result.word,
      ipa: result.ipa,
      ipaUs: result.ipaUs,
      pos: result.pos,
      meaning: result.meaning,
      meaningCn: result.meaningCn,
      example: result.example
    };
    this.fetched = true;
    // 默认覆盖表单（用户可改回本地值）
    this.formIpa = result.ipa;
    this.formIpaUs = result.ipaUs;
    this.formPos = result.pos;
    this.formMeaning = result.meaning;
    this.formMeaningCn = result.meaningCn;
    this.formExample = result.example;
  }

  private previewLocal(): void {
    const word = this.local.word.trim();
    if (word.length === 0 || this.audioBusy) {
      return;
    }
    AudioFacade.speak(word);
  }

  private previewRemote(): void {
    const word = this.remote.word.trim().length > 0 ? this.remote.word.trim() : this.local.word.trim();
    if (word.length === 0 || this.audioBusy) {
      return;
    }
    AudioFacade.previewWord(word, this.store.settings().ipaAccent);
  }

  private async downloadAudio(): Promise<void> {
    const word = this.local.word.trim();
    if (word.length === 0 || this.audioBusy) {
      return;
    }
    const ok = await AudioFacade.downloadWord(this.context(), word, this.store.settings().ipaAccent);
    this.audioDownloaded = hasLocalAudio(this.context(), word);
    this.onToast(ok
      ? this.t('Recording saved.', '发音已下载。')
      : this.t('Download failed. Check your network.', '下载失败，请检查网络。'));
  }

  private async saveCopy(): Promise<void> {
    const entry = this.currentEntry();
    if (entry === undefined) {
      return;
    }
    const ok = await this.store.updateWord(entry.word, entry.word, this.formIpa, this.formPos,
      this.formMeaning, this.formExample, this.formMeaningCn, this.formIpaUs);
    if (!ok) {
      this.onToast(this.t('Could not save the copy.', '副本保存失败。'));
      return;
    }
    await this.store.markIpaReviewed(entry.word);
    this.onToast(this.t('Saved.', '已保存。'));
    this.onChange();
    // 保存后跳到下一条待校准
    this.nextPending();
  }

  // 仅标记「看过了」，不改词条：用于"这条没问题，下一条"
  private async markOnly(): Promise<void> {
    const entry = this.currentEntry();
    if (entry === undefined) {
      return;
    }
    await this.store.markIpaReviewed(entry.word);
    this.onChange();
    this.nextPending();
  }

  // —— 导出 ——

  // 把「校准结果」序列化成 pep_dictionary.json 同格式的 JSON 数组。
  // 只导出当前级别下「用户保存过副本」的词条（state.dictionaryEdits 里 origin 指向内置词的），
  // 字段顺序 / 缺省值与原文件保持一致，便于直接替换或脚本合并。
  private buildExportJson(): string {
    const list: DictEntry[] = this.store.state.dictionaryEdits.filter((e: DictEntry) =>
      this.levelMatches(e));
    const arr: string[] = [];
    for (const e of list) {
      const word = normWord(e.word);
      const origin = e.origin !== undefined ? e.origin : '';
      const obj: string = `{
  "word": ${JSON.stringify(e.word)},
  "ipa": ${JSON.stringify(e.ipa)},
  "ipaUs": ${JSON.stringify(e.ipaUs)},
  "phoneticRaw": ${JSON.stringify(e.ipa.replace(/\//g, ''))},
  "pos": ${JSON.stringify(e.pos)},
  "level": ${JSON.stringify(e.level !== undefined && e.level.length > 0 ? e.level : '')},
  "tags": [],
  "meaningCn": ${JSON.stringify(e.meaningCn)},
  "meaning": ${JSON.stringify(e.meaning)},
  "exchange": "",
  "collins": "",
  "oxford": "",
  "bnc": 0,
  "frq": 0,
  "example": ${JSON.stringify(e.example)},
  "builtin": true,
  "calibratedFrom": ${JSON.stringify(origin)},
  "normWord": ${JSON.stringify(word)}
}`;
      arr.push(obj);
    }
    return `[\n${arr.join(',\n')}\n]`;
  }

  private async exportJson(): Promise<void> {
    if (this.exporting) {
      return;
    }
    this.exporting = true;
    const json = this.buildExportJson();
    const ctx = this.context() as common.UIAbilityContext;
    const result = await FileService.saveText(ctx, `calibrated_${this.level}.json`, json);
    this.exporting = false;
    if (result === SaveResult.SAVED) {
      this.onToast(this.t('Exported.', '已导出。'));
    } else if (result === SaveResult.CANCELLED) {
      // 用户取消，不提示
    } else {
      this.onToast(this.t('Export failed.', '导出失败。'));
    }
  }

  // 音频打包：把当前级别下所有"已下载到本机"的录音合并成一个 zip。
  // 因为 .ets 侧没有现成 zip 库，这里退而求其次：导出一个"音频清单 JSON"，
  // 列出「word → 本机文件路径」，配合 scripts/pack-audio.py（待写）在电脑端打包。
  private async exportAudioManifest(): Promise<void> {
    if (this.exporting) {
      return;
    }
    this.exporting = true;
    const list: DictEntry[] = this.pool;
    const items: string[] = [];
    for (const e of list) {
      if (hasLocalAudio(this.context(), e.word)) {
        const path = localAudioPath(this.context(), e.word);
        items.push(`  { "word": ${JSON.stringify(e.word)}, "path": ${JSON.stringify(path)} }`);
      }
    }
    const json = `[\n${items.join(',\n')}\n]`;
    const ctx = this.context() as common.UIAbilityContext;
    const result = await FileService.saveText(ctx, `audio_manifest_${this.level}.json`, json);
    this.exporting = false;
    if (result === SaveResult.SAVED) {
      this.onToast(this.t('Manifest exported. Run scripts/pack-audio.py on your PC to bundle.',
        '清单已导出，电脑端运行打包脚本即可。'));
    }
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Calibrate', '校准'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('')
          .width(40)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      // 级别 chip + 进度
      Column({ space: 8 }) {
        Row({ space: 6 }) {
          ForEach([LEVEL_ZK, LEVEL_GK, LEVEL_PHRASE, LEVEL_OTHER, LEVEL_ALL], (lv: string) => {
            Chip({
              label: this.levelLabel(lv),
              active: this.level === lv,
              onTap: () => this.setLevel(lv)
            })
          }, (lv: string) => lv)
        }
        .width('100%')
        Text(this.t(`${this.done} / ${this.pool.length} calibrated`,
          `已校准 ${this.done} / ${this.pool.length}`))
          .fontSize(11)
          .fontColor(Palette.sub)
          .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20 })

      Scroll() {
        Column({ space: 12 }) {
          if (this.currentEntry() !== undefined) {
            // 当前词条卡：本地字段（大字突出 word）
            Column({ space: 8 }) {
              Row() {
                Text(this.local.word)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Palette.ink)
                  .layoutWeight(1)
                Text(`${this.cursor + 1} / ${this.pool.length}`)
                  .fontSize(11)
                  .fontColor(Palette.sub)
              }
              .width('100%')
              this.fieldRow(this.t('IPA (UK)', '英式'), this.local.ipa, this.remote.ipa, this.fetched)
              this.fieldRow(this.t('IPA (US)', '美式'), this.local.ipaUs, this.remote.ipaUs, this.fetched)
              this.fieldRow(this.t('POS', '词性'), this.local.pos, this.remote.pos, this.fetched)
              this.fieldRow(this.t('Meaning (CN)', '中文'), this.local.meaningCn, this.remote.meaningCn,
                this.fetched)
              this.fieldRow(this.t('Meaning (EN)', '英文'), this.local.meaning, this.remote.meaning,
                this.fetched)
              this.fieldRow(this.t('Example', '例句'), this.local.example, this.remote.example, this.fetched)
            }
            .width('100%')
            .padding(14)
            .backgroundColor(Palette.surface)
            .borderRadius(14)

            // 双发音 + 查询/下载
            Row({ space: 8 }) {
              Column() {
                AppButton({
                  label: this.t('Local TTS', '本地 TTS'),
                  bg: Palette.primarySoft,
                  fg: Palette.primary,
                  isEnabled: !this.audioBusy,
                  buttonHeight: 38,
                  onTap: () => this.previewLocal()
                })
              }
              .layoutWeight(1)
              Column() {
                AppButton({
                  label: this.t('Online audio', '在线发音'),
                  bg: Palette.primarySoft,
                  fg: Palette.primary,
                  isEnabled: !this.audioBusy,
                  buttonHeight: 38,
                  onTap: () => this.previewRemote()
                })
              }
              .layoutWeight(1)
            }
            .width('100%')

            Row({ space: 8 }) {
              Column() {
                AppButton({
                  label: this.busy ? this.t('Looking up…', '查询中…') : this.t('Fetch online', '查询在线'),
                  bg: Palette.primary,
                  fg: Palette.onPrimary,
                  isEnabled: !this.busy,
                  buttonHeight: 38,
                  onTap: () => this.fetchOnline()
                })
              }
              .layoutWeight(1)
              Column() {
                AppButton({
                  label: this.audioDownloaded ? this.t('Saved', '已下载') : this.t('Download audio',
                    '下载发音'),
                  bg: Palette.primarySoft,
                  fg: Palette.primary,
                  isEnabled: !this.audioBusy && !this.audioDownloaded,
                  buttonHeight: 38,
                  onTap: () => this.downloadAudio()
                })
              }
              .layoutWeight(1)
            }
            .width('100%')

            // 编辑表单：基于本地值，查询在线后默认覆盖；用户可手改
            Column({ space: 8 }) {
              SectionTitle({ title: this.t('Edit copy', '编辑副本') })
              TextInput({ placeholder: this.t('IPA (UK)', '英式音标'), text: this.formIpa })
                .constraintSize({ minHeight: 40 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.formIpa = v;
                })
              TextInput({ placeholder: this.t('IPA (US)', '美式音标'), text: this.formIpaUs })
                .constraintSize({ minHeight: 40 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.formIpaUs = v;
                })
              TextInput({ placeholder: this.t('Part of speech', '词性'), text: this.formPos })
                .constraintSize({ minHeight: 40 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.formPos = v;
                })
              TextArea({ placeholder: this.t('Chinese meaning', '中文释义'), text: this.formMeaningCn })
                .constraintSize({ minHeight: 64 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .onChange((v: string) => {
                  this.formMeaningCn = v;
                })
              TextArea({ placeholder: this.t('English meaning', '英文释义'), text: this.formMeaning })
                .constraintSize({ minHeight: 64 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .onChange((v: string) => {
                  this.formMeaning = v;
                })
              TextArea({ placeholder: this.t('Example', '例句'), text: this.formExample })
                .constraintSize({ minHeight: 64 })
                .borderRadius(10)
                .backgroundColor(Palette.surface)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .onChange((v: string) => {
                  this.formExample = v;
                })
            }
            .width('100%')

            // 保存 + 仅标记 + 跳过
            Row({ space: 8 }) {
              Column() {
                AppButton({
                  label: this.t('Save & next', '保存并下一条'),
                  onTap: () => this.saveCopy()
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            Row({ space: 12 }) {
              Text(this.t('Mark reviewed', '仅标记已看'))
                .fontSize(12)
                .fontColor(Palette.primary)
                .onClick(() => this.markOnly())
              Text(this.t('Skip', '跳过'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .onClick(() => this.skip())
              Text(this.t('Next pending', '下一待办'))
                .fontSize(12)
                .fontColor(Palette.sub)
                .onClick(() => this.nextPending())
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            // 导出
            Column({ space: 8 }) {
              SectionTitle({ title: this.t('Export', '导出') })
              Text(this.t('JSON is in the same shape as rawfile/pep_dictionary.json. Audio manifest can be zipped on PC.',
                'JSON 与 rawfile/pep_dictionary.json 同结构。音频清单在电脑端打包成 zip。'))
                .fontSize(11)
                .fontColor(Palette.sub)
                .lineHeight(16)
                .width('100%')
              Row({ space: 8 }) {
                Column() {
                  AppButton({
                    label: this.t('Export JSON', '导出 JSON'),
                    bg: Palette.primarySoft,
                    fg: Palette.primary,
                    isEnabled: !this.exporting,
                    buttonHeight: 38,
                    onTap: () => this.exportJson()
                  })
                }
                .layoutWeight(1)
                Column() {
                  AppButton({
                    label: this.t('Audio manifest', '音频清单'),
                    bg: Palette.primarySoft,
                    fg: Palette.primary,
                    isEnabled: !this.exporting,
                    buttonHeight: 38,
                    onTap: () => this.exportAudioManifest()
                  })
                }
                .layoutWeight(1)
              }
              .width('100%')
            }
            .width('100%')
            .margin({ top: 8 })
          } else {
            Text(this.t('No entries in this level.', '这个级别下没有词条。'))
              .fontSize(13)
              .fontColor(Palette.sub)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 40 })
          }
        }
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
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
  fieldRow(label: string, localVal: string, remoteVal: string, hasRemote: boolean) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
      Row({ space: 8 }) {
        Column() {
          Text(localVal.length > 0 ? localVal : '—')
            .fontSize(12)
            .fontColor(Palette.ink)
            .width('100%')
        }
        .layoutWeight(1)
        .padding(8)
        .borderRadius(8)
        .backgroundColor(Palette.bg)
        Column() {
          Text(hasRemote ? (remoteVal.length > 0 ? remoteVal : '—') : this.t('(not fetched)', '(未查询)'))
            .fontSize(12)
            .fontColor(hasRemote ? Palette.ink : Palette.sub)
            .width('100%')
        }
        .layoutWeight(1)
        .padding(8)
        .borderRadius(8)
        .backgroundColor(hasRemote ? Palette.primarySoft : Palette.bg)
      }
      .width('100%')
    }
    .width('100%')
  }
}
