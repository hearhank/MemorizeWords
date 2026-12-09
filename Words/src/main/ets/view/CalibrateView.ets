import { AppStore } from '../data/AppStore';
import { DictEntry, normWord } from '../model/Models';
import { AudioFacade } from '../service/AudioFacade';
import { LookupService } from '../service/LookupService';
import { LookupResult } from '../logic/DictionaryLookup';
import { AppButton, Chip, Palette } from '../common/Ui';
import { tr } from '../common/I18n';
import { common } from '@kit.AbilityKit';
import { hasLocalAudio } from '../service/WordAudioCache';
import { PACK_INDEX_FILE, LibraryPack, LibraryPackMeta, LibraryPackIndex, packFileName } from '../logic/LibraryPacks';
import { util } from '@kit.ArkTS';
import { CalibrateEditDialog } from './CalibrateEditDialog';

// 校准：开发者/内测家长用。按内置词库（level-01 ~ level-09，与 LibraryPacks 同源）
// 逐条把内置词条与在线词典比对，编辑后保存为副本（dictionaryEdits），可一键导出为
// pep_dictionary.json 同格式与音频清单，供合并进下一版系统词库。正式版本会下线。
//
// 进度：复用 state.ipaReviewed（任何入口标过的词条都算"看过了"），按词库分组展示。

const LEVEL_ALL: string = 'all';
const FILTER_PENDING: string = 'pending';
const FILTER_REVIEWED: string = 'reviewed';
const FILTER_SKIPPED: string = 'skipped';
// 从备份合并进系统词库的词：内容已由用户确认，不必再逐条比对
const FILTER_MERGED: string = 'merged';
const LIST_PAGE_SIZE: number = 20;

interface CalibRow {
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
}

// 字段集合：word 不参与校准（编辑不能改名），英式音标不参与对比（保存时固定沿用原值），
// 其余 5 个字段按 local / remote 选择
const FIELDS: string[] = ['ipaUs', 'pos', 'meaningCn', 'meaning', 'example'];

@Component
export struct CalibrateView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevision') revision: number = 0;
  @StorageProp('audioBusy') @Watch('onAudioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onToast: (message: string) => void = () => {};
  onChange: () => void = () => {};

  @State packs: LibraryPackMeta[] = [];
  @StorageLink('calibrate_level') level: string = 'level-01';
  @StorageLink('calibrate_cursor') cursor: number = 0;
  @State pool: DictEntry[] = [];
  @State done: number = 0;
  @State busy: boolean = false;
  @State filter: string = FILTER_PENDING;
  // 保存并下一条时跳过下一词的自动发音
  private skipNextAutoPlay: boolean = false;
  // 列表搜索词与分页（已校准/已跳过视图用）
  @State searchText: string = '';
  @State listPage: number = 0;
  // 自动播放阶段：'' 空闲 / 'tts' 播本地TTS / 'online' 播在线发音 / 'done' 完成
  @State autoPlayStep: string = '';
  // 自动播放期间锁定界面，播完才解锁
  @State uiLocked: boolean = false;
  // 自动播放兜底超时句柄：音频回调异常时强制解锁，避免界面永久卡死
  private autoPlayGuard: number = -1;
  // TTS 与在线发音之间的 1 秒间隔定时器句柄
  // 保存/跳过期间 reload 只重建池子不切词条，由 persist/skip 统一处理光标
  private saving: boolean = false;
  // 已校准词条的 normWord 集合（= ipaReviewed，含词条规范页处理过的）
  private reviewedSet: Set<string> = new Set<string>();
  // 已跳过词条的 normWord 集合（= calibrateSkipped）
  private skippedSet: Set<string> = new Set<string>();
  // 合并进系统词库的词：不进待校准池，单独一栏可查看
  private mergedSet: Set<string> = new Set<string>();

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
    // 建索引，把 O(n*m) 降到 O(n+m)：否则「全部」级别 7200×7892 会阻塞主线程数百 ms
    const byWord: Map<string, DictEntry> = new Map<string, DictEntry>();
    for (const e of this.store.state.dictionary) {
      byWord.set(normWord(e.word), e);
    }
    const reviewedSet: Set<string> = new Set<string>();
    for (const w of this.store.state.ipaReviewed) {
      reviewedSet.add(normWord(w));
    }
    this.reviewedSet = reviewedSet;
    const skippedSet: Set<string> = new Set<string>();
    for (const w of this.store.state.calibrateSkipped) {
      skippedSet.add(normWord(w));
    }
    this.skippedSet = skippedSet;
    const mergedSet: Set<string> = new Set<string>();
    for (const w of this.store.state.mergedWords) {
      mergedSet.add(normWord(w));
    }
    this.mergedSet = mergedSet;
    const packKeys = new Set<string>(this.loadPackWords(this.level));
    const list: DictEntry[] = [];
    let reviewedCount = 0;
    let skippedCount = 0;
    if (this.filter === FILTER_REVIEWED) {
      // 已校准：按加入时间倒序（数组末尾最新），只取当前词库内的词
      const arr = this.store.state.ipaReviewed;
      for (let i = arr.length - 1; i >= 0; i--) {
        const k = normWord(arr[i]);
        if (packKeys.has(k)) {
          const entry = byWord.get(k);
          if (entry !== undefined) {
            list.push(entry);
          }
        }
      }
      reviewedCount = list.length;
    } else if (this.filter === FILTER_SKIPPED) {
      // 已跳过：按加入时间倒序
      const arr = this.store.state.calibrateSkipped;
      for (let i = arr.length - 1; i >= 0; i--) {
        const k = normWord(arr[i]);
        if (packKeys.has(k)) {
          const entry = byWord.get(k);
          if (entry !== undefined) {
            list.push(entry);
          }
        }
      }
      skippedCount = list.length;
    } else if (this.filter === FILTER_MERGED) {
      // 不必校准：按合并顺序倒序，只取当前词库内的词
      const arr = this.store.state.mergedWords;
      for (let i = arr.length - 1; i >= 0; i--) {
        const k = normWord(arr[i]);
        if (packKeys.has(k)) {
          const entry = byWord.get(k);
          if (entry !== undefined) {
            list.push(entry);
          }
        }
      }
    } else {
      // 待校准：词库顺序，排除已校准、已跳过与已合并
      for (const k of packKeys) {
        const entry = byWord.get(k);
        if (entry === undefined) {
          continue;
        }
        const nk = normWord(entry.word);
        const isReviewed = reviewedSet.has(nk);
        const isSkipped = skippedSet.has(nk);
        const isMerged = mergedSet.has(nk);
        if (isReviewed) {
          reviewedCount += 1;
        } else if (isSkipped) {
          skippedCount += 1;
        }
        if (!isReviewed && !isSkipped && !isMerged) {
          list.push(entry);
        }
      }
    }
    this.pool = list;
    this.done = reviewedCount;
    if (this.filter !== FILTER_PENDING) {
      const pageTotal = this.listPageTotal();
      if (this.listPage >= pageTotal) {
        this.listPage = pageTotal - 1;
      }
    }
    if (this.cursor >= this.pool.length) {
      this.cursor = 0;
    }
    // 保存/跳过期间不自动切换词条，由调用方统一处理光标
    if (this.saving) {
      return;
    }
    // 仅当当前词条变化时才重置 remote/fetched（避免 stateRev 刷新时把在线结果冲掉）
    const current = this.currentEntry();
    if (current === undefined || normWord(current.word) !== normWord(this.local.word)) {
      this.loadCurrent();
    }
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
    if (this.filter === FILTER_PENDING) {
      // 只有逐条校准视图需要在线对比与自动发音；列表视图不触发网络请求和声音
      this.fetchOnline();
      this.beginAutoPlay();
    }
  }

  // 自动播放只读本地 TTS；在线发音改为手动试听，不再自动连播
  private beginAutoPlay(): void {
    // 保存并下一条后不自动播放下一词的发音
    if (this.skipNextAutoPlay) {
      this.skipNextAutoPlay = false;
      return;
    }
    const word = this.local.word.trim();
    if (word.length === 0) {
      return;
    }
    this.clearAutoPlayGuard();
    this.uiLocked = true;
    const ttsOk = AudioFacade.speak(word);
    if (!ttsOk) {
      // TTS 引擎不可用：直接解锁，不自动改播在线发音
      this.autoPlayStep = 'done';
      this.uiLocked = false;
      return;
    }
    this.autoPlayStep = 'tts';
    this.armAutoPlayGuard(10000);
  }

  private onAudioBusy(): void {
    // audioBusy 变 false 表示当前播放完成
    if (this.audioBusy) {
      return;
    }
    if (this.autoPlayStep === 'tts') {
      this.autoPlayStep = 'done';
      this.uiLocked = false;
      this.clearAutoPlayGuard();
    }
  }

  private armAutoPlayGuard(ms: number): void {
    this.clearAutoPlayGuard();
    this.autoPlayGuard = setTimeout(() => {
      this.autoPlayGuard = -1;
      // 超时兜底：直接解锁，避免界面永久锁定
      this.autoPlayStep = 'done';
      this.uiLocked = false;
    }, ms);
  }

  private clearAutoPlayGuard(): void {
    if (this.autoPlayGuard !== -1) {
      clearTimeout(this.autoPlayGuard);
      this.autoPlayGuard = -1;
    }
  }

  aboutToDisappear(): void {
    this.clearAutoPlayGuard();
    AudioFacade.stopAll();
  }

  private setLevel(level: string): void {
    if (this.level === level) {
      return;
    }
    this.level = level;
    this.cursor = 0;
    this.listPage = 0;
    this.reload();
  }

  private setFilter(filter: string): void {
    if (this.filter === filter) {
      return;
    }
    this.filter = filter;
    this.cursor = 0;
    this.listPage = 0;
    this.reload();
  }

  private async skip(): Promise<void> {
    const entry = this.currentEntry();
    if (entry === undefined) {
      return;
    }
    this.saving = true;
    await this.store.markCalibrateSkipped(entry.word);
    this.onChange();
    this.saving = false;
    // 已跳过的词从待校准池移除，光标位置不变但已指向下一条
    this.loadCurrent();
  }

  // 列表里点「重新校准」：把词从已校准/已跳过移除，切回待校准并定位到该词
  private async recalibrate(word: string): Promise<void> {
    if (this.filter === FILTER_REVIEWED) {
      await this.store.unmarkIpaReviewed(word);
    } else if (this.filter === FILTER_MERGED) {
      await this.store.unmarkMergedWord(word);
    } else {
      await this.store.unmarkCalibrateSkipped(word);
    }
    this.onChange();
    // 切到待校准，光标指向该词
    this.filter = FILTER_PENDING;
    this.searchText = '';
    this.listPage = 0;
    this.reload();
    const idx = this.pool.findIndex((e: DictEntry) => normWord(e.word) === normWord(word));
    if (idx >= 0) {
      this.cursor = idx;
      this.loadCurrent();
    }
  }

  // 搜索过滤后的列表（已校准/已跳过视图用）
  private filteredList(): DictEntry[] {
    const q = this.searchText.trim().toLowerCase();
    if (q.length === 0) {
      return this.pool;
    }
    return this.pool.filter((e: DictEntry) =>
      normWord(e.word).indexOf(q) >= 0 || e.meaningCn.toLowerCase().indexOf(q) >= 0);
  }

  // 列表空态：区分「还没导入过」和「搜索没命中」
  private emptyListHint(): string {
    if (this.filter === FILTER_MERGED) {
      return this.t('Words merged into the system dictionary appear here. Import a backup with merging on to fill this list.',
        '从备份合并进系统词库的词会出现在这里。导入时勾选「合并到系统词库」即可产生。');
    }
    if (this.searchText.trim().length > 0) {
      return this.t('No word matches this search.', '没有匹配的单词。');
    }
    return this.filter === FILTER_REVIEWED
      ? this.t('Nothing calibrated yet.', '还没有校准过的词条。')
      : this.t('Nothing skipped yet.', '还没有跳过任何词条。');
  }

  private listPageTotal(): number {
    return Math.max(1, Math.ceil(this.filteredList().length / LIST_PAGE_SIZE));
  }

  private pagedList(): DictEntry[] {
    const start = this.listPage * LIST_PAGE_SIZE;
    return this.filteredList().slice(start, start + LIST_PAGE_SIZE);
  }

  private goListPage(delta: number): void {
    const next = this.listPage + delta;
    if (next >= 0 && next < this.listPageTotal()) {
      this.listPage = next;
    }
  }

  private async fetchOnline(): Promise<void> {
    const targetWord = this.local.word.trim();
    if (targetWord.length === 0) {
      return;
    }
    this.busy = true;
    const settings = this.store.settings();
    const result: LookupResult | null = await LookupService.fetchWord(targetWord, settings.lookupUrl,
      settings.lookupHosts);
    // 结果回来时若词条已切换，丢弃旧结果，避免上一词的在线数据串到下一词
    if (normWord(this.local.word) !== normWord(targetWord)) {
      this.busy = false;
      return;
    }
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

  // 本地与在线是否不一致（都非空且不相等才算差异；空值不高亮，避免误导）
  private fieldDiffers(key: string): boolean {
    // 英式音标只展示，不参与对比，也不在校准中修改
    if (key === 'ipa') {
      return false;
    }
    const l = this.localValueFor(key).trim();
    const r = this.remoteValueFor(key).trim();
    return l.length > 0 && r.length > 0 && l !== r;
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
    this.saving = true;
    // 英式音标固定沿用原词条值：校准只修订美式音标与其他字段
    const ok = await this.store.updateWord(entry.word, entry.word, entry.ipa, pos, meaning, example,
      meaningCn, ipaUs);
    if (!ok) {
      this.saving = false;
      this.onToast(this.t('Could not save the copy.', '副本保存失败。'));
      return;
    }
    await this.store.markIpaReviewed(entry.word);
    this.onChange();
    this.saving = false;
    // 保存并下一条：不自动播放下一词的发音
    this.skipNextAutoPlay = true;
    // 已校准的词从待校准池移除，光标位置不变但已指向下一条
    this.loadCurrent();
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
              onTap: () => {
                if (!this.uiLocked) {
                  this.setLevel(meta.id);
                }
              }
            })
          }, (meta: LibraryPackMeta) => meta.id)
          Chip({
            label: this.t('All', '全部'),
            active: this.level === LEVEL_ALL,
            onTap: () => {
              if (!this.uiLocked) {
                this.setLevel(LEVEL_ALL);
              }
            }
          })
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .padding({ left: 20, right: 20 })

      // 状态过滤：待校准（默认，不含已校准 / 已跳过 / 已合并）/ 不必校准 / 已校准 / 已跳过
      Row({ space: 6 }) {
        Chip({
          label: this.t('Pending', '待校准'),
          active: this.filter === FILTER_PENDING,
          onTap: () => {
            if (!this.uiLocked) {
              this.setFilter(FILTER_PENDING);
            }
          }
        })
        Chip({
          label: this.t('Not needed', '不必校准'),
          active: this.filter === FILTER_MERGED,
          onTap: () => {
            if (!this.uiLocked) {
              this.setFilter(FILTER_MERGED);
            }
          }
        })
        Chip({
          label: this.t('Calibrated', '已校准'),
          active: this.filter === FILTER_REVIEWED,
          onTap: () => {
            if (!this.uiLocked) {
              this.setFilter(FILTER_REVIEWED);
            }
          }
        })
        Chip({
          label: this.t('Skipped', '已跳过'),
          active: this.filter === FILTER_SKIPPED,
          onTap: () => {
            if (!this.uiLocked) {
              this.setFilter(FILTER_SKIPPED);
            }
          }
        })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8 })

      Text(this.t(`${this.levelFullLabel(this.level)} · ${this.done} / ${this.pool.length}`,
        `${this.levelFullLabel(this.level)} · 已校准 ${this.done} / ${this.pool.length}`))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
        .padding({ left: 20, right: 20, top: 4 })

      if (this.filter === FILTER_PENDING) {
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
                  isEnabled: !this.audioBusy && !this.uiLocked,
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
                  isEnabled: !this.audioBusy && !this.uiLocked,
                  buttonHeight: 36,
                  onTap: () => this.previewRemote()
                })
              }
              .layoutWeight(1)
              Column() {
                AppButton({
                  label: this.audioDownloaded ? this.t('Saved', '已下载') : this.t('下载',
                    '下载'),
                  bg: Palette.chipBg,
                  fg: Palette.ink,
                  isEnabled: !this.audioBusy && !this.audioDownloaded && !this.uiLocked,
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
                Row({ space: 6 }) {
                  Text(this.t('Online', '在线'))
                    .fontSize(11)
                    .fontColor(Palette.sub)
                  // 在线查询失败（或未返回）时显示重试按钮
                  if (!this.fetched && !this.busy) {
                    Text(this.t('Retry', '重试'))
                      .fontSize(11)
                      .fontColor(Palette.primary)
                      .onClick(() => this.fetchOnline())
                  }
                }
                .layoutWeight(1)
                .justifyContent(FlexAlign.End)
              }
              .width('100%')
              ForEach(FIELDS, (key: string) => {
                this.fieldRow(key)
              }, (key: string) => key)
              Row({ space: 8 }) {
                Text(this.t('All local', '全用本地'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .onClick(() => {
                    if (!this.uiLocked) {
                      this.allChoice('local');
                    }
                  })
                Text(this.t('All online', '全用在线'))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .onClick(() => {
                    if (!this.uiLocked) {
                      this.allChoice('remote');
                    }
                  })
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
              isEnabled: !this.uiLocked,
              onTap: () => this.saveAndNext()
            })
            Row({ space: 8 }) {
              Column() {
                AppButton({
                  label: this.t('Save & edit', '保存并编辑'),
                  bg: Palette.primarySoft,
                  fg: Palette.primary,
                  buttonHeight: 42,
                  isEnabled: !this.uiLocked,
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
                  isEnabled: !this.uiLocked,
                  onTap: () => this.skip()
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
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
      } else {
        this.listView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  // 已校准 / 已跳过 / 不必校准 列表视图：搜索框 + 每页 20 条，左滑显示「重新校准」
  @Builder
  listView() {
    Column() {
      TextInput({ placeholder: this.t('Search word or phrase', '搜索单词或短语'), text: this.searchText })
        .height(38)
        .borderRadius(10)
        .backgroundColor(Palette.surface)
        .padding({ left: 12, right: 12 })
        .margin({ left: 20, right: 20, top: 4, bottom: 8 })
        .onChange((v: string) => {
          this.searchText = v;
          this.listPage = 0;
        })

      if (this.pagedList().length === 0) {
        Text(this.emptyListHint())
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 40 })
      }

      List() {
        ForEach(this.pagedList(), (entry: DictEntry) => {
          ListItem() {
            Row() {
              Column({ space: 2 }) {
                Text(entry.word)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.ink)
                if (entry.meaningCn.length > 0) {
                  Text(entry.meaningCn)
                    .fontSize(11)
                    .fontColor(Palette.sub)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .padding({ left: 4, right: 4 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            .backgroundColor(Palette.surface)
            .borderRadius(10)
          }
          .padding({ left: 20, right: 20, bottom: 6 })
          .swipeAction({
            end: {
              builder: this.recalibrateAction(entry.word)
            }
          })
        }, (entry: DictEntry) => entry.word)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      if (this.listPageTotal() > 1) {
        Row({ space: 16 }) {
          Text(this.t('‹ Previous', '‹ 上一页'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .opacity(this.listPage > 0 ? 1 : 0.35)
            .padding({ top: 8, bottom: 8 })
            .onClick(() => this.goListPage(-1))
          Text(`${this.listPage + 1} / ${this.listPageTotal()}`)
            .fontSize(12)
            .fontColor(Palette.sub)
          Text(this.t('Next ›', '下一页 ›'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .opacity(this.listPage < this.listPageTotal() - 1 ? 1 : 0.35)
            .padding({ top: 8, bottom: 8 })
            .onClick(() => this.goListPage(1))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ left: 20, right: 20, top: 6, bottom: 18 })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  recalibrateAction(word: string) {
    Text(this.t('Recalibrate', '重新校准'))
      .fontSize(13)
      .fontColor(Palette.onPrimary)
      .padding({ left: 16, right: 16 })
      .height('100%')
      .backgroundColor(Palette.primary)
      .onClick(() => this.recalibrate(word))
  }

  @Builder
  fieldRow(key: string) {
    Column({ space: 4 }) {
      Row() {
        Text(this.fieldLabel(key))
          .fontSize(10)
          .fontColor(Palette.sub)
          .layoutWeight(1)
        if (this.fetched && this.fieldDiffers(key)) {
          Text(this.t('Differs', '不一致'))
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
        .backgroundColor(this.choiceOf(key) === 'local'
          ? Palette.primarySoft
          : (this.fetched && this.fieldDiffers(key) ? Palette.warningSoft : Palette.bg))
        .onClick(() => {
          // 英式音标只作为参考展示，不参与选择
          if (!this.uiLocked && key !== 'ipa') {
            this.setChoice(key, 'local');
          }
        })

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
        .backgroundColor(this.choiceOf(key) === 'remote'
          ? Palette.primarySoft
          : (this.fetched && this.fieldDiffers(key) ? Palette.warningSoft : Palette.bg))
        .onClick(() => {
          if (this.fetched && !this.uiLocked && key !== 'ipa') {
            this.setChoice(key, 'remote');
          }
        })
      }
      .width('100%')
    }
    .width('100%')
  }
}
