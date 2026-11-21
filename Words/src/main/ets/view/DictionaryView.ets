import { AppStore } from '../data/AppStore';
import { DictEntry, normWord } from '../model/Models';
import { TtsService } from '../service/TtsService';
import { AppButton, Palette, Tag } from '../common/Ui';

@Component
export struct DictionaryView {
  store: AppStore = AppStore.get();
  @Prop revision: number = 0;
  onBack: () => void = () => {};
  onOpenWord: (word: string) => void = () => {};
  onChange: () => void = () => {};
  onToast: (message: string) => void = () => {};

  @State query: string = '';
  @State mode: string = 'list';
  @State formWord: string = '';
  @State formIpa: string = '';
  @State formPos: string = '';
  @State formMeaning: string = '';
  @State formExample: string = '';
  @State editingOriginal: string = '';

  private entries(): DictEntry[] {
    const q = normWord(this.query);
    let list = this.store.state.dictionary.filter((e: DictEntry) => e.builtin);
    const custom = this.store.state.dictionary.filter((e: DictEntry) => !e.builtin);
    list = custom.concat(list);
    if (q.length === 0) {
      return list;
    }
    return list.filter((e: DictEntry) =>
      normWord(e.word).includes(q) || e.meaning.toLowerCase().includes(q));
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
        this.onToast('Could not update this word');
        return;
      }
      this.onToast('Word updated');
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
        Text('Back')
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.onBack())
        Blank()
        Text('Dictionary')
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
      Text('Built-in entries are read-only. Add a word when a library reports a missing word.')
        .fontSize(12)
        .fontColor(Palette.sub)
        .lineHeight(18)
        .width('100%')
        .padding({ left: 20, right: 20 })

      TextInput({ placeholder: 'Search word or meaning', text: this.query })
        .height(44)
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .margin({ left: 20, right: 20 })
        .onChange((value: string) => {
          this.query = value;
        })

      Column() {
        AppButton({
          label: 'Add a word',
          onTap: () => this.startAdd()
        })
      }
      .margin({ left: 20, right: 20 })

      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.entries(), (entry: DictEntry) => {
            Column({ space: 4 }) {
              Row({ space: 8 }) {
                Text(entry.word)
                  .fontSize(17)
                  .fontColor(Palette.primary)
                  .decoration({ type: TextDecorationType.Underline, color: Palette.primary })
                  .onClick(() => this.onOpenWord(entry.word))
                if (entry.ipa.length > 0) {
                  Text(entry.ipa)
                    .fontSize(12)
                    .fontColor(Palette.sub)
                }
                if (entry.pos.length > 0) {
                  Text(entry.pos)
                    .fontSize(11)
                    .fontColor(Palette.primary)
                }
                Blank()
                if (entry.builtin) {
                  Tag({ label: 'Built-in' })
                } else {
                  Text('Edit')
                    .fontSize(12)
                    .fontColor(Palette.primary)
                    .onClick(() => this.startEdit(entry))
                }
                Text('Listen')
                  .fontSize(11)
                  .fontColor(Palette.primary)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(Palette.primarySoft)
                  .borderRadius(8)
                  .onClick(() => TtsService.get().speak(entry.word))
              }
              .width('100%')
              Text(entry.meaning)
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

        Text('Word')
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: 'apple', text: this.formWord })
          .height(46)
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formWord = value;
          })

        Text('IPA')
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: '/ˈæpl/', text: this.formIpa })
          .height(46)
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formIpa = value;
          })

        Text('Part of speech')
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: 'n.', text: this.formPos })
          .height(46)
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formPos = value;
          })

        Text('English meaning')
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: 'a round fruit with red or green skin', text: this.formMeaning })
          .height(46)
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formMeaning = value;
          })

        Text('Example sentence')
          .fontSize(12)
          .fontColor(Palette.sub)
          .width('100%')
        TextInput({ placeholder: 'I eat an apple every day.', text: this.formExample })
          .height(46)
          .borderRadius(12)
          .backgroundColor(Palette.surface)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.formExample = value;
          })

        AppButton({
          label: 'Save',
          onTap: () => {
            this.save();
          }
        })
        AppButton({
          label: 'Cancel',
          bg: Palette.primarySoft,
          fg: Palette.primary,
          onTap: () => {
            this.mode = 'list';
          }
        })
        if (this.mode === 'edit') {
          AppButton({
            label: 'Delete this word',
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
