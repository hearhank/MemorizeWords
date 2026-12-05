import { AppStore } from '../data/AppStore';
import { ItemKind } from '../model/Models';
import { ShadowCardView } from './ShadowCardView';
import { Palette } from '../common/Ui';

@CustomDialog
export struct ShadowPracticeDialog {
  controller?: CustomDialogController;
  store: AppStore = AppStore.get();
  kind: ItemKind = ItemKind.WORD;
  itemKey: string = '';
  onClosed: () => void = () => {};

  build() {
    Column() {
      ShadowCardView({
        kind: this.kind,
        itemKey: this.itemKey,
        scored: false,
        onClose: () => this.onClosed()
      })
    }
    .width('100%')
    // 与练习页的页面边距（20）对齐，两侧才会同宽同大小的按钮
    .padding(20)
    .backgroundColor(Palette.bg)
    .borderRadius(20)
  }
}
