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
    .padding(16)
    .backgroundColor(Palette.bg)
    .borderRadius(20)
  }
}
