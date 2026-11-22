import { AppStore } from '../data/AppStore';
import { findEntry } from '../logic/Scheduler';
import { Palette } from './Ui';

@Component
export struct TappableText {
  store: AppStore = AppStore.get();
  // 这些属性必须用 @Prop 才能随父组件（换卡/换词）同步更新；
  // 普通成员只在组件创建时赋值一次，会导致释义、例句停留在旧内容
  @Prop text: string = '';
  @Prop fontSize: number = 16;
  @Prop color: string = Palette.ink;
  @Prop linkColor: string = Palette.primary;
  onWord: (word: string) => void = () => {};

  private tokens(): string[] {
    return this.text.split(' ');
  }

  private clean(token: string): string {
    return token.replace(/[^A-Za-z'-]/g, '').toLowerCase();
  }

  private isKnown(token: string): boolean {
    const word = this.clean(token);
    if (word.length === 0) {
      return false;
    }
    return findEntry(this.store.state, word) !== undefined;
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      ForEach(this.tokens(), (token: string, index: number) => {
        if (this.isKnown(token)) {
          Text(token)
            .fontSize(this.fontSize)
            .fontColor(this.linkColor)
            .decoration({ type: TextDecorationType.Underline, color: this.linkColor })
            .margin({ right: 5, bottom: 2 })
            .onClick(() => this.onWord(this.clean(token)))
        } else {
          Text(token)
            .fontSize(this.fontSize)
            .fontColor(this.color)
            .margin({ right: 5, bottom: 2 })
        }
      }, (token: string, index: number) => `${index}_${token}`)
    }
    .width('100%')
  }
}
