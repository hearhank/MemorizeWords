import { PHONEMES, PhonemeInfo, phonemeTypeBgFor, phonemeTypeColorFor } from '../data/PhonemeData';
import { Palette } from '../common/Ui';

// 音标编辑键盘的附加符号：斜杠、重音、长音、空格、连字符与少量标点
const EXTRA_SYMBOLS: string[] = ['/', 'ˈ', 'ˌ', 'ː', ' ', '-', '.', ',', ';'];

// 音标专用编辑弹窗：上方编辑框，下方自定义键盘。
// 不走系统输入法，避免音标字符要在普通键盘里翻找。
@CustomDialog
export struct IpaEditorDialog {
  controller?: CustomDialogController;
  // 打开时读取最新值：CustomDialogController 在创建时就绑定了参数，闭包才能拿到当前表单内容
  readValue: () => string = () => '';
  accentLabel: string = '';
  tr: (en: string, zh: string) => string = (en: string, zh: string) => zh;
  onConfirm: (value: string) => void = () => {};

  @State value: string = '';
  @State caret: number = 0;
  private input: TextInputController = new TextInputController();

  aboutToAppear(): void {
    this.value = this.readValue();
    this.caret = this.value.length;
    this.placeCaret();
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
    this.onConfirm(this.value.trim());
    this.controller?.close();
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
  symbolKey(symbol: string, label: string, textColor: string, bgColor: string) {
    Button(label)
      .fontSize(14)
      .fontColor(textColor)
      .backgroundColor(bgColor)
      .height(34)
      .constraintSize({ minWidth: 38 })
      .padding({ left: 6, right: 6 })
      .margin(2)
      .onClick(() => this.insert(symbol))
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.accentLabel)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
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

      // 符号行
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(EXTRA_SYMBOLS, (symbol: string, index: number) => {
          this.symbolKey(symbol, symbol === ' ' ? this.tr('Space', '空格') : symbol,
            Palette.ink, Palette.chipBg)
        }, (symbol: string, index: number) => `extra_${index}_${symbol}`)
      }
      .width('100%')

      // 48 个音标：按长元音、短元音、双元音、辅音的原顺序排列
      Scroll() {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
          ForEach(PHONEMES, (info: PhonemeInfo, index: number) => {
            this.symbolKey(info.symbol, info.symbol, phonemeTypeColorFor(info.symbol),
              phonemeTypeBgFor(info.symbol))
          }, (info: PhonemeInfo, index: number) => `ipa_${index}_${info.symbol}`)
        }
        .width('100%')
      }
      .edgeEffect(EdgeEffect.Spring)
      .height(240)
      .scrollBar(BarState.Off)
      .width('100%')

      Row({ space: 10 }) {
        Button(this.tr('Cancel', '取消'))
          .fontSize(14)
          .fontColor(Palette.ink)
          .backgroundColor(Palette.chipBg)
          .height(42)
          .layoutWeight(1)
          .onClick(() => this.controller?.close())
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
