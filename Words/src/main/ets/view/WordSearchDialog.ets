import { common } from '@kit.AbilityKit';
import { AppStore } from '../data/AppStore';
import { findEntry } from '../logic/Scheduler';
import { displayIpa } from '../data/PhonemeData';
import { OnlineLookup } from '../service/OnlineLookup';
import { AudioFacade } from '../service/AudioFacade';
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
import { accentOf, accentTagOf, normWord } from '../model/Models';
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
  // 编辑词条：密码验证通过后交给外层打开录入表单
  onEditWord: (word: string) => void = () => {};
  onToast: (message: string) => void = () => {};
  // 由父组件持有的 controller 关闭弹窗：@CustomDialog 注入的 controller 在这里不可用，
  // 原先的 ✕ 与「关闭」按钮点了没反应就是这个原因
  onClosed: () => void = () => {};
  // 外部带入的查询词（记录页把搜索框内容带进来），非空时直接出结果
  initialQuery: string = '';

  @StorageProp('audioBusy') audioBusy: boolean = false;
  @State query: string = '';
  @State hits: SearchHit[] = [];
  @State searching: boolean = false;
  // 已经问过在线（用于区分「还没查」与「查了没有」）
  @State asked: boolean = false;
  // 待验证的编辑目标：非空时显示密码栏
  @State pinForWord: string = '';
  @State pinText: string = '';
  @State pinError: string = '';
  // 本次打开弹窗内已验证过一次密码，后续编辑不再重复问
  @State unlocked: boolean = false;
  private timer: number = -1;
  // 每次查询与每次关闭都自增，回包不匹配就丢弃
  private token: number = 0;
  // 在线查词是否可用：关闭时只查本机词库，结果行也不显示「补全 / 编辑」。
  // 每次使用时求值，不在首帧固化：切到「仅本地功能」后不必重进页面
  private onlineAvailable(): boolean {
    return OnlineLookup.available();
  }

  aboutToAppear(): void {
    this.reset();
    // 带着查询词进来时直接出结果，不必再敲一次
    if (this.initialQuery.trim().length > 0) {
      this.query = this.initialQuery;
      this.search();
    }
  }

  aboutToDisappear(): void {
    this.cancelTimer();
    this.token += 1;
  }

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  // 这个单词会放音频文件还是交给 TTS：用于给播放按钮描边
  private wordSource(word: string): string {
    const context = this.getUIContext().getHostContext() as common.Context;
    return AudioFacade.wordAudioSource(context, word, this.store.settings().ipaAccent);
  }

  private reset(): void {
    this.cancelTimer();
    this.token += 1;
    this.query = '';
    this.hits = [];
    this.searching = false;
    this.asked = false;
    this.pinForWord = '';
    this.pinText = '';
    this.pinError = '';
    this.unlocked = false;
  }

  // 编辑词条前先验家长密码；同一次打开弹窗里验过一次就不再问
  private requestEdit(word: string): void {
    if (this.unlocked) {
      this.onEditWord(word);
      return;
    }
    this.pinForWord = word;
    this.pinText = '';
    this.pinError = '';
  }

  private confirmEditPin(): void {
    if (!this.store.verifyPin(this.pinText)) {
      this.pinError = this.t('Wrong PIN. Try again.', '密码错误，请重试。');
      return;
    }
    this.unlocked = true;
    const word = this.pinForWord;
    this.pinForWord = '';
    this.pinText = '';
    this.pinError = '';
    if (word.length > 0) {
      this.onEditWord(word);
    }
  }

  private cancelEditPin(): void {
    this.pinForWord = '';
    this.pinText = '';
    this.pinError = '';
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
    // 先查本机词库（我的词条 + 系统词典），有完全一致的词条就不再联网
    const local = localSearch(this.store.state.dictionary, text, LOCAL_LIMIT);
    this.hits = local;
    if (this.hasExact(local, text) || !this.onlineAvailable()) {
      this.searching = false;
      this.asked = local.length === 0;
      return;
    }
    // 没有完全一致的词条且在线查词开着：本地结果先显示，再补一次在线查询
    this.searching = true;
    const settings = this.store.settings();
    const result = await OnlineLookup.fetch(text, settings.lookupSource, settings.lookupUrl, settings.lookupHosts);
    if (mine !== this.token) {
      return;
    }
    this.searching = false;
    this.asked = this.hits.length === 0;
    if (result === null) {
      return;
    }
    const online = hitFromOnline(result);
    const next: SearchHit[] = [];
    let replaced = false;
    for (const item of this.hits) {
      if (normWord(item.word) === normWord(online.word)) {
        next.push(online);
        replaced = true;
      } else {
        next.push(item);
      }
    }
    if (!replaced) {
      next.push(online);
    }
    this.hits = next;
    // 无结果不弹 toast：列表位置的提示已经说明一切，两者同时出现只是噪声
  }

  // 本地结果里是否有与输入完全一致的词条（不只是前缀或包含匹配）
  private hasExact(hits: SearchHit[], text: string): boolean {
    const q = normWord(text);
    for (const hit of hits) {
      if (normWord(hit.word) === q) {
        return true;
      }
    }
    return false;
  }

  // 本地命中但缺音标或缺释义：补问一次在线并就地替换
  private async complete(hit: SearchHit): Promise<void> {
    // 在线查词关闭时没有补全来源
    if (!this.onlineAvailable() || this.searching) {
      return;
    }
    this.token += 1;
    const mine = this.token;
    this.searching = true;
    const settings = this.store.settings();
    const result = await OnlineLookup.fetch(hit.word, settings.lookupSource, settings.lookupUrl, settings.lookupHosts);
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
    AudioFacade.playWord(this.getUIContext().getHostContext() as common.Context, word,
      this.store.settings().ipaAccent);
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
            this.onClosed();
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
          // 带着查询词进来时结果已经在跑，不再抢焦点弹键盘挡结果
          if (this.initialQuery.trim().length > 0) {
            return;
          }
          setTimeout(() => {
            try {
              this.getUIContext().getFocusController().requestFocus(INPUT_ID);
            } catch (error) {
            }
          }, 100);
        })

      Text(this.onlineAvailable()
        ? this.t('Your words first, then the system dictionary, then online.',
          '先查我的词条，再查系统词典，最后查在线。')
        : this.t('Your words first, then the system dictionary.',
          '先查我的词条，再查系统词典。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')

      if (this.hits.length > 0) {
        List({ space: 8 }) {
          ForEach(this.hits, (hit: SearchHit) => {
            this.hitRow(hit)
          }, (hit: SearchHit) => `${hit.source}_${hit.word}`)
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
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
        Text(this.onlineAvailable()
          ? this.t('Nothing found in your words, the dictionary, or online. If it should exist, check the lookup URL in Settings.',
            '你的词条、系统词典与在线都没有找到；如果应该能查到，请检查设置里的查词地址。')
          : this.t('Nothing found in your words or the built-in dictionary.',
            '你的词条与系统词典里都没有找到。'))
          .fontSize(13)
          .fontColor(Palette.sub)
          .lineHeight(19)
          .width('100%')
          .padding({ top: 20, bottom: 20 })
      }

      // 密码栏放在列表下方：验证的是「编辑这个动作」，不遮挡结果
      if (this.pinForWord.length > 0) {
        Column({ space: 8 }) {
          Text(this.t(`Parent PIN is required to edit \u201c${this.pinForWord}\u201d.`,
            `编辑“${this.pinForWord}”需要家长密码。`))
            .fontSize(12)
            .fontColor(Palette.sub)
            .width('100%')
          Row({ space: 8 }) {
            TextInput({ placeholder: this.t('4-digit PIN', '4 位数字密码'), text: this.pinText })
              .type(InputType.NUMBER_PASSWORD)
              .maxLength(4)
              .layoutWeight(1)
              .constraintSize({ minHeight: 40 })
              .borderRadius(10)
              .backgroundColor(Palette.surface)
              .padding({ left: 12, right: 12 })
              .onChange((value: string) => {
                this.pinText = value;
                this.pinError = '';
              })
            Text(this.t('Unlock', '解锁'))
              .fontSize(12)
              .fontColor(Palette.onPrimary)
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .backgroundColor(Palette.primary)
              .borderRadius(10)
              .onClick(() => this.confirmEditPin())
            Text(this.t('Cancel', '取消'))
              .fontSize(12)
              .fontColor(Palette.sub)
              .padding({ left: 8, right: 8, top: 11, bottom: 11 })
              .onClick(() => this.cancelEditPin())
          }
          .width('100%')
          if (this.pinError.length > 0) {
            Text(this.pinError)
              .fontSize(11)
              .fontColor(Palette.danger)
              .width('100%')
          }
        }
        .width('100%')
        .padding(12)
        .backgroundColor(Palette.surface)
        .borderRadius(12)
      }

      AppButton({
        label: this.t('Close', '关闭'),
        bg: Palette.surface,
        fg: Palette.primary,
        onTap: () => {
          this.token += 1;
          this.onClosed();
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
          if (hit.ipa.length > 0 || hit.ipaUs.length > 0) {
            Row({ space: 3 }) {
              Text(displayIpa(hit.ipaUs.length > 0 ? hit.ipaUs : hit.ipa))
                .fontSize(12)
                .fontColor(Palette.sub)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              // 这一行音标是美式还是英式
              Text(accentTagOf(hit.ipaUs.length > 0 ? 'us' : 'uk'))
                .fontSize(10)
                .fontColor(Palette.sub)
            }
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

      if (this.onlineAvailable() && needsLookup(hit) && hit.source !== SEARCH_ONLINE) {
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
        source: this.wordSource(hit.word),
        accent: accentOf(this.store.settings().ipaAccent),
        playKey: AudioFacade.playKeyWord(hit.word, this.store.settings().ipaAccent),
        onTap: () => this.speak(hit.word)
      })
      // 只有已在词库里的词才能编辑；在线未入库的结果走右侧的「+」
      if (this.onlineAvailable() && this.alreadyLocal(hit.word)) {
        Text(this.t('Edit', '编辑'))
          .fontSize(11)
          .fontColor(Palette.primary)
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .backgroundColor(Palette.primarySoft)
          .borderRadius(8)
          .onClick(() => this.requestEdit(hit.word))
      }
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
