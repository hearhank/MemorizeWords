import { AppStore } from '../data/AppStore';
import { AppButton, Palette } from '../common/Ui';
import { tr } from '../common/I18n';

// 粘贴文本导入词库：与文件导入共用同一套解析规则
@CustomDialog
export struct PasteImportDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  onImport: (text: string) => void = () => {};
  // 由父组件持有的 controller 关闭弹窗，避免注入的 controller 不可用
  onClosed: () => void = () => {};
  onToast: (message: string) => void = () => {};

  @State text: string = '';

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  private confirm(): void {
    if (this.text.trim().length === 0) {
      this.onToast(this.t('Paste some words first', '请先粘贴单词内容'));
      return;
    }
    this.onImport(this.text);
    this.text = '';
    this.onClosed();
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text(this.t('Paste words to import', '粘贴文本导入词库'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Palette.ink)
        Blank()
        Text('✕')
          .fontSize(16)
          .fontColor(Palette.sub)
          .padding(6)
          .onClick(() => this.onClosed())
      }
      .width('100%')

      Text(this.t('One word per line. Start a new unit with a line beginning with ###.',
        '每行一个单词或短语，用 ### 开头另起一个单元。'))
        .fontSize(11)
        .fontColor(Palette.sub)
        .width('100%')

      // 文本区封顶：不封的话粘贴几十行会把弹窗顶出屏幕，导入/取消按钮跟着跑丢
      TextArea({ placeholder: this.t('Paste your word list here', '在此粘贴单词列表'), text: this.text })
        .width('100%')
        .constraintSize({ minHeight: 200, maxHeight: 300 })
        .borderRadius(10)
        .backgroundColor(Palette.surface)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .onChange((value: string) => {
          this.text = value;
        })

      AppButton({
        label: this.t('Import', '导入'),
        onTap: () => this.confirm()
      })
      AppButton({
        label: this.t('Cancel', '取消'),
        bg: Palette.chipBg,
        fg: Palette.sub,
        onTap: () => this.onClosed()
      })
    }
    .width('92%')
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(16)
  }
}
