import { AppStore } from '../data/AppStore';
import { CardTarget, DictEntry, ItemKind, accentOf, accentTagOf, ipaAccentOf, ipaFor, meaningText, normWord }
  from '../model/Models';
import { AudioFacade } from '../service/AudioFacade';
import { FileService, SaveResult } from '../service/FileService';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton, Tag } from '../common/Ui';
import { tr } from '../common/I18n';
import { resolveBaseForm } from '../logic/WordForms';
import { findEntry } from '../logic/Scheduler';
import { dictionaryIndexFor } from '../logic/DictionaryIndex';
import { WordLookupDialog } from './WordLookupDialog';
import { IpaEditorDialog } from './IpaEditorDialog';
import { OnlineLookup } from '../service/OnlineLookup';
import { ipaNeedsNotationReview, displayIpaByAccent } from '../data/PhonemeData';
import { needsUsIpaReview } from '../data/IpaUsReview';
import { SPEC_DONE, SPEC_DONE_FROZEN, SPEC_PENDING, SPEC_PENDING_FROZEN, isWordFrozen, specStateOf }
  from '../logic/SpecMark';
import { isQueued, queueDesc, queuedItemOf } from '../logic/SpecQueue';
import {
  CLEANUP_CHINESE_MEANING,
  CLEANUP_NO_MEANING,
  CLEANUP_NONE,
  cleanupReason,
  explanationNeedsWork
} from '../logic/DictionaryCleanup';

const PAGE_SIZE: number = 50;
const CATEGORY_ALL: string = 'ALL';
// 词条规范的两个筛选维度：
//   完成度：pending=待规范（默认）/ done=已规范（已编辑副本或在线添加的词条）
//   类型：all=全部 / word=单词（含缩写）/ phrase=短语（含空格的）
const SPEC_DONE_PENDING: string = 'pending';
const SPEC_DONE_DONE: string = 'done';
const SPEC_TYPE_ALL: string = 'all';
const SPEC_TYPE_WORD: string = 'word';
const SPEC_TYPE_PHRASE: string = 'phrase';
// 搜索输入防抖：1 万词条下逐键全量扫描会掉帧
const SEARCH_DEBOUNCE_MS: number = 200;

@Component
export struct DictionaryView {
  store: AppStore = AppStore.get();
  @StorageProp('stateRev') @Watch('onRevision') revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  // 从“缺 X 个词”进入时直接打开词条规范
  startSpec: boolean = false;
  // 从缺失单词处进入时预填并打开新增表单
  prefillWord: string = '';
  // 从学习卡的「编辑此词条」进入时直接打开该词条的编辑表单
  editWord: string = '';
  // 页面标题跟进入它的菜单项走，空串时回退到词条管理
  titleText: string = '';
  onBack: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  // 打开浏览卡时带上当前可见列表（当前页/当前筛选结果），上下滑即可继续翻，不必回列表
  onOpenCards: (items: CardTarget[], index: number) => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  // 点词打开浏览卡：卡组就是当前可见的这一页/这一份筛选结果，上下滑即可换词
  private openEntryList(word: string): void {
    const items: CardTarget[] = [];
    let index = 0;
    const key = normWord(word);
    for (let i = 0; i < this.rows.length; i++) {
      const entry = this.rows[i];
      const target: CardTarget = { kind: ItemKind.WORD, key: normWord(entry.word) };
      items.push(target);
      if (normWord(entry.word) === key) {
        index = i;
      }
    }
    if (items.length === 0) {
      this.onOpenWord(word);
      return;
    }
    this.onOpenCards(items, index);
  }

  // 这个单词会放音频文件还是交给 TTS：用于给播放按钮描边
  private wordSource(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.store.settings().ipaAccent);
  }

  // 列表里的音标：按设置口音取，并明确标出实际显示的是英式还是美式
  private wordIpa(entry: DictEntry): string {
    const accent = this.store.settings().ipaAccent;
    const shown = ipaAccentOf(entry, accent);
    const ipa = displayIpaByAccent(ipaFor(entry, accent), shown);
    if (ipa.length === 0) {
      return '';
    }
    return `${ipa} ${accentTagOf(shown)}`;
  }

  // 查询词与筛选跨页面存活：点进单词信息会重建本视图，用 AppStorage 保住搜索上下文
  @StorageLink('dictQuery') query: string = '';
  @State mode: string = 'list';
  // 词条规范：待整理、音标待规范、缺失词条合并成一个列表
  @State specMode: boolean = false;
  @State specDone: string = SPEC_DONE_PENDING;
  @State specType: string = SPEC_TYPE_ALL;
  // 词条规范的筛选词：只过滤规范列表，不影响浏览页的搜索
  @State specQuery: string = '';
  @StorageLink('dictCategory') category: string = CATEGORY_ALL;
  @StorageLink('dictPage') page: number = 0;
  @State formWord: string = '';
  @State formIpa: string = '';
  @State formIpaUs: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formMeaningCn: string = '';
  @State formExample: string = '';
  @State editingOriginal: string = '';
  // 本页是被外部“直达编辑”打开的：保存或取消后回来源页，而不是停在词条列表
  @State externalEdit: boolean = false;
  // 当前页渲染数据：避免 build 里重复扫描整本词典
  @State rows: DictEntry[] = [];
  @State rowTotal: number = 0;
  @State pageTotal: number = 1;
  @State pageIndex: number = 0;
  @State specTotal: number = 0;
  @State specPendingTotal: number = 0;
  @State specDoneTotal: number = 0;
  @State missingItems: string[] = [];
  @State missingTotal: number = 0;
  // 搜索提示只按防抖后的查询计算一次，渲染时直接读，避免每次 build 全量扫描
  @State hintQuery: string = '';
  @State matchHint: boolean = true;
  @State suggestWord: string = '';
  private searchTimer: number = -1;
  private missingAll: string[] = [];
  private specCache: DictEntry[] = [];
  // 在线查词是否可用：关闭时只保留本地编辑与离线新增，不联网。
  // 每次使用时求值，不在首帧固化：切到「仅本地功能」后不必重进页面
  private onlineAvailable(): boolean {
    return OnlineLookup.available();
  }
  private lookupDialog: CustomDialogController | null = null;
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
    this.specMode = this.startSpec;
    this.specDone = SPEC_DONE_PENDING;
    this.specType = SPEC_TYPE_ALL;
    this.reloadAll();
    // 在线查词/编辑关闭时，外部“直达编辑/新增”的入口不生效，只停在词条列表
    if (!this.onlineAvailable()) {
      return;
    }
    if (this.editWord.trim().length > 0) {
      const entry = findEntry(this.store.state, this.editWord.trim());
      if (entry !== undefined) {
        this.externalEdit = true;
        this.startEdit(entry);
        return;
      }
    }
    if (this.prefillWord.trim().length > 0) {
      this.startAdd(this.prefillWord);
    }
  }

  aboutToDisappear(): void {
    this.cancelSearch();
  }

  private filteredRows(): DictEntry[] {
    const q = normWord(this.query);
    const list = this.specMode
      ? this.specCache.filter((e: DictEntry) => this.specEntryMatches(e))
      : this.allEntries();
    if (this.specMode) {
      return this.filterSpec(list);
    }
    if (q.length === 0) {
      return list;
    }
    const spelling = list.filter((e: DictEntry) =>
      normWord(e.word).includes(q) ||
      (e.origin !== undefined && normWord(e.origin).includes(q)));
    // 完全匹配排最前，其次是前缀匹配，最后是中间的包含匹配
    spelling.sort((a: DictEntry, b: DictEntry) => this.compareByRank(a, b, q));
    return spelling;
  }

  // 规范页自己的一份筛选：按输入词过滤，完全匹配排最前，其余保持“已加工在后”的顺序
  private filterSpec(list: DictEntry[]): DictEntry[] {
    const q = normWord(this.specQuery);
    if (q.length === 0) {
      return list;
    }
    const hit = list.filter((e: DictEntry) =>
      normWord(e.word).includes(q) ||
      (e.origin !== undefined && normWord(e.origin).includes(q)));
    hit.sort((a: DictEntry, b: DictEntry) => {
      const ra = this.searchRank(a, q);
      const rb = this.searchRank(b, q);
      if (ra !== rb) {
        return ra - rb;
      }
      return normWord(a.word).localeCompare(normWord(b.word));
    });
    return hit;
  }

  private compareByRank(a: DictEntry, b: DictEntry, q: string): number {
    const ra = this.searchRank(a, q);
    const rb = this.searchRank(b, q);
    if (ra !== rb) {
      return ra - rb;
    }
    return normWord(a.word).localeCompare(normWord(b.word));
  }

  private searchRank(entry: DictEntry, q: string): number {
    const word = normWord(entry.word);
    const origin = entry.origin !== undefined ? normWord(entry.origin) : '';
    if (word === q || origin === q) {
      return 0;
    }
    if (word.startsWith(q) || origin.startsWith(q)) {
      return 1;
    }
    if (word.includes(q) || origin.includes(q)) {
      return 2;
    }
    return 3;
  }

  // 短语判定：含空格的就是短语（含缩写、复合词按空格切分后的整体），否则是单词
  private isPhrase(word: string): boolean {
    return word.trim().indexOf(' ') >= 0;
  }

  // 类型过滤：all=全部，word=仅单词，phrase=仅短语
  private typeMatches(word: string): boolean {
    if (this.specType === SPEC_TYPE_WORD) {
      return !this.isPhrase(word);
    }
    if (this.specType === SPEC_TYPE_PHRASE) {
      return this.isPhrase(word);
    }
    return true;
  }

  // 完成度过滤 + 类型过滤
  //   已规范 = 非内置（已编辑副本或在线添加）
  //   待规范 = 内置且仍在 specCache 里（缺失词列表单独处理，不进 filteredRows）
  private specEntryMatches(entry: DictEntry): boolean {
    if (this.specDone === SPEC_DONE_DONE) {
      return !entry.builtin && this.typeMatches(entry.word);
    }
    return entry.builtin && this.typeMatches(entry.word);
  }

  private allEntries(): DictEntry[] {
    // state.dictionary 已按「随包顺序 + 用户自建追加」排好，编辑副本在原位替换。
    // 这里只把用户自己新建的词提到最前；带 origin 的副本（含随包音标补丁）留在原位，
    // 否则几千条补丁副本会整体挤到列表最前，打乱字母顺序。
    const own: DictEntry[] = [];
    const rest: DictEntry[] = [];
    for (const entry of this.store.state.dictionary) {
      const isCopy = !entry.builtin && entry.origin !== undefined && entry.origin.length > 0;
      if (!entry.builtin && !isCopy) {
        own.push(entry);
      } else {
        rest.push(entry);
      }
    }
    return own.concat(rest);
  }

  // 释义为空或为中文的词条需要整理；已确认过的词不再出现
  private cleanupEntries(): DictEntry[] {
    const done = new Set<string>();
    for (const word of this.store.state.cleanupDone) {
      done.add(normWord(word));
    }
    const list: DictEntry[] = [];
    for (const entry of this.store.state.dictionary) {
      const key = normWord(entry.word);
      if (done.has(key)) {
        continue;
      }
      if (cleanupReason(entry) === CLEANUP_NONE) {
        continue;
      }
      list.push(entry);
    }
    list.sort((a: DictEntry, b: DictEntry) => {
      const aBad = explanationNeedsWork(a) ? 0 : 1;
      const bBad = explanationNeedsWork(b) ? 0 : 1;
      if (aBad !== bBad) {
        return aBad - bBad;
      }
      return a.word.localeCompare(b.word);
    });
    return list;
  }

  // 音标写法不规范（如裸 ɔ）的词条，供人工修订；已有可编辑副本的原词条不再列出
  private ipaEntries(): DictEntry[] {
    const replaced = new Set<string>();
    for (const entry of this.store.state.dictionary) {
      if (!entry.builtin && entry.origin !== undefined && entry.origin.length > 0) {
        replaced.add(normWord(entry.origin));
      }
    }
    const list: DictEntry[] = [];
    for (const entry of this.store.state.dictionary) {
      if (entry.builtin && replaced.has(normWord(entry.word))) {
        continue;
      }
      if (ipaNeedsNotationReview(entry.ipa, entry.word) || needsUsIpaReview(entry.word, entry.ipaUs) ||
        this.isFrozenEntry(entry)) {
        list.push(entry);
      }
    }
    list.sort((a: DictEntry, b: DictEntry) => a.word.localeCompare(b.word));
    return list;
  }

  // 词条规范：手动排进来的在最前（后加的在上），其余待处理的按缺失程度排；
  // 已编辑的副本与在线添加的词（非内置）统一排到最后。
  private specEntries(): DictEntry[] {
    const seen = new Set<string>();
    const queued: DictEntry[] = [];
    const pending: DictEntry[] = [];
    const processed: DictEntry[] = [];
    const mark = (entry: DictEntry): void => {
      seen.add(normWord(entry.word));
    };
    const take = (items: DictEntry[], target: DictEntry[]): void => {
      for (const entry of items) {
        const key = normWord(entry.word);
        if (seen.has(key)) {
          continue;
        }
        mark(entry);
        target.push(entry);
      }
    };
    const queuedEntries: DictEntry[] = [];
    for (const item of queueDesc(this.store.state.specQueue)) {
      const entry = findEntry(this.store.state, item.word);
      if (entry !== undefined) {
        queuedEntries.push(entry);
      }
    }
    take(queuedEntries, queued);
    take(this.cleanupEntries(), pending);
    take(this.ipaEntries(), pending);
    pending.sort((a: DictEntry, b: DictEntry) => {
      const aRank = this.specRank(a);
      const bRank = this.specRank(b);
      if (aRank !== bRank) {
        return aRank - bRank;
      }
      return a.word.localeCompare(b.word);
    });
    // 已编辑副本 / 在线添加：排在最后，保持字母序
    const all: DictEntry[] = this.store.state.dictionary.filter((e: DictEntry) => !e.builtin);
    all.sort((a: DictEntry, b: DictEntry) => a.word.localeCompare(b.word));
    take(all, processed);
    return queued.concat(pending, processed);
  }

  // 已在词典里的词（大小写无关），用于判断输入词是否完全命中
  private hasExactEntry(word: string): boolean {
    const key = normWord(word);
    if (key.length === 0) {
      return false;
    }
    return this.store.state.dictionary.some((e: DictEntry) => normWord(e.word) === key);
  }

  private specRank(entry: DictEntry): number {
    const reason = cleanupReason(entry);
    if (reason === CLEANUP_NO_MEANING) {
      return 0;
    }
    if (reason === CLEANUP_CHINESE_MEANING) {
      return 1;
    }
    return 2;
  }

  private isFrozenEntry(entry: DictEntry): boolean {
    return isWordFrozen(this.store.state, entry.word);
  }

  private specLabels(entry: DictEntry): string[] {
    const labels: string[] = [];
    const queued = queuedItemOf(this.store.state.specQueue, entry.word);
    if (queued !== undefined) {
      labels.push(queued.source === 'auto'
        ? this.t('Machine gloss to polish', '机翻待润色')
        : this.t('Manually queued', '手动待处理'));
    }
    const reason = cleanupReason(entry);
    if (reason === CLEANUP_NO_MEANING) {
      labels.push(this.t('No explanation', '缺少释义'));
    } else if (reason === CLEANUP_CHINESE_MEANING) {
      labels.push(this.t('Chinese explanation', '释义为中文'));
    }
    const state = specStateOf(this.store.state, entry);
    if (state === SPEC_PENDING) {
      labels.push(this.t('IPA to review', '音标待规范'));
    } else if (state === SPEC_PENDING_FROZEN) {
      labels.push(this.t('IPA to review · frozen', '音标待规范 · 冻结'));
    } else if (state === SPEC_DONE) {
      labels.push(this.t('IPA checked', '音标已规范'));
    } else if (state === SPEC_DONE_FROZEN) {
      labels.push(this.t('IPA checked · frozen', '音标已规范 · 冻结'));
    }
    return labels;
  }

  // 缺失词条沿用在线查词弹窗，查询成功直接写入词典
  private openMissingLookup(word: string, showForm: boolean = true, queueAfterSave: boolean = false): void {
    const target = word.trim();
    const dialog = new CustomDialogController({
      builder: WordLookupDialog({
        initialWord: target,
        showForm: showForm,
        onSaved: () => {
          if (queueAfterSave && target.length > 0) {
            // 在线查到的词直接排进规范列表，打开就能看到它待处理
            this.store.queueSpecEntry(target).then(() => {
              this.specQuery = target;
              this.onChange();
            });
            return;
          }
          this.onChange();
        },
        onClosed: (): void => {
          this.lookupDialog?.close();
        },
        onToast: (message: string) => this.onToast(message)
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.lookupDialog = dialog;
    dialog.open();
  }

  // 规范页顶部的「添加」：对输入词做在线查词，保存后加入规范列表
  private addFromSpecQuery(): void {
    const word = this.specQuery.trim();
    if (word.length === 0) {
      this.onToast(this.t('Enter a word first', '请先输入单词'));
      return;
    }
    this.openMissingLookup(word, true, true);
  }

  // 规范页顶部的「添加」：对输入词做在线查词，保存后加入规范列表
  private canDeleteEditing(): boolean {
    const entry = this.store.state.dictionary.find((e: DictEntry) =>
      normWord(e.word) === normWord(this.editingOriginal));
    return entry !== undefined && !entry.builtin;
  }

  private editingEntry(): DictEntry | undefined {
    return this.store.state.dictionary.find((e: DictEntry) =>
      normWord(e.word) === normWord(this.editingOriginal));
  }

  private editingHasCopy(): boolean {
    const entry = this.editingEntry();
    return entry !== undefined && entry.origin !== undefined && entry.origin.length > 0;
  }

  private editingIsSystem(): boolean {
    const entry = this.editingEntry();
    if (!entry) {
      return false;
    }
    return entry.builtin || (entry.origin !== undefined && entry.origin.length > 0);
  }

  private categoryOf(word: string): string {
    const text = word.trim();
    if (text.length === 0) {
      return '#';
    }
    const first = text.charAt(0);
    const upper = first.toUpperCase();
    if (upper.length === 1 && upper >= 'A' && upper <= 'Z') {
      return upper;
    }
    return '#';
  }

  private categories(): string[] {
    const list: string[] = [CATEGORY_ALL];
    for (let i = 0; i < 26; i++) {
      list.push(String.fromCharCode(65 + i));
    }
    list.push('#');
    return list;
  }

  private categorizedRows(): DictEntry[] {
    // 无搜索词时直接按首字母桶取数，避免为分类筛选扫描整本词典
    if (this.category !== CATEGORY_ALL && !this.specMode && this.query.trim().length === 0) {
      const bucket = dictionaryIndexFor(this.store.state.dictionary).bucket(this.category);
      const custom: DictEntry[] = [];
      const builtin: DictEntry[] = [];
      for (const entry of bucket) {
        if (entry.builtin) {
          builtin.push(entry);
        } else {
          custom.push(entry);
        }
      }
      return custom.concat(builtin);
    }
    const all = this.filteredRows();
    if (this.category === CATEGORY_ALL) {
      return all;
    }
    return all.filter((e: DictEntry) => this.categoryOf(e.word) === this.category);
  }

  // 只在查询、分类、翻页或数据变化时重算当前页，避免每次渲染全量扫描词典
  private reloadRows(): void {
    const all = this.categorizedRows();
    this.rowTotal = all.length;
    this.pageTotal = all.length === 0 ? 1 : Math.ceil(all.length / PAGE_SIZE);
    const last = this.pageTotal - 1;
    if (this.page > last) {
      this.page = last;
    }
    if (this.page < 0) {
      this.page = 0;
    }
    this.pageIndex = this.page;
    const start = this.page * PAGE_SIZE;
    this.rows = all.slice(start, start + PAGE_SIZE);
    // 规范页的缺失词列表跟着顶部筛选词走；浏览页用搜索框的词
    // 「已规范」tab 不显示缺失词（缺失词本身还没录入词典，无所谓规不规范）
    const q = this.specMode ? normWord(this.specQuery) : normWord(this.query);
    const missing = this.specMode && this.specDone === SPEC_DONE_DONE
      ? []
      : this.missingAll.filter((word: string) => this.typeMatches(word));
    this.missingItems = q.length === 0
      ? missing
      : missing.filter((word: string) => normWord(word).includes(q));
  }

  // 「词条规范」数量与缺失词缓存只在数据变化时重算，打字和翻页不触发
  private reloadSpec(): void {
    this.missingAll = this.store.missingWordsForAllLibraries();
    this.missingTotal = this.missingAll.length;
    this.specCache = this.specEntries();
    this.specTotal = this.specCache.length + this.missingTotal;
    // 待规范 / 已规范 计数分开：顶部 chip 显示用，跟随类型筛选
    let pending = 0;
    let done = 0;
    for (const entry of this.specCache) {
      if (!this.typeMatches(entry.word)) {
        continue;
      }
      if (entry.builtin) {
        pending += 1;
      } else {
        done += 1;
      }
    }
    this.specPendingTotal = pending + (this.specDone === SPEC_DONE_DONE
      ? 0
      : this.missingAll.filter((w: string) => this.typeMatches(w)).length);
    this.specDoneTotal = done;
  }

  private reloadAll(): void {
    this.reloadSpec();
    this.refreshHint();
    this.reloadRows();
  }

  // 搜索提示（是否命中拼写、建议原形）只在防抖后或数据变化时算一次
  private refreshHint(): void {
    this.hintQuery = this.query;
    this.matchHint = this.spellingMatched();
    const base = this.suggestedBase();
    this.suggestWord = base ? base.word : '';
  }

  private scheduleSearch(): void {
    this.cancelSearch();
    this.searchTimer = setTimeout(() => {
      this.searchTimer = -1;
      this.page = 0;
      this.refreshHint();
      this.reloadRows();
    }, SEARCH_DEBOUNCE_MS);
  }

  private cancelSearch(): void {
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  onRevision(): void {
    this.reloadAll();
  }

  private setCategory(next: string): void {
    this.category = next;
    this.page = 0;
    this.reloadRows();
  }

  // 完成度切换：必选一个，默认 pending
  private setSpecDone(next: string): void {
    this.specDone = next;
    this.page = 0;
    this.reloadRows();
  }

  // 类型切换：点已选中的回到「全部」（两个都不选 = 全部）
  private setSpecType(next: string): void {
    this.specType = this.specType === next ? SPEC_TYPE_ALL : next;
    this.page = 0;
    // 计数也要跟类型过滤走
    this.reloadSpec();
    this.reloadRows();
  }

  private goPage(delta: number): void {
    const next = this.pageIndex + delta;
    if (next < 0 || next >= this.pageTotal) {
      return;
    }
    this.page = next;
    this.reloadRows();
  }

  // 搜索词是否命中任何词条的拼写
  private spellingMatched(): boolean {
    const q = normWord(this.query);
    if (q.length === 0) {
      return true;
    }
    return this.store.state.dictionary.some((e: DictEntry) =>
      normWord(e.word).includes(q) || (e.origin !== undefined && normWord(e.origin).includes(q)));
  }

  // used/books 这类未收录的变形词，反查词库里存在的原形
  private suggestedBase(): DictEntry | undefined {
    const q = normWord(this.query);
    if (q.length === 0) {
      return undefined;
    }
    const base = resolveBaseForm(q, (candidate: string) => findEntry(this.store.state, candidate) !== undefined);
    return base.length === 0 ? undefined : findEntry(this.store.state, base);
  }

  private async exportCsv(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const result = await FileService.saveText(context, 'memorize-dictionary.csv', this.store.exportDictionaryCsv());
      if (result === SaveResult.SAVED) {
        this.onToast(this.t('Dictionary exported', '词库已导出'));
      } else if (result === SaveResult.CANCELLED) {
        this.onToast(this.t('Export cancelled', '已取消导出'));
      } else {
        this.onToast(this.t('Could not export the dictionary', '导出词库失败'));
      }
    } catch (error) {
      this.onToast(this.t('Could not export the dictionary', '导出词库失败'));
    }
  }

  private async importCsv(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const picked = await FileService.pickCsv(context);
      if (!picked) {
        return;
      }
      if (picked.tooLarge) {
        this.onToast(this.t('This CSV file is too large', 'CSV 文件太大'));
        return;
      }
      const result = await this.store.importDictionaryCsv(picked.text);
      if (result.added === 0 && result.invalid === 0) {
        this.onToast(this.t('No new words to import', '没有可导入的新词条'));
      } else {
        this.onToast(this.t(
          `Imported ${result.added}, skipped ${result.skipped}, invalid ${result.invalid}`,
          `导入 ${result.added} 条，跳过 ${result.skipped} 条，无效 ${result.invalid} 条`));
      }
      this.onChange();
    } catch (error) {
      this.onToast(this.t('Could not import the dictionary', '导入词库失败'));
    }
  }

  private startAdd(word: string = ''): void {
    this.mode = 'add';
    this.editingOriginal = '';
    this.formWord = word.trim();
    this.formIpa = '';
    this.formIpaUs = '';
    this.formPos = '';
    this.formMeaning = '';
    this.formMeaningCn = '';
    this.formExample = '';
  }
  private startEdit(entry: DictEntry): void {
    this.mode = 'edit';
    this.editingOriginal = entry.word;
    this.formWord = entry.word;
    this.formIpa = entry.ipa;
    this.formIpaUs = entry.ipaUs;
    this.formPos = entry.pos;
    this.formMeaning = entry.meaning;
    this.formMeaningCn = entry.meaningCn;
    this.formExample = entry.example;
  }

  // 编辑收尾：直达编辑进来的回来源页（学习卡），否则退回词条列表
  private finishEdit(): void {
    if (this.externalEdit) {
      this.onChange();
      this.onBack();
      return;
    }
    this.mode = 'list';
    this.onChange();
  }

  // 单词右侧「查询」按钮：
  // - 编辑既有词条：走 WordLookupDialog 对比模式，确认后保存副本（系统词条不动）
  // - 新增词条：用 formWord 作为初始词，进入同一弹窗的"在线查询 + 入库"流程
  private openLookupForEdit(): void {
    const word = this.mode === 'edit' ? this.editingOriginal : this.formWord.trim();
    if (word.length === 0) {
      this.onToast(this.t('Type a word first', '先输入单词'));
      return;
    }
    const dialog = new CustomDialogController({
      builder: WordLookupDialog({
        initialWord: word,
        editOriginal: this.mode === 'edit' ? this.editingOriginal : '',
        autoCompare: this.mode === 'edit',
        onSaved: () => {
          this.finishEdit();
        },
        onClosed: (): void => {
          this.lookupDialog?.close();
        },
        onToast: (message: string) => this.onToast(message)
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.lookupDialog = dialog;
    dialog.open();
  }

  private async save(): Promise<void> {
    if (this.formWord.trim().length === 0) {
      this.onToast(this.t('Word cannot be empty', '单词不能为空'));
      return;
    }
    if (this.mode === 'add') {
      const ok = await this.store.addWord(this.formWord, this.formIpa, this.formPos, this.formMeaning,
        this.formExample, this.formMeaningCn, this.formIpaUs);
      if (!ok) {
        this.onToast(this.t('This word already exists', '该词条已存在'));
        return;
      }
      this.onToast(this.t('Word added', '词条已添加'));
    } else {
      const before = this.store.state.dictionary.find((e: DictEntry) =>
        normWord(e.word) === normWord(this.editingOriginal));
      const hadCleanup = before !== undefined && cleanupReason(before) !== CLEANUP_NONE;
      const systemEdit = this.editingIsSystem();
      // 手动排进规范页的词：保存一次就算处理完，从队列里移除
      const wasQueued = isQueued(this.store.state.specQueue, this.editingOriginal);
      // 原词条没有美式音标时，用当前输入的英式音标补上，避免保存后缺音标
      const ipaUs = this.formIpaUs.trim().length > 0
        ? this.formIpaUs
        : (before !== undefined && before.ipaUs.trim().length === 0 ? this.formIpa : '');
      const ok = await this.store.updateWord(this.editingOriginal, this.formWord, this.formIpa, this.formPos,
        this.formMeaning, this.formExample, this.formMeaningCn, ipaUs);
      if (!ok) {
        this.onToast(this.t('Could not update this word', '无法更新该词条'));
        return;
      }
      if (this.specMode && (hadCleanup || wasQueued)) {
        await this.store.markCleanupDone(this.formWord);
        await this.store.markIpaReviewed(this.editingOriginal);
        if (wasQueued) {
          await this.store.unqueueSpecEntry(this.editingOriginal);
        }
        this.onToast(this.t('Saved and removed from the list', '已保存并移出列表'));
      } else if (systemEdit) {
        await this.store.markIpaReviewed(this.editingOriginal);
        this.onToast(this.t('Saved as an editable copy', '已保存为可编辑副本'));
      } else {
        this.onToast(this.t('Word updated', '词条已更新'));
      }
    }
    this.finishEdit();
  }

  private async remove(): Promise<void> {
    const hadCopy = this.editingHasCopy();
    const ok = await this.store.deleteWord(this.editingOriginal);
    if (!ok) {
      this.onToast(this.t('Built-in words cannot be deleted', '内置词条不能删除'));
      return;
    }
    this.onToast(hadCopy
      ? this.t('Copy deleted, original restored', '已删除副本，恢复原词条')
      : this.t('Word deleted', '词条已删除'));
    this.finishEdit();
  }

  // 列表行右滑露出的操作：编辑 / 冻结 / 删除
  // 规范页里内置词没有“删除”权限，但可以“移出列表”；副本与在线添加的词才真删
  private canDeleteEntry(entry: DictEntry): boolean {
    return this.specMode || !entry.builtin;
  }

  private deleteEntry(entry: DictEntry): void {
    if (entry.builtin) {
      this.dismissFromSpec(entry.word);
      return;
    }
    const hadCopy = entry.origin !== undefined && entry.origin.length > 0;
    this.store.deleteWord(entry.word).then((ok: boolean) => {
      if (!ok) {
        this.onToast(this.t('Could not delete this word', '这个词条删不掉'));
        return;
      }
      this.onToast(hadCopy
        ? this.t('Copy deleted, original restored', '已删除副本，恢复原词条')
        : this.t('Word deleted', '词条已删除'));
      this.onChange();
    });
  }

  // 内置词不能从词典删，只能先冻结再标记已处理，才不会再出现在规范列表里
  private dismissFromSpec(word: string): void {
    const entry = findEntry(this.store.state, word);
    const frozen = entry !== undefined && this.isFrozenEntry(entry);
    const steps: Promise<void | boolean>[] = [];
    if (frozen) {
      steps.push(this.store.setWordFrozen(word, false));
    }
    steps.push(this.store.markCleanupDone(word));
    steps.push(this.store.markIpaReviewed(word));
    steps.push(this.store.unqueueSpecEntry(word));
    Promise.all(steps).then(() => {
      this.onToast(this.t('Removed from the list', '已从规范列表移除'));
      this.onChange();
    });
  }

  @Builder
  entryActions(entry: DictEntry) {
    Row({ space: 8 }) {
      // 浏览与词条规范都提供手动编辑：只改本地数据，离线时同样可用，不触发在线查询
      Row() {
        Text(this.t('Edit', '编辑'))
          .fontSize(13)
          .fontColor(Palette.primary)
      }
      .height(40)
      .padding({ left: 14, right: 14 })
      .backgroundColor(Palette.primarySoft)
      .borderRadius(10)
      .onClick(() => this.startEdit(entry))

      // 音标修不好时可以先冻结：不进抽卡，但保留在列表里等以后处理
      if (this.specMode) {
        Row() {
          Text(this.isFrozenEntry(entry) ? this.t('Unfreeze', '解冻') : this.t('Freeze', '冻结'))
            .fontSize(13)
            .fontColor(this.isFrozenEntry(entry) ? Palette.success : Palette.danger)
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .backgroundColor(this.isFrozenEntry(entry) ? Palette.successSoft : Palette.dangerSoft)
        .borderRadius(10)
        .onClick(() => {
          this.store.setWordFrozen(entry.word, !this.isFrozenEntry(entry)).then(() => {
            this.onChange();
          });
        })
      }

      if (this.canDeleteEntry(entry)) {
        Row() {
          Text(entry.builtin ? this.t('Remove', '移出列表') : this.t('Delete', '删除'))
            .fontSize(13)
            .fontColor(Palette.onPrimary)
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .backgroundColor(Palette.danger)
        .borderRadius(10)
        .onClick(() => this.deleteEntry(entry))
      }
    }
    .height('100%')
    .padding({ left: 8 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.titleText.length > 0 ? this.titleText : this.t('Entry management', '词条管理'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('')
          .width(40)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 8 })

      if (this.mode === 'list') {
        this.listView()
      } else {
        this.formView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Palette.bg)
  }

  @Builder
  listView() {
    Column({ space: 12 }) {
      Text(this.specMode
        ? this.t('Entries that need a quick review or were added by you.',
          '需要修订的词条，以及你新增的词条。')
        : (this.onlineAvailable()
          ? this.t('All entries can be edited. Editing a built-in word saves an editable copy that overrides the system entry; delete the copy to restore the original.',
            '所有词条都可以修改。修改内置词条会新增一条可编辑副本覆盖系统词条；删除副本即可恢复原词条。')
          : this.t('Browse entries here. To revise an entry, open Normalize entries and edit it there.',
            '这里用于浏览词条；需要修订时请进「词条规范」手动编辑。')))
        .fontSize(12)
        .fontColor(Palette.sub)
        .lineHeight(18)
        .width('100%')
        .padding({ left: 20, right: 20 })

      if (!this.specMode) {
        TextInput({ placeholder: this.t('Search spelling', '搜索单词'), text: this.query })
          .constraintSize({ minHeight: 44 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .margin({ left: 20, right: 20 })
          .onChange((value: string) => {
            this.query = value;
            // 搜索时跳到全部字母，避免被当前字母筛选挡住
            if (value.trim().length > 0) {
              this.category = CATEGORY_ALL;
            }
            this.scheduleSearch();
          })
      }

      if (!this.specMode) {
        Row({ space: 8 }) {
          Text(this.t('Export CSV', '导出 CSV'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => {
              this.exportCsv();
            })
          Text(this.t('Import CSV', '导入 CSV'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => {
              this.importCsv();
            })
        }
        .margin({ left: 20, right: 20 })
      }

      if (!this.specMode) {
        Row({ space: 8 }) {
          Text(this.t(`Normalize entries (${this.specTotal})`, `词条规范 (${this.specTotal})`))
            .fontSize(12)
            .fontColor(this.specMode ? Palette.onPrimary : Palette.primary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 9, bottom: 9 })
            .backgroundColor(this.specMode ? Palette.primary : Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => {
              this.specMode = true;
              this.specDone = SPEC_DONE_PENDING;
              this.specType = SPEC_TYPE_ALL;
              this.cancelSearch();
              this.query = '';
              this.category = CATEGORY_ALL;
              this.page = 0;
              this.refreshHint();
              this.reloadRows();
            })
        }
        .margin({ left: 20, right: 20 })
      }

      // 离线新增：不查在线，直接打开空白表单手动录入
      if (!this.onlineAvailable()) {
        Row({ space: 8 }) {
          Text(this.t('+ Add a word', '＋ 新增词条'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 9, bottom: 9 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(10)
            .onClick(() => this.startAdd(''))
        }
        .margin({ left: 20, right: 20 })
      }

      if (this.specMode) {
        Row({ space: 8 }) {
          TextInput({
            placeholder: this.t('Filter entries, or type a new word to add', '筛选词条，或输入新词添加'),
            text: this.specQuery
          })
            .layoutWeight(1)
            .constraintSize({ minHeight: 44 })
            .borderRadius(12)
            .backgroundColor(Palette.surface)
            .padding({ left: 14, right: 14 })
            .onChange((value: string) => {
              this.specQuery = value;
              this.page = 0;
              this.reloadRows();
            })
          // 输入词在词典里一个都对不上时才给「添加」：查到后自动排进规范列表最前
          if (this.onlineAvailable() && this.specQuery.trim().length > 0 && !this.hasExactEntry(this.specQuery)) {
            Text(this.t('Add', '添加'))
              .fontSize(12)
              .fontColor(Palette.onPrimary)
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .backgroundColor(Palette.primary)
              .borderRadius(12)
              .onClick(() => this.addFromSpecQuery())
          }
        }
        .margin({ left: 20, right: 20 })
      }

      if (this.specMode) {
        Column({ space: 6 }) {
          // 完成度：待规范 / 已规范（带计数，字号偏小）
          Row({ space: 8 }) {
            Text(`${this.t('Pending', '待规范')} ${this.specPendingTotal}`)
              .fontSize(11)
              .fontColor(this.specDone === SPEC_DONE_PENDING ? Palette.onPrimary : Palette.ink)
              .padding({ left: 12, right: 12, top: 5, bottom: 5 })
              .backgroundColor(this.specDone === SPEC_DONE_PENDING ? Palette.primary : Palette.surface)
              .borderRadius(9)
              .onClick(() => this.setSpecDone(SPEC_DONE_PENDING))
            Text(`${this.t('Normalized', '已规范')} ${this.specDoneTotal}`)
              .fontSize(11)
              .fontColor(this.specDone === SPEC_DONE_DONE ? Palette.onPrimary : Palette.ink)
              .padding({ left: 12, right: 12, top: 5, bottom: 5 })
              .backgroundColor(this.specDone === SPEC_DONE_DONE ? Palette.primary : Palette.surface)
              .borderRadius(9)
              .onClick(() => this.setSpecDone(SPEC_DONE_DONE))
          }
          .width('100%')

          // 类型：单词 / 短语（多选过滤；两个都不选 = 全部）
          Row({ space: 8 }) {
            Text(this.t('Words', '单词'))
              .fontSize(11)
              .fontColor(this.specType === SPEC_TYPE_WORD ? Palette.onPrimary : Palette.sub)
              .padding({ left: 12, right: 12, top: 4, bottom: 4 })
              .backgroundColor(this.specType === SPEC_TYPE_WORD ? Palette.primary : Palette.surface)
              .borderRadius(8)
              .onClick(() => this.setSpecType(SPEC_TYPE_WORD))
            Text(this.t('Phrases', '短语'))
              .fontSize(11)
              .fontColor(this.specType === SPEC_TYPE_PHRASE ? Palette.onPrimary : Palette.sub)
              .padding({ left: 12, right: 12, top: 4, bottom: 4 })
              .backgroundColor(this.specType === SPEC_TYPE_PHRASE ? Palette.primary : Palette.surface)
              .borderRadius(8)
              .onClick(() => this.setSpecType(SPEC_TYPE_PHRASE))
          }
          .width('100%')
        }
        .margin({ left: 20, right: 20 })
      }

      if (this.specMode) {
        this.missingSection()
      }

      if (!this.specMode) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.categories(), (item: string) => {
              Text(item === CATEGORY_ALL ? this.t('All', '全部') : item)
                .fontSize(12)
                .fontColor(this.category === item ? Palette.onPrimary : Palette.ink)
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(this.category === item ? Palette.primary : Palette.surface)
                .borderRadius(9)
                .onClick(() => this.setCategory(item))
            }, (item: string) => item)
          }
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .padding({ left: 20, right: 20 })
        .margin({ top: 8, bottom: 4 })
      }

      if (this.query.trim().length > 0 && !this.specMode && this.hintQuery === this.query &&
        !this.matchHint && this.suggestWord.length > 0) {
        Column({ space: 8 }) {
          Text(this.t(`“${this.query.trim()}” is not in the dictionary.`,
            `词库中没有 “${this.query.trim()}”。`))
            .fontSize(13)
            .fontColor(Palette.ink)
            .width('100%')
          Text(this.t(`Did you mean “${this.suggestWord}”?`,
            `您是不是要找 “${this.suggestWord}”？`))
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
          Row({ space: 8 }) {
            Text(this.t(`Open ${this.suggestWord}`, `打开 ${this.suggestWord}`))
              .fontSize(12)
              .fontColor(Palette.primary)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor(Palette.primarySoft)
              .borderRadius(8)
              .onClick(() => this.onOpenWord(this.suggestWord))
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
        .margin({ left: 20, right: 20 })
      }

      if (this.rowTotal === 0 && (!this.specMode || this.missingItems.length === 0)) {
        Column({ space: 8 }) {
          Text(this.t('No matching entries', '没有匹配的词条'))
            .fontSize(14)
            .fontColor(Palette.ink)
            .textAlign(TextAlign.Center)
            .width('100%')
          if (this.query.trim().length > 0) {
            Text(this.t('Try another spelling or browse the dictionary.',
              '换个拼写再试，或直接浏览词典。'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .textAlign(TextAlign.Center)
              .width('100%')
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Start)
        .padding({ top: 24 })
      } else {
      Text(this.t(
        `${this.rowTotal} entries · page ${this.pageIndex + 1}/${this.pageTotal}`,
        `共 ${this.rowTotal} 个词条 · 第 ${this.pageIndex + 1}/${this.pageTotal} 页`))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
        .padding({ left: 20, right: 20 })

      List({ space: 8 }) {
        ForEach(this.rows, (entry: DictEntry) => {
          ListItem() {
            Column({ space: 4 }) {
              Row({ space: 8 }) {
                Text(entry.word)
                  .fontSize(17)
                  .fontColor(Palette.primary)
                  .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                  .onClick(() => this.openEntryList(entry.word))
                SpeakerButton({
                  canPlay: !this.audioBusy,
                  diameter: 28,
                  source: this.wordSource(entry.word),
                  accent: accentOf(this.store.settings().ipaAccent),
                  playKey: AudioFacade.playKeyWord(entry.word, this.store.settings().ipaAccent),
                  onTap: () => AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context,
                    entry.word, this.store.settings().ipaAccent)
                })
              }
              .width('100%')
              Row({ space: 8 }) {
                if (this.wordIpa(entry).length > 0) {
                  Text(this.wordIpa(entry))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                } else {
                  Blank()
                }
                if (entry.pos.length > 0) {
                  Text(entry.pos)
                    .fontSize(11)
                    .fontColor(Palette.primary)
                }
                if (this.specMode) {
                  ForEach(this.specLabels(entry), (label: string) => {
                    Tag({ label: label })
                  }, (label: string) => label)
                } else if (entry.origin !== undefined && entry.origin.length > 0) {
                  Tag({ label: this.t('Edited', '已修改') })
                } else if (entry.builtin) {
                  Tag({ label: this.t('Built-in', '内置') })
                } else {
                  Tag({ label: this.t('User added', '用户添加'), bg: Palette.successSoft, fg: Palette.success })
                }
              }
              .width('100%')
              Text(meaningText(entry))
                .fontSize(12)
                .fontColor(Palette.sub)
                .width('100%')
              if (entry.example.length > 0) {
                Text(`[${entry.example}]`)
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width('100%')
              }
              if (entry.origin !== undefined && normWord(entry.origin) !== normWord(entry.word)) {
                Text(this.t(`Replaces “${entry.origin}”`, `替代原词条 “${entry.origin}”`))
                  .fontSize(11)
                  .fontColor(Palette.sub)
                  .width('100%')
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(Palette.surface)
            .borderRadius(12)
          }
          .swipeAction({
            end: {
              builder: this.entryActions(entry)
            },
            edgeEffect: SwipeEdgeEffect.None
          })
        // key 带上冻结态：冻结只改 store、不推表，key 不变的话同一行会复用旧节点，文案与配色不会重跑
        }, (entry: DictEntry) => `${entry.word}|${this.isFrozenEntry(entry) ? 'f' : 'n'}`)
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .padding({ left: 20, right: 20, bottom: 24 })
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Row({ space: 16 }) {
        Text(this.t('‹ Previous', '‹ 上一页'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .opacity(this.pageIndex > 0 ? 1 : 0.35)
          .padding({ top: 8, bottom: 8 })
          .onClick(() => this.goPage(-1))
        Text(`${this.pageIndex + 1} / ${this.pageTotal}`)
          .fontSize(12)
          .fontColor(Palette.sub)
        Text(this.t('Next ›', '下一页 ›'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .opacity(this.pageIndex < this.pageTotal - 1 ? 1 : 0.35)
          .padding({ top: 8, bottom: 8 })
          .onClick(() => this.goPage(1))
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      // 页码导航单独上移，留出约 1.5 倍字号的高度，避开系统交互区
      .padding({ left: 20, right: 20, top: 6, bottom: 18 })
      .backgroundColor(Palette.bg)
      }
    }
    .width('100%')
    .height('100%')
  }

  // 缺失词条并入词条规范：手动输入或从列表直接在线查询后入库
  @Builder
  missingSection() {
    Column({ space: 8 }) {
      Text(this.t(`Missing words (${this.missingTotal})`,
        `缺失词条 (${this.missingTotal})`))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(Palette.ink)
        .width('100%')
      Text(this.onlineAvailable()
        ? this.t('Words in your libraries that the dictionary does not contain. Look them up online and add them here.',
          '词库里出现但词典尚未收录的词。用上面的输入框输入后即可在线查询并加入。')
        : this.t('Words in your libraries that the dictionary does not contain.',
          '词库里出现但词典尚未收录的词。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .lineHeight(16)
        .width('100%')

      if (this.missingTotal === 0) {
        Text(this.t('Every word in your libraries is already in the dictionary.',
          '词库里的单词都已收录。'))
          .fontSize(11)
          .fontColor(Palette.sub)
          .width('100%')
      } else if (this.missingItems.length === 0) {
        Text(this.t('No matching words', '没有匹配的词条'))
          .fontSize(11)
          .fontColor(Palette.sub)
          .width('100%')
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.missingItems, (word: string) => {
              Row() {
                Text(word)
                  .fontSize(14)
                  .fontColor(Palette.warning)
                  .layoutWeight(1)
                if (this.onlineAvailable()) {
                  Text(this.t('Look up & add', '查询并添加'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                    .backgroundColor(Palette.primarySoft)
                    .borderRadius(8)
                    .onClick(() => this.openMissingLookup(word))
                }
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 9, bottom: 9 })
              .backgroundColor(Palette.surface)
              .borderRadius(10)
            }, (word: string) => `missing_${word}`)
          }
          .width('100%')
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .width('100%')
        .constraintSize({ maxHeight: 216 })
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  formView() {
    Scroll() {
      Column({ space: 12 }) {
        Text(this.mode === 'add' ? this.t('Add a word', '新增词条') : this.t('Edit word', '编辑词条'))
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
          .width('100%')

        if (this.mode === 'edit' && this.editingIsSystem()) {
          Text(this.t('Saving creates an editable copy. The original system entry is kept and returns if you delete the copy.',
            '保存会生成一份可编辑副本，系统原词条继续保留；删除副本即可恢复。'))
            .fontSize(12)
            .fontColor(Palette.sub)
            .lineHeight(18)
            .width('100%')
        }

        Text(this.t('Word', '单词'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        Row({ space: 8 }) {
          TextInput({ placeholder: this.t('apple', 'apple'), text: this.formWord })
            .constraintSize({ minHeight: 46 })
            .borderRadius(12)
            .backgroundColor(Palette.surface)
            .padding({ left: 14, right: 14 })
            .layoutWeight(1)
            // 编辑既有词条时不允许改单词名（保持引用稳定：词库单元、学习记录、收藏都按 wordKey 关联）
            // 新增模式下仍可输入，输入会在保存时被规范化（小写、单空格）
            .enabled(this.mode !== 'edit')
            .onChange((value: string) => {
              this.formWord = value;
            })
          // 查询按钮：编辑既有词条走"对比模式"弹窗（用户选字段后保存副本）；
          // 新增词条走"在线查词弹窗"（查询结果回填表单）。按钮固定窄宽，单词框占满剩余空间。
          if (this.onlineAvailable()) {
            AppButton({
              label: this.t('Look up', '查询'),
              bg: Palette.primarySoft,
              fg: Palette.primary,
              buttonHeight: 40,
              buttonWidth: 64,
              onTap: () => {
                this.openLookupForEdit();
              }
            })
          }
        }
        .width('100%')
        if (this.mode === 'edit') {
          Text(this.t('The word itself cannot be renamed. Edit the IPA, meaning or example instead.',
            '单词短语的名字不可修改，只能修订音标、释义或例句。'))
            .fontSize(10)
            .fontColor(Palette.sub)
            .width('100%')
        }

        Text(this.t('IPA (UK)', '英式音标'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        Row() {
          Text(this.formIpa.length > 0 ? this.formIpa : '/ˈæpl/')
            .fontSize(15)
            .fontColor(this.formIpa.length > 0 ? Palette.ink : Palette.sub)
            .layoutWeight(1)
          Text(this.t('Edit', '编辑'))
            .fontSize(12)
            .fontColor(Palette.primary)
        }
        .width('100%')
        .constraintSize({ minHeight: 46 })
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .onClick(() => this.openIpaEditor('uk'))

        Text(this.t('IPA (US)', '美式音标'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        Row() {
          Text(this.formIpaUs.length > 0 ? this.formIpaUs : '/ˈæpl/')
            .fontSize(15)
            .fontColor(this.formIpaUs.length > 0 ? Palette.ink : Palette.sub)
            .layoutWeight(1)
          Text(this.t('Edit', '编辑'))
            .fontSize(12)
            .fontColor(Palette.primary)
        }
        .width('100%')
        .constraintSize({ minHeight: 46 })
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .onClick(() => this.openIpaEditor('us'))

        Text(this.t('Part of speech', '词性'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: 'n.', text: this.formPos })
          .constraintSize({ minHeight: 46 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formPos = value;
          })

        Text(this.t('Chinese meaning', '中文释义'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextArea({ placeholder: this.t('a kind of fruit', '一种水果'), text: this.formMeaningCn })
          .constraintSize({ minHeight: 76 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .onChange((value: string) => {
            this.formMeaningCn = value;
          })

        Text(this.t('English meaning', '英文释义'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextArea({ placeholder: 'a round fruit with red or green skin', text: this.formMeaning })
          .constraintSize({ minHeight: 76 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .onChange((value: string) => {
            this.formMeaning = value;
          })

        Text(this.t('Example sentence', '例句'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextArea({ placeholder: 'I eat an apple every day.', text: this.formExample })
          .constraintSize({ minHeight: 76 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .onChange((value: string) => {
            this.formExample = value;
          })

        AppButton({
          label: this.t('Save', '保存'),
          onTap: () => {
            this.save();
          }
        })
        AppButton({
          label: this.t('Cancel', '取消'),
          bg: Palette.primarySoft,
          fg: Palette.primary,
          onTap: () => {
            this.finishEdit();
          }
        })
        if (this.mode === 'edit' && this.canDeleteEditing()) {
          AppButton({
            label: this.editingHasCopy()
              ? this.t('Restore original entry', '恢复原词条')
              : this.t('Delete this word', '删除这个词条'),
            bg: Palette.dangerSoft,
            fg: Palette.danger,
            onTap: () => {
              this.remove();
            }
          })
        }
      }
      .padding({ left: 20, right: 20, bottom: 24 })
      .width('100%')
    }
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }
}
