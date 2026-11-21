import { AppStore } from '../data/AppStore';
import { DictEntry, ipaFor, meaningText, normWord } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { FileService } from '../service/FileService';
import { common } from '@kit.AbilityKit';
import { AppButton, Palette, Tag } from '../common/Ui';
import { tr } from '../common/I18n';
import { baseCandidates, derivedIpa } from '../logic/WordForms';
import {
  CLEANUP_NONE,
  cleanupReason,
  explanationNeedsWork
} from '../logic/DictionaryCleanup';

const VISIBLE_LIMIT: number = 100;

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
  @State formWord: string = '';
  @State formIpa: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formExample: string = '';
  @State editingOriginal: string = '';

  private entries(): DictEntry[] {
    const q = normWord(this.query);
    let list = this.cleanupMode ? this.cleanupEntries() : this.allEntries();
    if (q.length === 0) {
      return list;
    }
    return list.filter((e: DictEntry) =>
      normWord(e.word).includes(q) || e.meaning.toLowerCase().includes(q) ||
      e.meaningCn.toLowerCase().includes(q));
  }

  private allEntries(): DictEntry[] {
    const list = this.store.state.dictionary.filter((e: DictEntry) => e.builtin);
    const custom = this.store.state.dictionary.filter((e: DictEntry) => !e.builtin);
    return custom.concat(list);
  }

  private libraryKeys(): Set<string> {
    const keys = new Set<string>();
    const child = this.store.activeChild();
    if (!child) {
      return keys;
    }
    for (const library of this.store.state.libraries) {
      if (library.childId !== child.id) {
        continue;
      }
      for (const unit of library.units) {
        for (const word of unit.words) {
          keys.add(normWord(word));
        }
      }
    }
    return keys;
  }

  // 释义为空 / 为中文，或未加入当前孩子任何词库；编辑确认过的词不再出现
  private cleanupEntries(): DictEntry[] {
    const hasChild = this.store.activeChild() !== undefined;
    const included = this.libraryKeys();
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
      const inLibrary = !hasChild || included.has(key);
      if (cleanupReason(entry, inLibrary) === CLEANUP_NONE) {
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

  private reasonLabel(entry: DictEntry): string {
    if (entry.meaning.trim().length === 0) {
      return this.t('No explanation', '缺少释义');
    }
    if (explanationNeedsWork(entry)) {
      return this.t('Chinese explanation', '释义为中文');
    }
    return this.t('Not in libraries', '未加入词库');
  }

  private canDeleteEditing(): boolean {
    const entry = this.store.state.dictionary.find((e: DictEntry) =>
      normWord(e.word) === normWord(this.editingOriginal));
    return entry !== undefined && !entry.builtin;
  }

  // 系统词库有数千条，列表只渲染前一部分，避免一次性创建大量组件
  private visibleEntries(): DictEntry[] {
    const all = this.entries();
    return all.length > VISIBLE_LIMIT ? all.slice(0, VISIBLE_LIMIT) : all;
  }

  // 搜索词是否命中任何词条的拼写（只命中释义时不提示补词）
  private spellingMatched(): boolean {
    const q = normWord(this.query);
    if (q.length === 0) {
      return true;
    }
    return this.store.state.dictionary.some((e: DictEntry) => normWord(e.word).includes(q));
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

  private async addSuggested(): Promise<void> {
    const base = this.suggestedBase();
    const typed = this.query.trim();
    if (!base || typed.length === 0) {
      return;
    }
    const ok = await this.store.addDerivedWord(typed, derivedIpa(base, typed, 'uk'),
      derivedIpa(base, typed, 'us'), base);
    if (!ok) {
      this.onToast(this.t('This word already exists', '该词条已存在'));
      return;
    }
    this.onToast(this.t('Word added', '词条已添加'));
    this.onChange();
  }

  private async exportCsv(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const ok = await FileService.saveText(context, 'memorize-dictionary.csv', this.store.exportDictionaryCsv());
      this.onToast(ok ? this.t('Dictionary exported', '词库已导出') : this.t('Export cancelled', '已取消导出'));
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

  private async save(): Promise<void> {
    if (this.formWord.trim().length === 0) {
      this.onToast('Word cannot be empty');
      return;
    }
    if (this.mode === 'add') {
      const ok = await this.store.addWord(this.formWord, this.formIpa, this.formPos, this.formMeaning, this.formExample);
      if (!ok) {
        this.onToast('This word already exists');
        return;
      }
      this.onToast('Word added');
    } else {
      const ok = await this.store.updateWord(this.editingOriginal, this.formWord, this.formIpa, this.formPos,
        this.formMeaning, this.formExample);
      if (!ok) {
        this.onToast(this.t('Could not update this word', '无法更新该词条'));
        return;
      }
      if (this.cleanupMode) {
        await this.store.markCleanupDone(this.formWord);
        this.onToast(this.t('Saved and removed from the list', '已保存并移出列表'));
      } else {
        this.onToast('Word updated');
      }
    }
    this.mode = 'list';
    this.onChange();
  }

  private async remove(): Promise<void> {
    const ok = await this.store.deleteWord(this.editingOriginal);
    if (!ok) {
      this.onToast('Built-in words cannot be deleted');
      return;
    }
    this.mode = 'list';
    this.onToast('Word deleted');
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
        ? this.t('Words whose English explanation is empty or Chinese, or that are not in any of this learner’s libraries. Saving an edit removes it from this list.',
          '列出英文释义为空或为中文的词，以及未加入当前孩子任何词库的词。编辑保存后自动移出列表。')
        : this.t('Built-in entries are read-only. Add a word when a library reports a missing word.',
          '内置词条只读。词库提示缺词时可以在这里添加。'))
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
        })

      if (!this.cleanupMode) {
        Column() {
          AppButton({
            label: this.t('Add a word', '添加词条'),
            onTap: () => this.startAdd()
          })
        }
        .margin({ left: 20, right: 20 })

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

      Column() {
        Text(this.cleanupMode
          ? this.t('Back to all words', '返回全部词条')
          : this.t(`Needs cleanup (${this.cleanupEntries().length})`, `待整理 (${this.cleanupEntries().length})`))
          .fontSize(12)
          .fontColor(this.cleanupMode ? Palette.onPrimary : Palette.primary)
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 9, bottom: 9 })
          .backgroundColor(this.cleanupMode ? Palette.primary : Palette.primarySoft)
          .borderRadius(10)
          .onClick(() => {
            this.cleanupMode = !this.cleanupMode;
            this.query = '';
          })
      }
      .margin({ left: 20, right: 20 })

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
            Text(this.t(`Add “${this.query.trim()}”`, `添加 “${this.query.trim()}”`))
              .fontSize(12)
              .fontColor(Palette.onPrimary)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor(Palette.primary)
              .borderRadius(8)
              .onClick(() => {
                this.addSuggested();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
        .margin({ left: 20, right: 20 })
      }

      Text(this.cleanupMode
        ? this.t(`Showing ${this.visibleEntries().length} of ${this.entries().length} words to clean up.`,
          `共 ${this.entries().length} 个待整理词条，当前显示 ${this.visibleEntries().length} 个。`)
        : this.t(`Showing ${this.visibleEntries().length} of ${this.entries().length} entries. Search to see more.`,
          `共 ${this.entries().length} 个词条，当前显示 ${this.visibleEntries().length} 个，输入关键词可查看其余词条。`))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')
        .padding({ left: 20, right: 20 })

      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.visibleEntries(), (entry: DictEntry) => {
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
                } else if (entry.builtin) {
                  Tag({ label: this.t('Built-in', '内置') })
                } else {
                  Text(this.t('Edit', '编辑'))
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startEdit(entry))
                }
                Text(this.t('Listen', '听发音'))
                  .fontSize(11)
                  .fontColor(this.audioBusy ? Palette.sub : Palette.primary)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(this.audioBusy ? Palette.chipBg : Palette.primarySoft)
                  .borderRadius(8)
                  .onClick(() => {
                    if (!this.audioBusy) {
                      TtsService.get().speak(entry.word);
                    }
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
            label: this.t('Delete this word', '删除这个词条'),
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
