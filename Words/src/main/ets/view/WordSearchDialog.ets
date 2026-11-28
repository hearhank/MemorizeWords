import { AppStore } from '../data/AppStore';
import { findEntry } from '../logic/Scheduler';
import { LookupService } from '../service/LookupService';
import { TtsService } from '../service/TtsService';
import {
  SEARCH_ONLINE,
  SEARCH_SYSTEM,
  SEARCH_USER,
  SearchHit,
  canAddDirectly,
  hitFromOnline,
  localSearch,
  needsLookup
} from '../logic/WordSearch';
import { AppButton, Palette, SpeakerButton } from '../common/Ui';
import { tr } from '../common/I18n';

const SEARCH_DEBOUNCE_MS = 400;
const LOCAL_LIMIT = 12;
const INPUT_ID = 'wordSearchInput';

@CustomDialog
export struct WordSearchDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  // 点结果行：交给记录页打开该词的卡片
  onPick: (word: string) => void = () => {};
  // 在线结果信息不全时，交给外层打开录入弹窗
  onManualAdd: (word: string) => void = () => {};
  onToast: (message: string) => void = () => {};

  @StorageProp('audioBusy') audioBusy: boolean = false;
  @State query: string = '';
  @State hits: SearchHit[] = [];
  @State searching: boolean = false;
  // 已经问过在线（用于区分「还没查」与「查了没有」）
  @State asked: boolean = false;
  private timer: number = -1;
  // 每次查询与每次关闭都自增，回包不匹配就丢弃
  private token: number = 0;

  aboutToAppear(): void {
    this.reset();
  }

  aboutToDisappear(): void {
    this.cancelTimer();
    this.token += 1;
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private reset(): void {
    this.cancelTimer();
    this.token += 1;
    this.query = '';
    this.hits = [];
    this.searching = false;
    this.asked = false;
  }

  private cancelTimer(): void {
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private schedule(text: string): void {
    this.cancelTimer();
    this.query = text;
    this.asked = false;
    if (text.trim().length === 0) {
      this.token += 1;
      this.hits = [];
      this.searching = false;
      return;
    }
    this.timer = setTimeout(() => {
      this.timer = -1;
      this.search();
    }, SEARCH_DEBOUNCE_MS);
  }

  private async search(): Promise<void> {
    const text = this.query.trim();
    if (text.length === 0) {
      return;
    }
    this.token += 1;
    const mine = this.token;
    // 本地命中即停，不联网
    const local = localSearch(this.store.state.dictionary, text, LOCAL_LIMIT);
    if (local.length > 0) {
      this.hits = local;
      this.searching = false;
      this.asked = false;
      return;
    }
    this.hits = [];
    this.searching = true;
    const settings = this.store.settings();
    const result = await LookupService.fetchWord(text, settings.lookupUrl, settings.lookupHosts);
    if (mine !== this.token) {
      return;
    }
    this.searching = false;
    this.asked = true;
    if (result !== null) {
      this.hits = [hitFromOnline(result)];
      return;
    }
    this.onToast(this.t('Nothing found in your words, the dictionary, or online',
      '你的词条、系统词典与在线都没有找到'));
  }

  // 本地命中但缺音标或缺释义：补问一次在线并就地替换
  private async complete(hit: SearchHit): Promise<void> {
    if (this.searching) {
      return;
    }
    this.token += 1;
    const mine = this.token;
    this.searching = true;
    const settings = this.store.settings();
    const result = await LookupService.fetchWord(hit.word, settings.lookupUrl, settings.lookupHosts);
    if (mine !== this.token) {
      return;
    }
    this.searching = false;
    if (result === null) {
      this.onToast(this.t('Could not search online. Check the lookup URL in Settings.',
        '在线查询失败，请检查设置里的查词地址。'));
      return;
    }
    const online = hitFromOnline(result);
    const next: SearchHit[] = [];
    for (const item of this.hits) {
      next.push(item.word === hit.word ? online : item);
    }
    this.hits = next;
  }

  private alreadyLocal(word: string): boolean {
    return findEntry(this.store.state, word) !== undefined;
  }

  private async add(hit: SearchHit): Promise<void> {
    if (this.alreadyLocal(hit.word)) {
      this.onToast(this.t('This word is already in your dictionary', '这个词已经在词库里了'));
      return;
    }
    if (!canAddDirectly(hit)) {
      this.onManualAdd(hit.word);
      return;
    }
    const ok = await this.store.addWord(hit.word, hit.ipa, hit.pos, hit.meaning, hit.example,
      hit.meaningCn, hit.ipaUs);
    this.onToast(ok
      ? this.t('Added to my words', '已加入词库')
      : this.t('Could not add this word', '无法加入词库'));
    if (ok) {
      const next: SearchHit[] = [];
      for (const item of this.hits) {
        if (item.word === hit.word) {
          const copy: SearchHit = {
            source: SEARCH_USER, system: false, word: item.word, ipa: item.ipa, ipaUs: item.ipaUs,
            pos: item.pos, meaning: item.meaning, meaningCn: item.meaningCn, example: item.example
          };
          next.push(copy);
        } else {
          next.push(item);
        }
      }
      this.hits = next;
    }
  }

  private sourceLabel(hit: SearchHit): string {
    if (hit.source === SEARCH_ONLINE) {
      return this.t('Online', '在线');
    }
    if (hit.source === SEARCH_SYSTEM) {
      return this.t('System', '系统词典');
    }
    return this.t('Mine', '我的词条');
  }

  private speak(word: string): void {
    if (this.audioBusy) {
      return;
    }
    TtsService.get().speak(word);
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        Text(this.t('Search', '搜索'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(Palette.ink)
        Blank()
        Text('✕')
          .fontSize(18)
          .fontColor(Palette.sub)
          .padding({ left: 8, right: 8 })
          .onClick(() => {
            this.token += 1;
            if (this.controller) {
              this.controller.close();
            }
          })
      }
      .width('100%')

      TextInput({ placeholder: this.t('Search words or phrases', '搜索单词或短语'), text: this.query })
        .id(INPUT_ID)
        .fontSize(16)
        .constraintSize({ minHeight: 46 })
        .borderRadius(12)
        .backgroundColor(Palette.surface)
        .padding({ left: 14, right: 14 })
        .onChange((value: string) => {
          this.schedule(value);
        })
        .onAppear(() => {
          setTimeout(() => {
            try {
              this.getUIContext().getFocusController().requestFocus(INPUT_ID);
            } catch (error) {
            }
          }, 100);
        })

      Text(this.t('Your words first, then the system dictionary, then online.',
        '先查我的词条，再查系统词典，最后查在线。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')

      if (this.hits.length > 0) {
        List({ space: 8 }) {
          ForEach(this.hits, (hit: SearchHit) => {
            this.hitRow(hit)
          }, (hit: SearchHit) => `${hit.source}_${hit.word}`)
        }
        .width('100%')
        .height(320)
        .scrollBar(BarState.Auto)
      } else if (this.searching) {
        Text(this.t('Searching…', '正在查询…'))
          .fontSize(13)
          .fontColor(Palette.sub)
          .width('100%')
          .padding({ top: 20, bottom: 20 })
      } else if (this.asked) {
        Text(this.t('Nothing found in your words, the dictionary, or online',
          '你的词条、系统词典与在线都没有找到'))
          .fontSize(13)
          .fontColor(Palette.sub)
          .width('100%')
          .padding({ top: 20, bottom: 20 })
      }

      AppButton({
        label: this.t('Close', '关闭'),
        bg: Palette.surface,
        fg: Palette.primary,
        onTap: () => {
          this.token += 1;
          if (this.controller) {
            this.controller.close();
          }
        }
      })
    }
    .width('92%')
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(16)
  }

  @Builder
  hitRow(hit: SearchHit) {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Text(hit.word)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (hit.ipa.length > 0) {
            Text(hit.ipa)
              .fontSize(12)
              .fontColor(Palette.sub)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Text(this.sourceLabel(hit))
            .fontSize(10)
            .fontColor(Palette.primary)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(Palette.primarySoft)
            .borderRadius(6)
        }
        .width('100%')

        Text(hit.meaningCn.length > 0 ? hit.meaningCn : hit.meaning)
          .fontSize(12)
          .fontColor(Palette.sub)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => this.onPick(hit.word))

      if (needsLookup(hit) && hit.source !== SEARCH_ONLINE) {
        Text(this.t('Fill', '补全'))
          .fontSize(11)
          .fontColor(Palette.primary)
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(8)
          .onClick(() => {
            this.complete(hit);
          })
      }
      SpeakerButton({
        canPlay: !this.audioBusy,
        diameter: 32,
        onTap: () => this.speak(hit.word)
      })
      if (hit.source === SEARCH_ONLINE && !this.alreadyLocal(hit.word)) {
        Text('+')
          .fontSize(18)
          .fontColor(Palette.primary)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(8)
          .onClick(() => {
            this.add(hit);
          })
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(Palette.surface)
    .borderRadius(12)
  }
}
