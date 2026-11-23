import { AppStore } from '../data/AppStore';
import { DictEntry, ipaFor, meaningText, normWord } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { FileService, SaveResult } from '../service/FileService';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, SpeakerButton, Tag } from '../common/Ui';
import { tr } from '../common/I18n';
import { baseCandidates } from '../logic/WordForms';
import { WordLookupDialog } from './WordLookupDialog';
import { ipaNeedsNotationReview } from '../data/PhonemeData';
import {
  CLEANUP_NONE,
  cleanupReason,
  explanationNeedsWork
} from '../logic/DictionaryCleanup';

const PAGE_SIZE: number = 50;
const CATEGORY_ALL: string = 'ALL';

@Component
export struct DictionaryView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  @StorageProp('audioBusy') audioBusy: boolean = false;
  onBack: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  @State query: string = '';
  @State mode: string = 'list';
  @State cleanupMode: boolean = false;
  @State ipaMode: boolean = false;
  @State category: string = CATEGORY_ALL;
  @State page: number = 0;
  @State formWord: string = '';
  @State formIpa: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formExample: string = '';
  @State editingOriginal: string = '';
  private lookupDialog: CustomDialogController | null = null;

  private entries(): DictEntry[] {
    const q = normWord(this.query);
    let list = this.cleanupMode
      ? this.cleanupEntries()
      : (this.ipaMode ? this.ipaEntries() : this.allEntries());
    if (q.length === 0) {
      return list;
    }
    return list.filter((e: DictEntry) =>
      normWord(e.word).includes(q) ||
      (e.origin !== undefined && normWord(e.origin).includes(q)) ||
      e.meaning.toLowerCase().includes(q) || e.meaningCn.toLowerCase().includes(q));
  }

  private allEntries(): DictEntry[] {
    const list = this.store.state.dictionary.filter((e: DictEntry) => e.builtin);
    const custom = this.store.state.dictionary.filter((e: DictEntry) => !e.builtin);
    return custom.concat(list);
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
      if (ipaNeedsNotationReview(entry.ipa)) {
        list.push(entry);
      }
    }
    list.sort((a: DictEntry, b: DictEntry) => a.word.localeCompare(b.word));
    return list;
  }

  private reasonLabel(entry: DictEntry): string {
    if (entry.meaning.trim().length === 0) {
      return this.t('No explanation', '缺少释义');
    }
    if (explanationNeedsWork(entry)) {
      return this.t('Chinese explanation', '释义为中文');
    }
    return this.t('Needs review', '待检查');
  }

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

  private categorizedEntries(): DictEntry[] {
    const all = this.entries();
    if (this.category === CATEGORY_ALL) {
      return all;
    }
    return all.filter((e: DictEntry) => this.categoryOf(e.word) === this.category);
  }

  private pageCount(): number {
    const total = this.categorizedEntries().length;
    return total === 0 ? 1 : Math.ceil(total / PAGE_SIZE);
  }

  private currentPage(): number {
    const last = this.pageCount() - 1;
    return this.page > last ? last : this.page;
  }

  private pageEntries(): DictEntry[] {
    const all = this.categorizedEntries();
    const start = this.currentPage() * PAGE_SIZE;
    return all.slice(start, start + PAGE_SIZE);
  }

  private setCategory(next: string): void {
    this.category = next;
    this.page = 0;
  }

  private goPage(delta: number): void {
    const next = this.currentPage() + delta;
    if (next < 0 || next >= this.pageCount()) {
      return;
    }
    this.page = next;
  }

  // 搜索词是否命中任何词条的拼写（只命中释义时不提示补词）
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
    for (const candidate of baseCandidates(q)) {
      const found = this.store.state.dictionary.find((e: DictEntry) => normWord(e.word) === candidate);
      if (found) {
        return found;
      }
    }
    return undefined;
  }

  private suggestionWord(): string {
    const base = this.suggestedBase();
    return base ? base.word : '';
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

  private startAdd(): void {
    this.mode = 'add';
    this.editingOriginal = '';
    this.formWord = '';
    this.formIpa = '';
    this.formPos = '';
    this.formMeaning = '';
    this.formExample = '';
  }
  private startEdit(entry: DictEntry): void {
    this.mode = 'edit';
    this.editingOriginal = entry.word;
    this.formWord = entry.word;
    this.formIpa = entry.ipa;
    this.formPos = entry.pos;
    this.formMeaning = entry.meaning;
    this.formExample = entry.example;
  }

  // 编辑内置词条时打开与缺失词条相同的查词弹窗，查询结果可直接覆盖该词条
  private openLookupForEdit(): void {
    const dialog = new CustomDialogController({
      builder: WordLookupDialog({
        initialWord: this.editingOriginal,
        editOriginal: this.editingOriginal,
        onSaved: () => {
          this.mode = 'list';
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

  private async save(): Promise<void> {
    if (this.formWord.trim().length === 0) {
      this.onToast(this.t('Word cannot be empty', '单词不能为空'));
      return;
    }
    if (this.mode === 'add') {
      const ok = await this.store.addWord(this.formWord, this.formIpa, this.formPos, this.formMeaning, this.formExample);
      if (!ok) {
        this.onToast(this.t('This word already exists', '该词条已存在'));
        return;
      }
      this.onToast(this.t('Word added', '词条已添加'));
    } else {
      const systemEdit = this.editingIsSystem();
      const ok = await this.store.updateWord(this.editingOriginal, this.formWord, this.formIpa, this.formPos,
        this.formMeaning, this.formExample);
      if (!ok) {
        this.onToast(this.t('Could not update this word', '无法更新该词条'));
        return;
      }
      if (this.cleanupMode) {
        await this.store.markCleanupDone(this.formWord);
        this.onToast(this.t('Saved and removed from the list', '已保存并移出列表'));
      } else if (systemEdit) {
        this.onToast(this.t('Saved as an editable copy', '已保存为可编辑副本'));
      } else {
        this.onToast(this.t('Word updated', '词条已更新'));
      }
    }
    this.mode = 'list';
    this.onChange();
  }

  private async remove(): Promise<void> {
    const hadCopy = this.editingHasCopy();
    const ok = await this.store.deleteWord(this.editingOriginal);
    if (!ok) {
      this.onToast(this.t('Built-in words cannot be deleted', '内置词条不能删除'));
      return;
    }
    this.mode = 'list';
    this.onToast(hadCopy
      ? this.t('Copy deleted, original restored', '已删除副本，恢复原词条')
      : this.t('Word deleted', '词条已删除'));
    this.onChange();
  }

  build() {
    Column() {
      Row() {
        Text(this.t('Back', '返回'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text(this.t('Dictionary', '词典'))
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
      Text(this.cleanupMode
        ? this.t('Words whose English explanation is empty or Chinese, or that are not in any of this user’s libraries. Saving an edit removes it from this list.',
          '列出英文释义为空或为中文的词，以及未加入当前用户任何词库的词。编辑保存后自动移出列表。')
        : (this.ipaMode
          ? this.t('Words whose UK IPA uses a non-standard symbol, such as a bare ɔ (Boston /ˈbɔstən/). These are left as-is because auto-normalizing could pick the wrong vowel; edit them by hand.',
            '这些词条的英式音标使用了不规范写法，例如裸 ɔ（Boston /ˈbɔstən/）。自动归一可能选错元音，因此保持原样，请人工修订。')
          : this.t('All entries can be edited. Editing a built-in word saves an editable copy; the original stays in the system and returns if the copy is deleted.',
            '所有词条都可以修改。修改内置词条会保存一份可编辑副本，系统原词条仍然保留；删除副本即可恢复。')))
        .fontSize(12)
        .fontColor(Palette.sub)
        .lineHeight(18)
        .width('100%')
        .padding({ left: 20, right: 20 })

      TextInput({ placeholder: this.t('Search word or meaning', '搜索单词或释义'), text: this.query })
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
          this.page = 0;
        })

      if (!this.cleanupMode && !this.ipaMode) {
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

      Row({ space: 8 }) {
        Text(this.cleanupMode
          ? this.t('Back to all words', '返回全部词条')
          : this.t(`Needs cleanup (${this.cleanupEntries().length})`, `待整理 (${this.cleanupEntries().length})`))
          .fontSize(12)
          .fontColor(this.cleanupMode ? Palette.onPrimary : Palette.primary)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .padding({ top: 9, bottom: 9 })
          .backgroundColor(this.cleanupMode ? Palette.primary : Palette.primarySoft)
          .borderRadius(10)
          .onClick(() => {
            this.cleanupMode = !this.cleanupMode;
            if (this.cleanupMode) {
              this.ipaMode = false;
            }
            this.query = '';
            this.category = CATEGORY_ALL;
            this.page = 0;
          })
        Text(this.ipaMode
          ? this.t('Back to all words', '返回全部词条')
          : this.t(`IPA to review (${this.ipaEntries().length})`, `音标待规范 (${this.ipaEntries().length})`))
          .fontSize(12)
          .fontColor(this.ipaMode ? Palette.onPrimary : Palette.primary)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .padding({ top: 9, bottom: 9 })
          .backgroundColor(this.ipaMode ? Palette.primary : Palette.primarySoft)
          .borderRadius(10)
          .onClick(() => {
            this.ipaMode = !this.ipaMode;
            if (this.ipaMode) {
              this.cleanupMode = false;
            }
            this.query = '';
            this.category = CATEGORY_ALL;
            this.page = 0;
          })
      }
      .margin({ left: 20, right: 20 })

      if (!this.cleanupMode && !this.ipaMode) {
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
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .padding({ left: 20, right: 20 })
        .margin({ top: 8, bottom: 4 })
      }

      if (!this.spellingMatched() && this.suggestionWord().length > 0) {
        Column({ space: 8 }) {
          Text(this.t(`“${this.query.trim()}” is not in the dictionary.`,
            `词库中没有 “${this.query.trim()}”。`))
            .fontSize(13)
            .fontColor(Palette.ink)
            .width('100%')
          Text(this.t(`Did you mean “${this.suggestionWord()}”?`,
            `您是不是要找 “${this.suggestionWord()}”？`))
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
          Row({ space: 8 }) {
            Text(this.t(`Open ${this.suggestionWord()}`, `打开 ${this.suggestionWord()}`))
              .fontSize(12)
              .fontColor(Palette.primary)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor(Palette.primarySoft)
              .borderRadius(8)
              .onClick(() => this.onOpenWord(this.suggestionWord()))
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
        .margin({ left: 20, right: 20 })
      }

      if (this.categorizedEntries().length === 0) {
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
        `${this.entries().length} entries · page ${this.currentPage() + 1}/${this.pageCount()}`,
        `共 ${this.entries().length} 个词条 · 第 ${this.currentPage() + 1}/${this.pageCount()} 页`))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
        .padding({ left: 20, right: 20 })

      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.pageEntries(), (entry: DictEntry) => {
            Column({ space: 4 }) {
              Row({ space: 8 }) {
                Text(entry.word)
                  .fontSize(17)
                  .fontColor(Palette.primary)
                  .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                  .onClick(() => this.onOpenWord(entry.word))
                if (ipaFor(entry, this.store.settings().ipaAccent).length > 0) {
                  Text(ipaFor(entry, this.store.settings().ipaAccent))
                    .fontSize(12)
                    .fontColor(Palette.sub)
                }
                if (entry.pos.length > 0) {
                  Text(entry.pos)
                    .fontSize(11)
                    .fontColor(Palette.primary)
                }
                Blank()
                if (this.cleanupMode) {
                  Tag({ label: this.reasonLabel(entry) })
                  Text(this.t('Edit', '编辑'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startEdit(entry))
                } else if (this.ipaMode) {
                  Tag({ label: this.t('IPA to review', '音标待规范') })
                  Text(this.t('Edit', '编辑'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startEdit(entry))
                } else if (entry.origin !== undefined && entry.origin.length > 0) {
                  Tag({ label: this.t('Edited', '已修改') })
                  Text(this.t('Edit', '编辑'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startEdit(entry))
                } else if (entry.builtin) {
                  Tag({ label: this.t('Built-in', '内置') })
                  Text(this.t('Edit', '编辑'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startEdit(entry))
                } else {
                  Tag({ label: this.t('User added', '用户添加'), bg: Palette.successSoft, fg: Palette.success })
                  Text(this.t('Edit', '编辑'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startEdit(entry))
                }
                SpeakerButton({
                  canPlay: !this.audioBusy,
                  diameter: 28,
                  onTap: () => TtsService.get().speak(entry.word)
                })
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
          }, (entry: DictEntry) => entry.word)
        }
        .padding({ left: 20, right: 20, bottom: 24 })
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Row({ space: 16 }) {
        Text(this.t('‹ Previous', '‹ 上一页'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .opacity(this.currentPage() > 0 ? 1 : 0.35)
          .padding({ top: 8, bottom: 8 })
          .onClick(() => this.goPage(-1))
        Text(`${this.currentPage() + 1} / ${this.pageCount()}`)
          .fontSize(12)
          .fontColor(Palette.sub)
        Text(this.t('Next ›', '下一页 ›'))
          .fontSize(12)
          .fontColor(Palette.primary)
          .opacity(this.currentPage() < this.pageCount() - 1 ? 1 : 0.35)
          .padding({ top: 8, bottom: 8 })
          .onClick(() => this.goPage(1))
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      // 页码导航单独上移，留出约 1.5 倍字号的高度，避开系统交互区
      .padding({ top: 6, bottom: 18 })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  formView() {
    Scroll() {
      Column({ space: 12 }) {
        Text(this.mode === 'add' ? 'Add a word' : 'Edit word')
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

        if (this.mode === 'edit' && this.editingIsSystem()) {
          AppButton({
            label: this.t('Look up online & overwrite', '在线查询并覆盖'),
            bg: Palette.primarySoft,
            fg: Palette.primary,
            onTap: () => {
              this.openLookupForEdit();
            }
          })
        }

        Text(this.t('Word', '单词'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: this.t('apple', 'apple'), text: this.formWord })
          .constraintSize({ minHeight: 46 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formWord = value;
          })

        Text(this.t('IPA', '音标'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: '/ˈæpl/', text: this.formIpa })
          .constraintSize({ minHeight: 46 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formIpa = value;
          })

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

        Text(this.t('English meaning', '英文释义'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: 'a round fruit with red or green skin', text: this.formMeaning })
          .constraintSize({ minHeight: 46 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formMeaning = value;
          })

        Text(this.t('Example sentence', '例句'))
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: 'I eat an apple every day.', text: this.formExample })
          .constraintSize({ minHeight: 46 })
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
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
            this.mode = 'list';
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
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }
}
