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
import { PACK_INDEX_FILE, LibraryPack, LibraryPackMeta, LibraryPackIndex, packFileName } from '../logic/LibraryPacks';
import { util } from '@kit.ArkTS';
import { CalibrateEditDialog } from './CalibrateEditDialog';

// 校准：开发者/内测家长用。按内置词库（level-01 ~ level-09，与 LibraryPacks 同源）
// 逐条把内置词条与在线词典比对，编辑后保存为副本（dictionaryEdits），可一键导出为
// pep_dictionary.json 同格式与音频清单，供合并进下一版系统词库。正式版本会下线。
//
// 进度：复用 state.ipaReviewed（任何入口标过的词条都算"看过了"），按词库分组展示。

const LEVEL_ALL: string = 'all';

interface CalibRow {
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
}

// 字段集合：word 不参与校准（编辑不能改名），其它 6 个都按字段选择 local / remote
const FIELDS: string[] = ['ipa', 'ipaUs', 'pos', 'meaningCn', 'meaning', 'example'];

@Component
export struct CalibrateView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevision') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onToast: (message: string) => void = () => {};
  onChange: () => void = () => {};

  @State packs: LibraryPackMeta[] = [];
  @State level: string = 'level-01';
  @State pool: DictEntry[] = [];
  @State done: number = 0;
  @State cursor: number = 0;
  @State busy: boolean = false;
  @State exporting: boolean = false;

  // 当前词条的本地值：来自 store.state.dictionary（内置 + 已有副本合并视图）
  @State local: CalibRow = CalibrateView.blankRow();
  @State remote: CalibRow = CalibrateView.blankRow();
  @State fetched: boolean = false;
  // 字段选择：'local' / 'remote'，默认 local
  @State choice: Record<string, string> = {};
  @State audioDownloaded: boolean = false;
  private editDialog: CustomDialogController | null = null;

  private static blankRow(): CalibRow {
    return { word: '', ipa: '', ipaUs: '', pos: '', meaning: '', meaningCn: '', example: '' };
  }

  aboutToAppear(): void {
    this.loadPacks();
    // packs 加载失败时退回「全部」级别，保证页面仍能渲染
    if (this.packs.length === 0) {
      this.level = LEVEL_ALL;
    }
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

  // 加载内置词库包索引：level-01 ~ level-09
  private loadPacks(): void {
    try {
      const bytes = this.context().resourceManager.getRawFileContentSync(PACK_INDEX_FILE);
      const text = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
      const idx = JSON.parse(text) as LibraryPackIndex;
      this.packs = idx.packs;
    } catch (e) {
      this.packs = [];
    }
  }

  private levelLabel(id: string): string {
    if (id === LEVEL_ALL) {
      return this.t('All', '全部');
    }
    const meta = this.packs.find((p: LibraryPackMeta) => p.id === id);
    if (meta === undefined) {
      return id;
    }
    // 显示简短形式：「第 1 级 · 初中（一）」→「1」；不在 packs 里就用 id
    const m = meta.nameZh.match(/第\s*(\d+)\s*级/);
    if (m !== null && m.length > 1) {
      return m[1];
    }
    return meta.nameZh;
  }

  private levelFullLabel(id: string): string {
    if (id === LEVEL_ALL) {
      return this.t('All', '全部');
    }
    const meta = this.packs.find((p: LibraryPackMeta) => p.id === id);
    return meta !== undefined ? meta.nameZh : id;
  }

  // 当前词库 units 里出现的所有 word（去重），按字典序排序
  private loadPackWords(packId: string): string[] {
    if (packId === LEVEL_ALL) {
      // packs 失败时兜底：直接用内置词典全集，保证页面仍可用
      if (this.packs.length === 0) {
        const fallback: string[] = [];
        for (const e of this.store.state.dictionary) {
          if (e.builtin) {
            fallback.push(normWord(e.word));
          }
        }
        return fallback.sort();
      }
      // 全部：拼所有词库
      const all: Set<string> = new Set<string>();
      for (const meta of this.packs) {
        for (const w of this.loadPackWords(meta.id)) {
          all.add(normWord(w));
        }
      }
      return Array.from(all).sort();
    }
    try {
      const bytes = this.context().resourceManager.getRawFileContentSync(packFileName(packId));
      const text = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
      const pack = JSON.parse(text) as LibraryPack;
      const set: Set<string> = new Set<string>();
      for (const unit of pack.units) {
        for (const w of unit.words) {
          const k = normWord(w);
          if (k.length > 0) {
            set.add(k);
          }
        }
      }
      return Array.from(set).sort();
    } catch (e) {
      return [];
    }
  }

  private reload(): void {
    // 当前词库对应的所有词条：优先取内置；用户已有副本时合并视图用副本
    const keys = this.loadPackWords(this.level);
    const list: DictEntry[] = [];
    for (const k of keys) {
      const entry = this.store.state.dictionary.find((e: DictEntry) => normWord(e.word) === k);
      if (entry !== undefined) {
        list.push(entry);
      }
    }
    this.pool = list;
    // 已校准 = 在 state.ipaReviewed 里出现过
    let n = 0;
    for (const entry of list) {
      const k = normWord(entry.word);
      if (this.store.state.ipaReviewed.some((w: string) => normWord(w) === k)) {
        n += 1;
      }
    }
    this.done = n;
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
      this.audioDownloaded = false;
      this.choice = {};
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
    this.remote = CalibrateView.blankRow();
    this.fetched = false;
    this.audioDownloaded = hasLocalAudio(this.context(), entry.word);
    // 字段选择默认全部 local：保留本地是更安全的默认；用户点任一侧切换
    const next: Record<string, string> = {};
    for (const k of FIELDS) {
      next[k] = 'local';
    }
    this.choice = next;
    // 进入词条默认查一次在线：用户期望"默认就是对比视图"
    this.fetchOnline();
  }

  private setLevel(level: string): void {
    if (this.level === level) {
      return;
    }
    this.level = level;
    this.cursor = 0;
    this.reload();
  }

  private nextPending(): void {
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
      // 失败不打断流程：用户仍可以只看本地、跳过、或标记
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

  private setChoice(key: string, side: string): void {
    const next: Record<string, string> = {};
    for (const k of Object.keys(this.choice)) {
      next[k] = this.choice[k];
    }
    next[key] = side;
    this.choice = next;
  }

  private allChoice(side: string): void {
    const next: Record<string, string> = {};
    for (const k of FIELDS) {
      next[k] = side;
    }
    this.choice = next;
  }

  private choiceOf(key: string): string {
    const v = this.choice[key];
    return v === 'remote' ? 'remote' : 'local';
  }

  private valueFor(key: string): string {
    const useRemote = this.choiceOf(key) === 'remote';
    if (key === 'ipa') {
      return useRemote ? this.remote.ipa : this.local.ipa;
    }
    if (key === 'ipaUs') {
      return useRemote ? this.remote.ipaUs : this.local.ipaUs;
    }
    if (key === 'pos') {
      return useRemote ? this.remote.pos : this.local.pos;
    }
    if (key === 'meaning') {
      return useRemote ? this.remote.meaning : this.local.meaning;
    }
    if (key === 'meaningCn') {
      return useRemote ? this.remote.meaningCn : this.local.meaningCn;
    }
    return useRemote ? this.remote.example : this.local.example;
  }

  private localValueFor(key: string): string {
    if (key === 'ipa') {
      return this.local.ipa;
    }
    if (key === 'ipaUs') {
      return this.local.ipaUs;
    }
    if (key === 'pos') {
      return this.local.pos;
    }
    if (key === 'meaning') {
      return this.local.meaning;
    }
    if (key === 'meaningCn') {
      return this.local.meaningCn;
    }
    return this.local.example;
  }

  private remoteValueFor(key: string): string {
    if (key === 'ipa') {
      return this.remote.ipa;
    }
    if (key === 'ipaUs') {
      return this.remote.ipaUs;
    }
    if (key === 'pos') {
      return this.remote.pos;
    }
    if (key === 'meaning') {
      return this.remote.meaning;
    }
    if (key === 'meaningCn') {
      return this.remote.meaningCn;
    }
    return this.remote.example;
  }

  private fieldLabel(key: string): string {
    if (key === 'ipa') {
      return this.t('IPA (UK)', '英式');
    }
    if (key === 'ipaUs') {
      return this.t('IPA (US)', '美式');
    }
    if (key === 'pos') {
      return this.t('POS', '词性');
    }
    if (key === 'meaningCn') {
      return this.t('Chinese', '中文');
    }
    if (key === 'meaning') {
      return this.t('English', '英文');
    }
    return this.t('Example', '例句');
  }

  // 按当前 choice 保存副本 + 计入已校准 + 跳下一条
  private async saveAndNext(): Promise<void> {
    await this.persist(this.valueFor('ipa'), this.valueFor('ipaUs'), this.valueFor('pos'),
      this.valueFor('meaning'), this.valueFor('meaningCn'), this.valueFor('example'));
  }

  // 弹出编辑弹窗：用户在已选字段基础上手改；保存走同一 persist
  private saveAndEdit(): void {
    const entry = this.currentEntry();
    if (entry === undefined) {
      return;
    }
    const dialog = new CustomDialogController({
      builder: CalibrateEditDialog({
        word: this.local.word,
        ipa: this.valueFor('ipa'),
        ipaUs: this.valueFor('ipaUs'),
        pos: this.valueFor('pos'),
        meaning: this.valueFor('meaning'),
        meaningCn: this.valueFor('meaningCn'),
        example: this.valueFor('example'),
        onSave: (ipa: string, ipaUs: string, pos: string, meaning: string, meaningCn: string,
          example: string) => {
          this.persist(ipa, ipaUs, pos, meaning, meaningCn, example);
          if (this.editDialog !== null) {
            this.editDialog.close();
            this.editDialog = null;
          }
        },
        onCancel: () => {
          if (this.editDialog !== null) {
            this.editDialog.close();
            this.editDialog = null;
          }
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.editDialog = dialog;
    dialog.open();
  }

  private async persist(ipa: string, ipaUs: string, pos: string, meaning: string, meaningCn: string,
    example: string): Promise<void> {
    const entry = this.currentEntry();
    if (entry === undefined) {
      return;
    }
    const ok = await this.store.updateWord(entry.word, entry.word, ipa, pos, meaning, example,
      meaningCn, ipaUs);
    if (!ok) {
      this.onToast(this.t('Could not save the copy.', '副本保存失败。'));
      return;
    }
    await this.store.markIpaReviewed(entry.word);
    this.onChange();
    this.nextPending();
  }

  // —— 导出 ——

  private buildExportJson(): string {
    // 当前词库范围内、用户保存过副本的词条
    const keys = new Set<string>();
    for (const k of this.loadPackWords(this.level)) {
      keys.add(k);
    }
    const list: DictEntry[] = this.store.state.dictionaryEdits.filter((e: DictEntry) =>
      keys.has(normWord(e.word)));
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
    } else if (result === SaveResult.FAILED) {
      this.onToast(this.t('Export failed.', '导出失败。'));
    }
  }

  private async exportAudioManifest(): Promise<void> {
    if (this.exporting) {
      return;
    }
    this.exporting = true;
    const items: string[] = [];
    for (const e of this.pool) {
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
      this.onToast(this.t('Manifest exported. Run scripts/merge-calibrated.py on your PC.',
        '清单已导出，电脑端运行合并脚本即可。'));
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

      // 词库 chip：9 级 + 全部。横向滚动避免 9 个 chip 挤两行
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.packs, (meta: LibraryPackMeta) => {
            Chip({
              label: this.levelLabel(meta.id),
              active: this.level === meta.id,
              onTap: () => this.setLevel(meta.id)
            })
          }, (meta: LibraryPackMeta) => meta.id)
          Chip({
            label: this.t('All', '全部'),
            active: this.level === LEVEL_ALL,
            onTap: () => this.setLevel(LEVEL_ALL)
          })
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .padding({ left: 20, right: 20 })

      Text(this.t(`${this.levelFullLabel(this.level)} · ${this.done} / ${this.pool.length}`,
        `${this.levelFullLabel(this.level)} · 已校准 ${this.done} / ${this.pool.length}`))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
        .padding({ left: 20, right: 20, top: 4 })

      Scroll() {
        Column({ space: 12 }) {
          if (this.currentEntry() !== undefined) {
            // 当前词条 word 行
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

            // 双发音
            Row({ space: 8 }) {
              Column() {
                AppButton({
                  label: this.t('Local TTS', '本地 TTS'),
                  bg: Palette.primarySoft,
                  fg: Palette.primary,
                  isEnabled: !this.audioBusy,
                  buttonHeight: 36,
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
                  buttonHeight: 36,
                  onTap: () => this.previewRemote()
                })
              }
              .layoutWeight(1)
              Column() {
                AppButton({
                  label: this.audioDownloaded ? this.t('Saved', '已下载') : this.t('Download',
                    '下载'),
                  bg: Palette.chipBg,
                  fg: Palette.ink,
                  isEnabled: !this.audioBusy && !this.audioDownloaded,
                  buttonHeight: 36,
                  onTap: () => this.downloadAudio()
                })
              }
              .layoutWeight(1)
            }
            .width('100%')

            // 双栏对比：每字段一行，本地 vs 在线，点选切换
            Column({ space: 8 }) {
              Row() {
                Text(this.t('Local', '本地'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .layoutWeight(1)
                Text(this.t('Online', '在线'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .layoutWeight(1)
              }
              .width('100%')
              ForEach(FIELDS, (key: string) => {
                this.fieldRow(key)
              }, (key: string) => key)
              Row({ space: 8 }) {
                Text(this.t('All local', '全用本地'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .onClick(() => this.allChoice('local'))
                Text(this.t('All online', '全用在线'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .onClick(() => this.allChoice('remote'))
              }
              .width('100%')
              .justifyContent(FlexAlign.End)
            }
            .width('100%')
            .padding(12)
            .backgroundColor(Palette.surface)
            .borderRadius(14)

            // 三个操作：保存并下一条 / 保存并编辑 / 跳过
            AppButton({
              label: this.t('Save & next', '保存并下一条'),
              onTap: () => this.saveAndNext()
            })
            Row({ space: 8 }) {
              Column() {
                AppButton({
                  label: this.t('Save & edit', '保存并编辑'),
                  bg: Palette.primarySoft,
                  fg: Palette.primary,
                  buttonHeight: 42,
                  onTap: () => this.saveAndEdit()
                })
              }
              .layoutWeight(1)
              Column() {
                AppButton({
                  label: this.t('Skip', '跳过'),
                  bg: Palette.chipBg,
                  fg: Palette.ink,
                  buttonHeight: 42,
                  onTap: () => this.skip()
                })
              }
              .layoutWeight(1)
            }
            .width('100%')

            // 导出
            Column({ space: 8 }) {
              SectionTitle({ title: this.t('Export', '导出') })
              Text(this.t('JSON matches rawfile/pep_dictionary.json. Audio manifest zips on PC via scripts/merge-calibrated.py.',
                'JSON 与 rawfile/pep_dictionary.json 同结构；音频清单由 scripts/merge-calibrated.py 合并。'))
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
                    buttonHeight: 36,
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
                    buttonHeight: 36,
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
            Text(this.t('No entries in this level.', '这个词库里没有词条。'))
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
  fieldRow(key: string) {
    Column({ space: 4 }) {
      Text(this.fieldLabel(key))
        .fontSize(10)
        .fontColor(Palette.sub)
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
        .backgroundColor(this.choiceOf(key) === 'local' ? Palette.primarySoft : Palette.bg)
        .onClick(() => this.setChoice(key, 'local'))

        Column() {
          Text(this.fetched
            ? (this.remoteValueFor(key).length > 0 ? this.remoteValueFor(key) : '—')
            : (this.busy ? this.t('…', '…') : this.t('(none)', '(无)')))
            .fontSize(12)
            .fontColor(this.choiceOf(key) === 'remote' ? Palette.ink : Palette.sub)
            .width('100%')
        }
        .layoutWeight(1)
        .padding(8)
        .borderRadius(8)
        .backgroundColor(this.choiceOf(key) === 'remote' ? Palette.primarySoft : Palette.bg)
        .onClick(() => {
          if (this.fetched) {
            this.setChoice(key, 'remote');
          }
        })
      }
      .width('100%')
    }
    .width('100%')
  }
}
