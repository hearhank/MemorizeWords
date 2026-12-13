import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { DictEntry, ItemKind, SpecQueueItem, normWord } from '../../model/Models';
import { DictionaryImportResult, cellValue, isHeaderRow, parseCsv, toCsv } from '../../logic/DictionaryCsv';
import { editOriginOf, mergeDictionaryEntries } from '../../logic/DictionaryMerge';
import { isQueued, queueWord, seedQueue, unqueueWord } from '../../logic/SpecQueue';
import { markDictionaryIndexDirty } from '../../logic/DictionaryIndex';
import { findEntry } from '../../logic/Scheduler';
import { reportError } from '../../common/ErrorReporter';
import { StoreHost } from './StoreHost';

const BUNDLED_DICTIONARY_FILE = 'pep_dictionary.json';
// 构建期「机翻待润色」清单：由 scripts/build-graded-dictionary.mjs 生成
const MEANING_REVIEW_FILE = 'meaning_review.json';
// 清单版本：重生成清单后改这里，App 才会重新并入
const MEANING_SEED_VERSION: string = 'mr-2026-12-13';
// 系统词库改正过的旧错拼 → 正确拼写：启动时把用户数据里的引用一起搬过去
const RENAMED_BUNDLED_WORDS: string[][] = [
  ['black smith', 'blacksmith'],
  ['main land', 'mainland'],
  ['trade mark', 'trademark'],
  ['main stream', 'mainstream'],
  ['ground work', 'groundwork']
];

interface MeaningReviewRow {
  word: string;
  reason: string;
}

// 系统词库条目统一成只含词典字段、builtin 为真，丢弃副本标记与脏字段
function normalizeBundled(parsed: DictEntry[]): DictEntry[] {
  const entries: DictEntry[] = [];
  if (parsed === null || parsed === undefined) {
    return entries;
  }
  for (const item of parsed) {
    if (item === null || item === undefined || !item.word || item.word.length === 0) {
      continue;
    }
    entries.push({
      word: item.word,
      ipa: item.ipa ? item.ipa : '',
      ipaUs: item.ipaUs ? item.ipaUs : '',
      pos: item.pos ? item.pos : '',
      meaning: item.meaning ? item.meaning : '',
      meaningCn: item.meaningCn ? item.meaningCn : '',
      example: item.example ? item.example : '',
      builtin: true,
      level: item.level ? item.level : ''
    });
  }
  return entries;
}

// 词典域：随包词典合并、词条增删改、CSV 导入导出
export class DictionaryStore {
  private host: StoreHost;
  private bundledDictionary: DictEntry[] = [];
  private bundledLoaded: boolean = false;

  constructor(host: StoreHost) {
    this.host = host;
  }

  // 内置词条以随包 JSON 为唯一来源：每次启动都重建，数据库只存用户增量
  mergeBundledFromDisk(context: common.Context): boolean {
    this.bundledDictionary = this.readBundled(context);
    this.bundledLoaded = true;
    if (this.bundledDictionary.length === 0) {
      this.releaseBundled();
      return false;
    }
    this.mergeBundledDictionary();
    // 合并后立即释放词条对象；编辑内置词条时再按需加载
    this.releaseBundled();
    return true;
  }

  private releaseBundled(): void {
    this.bundledDictionary = [];
    this.bundledLoaded = false;
  }

  // 系统词库：只读随包 JSON；随内含用户自建词条，启动时与内置合并
  private readBundled(context: common.Context): DictEntry[] {
    try {
      const bytes = context.resourceManager.getRawFileContentSync(BUNDLED_DICTIONARY_FILE);
      const text = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
      return normalizeBundled(JSON.parse(text) as DictEntry[]);
    } catch (error) {
      // 读不到内置词典时只能退回库里已有词条，但必须留下可诊断的痕迹
      reportError('dict', 'bundled', `${error}`);
      return [];
    }
  }

  // 按需加载随包词典：启动合并后即释放，只有编辑内置词条时才需要原件
  private bundledEntries(): DictEntry[] {
    if (!this.bundledLoaded) {
      const context = this.host.context;
      this.bundledDictionary = context === null ? [] : this.readBundled(context);
      this.bundledLoaded = true;
    }
    return this.bundledDictionary;
  }

  private editOrigin(entry: DictEntry): string {
    return editOriginOf(entry);
  }

  mergeBundledDictionary(): void {
    this.host.state.dictionary = mergeDictionaryEntries(this.bundledEntries(),
      this.host.state.dictionaryEdits, this.host.state.dictionary);
    // 合并后词典整体变化，查询索引必须重建
    markDictionaryIndexDirty();
    this.host.markDictionaryDirty();
    this.host.markDictionaryEditsDirty();
  }

  async addWord(word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    // 示例模式只展示卡片，StoreHost 契约要求任何地方都不得写状态
    if (this.host.demo) {
      return false;
    }
    const clean = normWord(word);
    if (clean.length === 0 || findEntry(this.host.state, clean)) {
      return false;
    }
    this.host.state.dictionary.push({
      word: clean,
      ipa: ipa.trim(),
      ipaUs: ipaUs.trim(),
      pos: pos.trim(),
      meaning: meaning.trim(),
      meaningCn: meaningCn.trim(),
      example: example.trim(),
      builtin: false
    });
    this.host.markDictionaryDirty();
    await this.host.persist();
    return true;
  }

  // 搜索未命中的变形词一键入库，释义和词性复制自原形
  async addDerivedWord(word: string, ipa: string, ipaUs: string, base: DictEntry): Promise<boolean> {
    if (this.host.demo) {
      return false;
    }
    const clean = normWord(word);
    if (clean.length === 0 || findEntry(this.host.state, clean)) {
      return false;
    }
    this.host.state.dictionary.push({
      word: clean,
      ipa: ipa.trim(),
      ipaUs: ipaUs.trim(),
      pos: base.pos,
      meaning: base.meaning,
      meaningCn: base.meaningCn,
      example: '',
      builtin: false
    });
    this.host.markDictionaryDirty();
    await this.host.persist();
    return true;
  }

  // 导出全部词条（含内置与自建），CSV 带表头与 BOM
  exportDictionaryCsv(): string {
    return toCsv(this.host.state.dictionary);
  }

  // 导入 CSV：内置词条不可改，已存在的拼写跳过，只新增自建词条
  async importDictionaryCsv(text: string): Promise<DictionaryImportResult> {
    const rows = parseCsv(text);
    let added = 0;
    let skipped = 0;
    let invalid = 0;
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i];
      if (row.length === 0 || (row.length === 1 && row[0].trim().length === 0)) {
        continue;
      }
      if (i === 0 && isHeaderRow(row)) {
        continue;
      }
      const word = normWord(cellValue(row, 0));
      if (word.length === 0) {
        invalid += 1;
        continue;
      }
      if (findEntry(this.host.state, word)) {
        skipped += 1;
        continue;
      }
      this.host.state.dictionary.push({
        word: word,
        ipa: cellValue(row, 1),
        ipaUs: cellValue(row, 2),
        pos: cellValue(row, 3),
        meaning: cellValue(row, 4),
        meaningCn: cellValue(row, 5),
        example: cellValue(row, 6),
        builtin: false
      });
      added += 1;
    }
    if (added > 0) {
      this.host.markDictionaryDirty();
      await this.host.persist();
    }
    return { added: added, skipped: skipped, invalid: invalid };
  }

  canEditEntry(word: string): boolean {
    return findEntry(this.host.state, word) !== undefined;
  }

  // 编辑前的词条定位：优先走索引；索引失效或合并遗漏时退回线性扫描与随包词典，
  // 避免“页面上明明有这个词，保存却提示无法更新”。
  private entryForEdit(original: string): DictEntry | undefined {
    const key = normWord(original);
    if (key.length === 0) {
      return undefined;
    }
    const found = findEntry(this.host.state, original);
    if (found !== undefined) {
      return found;
    }
    // 索引可能因原地改名没被标记而失效：线性扫描兜底并重建索引
    for (const entry of this.host.state.dictionary) {
      if (normWord(entry.word) === key) {
        markDictionaryIndexDirty();
        return entry;
      }
    }
    // 系统词条被合并流程意外丢掉：用随包数据补回来后再查一次
    for (const entry of this.bundledEntries()) {
      if (normWord(entry.word) === key) {
        this.mergeBundledDictionary();
        return findEntry(this.host.state, original);
      }
    }
    return undefined;
  }

  // 编辑既有词条：只能改 IPA/词性/释义/例句，单词短语的名字本身不可改
  // （前端表单与对比模式都已禁用 word 字段，这里再兜一层：忽略传入的 word 参数）
  async updateWord(original: string, word: string, ipa: string, pos: string, meaning: string, example: string,
    meaningCn: string = '', ipaUs: string = ''): Promise<boolean> {
    if (this.host.demo) {
      return false;
    }
    const entry = this.entryForEdit(original);
    if (!entry) {
      return false;
    }
    // 单词短语的名字按 normWord 规范化后保持原样：任何调用方传进来的 word 都被忽略
    const clean = normWord(entry.word);
    const oldKey = normWord(entry.word);
    const newKey = oldKey;
    if (entry.builtin || (entry.origin !== undefined && entry.origin.length > 0)) {
      // 内置词条及其副本：只改副本，系统原词条保留在 bundledDictionary 中
      const origin = entry.origin !== undefined && entry.origin.length > 0 ? normWord(entry.origin) : oldKey;
      const copy: DictEntry = {
        word: clean,
        ipa: ipa.trim(),
        ipaUs: ipaUs.trim().length > 0 ? ipaUs.trim() : entry.ipaUs,
        pos: pos.trim(),
        meaning: meaning.trim(),
        meaningCn: meaningCn.trim().length > 0 ? meaningCn.trim() : entry.meaningCn,
        example: example.trim(),
        builtin: false,
        origin: origin
      };
      this.upsertDictionaryEdit(copy);
      this.mergeBundledDictionary();
      await this.host.persist();
      return true;
    }
    entry.word = clean;
    entry.ipa = ipa.trim();
    if (ipaUs.trim().length > 0) {
      entry.ipaUs = ipaUs.trim();
    }
    entry.pos = pos.trim();
    entry.meaning = meaning.trim();
    if (meaningCn.trim().length > 0) {
      entry.meaningCn = meaningCn.trim();
    }
    entry.example = example.trim();
    // 词条对象原地改写（拼写可能变化），索引需重建
    markDictionaryIndexDirty();
    this.host.markDictionaryDirty();
    await this.host.persist();
    return true;
  }

  private upsertDictionaryEdit(copy: DictEntry): void {
    const origin = this.editOrigin(copy);
    for (let i = 0; i < this.host.state.dictionaryEdits.length; i++) {
      if (this.editOrigin(this.host.state.dictionaryEdits[i]) === origin) {
        this.host.state.dictionaryEdits[i] = copy;
        return;
      }
    }
    this.host.state.dictionaryEdits.push(copy);
  }

  // 拼写变化时同步词库单元与学习记录，避免指向不存在的词条
  private renameWordEverywhere(oldKey: string, displayWord: string): void {
    const newKey = normWord(displayWord);
    for (const item of this.host.state.itemStates) {
      if (item.wordKey === oldKey) {
        item.wordKey = newKey;
      }
    }
    this.host.markItemStatesDirty();
    for (const score of this.host.state.typeScores) {
      if (score.wordKey === oldKey) {
        score.wordKey = newKey;
      }
    }
    // 主键变更：syncTypeScores 以 key 做 diff，旧行会被识别为 stale 删除、新行插入
    this.host.markTypeScoresDirty();
    for (const word of this.host.state.graduatedWords) {
      if (word.wordKey === oldKey) {
        word.wordKey = newKey;
      }
    }
    this.host.markGraduatedWordsDirty();
    for (const library of this.host.state.libraries) {
      for (const unit of library.units) {
        for (let i = 0; i < unit.words.length; i++) {
          if (normWord(unit.words[i]) === oldKey) {
            unit.words[i] = displayWord;
          }
        }
      }
    }
    this.host.markLibrariesDirty();
  }

  async markCleanupDone(word: string): Promise<void> {
    const key = normWord(word);
    if (key.length === 0) {
      return;
    }
    for (const done of this.host.state.cleanupDone) {
      if (normWord(done) === key) {
        return;
      }
    }
    this.host.state.cleanupDone.push(key);
    await this.host.persist();
  }

  // 词条规范里确认过音标：学习卡标记从「待规范」变「已规范」，但不再回退
  async markIpaReviewed(word: string): Promise<void> {
    const key = normWord(word);
    if (key.length === 0) {
      return;
    }
    for (const done of this.host.state.ipaReviewed) {
      if (normWord(done) === key) {
        return;
      }
    }
    this.host.state.ipaReviewed.push(key);
    await this.host.persist();
  }

  // 构建期清单并入「词条规范」：只并入一次，用户润色完不会被重新塞回来
  async seedMeaningReview(context: common.Context): Promise<void> {
    if (this.host.state.specSeed === MEANING_SEED_VERSION) {
      return;
    }
    const words: string[] = [];
    try {
      const bytes = context.resourceManager.getRawFileContentSync(MEANING_REVIEW_FILE);
      const text = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
      const rows = JSON.parse(text) as MeaningReviewRow[];
      for (const row of rows) {
        if (row !== null && row !== undefined && typeof row.word === 'string' && row.word.length > 0) {
          words.push(row.word);
        }
      }
    } catch (error) {
      // 读不到就下次再试：不推进版本号
      reportError('dict', 'meaning-review', `${error}`);
      return;
    }
    // 换用新清单时先清掉上一版自动并入的条目：这些词已在词库里修好，
    // 不该继续挂在「待规范」里；用户手动排入的条目保留
    const kept: SpecQueueItem[] = [];
    for (const item of this.host.state.specQueue) {
      if (item.source === 'auto') {
        continue;
      }
      kept.push(item);
    }
    this.host.state.specQueue = seedQueue(kept, words, Date.now(), 'auto');
    this.host.state.specSeed = MEANING_SEED_VERSION;
    await this.host.persist();
  }

  // 系统词库改正过拼写后，把用户数据里指向旧错拼的记录同步到新拼写。
  // 旧拼写仍在词库里（词库未升级）时不动，避免误改。
  async syncRenamedBundledWords(): Promise<number> {
    if (this.host.demo) {
      return 0;
    }
    let moved = 0;
    for (const pair of RENAMED_BUNDLED_WORDS) {
      const oldKey = normWord(pair[0]);
      const display = pair[1];
      if (oldKey === normWord(display)) {
        continue;
      }
      // 旧拼写仍作为内置词条存在，说明随包词库还没升级到新拼写，跳过
      let stale = false;
      for (const entry of this.host.state.dictionary) {
        if (entry.builtin && normWord(entry.word) === oldKey) {
          stale = true;
          break;
        }
      }
      if (stale) {
        continue;
      }
      // 用户数据里已经没有任何指向旧拼写的记录时不必重建索引
      if (!this.referencesWord(oldKey)) {
        continue;
      }
      this.renameWordEverywhere(oldKey, display);
      for (const item of this.host.state.specQueue) {
        if (normWord(item.word) === oldKey) {
          item.word = display;
        }
      }
      this.host.state.frozenWords = this.rewriteWordList(this.host.state.frozenWords, oldKey, display);
      this.host.state.cleanupDone = this.rewriteWordList(this.host.state.cleanupDone, oldKey, display);
      this.host.state.ipaReviewed = this.rewriteWordList(this.host.state.ipaReviewed, oldKey, display);
      for (const user of this.host.state.users) {
        if (user.pinnedWords === undefined) {
          continue;
        }
        user.pinnedWords = this.rewriteWordList(user.pinnedWords, oldKey, display);
      }
      for (const edit of this.host.state.dictionaryEdits) {
        if (edit.origin !== undefined && normWord(edit.origin) === oldKey) {
          edit.origin = display;
        }
        if (normWord(edit.word) === oldKey) {
          edit.word = display;
        }
      }
      moved += 1;
    }
    if (moved === 0) {
      return 0;
    }
    this.mergeBundledDictionary();
    await this.host.persist();
    return moved;
  }

  private referencesWord(key: string): boolean {
    for (const item of this.host.state.itemStates) {
      if (item.wordKey === key) {
        return true;
      }
    }
    for (const score of this.host.state.typeScores) {
      if (score.wordKey === key) {
        return true;
      }
    }
    for (const word of this.host.state.graduatedWords) {
      if (word.wordKey === key) {
        return true;
      }
    }
    for (const library of this.host.state.libraries) {
      for (const unit of library.units) {
        for (const word of unit.words) {
          if (normWord(word) === key) {
            return true;
          }
        }
      }
    }
    for (const item of this.host.state.specQueue) {
      if (normWord(item.word) === key) {
        return true;
      }
    }
    for (const word of this.host.state.frozenWords) {
      if (normWord(word) === key) {
        return true;
      }
    }
    for (const word of this.host.state.cleanupDone) {
      if (normWord(word) === key) {
        return true;
      }
    }
    for (const word of this.host.state.ipaReviewed) {
      if (normWord(word) === key) {
        return true;
      }
    }
    for (const user of this.host.state.users) {
      if (user.pinnedWords === undefined) {
        continue;
      }
      for (const word of user.pinnedWords) {
        if (normWord(word) === key) {
          return true;
        }
      }
    }
    for (const edit of this.host.state.dictionaryEdits) {
      if ((edit.origin !== undefined && normWord(edit.origin) === key) || normWord(edit.word) === key) {
        return true;
      }
    }
    return false;
  }

  private rewriteWordList(list: string[], oldKey: string, display: string): string[] {
    const next: string[] = [];
    for (const word of list) {
      next.push(normWord(word) === oldKey ? display : word);
    }
    return next;
  }

  // 系统词库已内置修正后，早期启动补丁写出的副本就多余了：
  // 内容与对应内置词条完全一致（含只差空格的新旧拼写）即删除，用户改过的不动。
  async purgeRedundantEdits(): Promise<number> {
    if (this.host.demo || this.host.state.dictionaryEdits.length === 0) {
      return 0;
    }
    const exact = new Map<string, DictEntry>();
    const compact = new Map<string, DictEntry>();
    for (const entry of this.host.state.dictionary) {
      if (!entry.builtin) {
        continue;
      }
      const key = normWord(entry.word);
      exact.set(key, entry);
      compact.set(key.replace(/\s+/g, ''), entry);
    }
    const keep: DictEntry[] = [];
    let removed = 0;
    for (const edit of this.host.state.dictionaryEdits) {
      const originKey = edit.origin !== undefined ? normWord(edit.origin) : '';
      let target: DictEntry | undefined = undefined;
      if (originKey.length > 0) {
        target = exact.get(originKey);
        if (target === undefined) {
          target = compact.get(originKey.replace(/\s+/g, ''));
        }
      }
      if (target !== undefined && this.sameEditContent(edit, target)) {
        removed += 1;
        continue;
      }
      keep.push(edit);
    }
    if (removed === 0) {
      return 0;
    }
    this.host.state.dictionaryEdits = keep;
    this.mergeBundledDictionary();
    await this.host.persist();
    return removed;
  }

  private sameEditContent(a: DictEntry, b: DictEntry): boolean {
    return a.ipa === b.ipa && a.ipaUs === b.ipaUs && a.pos === b.pos &&
      a.meaning === b.meaning && a.meaningCn === b.meaningCn && a.example === b.example;
  }

  // 学习卡上点「编辑此词条」但不直接搜词：排进「词条规范」等人工处理。
  // 已在队列里的词再点一次视为上浮，返回值区分「新加入」与「已上浮」
  async queueSpecEntry(word: string): Promise<boolean> {
    const key = normWord(word);
    if (key.length === 0) {
      return false;
    }
    const already = isQueued(this.host.state.specQueue, key);
    this.host.state.specQueue = queueWord(this.host.state.specQueue, key, Date.now());
    await this.host.persist();
    return !already;
  }

  async unqueueSpecEntry(word: string): Promise<void> {
    const key = normWord(word);
    if (key.length === 0) {
      return;
    }
    const next = unqueueWord(this.host.state.specQueue, key);
    if (next.length === this.host.state.specQueue.length) {
      return;
    }
    this.host.state.specQueue = next;
    await this.host.persist();
  }

  // 冻结：记录在案，抽卡时排除；解冻则从名单里去掉
  async setWordFrozen(word: string, frozen: boolean): Promise<void> {
    const key = normWord(word);
    if (key.length === 0) {
      return;
    }
    const list = this.host.state.frozenWords;
    const next: string[] = [];
    for (const value of list) {
      if (normWord(value) !== key) {
        next.push(value);
      }
    }
    if (frozen) {
      next.push(key);
    }
    this.host.state.frozenWords = next;
    this.host.markCardDirty();
    await this.host.persist();
  }

  async deleteWord(word: string): Promise<boolean> {
    if (this.host.demo) {
      return false;
    }
    const entry = findEntry(this.host.state, word);
    if (!entry) {
      return false;
    }
    if (entry.origin !== undefined && entry.origin.length > 0) {
      // 删除副本：撤掉修改记录，恢复被覆盖的系统词条
      const origin = normWord(entry.origin);
      const currentKey = normWord(entry.word);
      if (currentKey !== origin) {
        const original = this.bundledEntries().find((e: DictEntry) => normWord(e.word) === origin);
        this.renameWordEverywhere(currentKey, original ? original.word : origin);
      }
      this.host.state.dictionaryEdits = this.host.state.dictionaryEdits.filter((e: DictEntry) =>
        this.editOrigin(e) !== origin);
      this.mergeBundledDictionary();
      await this.host.persist();
      return true;
    }
    if (entry.builtin) {
      return false;
    }
    this.host.state.dictionary = this.host.state.dictionary.filter((e: DictEntry) =>
      normWord(e.word) !== normWord(entry.word));
    this.host.markDictionaryDirty();
    await this.host.persist();
    return true;
  }
}
