import { phonemeTypeBgFor, phonemeTypeColorFor } from '../data/PhonemeData';
import { Palette } from '../common/Ui';

// 常用符号：只占一行，最后一个位置留给「更多」
const EXTRA_COMMON: string[] = ['/', 'ˈ', 'ˌ', ' ', ';'];
// 其余符号默认隐藏，点「更多」才展开，选中一个后自动收起
const EXTRA_MORE: string[] = ['ː', '-', '.', ','];

// 键盘每行 6 列，格子高度与间距用于按行数算网格高度
const GRID_COLS: number = 6;
const KEY_HEIGHT: number = 34;
const KEY_GAP: number = 6;

// 一组键盘按键：标题、当前口音下的符号与配色，每次渲染按 this.accent 现算
interface IpaGroup {
  title: string;
  symbols: string[];
  textColor: string;
  bgColor: string;
}

// 一个发音位置：同一个音在英式、美式下各自的写法，切换口音时只换符号，位置不动
interface IpaSlot {
  uk: string;
  us: string;
}

// 单元音：K.K. 省长音符号，ɜː 记作 ɝ，ʊ 记作 ᴜ，e 记作 ɛ
const MONO_SLOTS: IpaSlot[] = [
  { uk: 'iː', us: 'i' },
  { uk: 'ɪ', us: 'ɪ' },
  { uk: 'e', us: 'ɛ' },
  { uk: 'æ', us: 'æ' },
  { uk: 'ɑː', us: 'ɑ' },
  { uk: 'ɔː', us: 'ɔ' },
  { uk: 'ʊ', us: 'ᴜ' },
  { uk: 'uː', us: 'u' },
  { uk: 'ʌ', us: 'ʌ' },
  { uk: 'ɜː', us: 'ɝ' },
  { uk: 'ə', us: 'ə' }
];

// 双元音：K.K. 把 face / goat 记成 e / oʊ，央元音+ə 记成 r 化拼写
const DIPH_SLOTS: IpaSlot[] = [
  { uk: 'eɪ', us: 'e' },
  { uk: 'əʊ', us: 'oʊ' },
  { uk: 'aɪ', us: 'aɪ' },
  { uk: 'aʊ', us: 'aʊ' },
  { uk: 'ɔɪ', us: 'ɔɪ' },
  { uk: 'ɪə', us: 'ɪr' },
  { uk: 'eə', us: 'ɛr' },
  { uk: 'ʊə', us: 'ʊr' }
];

// 辅音：两套体系只差 g 的字形，DJ 用开尾 ɡ、K.K. 用回尾 g
const CONSONANT_SLOTS: IpaSlot[] = [
  { uk: 'p', us: 'p' }, { uk: 'b', us: 'b' }, { uk: 't', us: 't' }, { uk: 'd', us: 'd' },
  { uk: 'k', us: 'k' }, { uk: 'ɡ', us: 'g' }, { uk: 'f', us: 'f' }, { uk: 'v', us: 'v' },
  { uk: 'θ', us: 'θ' }, { uk: 'ð', us: 'ð' }, { uk: 's', us: 's' }, { uk: 'z', us: 'z' },
  { uk: 'ʃ', us: 'ʃ' }, { uk: 'ʒ', us: 'ʒ' }, { uk: 'h', us: 'h' }, { uk: 'tʃ', us: 'tʃ' },
  { uk: 'dʒ', us: 'dʒ' }, { uk: 'm', us: 'm' }, { uk: 'n', us: 'n' }, { uk: 'ŋ', us: 'ŋ' },
  { uk: 'l', us: 'l' }, { uk: 'r', us: 'r' }, { uk: 'j', us: 'j' }, { uk: 'w', us: 'w' }
];

// 只有在本体系没有对应音位时才单独成组：
// 英式：ɒ 在美式并入 ɑ/ɔ；tr/dr/ts/dz 在 K.K. 与现 BBC 方案里不算独立音位
const UK_ONLY: string[] = ['ɒ', 'tr', 'dr', 'ts', 'dz'];
// 美式：ɚ 是 K.K. 专有符号；hw 在英式视为 /hw/ 连缀
const US_ONLY: string[] = ['ɚ', 'hw'];

// 音标专用编辑弹窗：上方编辑框，下方自定义键盘。
// 英式/美式共用一个弹窗，顶部切换口音；两套符号按 DJ / K.K. 体系分开排列，各方言特有符号单独成组。
// 不走系统输入法，避免音标字符要在普通键盘里翻找。
@CustomDialog
export struct IpaEditorDialog {
  // @CustomDialog 要求必须声明该属性；关闭动作由父组件的 onClosed 完成（注入的 controller 在本工程不可用）
  controller?: CustomDialogController;
  // 打开时按口音读取对应输入框的最新值：CustomDialogController 在创建时就绑定了参数，闭包才能拿到当前表单内容
  readValue: (accent: string) => string = (accent: string) => '';
  // 从哪个输入框点进来就先用哪个口音：'uk' | 'us'
  initialAccent: string = 'uk';
  tr: (en: string, zh: string) => string = (en: string, zh: string) => zh;
  // 确认时把值和口音一起回传，由调用方写回对应字段
  onConfirm: (value: string, accent: string) => void = () => {};
  // 由父组件持有的 controller 关闭弹窗：注入的 controller 在本工程不可用
  onClosed: () => void = () => {};

  @State accent: string = 'uk';
  @State value: string = '';
  @State caret: number = 0;
  // 「更多」符号行是否展开
  @State moreSymbols: boolean = false;
  private input: TextInputController = new TextInputController();

  aboutToAppear(): void {
    this.setAccent(this.initialAccent === 'us' ? 'us' : 'uk');
  }

  // 切换口音：换成该口音输入框里的现有内容，避免把英式内容写进美式
  private setAccent(next: string): void {
    this.accent = next;
    this.value = this.readValue(next);
    this.caret = this.value.length;
    this.placeCaret();
  }

  // 按符号个数算网格高度：整行等宽，不足一行也按整行高度占位
  private gridHeight(count: number): number {
    const rows = Math.ceil(count / GRID_COLS);
    return rows * KEY_HEIGHT + (rows - 1) * KEY_GAP;
  }

  // 当前口音下每个发音位置的写法：位置固定，只换符号
  private slotSymbols(slots: IpaSlot[]): string[] {
    const list: string[] = [];
    for (const slot of slots) {
      list.push(this.accent === 'uk' ? slot.uk : slot.us);
    }
    return list;
  }

  // 键盘分组：每次渲染都按当前口音重算，不能把数组当 @Builder 参数传进去（那是首帧快照，不会随口音刷新）
  private keyboardGroups(): IpaGroup[] {
    const groups: IpaGroup[] = [];
    const mono: IpaGroup = {
      title: this.tr('Monophthongs', '单元音'),
      symbols: this.slotSymbols(MONO_SLOTS),
      textColor: phonemeTypeColorFor('iː'),
      bgColor: phonemeTypeBgFor('iː')
    };
    groups.push(mono);
    const diph: IpaGroup = {
      title: this.tr('Diphthongs', '双元音'),
      symbols: this.slotSymbols(DIPH_SLOTS),
      textColor: phonemeTypeColorFor('eɪ'),
      bgColor: phonemeTypeBgFor('eɪ')
    };
    groups.push(diph);
    const cons: IpaGroup = {
      title: this.tr('Consonants', '辅音'),
      symbols: this.slotSymbols(CONSONANT_SLOTS),
      textColor: phonemeTypeColorFor('p'),
      bgColor: phonemeTypeBgFor('p')
    };
    groups.push(cons);
    // 只有本体系没有对应音位的符号才单独列出
    const special: IpaGroup = this.accent === 'uk'
      ? { title: this.tr('DJ only', '英式特有'), symbols: UK_ONLY,
        textColor: Palette.primary, bgColor: Palette.primarySoft }
      : { title: this.tr('K.K. only', '美式特有'), symbols: US_ONLY,
        textColor: Palette.primary, bgColor: Palette.primarySoft };
    groups.push(special);
    return groups;
  }

  // 编辑框保持聚焦以便显示光标，但不弹系统键盘
  private placeCaret(): void {
    const pos = this.caret;
    setTimeout(() => {
      this.input.caretPosition(pos);
    }, 30);
  }

  private insert(text: string): void {
    const at = this.caret < 0 ? 0 : (this.caret > this.value.length ? this.value.length : this.caret);
    this.value = this.value.slice(0, at) + text + this.value.slice(at);
    this.caret = at + text.length;
    this.placeCaret();
  }

  private backspace(): void {
    if (this.caret <= 0) {
      return;
    }
    const at = this.caret > this.value.length ? this.value.length : this.caret;
    this.value = this.value.slice(0, at - 1) + this.value.slice(at);
    this.caret = at - 1;
    this.placeCaret();
  }

  private deleteForward(): void {
    if (this.caret >= this.value.length) {
      return;
    }
    const at = this.caret < 0 ? 0 : this.caret;
    this.value = this.value.slice(0, at) + this.value.slice(at + 1);
    this.placeCaret();
  }

  private moveLeft(): void {
    if (this.caret > 0) {
      this.caret -= 1;
      this.placeCaret();
    }
  }

  private moveRight(): void {
    if (this.caret < this.value.length) {
      this.caret += 1;
      this.placeCaret();
    }
  }

  private clearAll(): void {
    this.value = '';
    this.caret = 0;
    this.placeCaret();
  }

  private finish(): void {
    this.onConfirm(this.value.trim(), this.accent);
    this.onClosed();
  }

  @Builder
  opButton(label: string, code: string) {
    Button(label)
      .fontSize(12)
      .fontColor(Palette.ink)
      .backgroundColor(Palette.chipBg)
      .height(34)
      .layoutWeight(1)
      .padding({ left: 0, right: 0 })
      .onClick(() => {
        if (code === 'left') {
          this.moveLeft();
        } else if (code === 'right') {
          this.moveRight();
        } else if (code === 'back') {
          this.backspace();
        } else if (code === 'del') {
          this.deleteForward();
        } else {
          this.clearAll();
        }
      })
  }

  @Builder
  accentChip(label: string, code: string) {
    Text(label)
      .fontSize(13)
      .fontColor(this.accent === code ? Palette.onPrimary : Palette.sub)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .backgroundColor(this.accent === code ? Palette.primary : Palette.chipBg)
      .borderRadius(8)
      .onClick(() => {
        if (this.accent !== code) {
          this.setAccent(code);
        }
      })
  }

  @Builder
  symbolKey(symbol: string, label: string, textColor: string, bgColor: string) {
    Button(label)
      .fontSize(14)
      .fontColor(textColor)
      .backgroundColor(bgColor)
      .width('100%')
      .height(34)
      .padding({ left: 0, right: 0 })
      .onClick(() => this.insert(symbol))
  }

  // 展开行里的符号：插入后立刻收起，恢复成常用的一行
  @Builder
  moreKey(symbol: string) {
    Button(symbol)
      .fontSize(14)
      .fontColor(Palette.ink)
      .backgroundColor(Palette.chipBg)
      .width('100%')
      .height(34)
      .padding({ left: 0, right: 0 })
      .onClick(() => {
        this.insert(symbol);
        this.moreSymbols = false;
      })
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        this.accentChip('IPA (UK)', 'uk')
        this.accentChip('IPA (US)', 'us')
        Blank()
        Text(this.tr('Done', '完成'))
          .fontSize(14)
          .fontColor(Palette.primary)
          .onClick(() => this.finish())
      }
      .width('100%')

      TextInput({ text: this.value, controller: this.input })
        .enableKeyboardOnFocus(false)
        .fontSize(18)
        .height(48)
        .borderRadius(10)
        .backgroundColor(Palette.surface)
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.value = value;
        })
        .onTextSelectionChange((start: number, end: number) => {
          this.caret = start;
        })

      // 第一行操作：光标左右移动、向前删除、向后删除、清空
      Row({ space: 6 }) {
        this.opButton('←', 'left')
        this.opButton('→', 'right')
        this.opButton('⌫', 'back')
        this.opButton('⌦', 'del')
        this.opButton(this.tr('Clear', '清空'), 'clear')
      }
      .width('100%')

      // 常用符号只占一行：前三个符号 + 空格 + 分号，最后一格是「更多」
      Row({ space: 6 }) {
        ForEach(EXTRA_COMMON, (symbol: string, index: number) => {
          Column() {
            this.symbolKey(symbol, symbol === ' ' ? this.tr('Space', '空格') : symbol,
              Palette.ink, Palette.chipBg)
          }
          .layoutWeight(1)
        }, (symbol: string, index: number) => `extra_${index}_${symbol}`)
        Column() {
          Button(this.moreSymbols ? this.tr('Less', '收起') : this.tr('More', '更多'))
            .fontSize(12)
            .fontColor(Palette.primary)
            .backgroundColor(Palette.primarySoft)
            .width('100%')
            .height(34)
            .padding({ left: 0, right: 0 })
            .onClick(() => {
              this.moreSymbols = !this.moreSymbols;
            })
        }
        .layoutWeight(1)
      }
      .width('100%')

      // 展开的其余符号：列宽与上一行一致，选中一个后自动收起
      if (this.moreSymbols) {
        Grid() {
          ForEach(EXTRA_MORE, (symbol: string, index: number) => {
            GridItem() {
              this.moreKey(symbol)
            }
          }, (symbol: string, index: number) => `extra_more_${index}_${symbol}`)
        }
        .columnsTemplate('repeat(6, 1fr)')
        .columnsGap(6)
        .rowsGap(6)
        .height(34)
        .width('100%')
      }

      // 音标表按 DJ / K.K. 体系分四段：单元音、双元音、辅音、本口音特有；特有符号单独成组
      Scroll() {
        Column({ space: 10 }) {
          // 分组内容在键盘分组方法里按当前口音现算，切换口音时整组重建；分区不写标题，省出高度
          ForEach(this.keyboardGroups(), (group: IpaGroup, groupIndex: number) => {
            Grid() {
              ForEach(group.symbols, (symbol: string, index: number) => {
                GridItem() {
                  this.symbolKey(symbol, symbol, group.textColor, group.bgColor)
                }
              }, (symbol: string, index: number) =>
                `ipa_${this.accent}_${groupIndex}_${index}_${symbol}`)
            }
            .columnsTemplate('repeat(6, 1fr)')
            .columnsGap(6)
            .rowsGap(6)
            .height(this.gridHeight(group.symbols.length))
            .width('100%')
          }, (group: IpaGroup, groupIndex: number) =>
            `grp_${this.accent}_${groupIndex}_${group.title}`)
        }
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .height(430)
      .scrollBar(BarState.Off)
      .width('100%')

      Row({ space: 10 }) {
        Button(this.tr('Cancel', '取消'))
          .fontSize(14)
          .fontColor(Palette.ink)
          .backgroundColor(Palette.chipBg)
          .height(42)
          .layoutWeight(1)
          .onClick(() => this.onClosed())
        Button(this.tr('Confirm', '确认'))
          .fontSize(14)
          .fontColor(Color.White)
          .backgroundColor(Palette.primary)
          .height(42)
          .layoutWeight(1)
          .onClick(() => this.finish())
      }
      .width('100%')
    }
    .width('92%')
    .padding(16)
    .borderRadius(16)
    .backgroundColor(Palette.bg)
  }
}
